-- App MBA - Lezioni annullate dalla scuola, sostituzioni e compensi (dopo i file 1-9). Si puo' rieseguire.

-- Un recupero spetta sia a chi avvisa in tempo sia a tutti quando la scuola annulla la lezione.
create or replace function recuperi_da_usare(iscritto uuid, per_il date default null) returns table (lezione_id uuid, formula formula, livello livello, scade_il date)
language sql stable security definer set search_path = public as $$
  select l.id, g.formula, g.livello, b.finisce_il
  from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id join blocchi b on b.id = l.blocco_id
  where p.iscritto_id = iscritto and p.stato in ('annullato_da_iscritto', 'annullato_da_scuola') and not p.recupero
    and b.finisce_il >= coalesce(per_il, (now() at time zone 'Europe/Rome')::date)
    and not exists (select 1 from presenze r where r.iscritto_id = iscritto and r.recupero and r.recupero_di = l.id)
  order by l.giorno
$$;
revoke execute on function recuperi_da_usare(uuid, date) from public;

create or replace function puo_gestire_lezione(gruppo uuid, giorno_lezione date) returns boolean
language sql stable security definer set search_path = public as $$
  select ruolo_corrente() = 'admin' or (ruolo_corrente() = 'coach' and mio_coach_id() is not null and (
    exists (select 1 from gruppi g where g.id = gruppo and g.coach_id = mio_coach_id())
    or exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.coach_effettivo_id = mio_coach_id())))
$$;
revoke execute on function puo_gestire_lezione(uuid, date) from public;

-- La scuola annulla una lezione (pioggia, campo non disponibile): tutti gli iscritti del gruppo hanno un recupero,
-- chi veniva a recuperare riprende il suo, e la lezione non entra nei compensi.
create or replace function annulla_lezione(gruppo uuid, giorno_lezione date, motivo text) returns void
language plpgsql security definer set search_path = public as $$
declare g gruppi%rowtype; lez uuid; blocco text; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if not coalesce(puo_gestire_lezione(gruppo, giorno_lezione), false) then raise exception 'Puoi annullare solo le lezioni dei tuoi gruppi'; end if;
  if nullif(trim(motivo), '') is null then raise exception 'Scrivi il motivo'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' gia'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if ruolo_corrente() = 'coach' and giorno_lezione < oggi - 7 then raise exception 'Sono passati piu'' di 7 giorni: chiedi al responsabile'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'svolta') then raise exception 'Le presenze di questa lezione sono gia'' state salvate'; end if;
  update lezioni set stato = 'annullata', motivo_annullamento = trim(motivo) where id = lez;
  delete from presenze where lezione_id = lez and recupero;                       -- chi recuperava qui riprende il recupero
  insert into presenze (lezione_id, iscritto_id, stato)
  select lez, gi.iscritto_id, 'annullato_da_scuola'::stato_presenza from gruppi_iscritti gi where gi.gruppo_id = gruppo and not gi.bozza
  on conflict (lezione_id, iscritto_id) do nothing;                                -- chi aveva gia' avvisato tiene il suo
  update sostituzioni set stato = 'annullata' where lezione_id = lez and stato in ('richiesta', 'accettata');
  if ruolo_corrente() = 'coach' then
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Lezione annullata',
      format('%s ha annullato il %s di %s: %s', (select nome from coach where id = mio_coach_id()), g.codice, to_char(giorno_lezione, 'DD/MM'), trim(motivo)));
  end if;
end $$;
revoke execute on function annulla_lezione(uuid, date, text) from public;
grant execute on function annulla_lezione(uuid, date, text) to authenticated;

create or replace function ripristina_lezione(gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare lez uuid;
begin
  if not coalesce(puo_gestire_lezione(gruppo, giorno_lezione), false) then raise exception 'Puoi ripristinare solo le lezioni dei tuoi gruppi'; end if;
  select id into lez from lezioni where gruppo_id = gruppo and giorno = giorno_lezione and stato = 'annullata';
  if lez is null then raise exception 'Questa lezione non risulta annullata'; end if;
  if exists (select 1 from presenze r where r.recupero and r.recupero_di = lez) then raise exception 'Qualcuno ha gia'' prenotato il recupero di questa lezione: non si puo'' piu'' ripristinare'; end if;
  delete from presenze where lezione_id = lez and stato = 'annullato_da_scuola';
  update lezioni set stato = 'prevista', motivo_annullamento = null where id = lez;
end $$;
revoke execute on function ripristina_lezione(uuid, date) from public;
grant execute on function ripristina_lezione(uuid, date) to authenticated;

-- SOSTITUZIONI: l'allenatore chiede, un collega accetta, il responsabile viene avvisato.
create or replace function chiedi_sostituzione(gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := mio_coach_id(); g gruppi%rowtype; lez uuid; blocco text;
begin
  select * into g from gruppi where id = gruppo and attivo;
  if me is null or g.id is null or g.coach_id is distinct from me then raise exception 'Puoi chiedere una sostituzione solo per i tuoi gruppi'; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'annullata') then raise exception 'Questa lezione e'' annullata'; end if;
  if exists (select 1 from sostituzioni where lezione_id = lez and stato in ('richiesta', 'accettata')) then raise exception 'Per questa lezione c''e'' gia'' una richiesta'; end if;
  insert into sostituzioni (lezione_id, chiesta_da) values (lez, me);
end $$;
revoke execute on function chiedi_sostituzione(uuid, date) from public;
grant execute on function chiedi_sostituzione(uuid, date) to authenticated;

create or replace function accetta_sostituzione(richiesta uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := mio_coach_id(); s sostituzioni%rowtype; l lezioni%rowtype; g gruppi%rowtype;
begin
  if me is null then raise exception 'Solo un allenatore puo'' accettare una sostituzione'; end if;
  select * into s from sostituzioni where id = richiesta for update;
  if s.id is null or s.stato <> 'richiesta' then raise exception 'Questa richiesta non e'' piu'' aperta'; end if;
  if s.chiesta_da = me then raise exception 'Non puoi sostituire te stesso'; end if;
  select * into l from lezioni where id = s.lezione_id; select * into g from gruppi where id = l.gruppo_id;
  if inizio_lezione(l.giorno, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  if exists (select 1 from gruppi g2 where g2.coach_id = me and g2.attivo and g2.giorno = g.giorno and g2.id <> g.id and g2.inizia < g.finisce and g.inizia < g2.finisce
             and not exists (select 1 from lezioni l2 where l2.gruppo_id = g2.id and l2.giorno = l.giorno and (l2.stato = 'annullata' or l2.coach_effettivo_id is distinct from null))) then
    raise exception 'A quell''ora hai gia'' un tuo gruppo';
  end if;
  update sostituzioni set stato = 'accettata', accettata_da = me where id = richiesta;
  update lezioni set coach_effettivo_id = me where id = l.id;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Sostituzione accettata',
    format('%s sostituisce %s nel %s di %s alle %s', (select nome from coach where id = me), (select nome from coach where id = s.chiesta_da),
           g.codice, to_char(l.giorno, 'DD/MM'), to_char(g.inizia, 'HH24:MI')));
end $$;
revoke execute on function accetta_sostituzione(uuid) from public;
grant execute on function accetta_sostituzione(uuid) to authenticated;

create or replace function ritira_sostituzione(richiesta uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := mio_coach_id(); s sostituzioni%rowtype; l lezioni%rowtype; g gruppi%rowtype;
begin
  select * into s from sostituzioni where id = richiesta for update;
  if s.id is null or s.stato not in ('richiesta', 'accettata') then raise exception 'Richiesta non trovata'; end if;
  if ruolo_corrente() is distinct from 'admin' and s.chiesta_da is distinct from me then raise exception 'Puoi ritirare solo le tue richieste'; end if;
  select * into l from lezioni where id = s.lezione_id; select * into g from gruppi where id = l.gruppo_id;
  if inizio_lezione(l.giorno, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  update sostituzioni set stato = 'annullata' where id = richiesta;
  update lezioni set coach_effettivo_id = null where id = l.id;
  if s.stato = 'accettata' then
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Sostituzione ritirata',
      format('%s tiene di nuovo il %s di %s', (select nome from coach where id = s.chiesta_da), g.codice, to_char(l.giorno, 'DD/MM')));
  end if;
end $$;
revoke execute on function ritira_sostituzione(uuid) from public;
grant execute on function ritira_sostituzione(uuid) to authenticated;

-- Le richieste ancora valide: per gli allenatori e per il responsabile. "urgente" = mancano meno di 24 ore e nessuno ha accettato.
create or replace function sostituzioni_in_corso() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me uuid := mio_coach_id();
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  return coalesce((select jsonb_agg(x.j order by x.quando) from (
    select inizio_lezione(l.giorno, g.inizia) as quando, jsonb_build_object(
      'id', s.id, 'stato', s.stato, 'gruppo_id', g.id, 'codice', g.codice, 'giorno', l.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
      'sede_id', g.sede_id, 'campo', ca.nome, 'formula', g.formula, 'livello', g.livello,
      'chiesta_da', c1.nome, 'accettata_da', c2.nome, 'mia', s.chiesta_da is not distinct from me, 'accettata_da_me', s.accettata_da is not distinct from me and me is not null,
      'urgente', s.stato = 'richiesta' and inizio_lezione(l.giorno, g.inizia) < now() + interval '24 hours') as j
    from sostituzioni s join lezioni l on l.id = s.lezione_id join gruppi g on g.id = l.gruppo_id
    left join campi ca on ca.id = g.campo_id join coach c1 on c1.id = s.chiesta_da left join coach c2 on c2.id = s.accettata_da
    where s.stato in ('richiesta', 'accettata') and inizio_lezione(l.giorno, g.inizia) > now()) x), '[]'::jsonb);
end $$;
revoke execute on function sostituzioni_in_corso() from public;
grant execute on function sostituzioni_in_corso() to authenticated;

-- COMPENSI: lezioni tenute (anche in sostituzione) per il compenso valido quel giorno, piu' le voci inserite a mano.
create or replace function compensi_del_mese(mese date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id(); dal date := date_trunc('month', mese)::date; al date := (date_trunc('month', mese) + interval '1 month')::date;
begin
  if r is null or r not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  return coalesce((select jsonb_agg(x.j order by x.nome) from (
    select c.nome, jsonb_build_object('coach_id', c.id, 'nome', c.nome,
      'compenso_ora', (select cc.a_lezione from compensi_coach cc where cc.coach_id = c.id and cc.valido_dal <= least(al - 1, (now() at time zone 'Europe/Rome')::date) order by cc.valido_dal desc limit 1),
      'lezioni', (select count(*) from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id),
      'sostituzioni', (select count(*) from lezioni l where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and l.coach_effettivo_id = c.id),
      'senza_compenso', (select count(*) from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id
                         and not exists (select 1 from compensi_coach cc where cc.coach_id = c.id and cc.valido_dal <= l.giorno)),
      'importo_lezioni', coalesce((select sum((select cc.a_lezione from compensi_coach cc where cc.coach_id = c.id and cc.valido_dal <= l.giorno order by cc.valido_dal desc limit 1))
                          from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id), 0),
      'voci', coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'giorno', v.giorno, 'importo', v.importo, 'descrizione', v.descrizione) order by v.giorno)
                        from voci_compenso v where v.coach_id = c.id and v.giorno >= dal and v.giorno < al), '[]'::jsonb),
      'importo_voci', coalesce((select sum(v.importo) from voci_compenso v where v.coach_id = c.id and v.giorno >= dal and v.giorno < al), 0)) as j
    from coach c where c.attivo and (r = 'admin' or c.id = me)) x), '[]'::jsonb);
end $$;
revoke execute on function compensi_del_mese(date) from public;
grant execute on function compensi_del_mese(date) to authenticated;

-- Le lezioni del giorno ora mostrano anche annulli e sostituzioni.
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

