-- App MBA - Area iscritto: allenamenti, "non ci sono" e recuperi (dopo i file 1-8). Si puo' rieseguire.

-- Un recupero prenotato ricorda quale lezione saltata sta recuperando.
alter table presenze add column if not exists recupero_di uuid references lezioni(id) on delete set null;

create or replace function posti_formula(f formula, posti smallint) returns int language sql immutable as
$$ select least(posti::int, case f when 'my6' then 6 when 'super8' then 8 else 10 end) $$;

-- Dove si puo' recuperare: stesso livello o inferiore; in un My6 entra solo chi viene da un My6.
create or replace function recupero_ammesso(da_formula formula, da_livello livello, a_formula formula, a_livello livello) returns boolean language sql immutable as
$$ select a_livello <= da_livello and (a_formula <> 'my6' or da_formula = 'my6') $$;

create or replace function inizio_lezione(giorno date, ora time) returns timestamptz language sql immutable as
$$ select (giorno + ora) at time zone 'Europe/Rome' $$;

-- Posti occupati in una lezione: iscritti del gruppo, meno chi ha avvisato, piu' chi viene a recuperare.
create or replace function occupati(gruppo uuid, giorno_lezione date) returns int language sql stable security definer set search_path = public as $$
  select (select count(*) from gruppi_iscritti gi where gi.gruppo_id = gruppo and not gi.bozza)::int
       - (select count(*) from presenze p join lezioni l on l.id = p.lezione_id
          where l.gruppo_id = gruppo and l.giorno = giorno_lezione and p.stato = 'annullato_da_iscritto' and not p.recupero)::int
       + (select count(*) from presenze p join lezioni l on l.id = p.lezione_id
          where l.gruppo_id = gruppo and l.giorno = giorno_lezione and p.recupero and p.stato in ('prenotato', 'presente'))::int
$$;
revoke execute on function occupati(uuid, date) from public;

-- Le lezioni saltate avvisando in tempo, non ancora recuperate e non scadute (valgono fino a fine quadrimestre).
create or replace function recuperi_da_usare(iscritto uuid, per_il date default null) returns table (lezione_id uuid, formula formula, livello livello, scade_il date)
language sql stable security definer set search_path = public as $$
  select l.id, g.formula, g.livello, b.finisce_il
  from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id join blocchi b on b.id = l.blocco_id
  where p.iscritto_id = iscritto and p.stato = 'annullato_da_iscritto' and not p.recupero
    and b.finisce_il >= coalesce(per_il, (now() at time zone 'Europe/Rome')::date)
    and not exists (select 1 from presenze r where r.iscritto_id = iscritto and r.recupero and r.recupero_di = l.id)
  order by l.giorno
$$;
revoke execute on function recuperi_da_usare(uuid, date) from public;

-- Tutto quello che serve alla pagina dell'iscritto, in una chiamata.
create or replace function area_iscritto() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); adesso timestamptz := now(); oggi date := (now() at time zone 'Europe/Rome')::date; fine date := oggi + 14;
        attivo boolean; crediti jsonb; n_crediti int;
begin
  if io is null then return null; end if;
  attivo := exists (select 1 from abbonamenti a where a.iscritto_id = io and oggi between a.dal and a.al and not a.sospeso);
  select count(*), coalesce(jsonb_agg(jsonb_build_object('formula', r.formula, 'livello', r.livello, 'scade_il', r.scade_il)), '[]'::jsonb)
    into n_crediti, crediti from recuperi_da_usare(io) r;
  return jsonb_build_object(
    'oggi', oggi, 'abbonamento_attivo', attivo, 'recuperi', n_crediti,
    'scade_il', (select min(r.scade_il) from recuperi_da_usare(io) r),
    'gruppi', (select count(*) from gruppi_iscritti gi where gi.iscritto_id = io and not gi.bozza),
    'allenamenti', coalesce((
      select jsonb_agg(x.j order by x.quando) from (
        -- le lezioni dei miei gruppi
        select inizio_lezione(d::date, g.inizia) as quando, jsonb_build_object(
          'gruppo_id', g.id, 'codice', g.codice, 'giorno', d::date, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
          'sede_id', g.sede_id, 'campo', ca.nome, 'coach', co.nome, 'formula', g.formula, 'livello', g.livello, 'recupero', false,
          'iniziata', inizio_lezione(d::date, g.inizia) <= adesso,
          'annullata', coalesce(l.stato = 'annullata', false),
          'avvisato', coalesce(p.stato = 'annullato_da_iscritto', false),
          'recuperata', exists (select 1 from presenze r where r.iscritto_id = io and r.recupero and r.recupero_di = l.id)) as j
        from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id and g.attivo
        cross join generate_series(oggi, fine, interval '1 day') d
        left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
        left join lezioni l on l.gruppo_id = g.id and l.giorno = d::date
        left join presenze p on p.lezione_id = l.id and p.iscritto_id = io and not p.recupero
        where gi.iscritto_id = io and not gi.bozza and extract(isodow from d)::int = g.giorno
          and not exists (select 1 from chiusure c where c.giorno = d::date)
          and exists (select 1 from blocchi b where d::date between b.inizia_il and b.finisce_il)
        union all
        -- i recuperi che ho prenotato
        select inizio_lezione(l.giorno, g.inizia), jsonb_build_object(
          'gruppo_id', g.id, 'codice', g.codice, 'giorno', l.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
          'sede_id', g.sede_id, 'campo', ca.nome, 'coach', co.nome, 'formula', g.formula, 'livello', g.livello, 'recupero', true,
          'iniziata', inizio_lezione(l.giorno, g.inizia) <= adesso, 'annullata', l.stato = 'annullata', 'avvisato', false, 'recuperata', false)
        from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id
        left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
        where p.iscritto_id = io and p.recupero and p.stato = 'prenotato' and l.giorno >= oggi
      ) x), '[]'::jsonb),
    'dove_recuperare', case when n_crediti = 0 or not attivo then '[]'::jsonb else coalesce((
      select jsonb_agg(y.j order by y.quando) from (
        select inizio_lezione(d::date, g.inizia) as quando, jsonb_build_object(
          'gruppo_id', g.id, 'codice', g.codice, 'giorno', d::date, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
          'sede_id', g.sede_id, 'campo', ca.nome, 'coach', co.nome, 'formula', g.formula, 'livello', g.livello,
          'liberi', posti_formula(g.formula, g.posti) - occupati(g.id, d::date)) as j
        from gruppi g cross join generate_series(oggi, fine, interval '1 day') d
        left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
        left join lezioni l on l.gruppo_id = g.id and l.giorno = d::date
        where g.attivo and extract(isodow from d)::int = g.giorno
          and inizio_lezione(d::date, g.inizia) > adesso
          and coalesce(l.stato, 'prevista') <> 'annullata'
          and not exists (select 1 from chiusure c where c.giorno = d::date)
          and exists (select 1 from blocchi b where d::date between b.inizia_il and b.finisce_il)
          and not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = g.id and gi.iscritto_id = io)
          and not exists (select 1 from presenze p where p.lezione_id = l.id and p.iscritto_id = io and p.recupero)
          and exists (select 1 from recuperi_da_usare(io, d::date) r where recupero_ammesso(r.formula, r.livello, g.formula, g.livello))
          and posti_formula(g.formula, g.posti) - occupati(g.id, d::date) > 0
      ) y), '[]'::jsonb) end);
end $$;
revoke execute on function area_iscritto() from public;
grant execute on function area_iscritto() to authenticated;

-- "Non ci sono": vale solo prima dell'inizio della lezione e da' diritto a un recupero.
create or replace function non_ci_sono(gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); g gruppi%rowtype; lez uuid; blocco text;
begin
  if io is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null or not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = io and not gi.bozza) then raise exception 'Non fai parte di questo gruppo'; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata: non si puo'' piu'' avvisare'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'annullata') then raise exception 'Questa lezione e'' stata annullata dalla scuola'; end if;
  insert into presenze (lezione_id, iscritto_id, stato, recupero) values (lez, io, 'annullato_da_iscritto', false)
  on conflict (lezione_id, iscritto_id) do update set stato = 'annullato_da_iscritto', aggiornato_il = now() where not presenze.recupero;
end $$;
revoke execute on function non_ci_sono(uuid, date) from public;
grant execute on function non_ci_sono(uuid, date) to authenticated;

-- "Alla fine ci sono": si puo' fare prima dell'inizio e solo se quel recupero non e' gia' stato prenotato altrove.
create or replace function ci_sono(gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); g gruppi%rowtype; lez uuid;
begin
  if io is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  select * into g from gruppi where id = gruppo;
  select id into lez from lezioni where gruppo_id = gruppo and giorno = giorno_lezione;
  if lez is null then return; end if;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  if exists (select 1 from presenze r where r.iscritto_id = io and r.recupero and r.recupero_di = lez) then
    raise exception 'Hai gia'' prenotato il recupero di questa lezione: annulla prima quello';
  end if;
  -- il posto e' ancora suo, a meno che nel frattempo l'abbia preso chi recupera
  if occupati(gruppo, giorno_lezione) + 1 > greatest(posti_formula(g.formula, g.posti),
       (select count(*) from gruppi_iscritti gi where gi.gruppo_id = gruppo and not gi.bozza)::int) then
    raise exception 'Il tuo posto e'' stato preso da chi recupera: per questa lezione il gruppo e'' pieno';
  end if;
  delete from presenze where lezione_id = lez and iscritto_id = io and stato = 'annullato_da_iscritto' and not recupero;
end $$;
revoke execute on function ci_sono(uuid, date) from public;
grant execute on function ci_sono(uuid, date) to authenticated;

-- Prenota un recupero in un'altra lezione: fino al minuto prima, se c'e' posto e le regole lo permettono.
create or replace function prenota_recupero(gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); g gruppi%rowtype; lez uuid; blocco text; da uuid; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if io is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  perform pg_advisory_xact_lock(hashtext(gruppo::text || giorno_lezione::text));   -- due persone sull'ultimo posto: una alla volta
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if not exists (select 1 from abbonamenti a where a.iscritto_id = io and oggi between a.dal and a.al and not a.sospeso) then raise exception 'Per recuperare serve un abbonamento attivo'; end if;
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = io) then raise exception 'In questo gruppo ci sei gia'''; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  select r.lezione_id into da from recuperi_da_usare(io, giorno_lezione) r
    where recupero_ammesso(r.formula, r.livello, g.formula, g.livello) limit 1;
  if da is null then raise exception 'Non hai un recupero che valga per questo gruppo'; end if;
  if posti_formula(g.formula, g.posti) - occupati(gruppo, giorno_lezione) <= 0 then raise exception 'Non c''e'' piu'' posto in questa lezione'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'annullata') then raise exception 'Questa lezione e'' stata annullata'; end if;
  insert into presenze (lezione_id, iscritto_id, stato, recupero, recupero_di) values (lez, io, 'prenotato', true, da);
exception when unique_violation then raise exception 'Hai gia'' una prenotazione in questa lezione';
end $$;
revoke execute on function prenota_recupero(uuid, date) from public;
grant execute on function prenota_recupero(uuid, date) to authenticated;

create or replace function annulla_recupero(gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); g gruppi%rowtype;
begin
  if io is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  select * into g from gruppi where id = gruppo;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata: il recupero non si puo'' piu'' annullare'; end if;
  delete from presenze p using lezioni l where l.id = p.lezione_id and l.gruppo_id = gruppo and l.giorno = giorno_lezione
    and p.iscritto_id = io and p.recupero and p.stato = 'prenotato';
end $$;
revoke execute on function annulla_recupero(uuid, date) from public;
grant execute on function annulla_recupero(uuid, date) to authenticated;

-- Gli allenatori vedono anche chi viene a recuperare e possono segnarne la presenza.
-- Le lezioni di un giorno, con gli iscritti di ogni gruppo. L'allenatore vede i suoi gruppi (o tutti, in sola lettura);
-- il responsabile li vede tutti. Il telefono si vede solo nei gruppi che si possono segnare.
create or replace function lezioni_del_giorno(giorno_richiesto date, tutti boolean default false) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id(); oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if r is null or r not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  return jsonb_build_object(
    'giorno', giorno_richiesto,
    'oggi', oggi,
    'chiusura', (select coalesce(motivo, 'Giorno di chiusura') from chiusure where giorno = giorno_richiesto),
    'in_calendario', exists (select 1 from blocchi b where giorno_richiesto between b.inizia_il and b.finisce_il),
    'gruppi', coalesce((
      select jsonb_agg(s.x order by s.inizia, s.sede_id, s.campo) from (
        select g.inizia, g.sede_id, ca.nome as campo, jsonb_build_object(
          'gruppo_id', g.id, 'codice', g.codice, 'sede_id', g.sede_id, 'campo', ca.nome,
          'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
          'formula', g.formula, 'livello', g.livello, 'posti', g.posti, 'coach', co.nome,
          'mio', (r = 'admin' or g.coach_id = me or coalesce(l.coach_effettivo_id = me, false)),
          'mio_gruppo', (me is not null and (g.coach_id = me or coalesce(l.coach_effettivo_id = me, false))),
          'stato', coalesce(l.stato::text, 'prevista'), 'salvate_il', l.presenze_salvate_il,
          'iscritti', coalesce((
            select jsonb_agg(jsonb_build_object(
              'id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'livello', i.livello,
              'cellulare', case when r = 'admin' or g.coach_id = me or coalesce(l.coach_effettivo_id = me, false) then i.cellulare end,
              'certificato', (select case when max(c.scade_il) is null then 'mancante' when max(c.scade_il) < giorno_richiesto then 'scaduto' else 'valido' end
                              from certificati c where c.iscritto_id = i.id),
              'presenza', p.stato, 'recupero', chi.ospite) order by chi.ospite, i.cognome, i.nome)
            from (select gi.iscritto_id, false as ospite from gruppi_iscritti gi where gi.gruppo_id = g.id and not gi.bozza
                  union all
                  select pr.iscritto_id, true from presenze pr where pr.lezione_id = l.id and pr.recupero) chi
            join iscritti i on i.id = chi.iscritto_id
            left join presenze p on p.lezione_id = l.id and p.iscritto_id = i.id), '[]'::jsonb)) as x
        from gruppi g
        left join campi ca on ca.id = g.campo_id
        left join coach co on co.id = g.coach_id
        left join lezioni l on l.gruppo_id = g.id and l.giorno = giorno_richiesto
        where g.attivo and g.giorno = extract(isodow from giorno_richiesto)::int
          and (tutti or r = 'admin' or g.coach_id = me or l.coach_effettivo_id = me)
      ) s), '[]'::jsonb));
end $$;
revoke execute on function lezioni_del_giorno(date, boolean) from public;
grant execute on function lezioni_del_giorno(date, boolean) to authenticated;

-- Salva le presenze di una lezione. L'allenatore puo' segnare solo i suoi gruppi, da oggi fino a 7 giorni indietro;
-- il responsabile qualsiasi gruppo e qualsiasi giorno passato.
create or replace function salva_presenze(gruppo uuid, giorno_lezione date, presenti uuid[], assenti uuid[]) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id(); g gruppi%rowtype; lez uuid; adesso timestamptz := now();
        oggi date := (now() at time zone 'Europe/Rome')::date; tutti uuid[] := coalesce(presenti, '{}') || coalesce(assenti, '{}');
begin
  if r is null or r not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if giorno_lezione > oggi then raise exception 'Non si possono segnare presenze di una lezione futura'; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Questo gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  if r = 'coach' then
    if not (g.coach_id is not distinct from me or exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.coach_effettivo_id = me)) or me is null then
      raise exception 'Puoi segnare le presenze solo dei tuoi gruppi';
    end if;
    if giorno_lezione < oggi - 7 then raise exception 'Sono passati piu'' di 7 giorni: chiedi al responsabile di correggere'; end if;
  end if;
  if exists (select 1 from unnest(coalesce(presenti, '{}')) p where p = any (coalesce(assenti, '{}'))) then raise exception 'Una persona non puo'' essere presente e assente insieme'; end if;
  if exists (select 1 from unnest(tutti) p where not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = p)
             and not exists (select 1 from presenze pr join lezioni l on l.id = pr.lezione_id
                             where l.gruppo_id = gruppo and l.giorno = giorno_lezione and pr.iscritto_id = p and pr.recupero)) then
    raise exception 'C''e'' una persona che non fa parte di questo gruppo';
  end if;
  insert into lezioni (gruppo_id, giorno, blocco_id, stato, presenze_salvate_il)
  values (gruppo, giorno_lezione, (select id from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1), 'svolta', adesso)
  on conflict (gruppo_id, giorno) do update set stato = 'svolta', presenze_salvate_il = adesso
  returning id into lez;
  insert into presenze (lezione_id, iscritto_id, stato, aggiornato_il)
  select lez, p, 'presente'::stato_presenza, adesso from unnest(coalesce(presenti, '{}')) p
  union all select lez, p, 'assente'::stato_presenza, adesso from unnest(coalesce(assenti, '{}')) p
  on conflict (lezione_id, iscritto_id) do update set stato = excluded.stato, aggiornato_il = adesso
    where presenze.stato not in ('annullato_da_iscritto', 'annullato_da_scuola') or excluded.stato = 'presente';
  return adesso;
end $$;
revoke execute on function salva_presenze(uuid, date, uuid[], uuid[]) from public;
grant execute on function salva_presenze(uuid, date, uuid[], uuid[]) to authenticated;

