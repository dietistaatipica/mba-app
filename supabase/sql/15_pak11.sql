-- App MBA - Pak 11: ingressi, prenotazioni dall'app e a mano (dopo i file 1-14). Si puo' rieseguire.
-- Regole: il Pak 11 non ha un gruppo fisso; l'ingresso si scala solo quando la persona e' segnata presente.

alter table presenze add column if not exists ingresso boolean not null default false;     -- lezione prenotata con un ingresso del pacchetto
alter table abbonamenti add column if not exists ingressi_usati_prima smallint;            -- ingressi gia' usati prima di passare all'app
alter table abbonamenti add column if not exists ingressi_contati_al date;                 -- fino a che giorno vale quel conteggio
update abbonamenti a set lezioni_totali = p.lezioni from prodotti p where p.id = a.prodotto_id and p.tipo = 'pak11' and a.lezioni_totali is null;

-- Il conto di un pacchetto: usati = quelli prima dell'app + le presenze segnate dopo; prenotati = lezioni future gia' prenotate.
create or replace function pak_conto(abbonamento uuid) returns table (totali int, usati int, prenotati int, rimasti int)
language sql stable security definer set search_path = public as $$
  select t.totali, t.usati, t.prenotati, greatest(t.totali - t.usati - t.prenotati, 0) from (
    select coalesce(a.lezioni_totali, 11)::int as totali,
      coalesce(a.ingressi_usati_prima, 0)::int + (select count(*) from presenze p join lezioni l on l.id = p.lezione_id
        where p.iscritto_id = a.iscritto_id and p.stato = 'presente' and not p.prova and not p.recupero
          and l.giorno between greatest(a.dal, coalesce(a.ingressi_contati_al + 1, a.dal)) and a.al)::int as usati,
      (select count(*) from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id
        where p.iscritto_id = a.iscritto_id and p.ingresso and p.stato = 'prenotato' and l.stato <> 'annullata'
          and l.giorno between a.dal and a.al and inizio_lezione(l.giorno, g.finisce) > now())::int as prenotati
    from abbonamenti a where a.id = abbonamento) t
$$;
revoke execute on function pak_conto(uuid) from public;

-- Il pacchetto valido in un certo giorno: prima quello che ha ancora ingressi, poi quello che scade prima.
create or replace function pak_attivo(iscritto uuid, giorno date) returns uuid
language sql stable security definer set search_path = public as $$
  select a.id from abbonamenti a join prodotti p on p.id = a.prodotto_id
  where a.iscritto_id = iscritto and p.tipo = 'pak11' and not a.sospeso and giorno between a.dal and a.al
  order by ((select c.rimasti from pak_conto(a.id) c) > 0) desc, a.al, a.dal limit 1
$$;
revoke execute on function pak_attivo(uuid, date) from public;

-- Controlli comuni a ogni prenotazione; restituisce la lezione (la crea se non c'e' ancora).
create or replace function pak_lezione(gruppo uuid, giorno_lezione date) returns uuid
language plpgsql security definer set search_path = public as $$
declare g gruppi%rowtype; blocco text; lez uuid;
begin
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if giorno_lezione is null or extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Questo gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.stato = 'annullata') then raise exception 'Quella lezione e'' stata annullata'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  return lez;
end $$;
revoke execute on function pak_lezione(uuid, date) from public;

-- ------------------------------------------------------------------ chi ha il Pak 11
create or replace function area_pak() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io iscritti%rowtype; oggi date := (now() at time zone 'Europe/Rome')::date; fine date := oggi + 14; pk uuid; a abbonamenti%rowtype; c record; scaduto date;
begin
  select * into io from iscritti where utente_id = auth.uid();
  if io.id is null then return null; end if;
  pk := pak_attivo(io.id, oggi);
  if pk is null then
    select max(x.al) into scaduto from abbonamenti x join prodotti p on p.id = x.prodotto_id where x.iscritto_id = io.id and p.tipo = 'pak11' and x.al < oggi and x.al > oggi - 90;
    if scaduto is null then return null; end if;
    return jsonb_build_object('attivo', false, 'scaduto_il', scaduto);
  end if;
  select * into a from abbonamenti where id = pk;
  select * into c from pak_conto(pk);
  return jsonb_build_object('attivo', true, 'totali', c.totali, 'usati', c.usati, 'prenotati', c.prenotati, 'rimasti', c.rimasti, 'scade_il', a.al,
    'da_caricare', a.ingressi_usati_prima is null and a.origine is distinct from 'registrato dal responsabile' and a.origine is distinct from 'nuovo iscritto',
    'senza_livello', io.livello is null,
    'prenotazioni', coalesce((select jsonb_agg(x.j order by x.quando) from (
      select inizio_lezione(l.giorno, g.inizia) as quando, jsonb_build_object('gruppo_id', g.id, 'codice', g.codice, 'giorno', l.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
        'sede_id', g.sede_id, 'campo', ca.nome, 'coach', co.nome, 'formula', g.formula, 'livello', g.livello,
        'iniziata', inizio_lezione(l.giorno, g.inizia) <= now(), 'annullata', l.stato = 'annullata') as j
      from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id
      left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
      where p.iscritto_id = io.id and p.ingresso and p.stato = 'prenotato' and l.giorno >= oggi) x), '[]'::jsonb),
    'dove', case when c.rimasti = 0 or io.livello is null then '[]'::jsonb else coalesce((select jsonb_agg(y.j order by y.quando) from (
      select inizio_lezione(d::date, g.inizia) as quando, jsonb_build_object('gruppo_id', g.id, 'codice', g.codice, 'giorno', d::date, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
        'sede_id', g.sede_id, 'campo', ca.nome, 'coach', co.nome, 'formula', g.formula, 'livello', g.livello,
        'liberi', posti_formula(g.formula, g.posti) - occupati(g.id, d::date)) as j
      from gruppi g cross join generate_series(oggi, least(fine, a.al), interval '1 day') d
      left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
      left join lezioni l on l.gruppo_id = g.id and l.giorno = d::date
      where g.attivo and extract(isodow from d)::int = g.giorno
        and inizio_lezione(d::date, g.inizia) > now()
        and coalesce(l.stato, 'prevista') <> 'annullata'
        and not exists (select 1 from chiusure k where k.giorno = d::date)
        and exists (select 1 from blocchi b where d::date between b.inizia_il and b.finisce_il)
        and not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = g.id and gi.iscritto_id = io.id)
        and not exists (select 1 from presenze p where p.lezione_id = l.id and p.iscritto_id = io.id)
        and recupero_ammesso('standard', io.livello, g.formula, g.livello)
        and posti_formula(g.formula, g.posti) - occupati(g.id, d::date) > 0) y), '[]'::jsonb) end);
end $$;
revoke execute on function area_pak() from public;
grant execute on function area_pak() to authenticated;

-- Prenota una lezione con un ingresso: fino al minuto prima, dove c'e' posto, al proprio livello o sotto, mai in un My6.
create or replace function prenota_pak(gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; g gruppi%rowtype; pk uuid; lez uuid;
begin
  select * into io from iscritti where utente_id = auth.uid();
  if io.id is null then raise exception 'Nessuna scheda collegata a questo accesso'; end if;
  pk := pak_attivo(io.id, giorno_lezione);
  if pk is null then raise exception 'In quel giorno non hai un Pak 11 valido'; end if;
  if (select rimasti from pak_conto(pk)) <= 0 then raise exception 'Hai finito gli ingressi del tuo Pak 11'; end if;
  if io.livello is null then raise exception 'Il responsabile deve ancora assegnarti il livello: scrivi alla segreteria'; end if;
  lez := pak_lezione(gruppo, giorno_lezione);
  select * into g from gruppi where id = gruppo;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'Questa lezione e'' gia'' iniziata'; end if;
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = io.id) or exists (select 1 from presenze p where p.lezione_id = lez and p.iscritto_id = io.id) then
    raise exception 'Sei gia'' in questa lezione';
  end if;
  if not recupero_ammesso('standard', io.livello, g.formula, g.livello) then raise exception 'Puoi prenotare solo al tuo livello o a un livello inferiore, e non nei gruppi My6'; end if;
  if posti_formula(g.formula, g.posti) - occupati(gruppo, giorno_lezione) <= 0 then raise exception 'Non ci sono piu'' posti liberi in questa lezione'; end if;
  insert into presenze (lezione_id, iscritto_id, stato, ingresso) values (lez, io.id, 'prenotato', true);
end $$;
revoke execute on function prenota_pak(uuid, date) from public;
grant execute on function prenota_pak(uuid, date) to authenticated;

create or replace function annulla_pak(gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); tolte int;
begin
  if io is null then raise exception 'Nessuna scheda collegata a questo accesso'; end if;
  if exists (select 1 from gruppi g where g.id = gruppo and inizio_lezione(giorno_lezione, g.inizia) <= now()) then raise exception 'La lezione e'' gia'' iniziata: non si puo'' piu'' annullare'; end if;
  delete from presenze p using lezioni l where l.id = p.lezione_id and l.gruppo_id = gruppo and l.giorno = giorno_lezione and p.iscritto_id = io and p.ingresso and p.stato = 'prenotato';
  get diagnostics tolte = row_count;
  if tolte = 0 then raise exception 'Non hai una prenotazione in questa lezione'; end if;
end $$;
revoke execute on function annulla_pak(uuid, date) from public;
grant execute on function annulla_pak(uuid, date) to authenticated;

-- ------------------------------------------------------------------ il responsabile
-- I pacchetti di una persona, con il conto e le lezioni prenotate.
create or replace function pak_di(iscritto uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('abbonamento_id', a.id, 'dal', a.dal, 'al', a.al, 'scaduto', a.al < oggi, 'totali', c.totali, 'usati', c.usati, 'prenotati', c.prenotati, 'rimasti', c.rimasti,
      'usati_prima', a.ingressi_usati_prima, 'contati_al', a.ingressi_contati_al,
      'prenotazioni', coalesce((select jsonb_agg(jsonb_build_object('gruppo_id', g.id, 'codice', g.codice, 'giorno', l.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'stato', p.stato) order by l.giorno, g.inizia)
                      from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id
                      where p.iscritto_id = a.iscritto_id and p.ingresso and l.giorno between a.dal and a.al and l.giorno >= oggi - 14), '[]'::jsonb)) order by a.al)
    from abbonamenti a join prodotti p on p.id = a.prodotto_id cross join lateral pak_conto(a.id) c
    where a.iscritto_id = iscritto and p.tipo = 'pak11' and a.al >= oggi - 60), '[]'::jsonb);
end $$;
revoke execute on function pak_di(uuid) from public;
grant execute on function pak_di(uuid) to authenticated;

-- Tutti i Pak 11 in corso, da chi ne ha meno.
create or replace function pak_riepilogo() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('abbonamento_id', a.id, 'iscritto_id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'livello', i.livello, 'sede_id', a.sede_id, 'al', a.al,
      'totali', c.totali, 'usati', c.usati, 'prenotati', c.prenotati, 'rimasti', c.rimasti, 'da_caricare', a.ingressi_usati_prima is null and a.origine is distinct from 'registrato dal responsabile' and a.origine is distinct from 'nuovo iscritto',
      'in_gruppo', exists (select 1 from gruppi_iscritti gi where gi.iscritto_id = i.id)) order by c.rimasti, a.al, i.cognome, i.nome)
    from abbonamenti a join prodotti p on p.id = a.prodotto_id join iscritti i on i.id = a.iscritto_id cross join lateral pak_conto(a.id) c
    where p.tipo = 'pak11' and not a.sospeso and a.al >= oggi), '[]'::jsonb);
end $$;
revoke execute on function pak_riepilogo() from public;
grant execute on function pak_riepilogo() to authenticated;

-- Quanti ingressi aveva gia' usato prima dell'app, e fino a che giorno vale quel numero.
create or replace function imposta_pak_usati(abbonamento uuid, usati int, contati_al date) returns void
language plpgsql security definer set search_path = public as $$
declare a abbonamenti%rowtype;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select x.* into a from abbonamenti x join prodotti p on p.id = x.prodotto_id where x.id = abbonamento and p.tipo = 'pak11';
  if a.id is null then raise exception 'Pak 11 non trovato'; end if;
  if usati is null or usati < 0 or usati > coalesce(a.lezioni_totali, 11) then raise exception 'Gli ingressi usati vanno da 0 a %', coalesce(a.lezioni_totali, 11); end if;
  update abbonamenti set ingressi_usati_prima = usati, ingressi_contati_al = coalesce(contati_al, (now() at time zone 'Europe/Rome')::date) where id = abbonamento;
end $$;
revoke execute on function imposta_pak_usati(uuid, int, date) from public;
grant execute on function imposta_pak_usati(uuid, int, date) to authenticated;

-- Il responsabile prenota a mano una lezione per chi ha il Pak 11 (anche se il gruppo e' pieno o di un altro livello: decide lui).
create or replace function prenota_pak_per(iscritto uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare pk uuid; lez uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile prenota per gli altri'; end if;
  pk := pak_attivo(iscritto, giorno_lezione);
  if pk is null then raise exception 'In quel giorno questa persona non ha un Pak 11 valido'; end if;
  if (select rimasti from pak_conto(pk)) <= 0 then raise exception 'Ha finito gli ingressi del Pak 11'; end if;
  lez := pak_lezione(gruppo, giorno_lezione);
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = iscritto) or exists (select 1 from presenze p where p.lezione_id = lez and p.iscritto_id = iscritto) then
    raise exception 'E'' gia'' in questa lezione';
  end if;
  insert into presenze (lezione_id, iscritto_id, stato, ingresso) values (lez, iscritto, 'prenotato', true);
end $$;
revoke execute on function prenota_pak_per(uuid, uuid, date) from public;
grant execute on function prenota_pak_per(uuid, uuid, date) to authenticated;

create or replace function togli_pak_per(iscritto uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare tolte int;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  delete from presenze p using lezioni l where l.id = p.lezione_id and l.gruppo_id = gruppo and l.giorno = giorno_lezione and p.iscritto_id = iscritto and p.ingresso;
  get diagnostics tolte = row_count;
  if tolte = 0 then raise exception 'Prenotazione non trovata'; end if;
end $$;
revoke execute on function togli_pak_per(uuid, uuid, date) from public;
grant execute on function togli_pak_per(uuid, uuid, date) to authenticated;

-- ------------------------------------------------------------------ funzioni gia' esistenti, aggiornate
-- Chi ha solo il Pak 11 non accumula recuperi: se non viene, l'ingresso non si scala.
create or replace function recuperi_da_usare(iscritto uuid, per_il date default null) returns table (lezione_id uuid, formula formula, livello livello, scade_il date)
language sql stable security definer set search_path = public as $$
  select l.id, g.formula, g.livello, b.finisce_il
  from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id join blocchi b on b.id = l.blocco_id
  where p.iscritto_id = iscritto and p.stato in ('annullato_da_iscritto', 'annullato_da_scuola') and not p.recupero
    and b.finisce_il >= coalesce(per_il, (now() at time zone 'Europe/Rome')::date)
    and not exists (select 1 from presenze r where r.iscritto_id = iscritto and r.recupero and r.recupero_di = l.id)
    and not p.prova and not p.ingresso
    and not (pak_attivo(iscritto, l.giorno) is not null and not exists (
      select 1 from abbonamenti a2 join prodotti p2 on p2.id = a2.prodotto_id
      where a2.iscritto_id = iscritto and p2.tipo = 'abbonamento' and l.giorno between a2.dal and a2.al))
  order by l.giorno
$$;
revoke execute on function recuperi_da_usare(uuid, date) from public;

-- Posti occupati: contano anche le prenotazioni con il Pak 11.
create or replace function occupati(gruppo uuid, giorno_lezione date) returns int language sql stable security definer set search_path = public as $$
  select (select count(*) from gruppi_iscritti gi where gi.gruppo_id = gruppo and nel_gruppo_il(gi, giorno_lezione))::int
       - (select count(*) from presenze p join lezioni l on l.id = p.lezione_id
          where l.gruppo_id = gruppo and l.giorno = giorno_lezione and p.stato = 'annullato_da_iscritto' and not p.recupero)::int
       + (select count(*) from presenze p join lezioni l on l.id = p.lezione_id
          where l.gruppo_id = gruppo and l.giorno = giorno_lezione and (p.recupero or p.prova or p.ingresso) and p.stato in ('prenotato', 'presente'))::int
$$;
revoke execute on function occupati(uuid, date) from public;

-- Nell'elenco della lezione entra anche chi ha prenotato con il Pak 11.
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
          'motivo', l.motivo_annullamento, 'titolare', g.coach_id is not distinct from me and me is not null,
          'sostituto', (select c2.nome from coach c2 where c2.id = l.coach_effettivo_id),
          'sostituzione', (select jsonb_build_object('id', s.id, 'stato', s.stato, 'chiesta_da', c3.nome, 'mia', s.chiesta_da is not distinct from me)
                           from sostituzioni s join coach c3 on c3.id = s.chiesta_da
                           where s.lezione_id = l.id and s.stato in ('richiesta', 'accettata') order by s.creata_il desc limit 1),
          'iniziata', inizio_lezione(giorno_richiesto, g.inizia) <= now(),
          'iscritti', coalesce((
            select jsonb_agg(jsonb_build_object(
              'id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'livello', i.livello,
              'cellulare', case when r = 'admin' or g.coach_id = me or coalesce(l.coach_effettivo_id = me, false) then i.cellulare end,
              'certificato', (select case when max(c.scade_il) is null then 'mancante' when max(c.scade_il) < giorno_richiesto then 'scaduto' else 'valido' end
                              from certificati c where c.iscritto_id = i.id),
              'presenza', p.stato, 'recupero', chi.ospite and not coalesce(p.prova, false) and not coalesce(p.ingresso, false), 'prova', coalesce(p.prova, false), 'pak', coalesce(p.ingresso, false),
              'esperienza', case when coalesce(p.prova, false) then (select pp.esperienza from proposte pp where pp.prova_lezione_id = l.id and pp.iscritto_id = i.id order by pp.creata_il desc limit 1) end)
              order by chi.ospite, i.cognome, i.nome)
            from (select gi.iscritto_id, false as ospite from gruppi_iscritti gi where gi.gruppo_id = g.id and nel_gruppo_il(gi, giorno_richiesto)
                  union all
                  select pr.iscritto_id, true from presenze pr where pr.lezione_id = l.id and (pr.recupero or pr.prova or pr.ingresso)) chi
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

-- Si segnano presente o assente anche le prenotazioni con il Pak 11.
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
  if exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.stato = 'annullata') then raise exception 'Questa lezione e'' stata annullata: ripristinala prima di segnare le presenze'; end if;
  if r = 'coach' then
    if not (g.coach_id is not distinct from me or exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.coach_effettivo_id = me)) or me is null then
      raise exception 'Puoi segnare le presenze solo dei tuoi gruppi';
    end if;
    if giorno_lezione < oggi - 7 then raise exception 'Sono passati piu'' di 7 giorni: chiedi al responsabile di correggere'; end if;
  end if;
  if exists (select 1 from unnest(coalesce(presenti, '{}')) p where p = any (coalesce(assenti, '{}'))) then raise exception 'Una persona non puo'' essere presente e assente insieme'; end if;
  if exists (select 1 from unnest(tutti) p where not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = p)
             and not exists (select 1 from presenze pr join lezioni l on l.id = pr.lezione_id
                             where l.gruppo_id = gruppo and l.giorno = giorno_lezione and pr.iscritto_id = p and (pr.recupero or pr.prova or pr.ingresso))) then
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
