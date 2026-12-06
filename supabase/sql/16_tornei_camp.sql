-- App MBA - Tornei e camp: eventi, iscrizioni, pagamenti, ritiri (dopo i file 1-15). Si puo' rieseguire.
-- Un'iscrizione = una persona (la quota e' a persona). Nei tornei le persone si abbinano in coppie.

alter table eventi add column if not exists descrizione text;
alter table eventi add column if not exists categoria text;                 -- misto, maschile, femminile, libero
alter table eventi add column if not exists finisce timestamptz;            -- per i camp di piu' giorni
alter table eventi add column if not exists link_esterno text;              -- se c'e', ci si iscrive li' (es. modulo Tally) e non nell'app
alter table eventi add column if not exists annullato boolean not null default false;
alter table iscrizioni_evento add column if not exists compagno_nome text;  -- il compagno, come l'ha scritto chi si iscrive
alter table iscrizioni_evento add column if not exists cellulare_esterno text;
alter table iscrizioni_evento add column if not exists ricevuta_path text;
alter table iscrizioni_evento add column if not exists metodo metodo_pag;
alter table iscrizioni_evento add column if not exists pagata_il timestamptz;
alter table iscrizioni_evento add column if not exists ritirata_il timestamptz;
alter table iscrizioni_evento add column if not exists in_lista_attesa boolean not null default false;
alter table iscrizioni_evento add column if not exists nota text;
alter table iscrizioni_evento add column if not exists creata_da uuid;
create unique index if not exists una_iscrizione_per_evento on iscrizioni_evento (evento_id, iscritto_id) where not ritirata and iscritto_id is not null;
create index if not exists iscrizioni_per_evento on iscrizioni_evento (evento_id);

-- Posti in persone: nei tornei due per coppia, nei camp uno a testa. Vuoto = senza limite.
create or replace function posti_evento(e eventi) returns int language sql immutable as
$$ select case when e.max_coppie is null then null when e.tipo = 'torneo' then e.max_coppie * 2 else e.max_coppie::int end $$;

create or replace function occupati_evento(evento uuid) returns int
language sql stable security definer set search_path = public as
$$ select count(*)::int from iscrizioni_evento r where r.evento_id = evento and not r.ritirata and not r.in_lista_attesa $$;
revoke execute on function occupati_evento(uuid) from public;

-- Quello che vede l'iscritto: i prossimi eventi, la sua iscrizione e gli ingressi torneo che ha da parte.
create or replace function eventi_aperti() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if io is null then return null; end if;
  return jsonb_build_object(
    'ingressi', (select count(*) from crediti c where c.iscritto_id = io and c.tipo = 'ingresso_torneo' and c.usato_il is null and (c.scade_il is null or c.scade_il >= oggi)),
    'bonifico', jsonb_build_object('intestatario', (select valore from testi where chiave = 'bonifico_intestatario'), 'iban', (select valore from testi where chiave = 'bonifico_iban')),
    'eventi', coalesce((select jsonb_agg(x.j order by x.inizia) from (
      select e.inizia, jsonb_build_object('id', e.id, 'tipo', e.tipo, 'nome', e.nome, 'sede_id', e.sede_id, 'inizia', e.inizia, 'finisce', e.finisce, 'quota', e.quota,
        'categoria', e.categoria, 'descrizione', e.descrizione, 'link', e.link_esterno, 'aperte', e.iscrizioni_aperte and e.inizia > now(),
        'posti', posti_evento(e), 'occupati', occupati_evento(e.id),
        'mia', (select jsonb_build_object('id', r.id, 'pagata', r.pagata, 'lista_attesa', r.in_lista_attesa, 'cerca', r.cerca_compagno, 'ricevuta_inviata', r.ricevuta_path is not null,
                  'compagno', coalesce((select coalesce(o.nome_esterno, oi.nome || ' ' || oi.cognome) from iscrizioni_evento o left join iscritti oi on oi.id = o.iscritto_id where o.id = r.compagno_id and not o.ritirata), r.compagno_nome),
                  'ospite', exists (select 1 from iscrizioni_evento o where o.compagno_id = r.id and o.iscritto_id is null and o.creata_da = auth.uid() and not o.ritirata),
                  'da_pagare', coalesce(e.quota, 0) * ((case when r.pagata then 0 else 1 end) + (select count(*) from iscrizioni_evento o where o.compagno_id = r.id and o.iscritto_id is null and o.creata_da = auth.uid() and not o.ritirata and not o.pagata)))
                from iscrizioni_evento r where r.evento_id = e.id and r.iscritto_id = io and not r.ritirata)) as j
      from eventi e
      where not e.annullato and coalesce(e.finisce, e.inizia) > now() - interval '12 hours'
        and (e.iscrizioni_aperte or exists (select 1 from iscrizioni_evento r where r.evento_id = e.id and r.iscritto_id = io and not r.ritirata))) x), '[]'::jsonb));
end $$;
revoke execute on function eventi_aperti() from public;
grant execute on function eventi_aperti() to authenticated;

-- Iscrizione a un torneo o a un camp. Nei tornei: con un compagno (anche non iscritto alla scuola) oppure "cerco compagno".
-- Se i posti sono finiti si entra in lista d'attesa. Chi ha un ingresso torneo da parte lo usa e non paga.
create or replace function iscriviti_evento(evento uuid, compagno text default null, cerco boolean default false, esterno boolean default false, esterno_cell text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; e eventi%rowtype; servono int := 1; liberi int; attesa boolean; mia uuid; sua uuid; credito uuid; nome_c text := nullif(trim(coalesce(compagno, '')), '');
begin
  select * into io from iscritti where utente_id = auth.uid();
  if io.id is null then raise exception 'Nessuna scheda collegata a questo accesso'; end if;
  select * into e from eventi where id = evento;
  if e.id is null or e.annullato then raise exception 'Evento non trovato'; end if;
  if e.link_esterno is not null then raise exception 'Per questo evento ci si iscrive dal modulo collegato'; end if;
  if not e.iscrizioni_aperte or e.inizia <= now() then raise exception 'Le iscrizioni sono chiuse'; end if;
  if exists (select 1 from iscrizioni_evento r where r.evento_id = evento and r.iscritto_id = io.id and not r.ritirata) then raise exception 'Sei gia'' iscritto a questo evento'; end if;
  if e.tipo = 'torneo' then
    if nome_c is null and not coalesce(cerco, false) then raise exception 'Scrivi il nome del tuo compagno, oppure scegli "Cerco compagno"'; end if;
    if coalesce(esterno, false) then
      if nome_c is null then raise exception 'Scrivi il nome del compagno che iscrivi tu'; end if;
      if length(regexp_replace(coalesce(esterno_cell, ''), '[^0-9]', '', 'g')) < 8 then raise exception 'Scrivi il cellulare del tuo compagno'; end if;
      servono := 2;
    end if;
  else nome_c := null;
  end if;
  liberi := posti_evento(e) - occupati_evento(evento);
  attesa := liberi is not null and liberi < servono;
  insert into iscrizioni_evento (evento_id, iscritto_id, compagno_nome, cerca_compagno, in_lista_attesa, creata_da)
  values (evento, io.id, nome_c, e.tipo = 'torneo' and nome_c is null, attesa, auth.uid()) returning id into mia;
  if servono = 2 then
    insert into iscrizioni_evento (evento_id, nome_esterno, cellulare_esterno, compagno_id, compagno_nome, in_lista_attesa, creata_da)
    values (evento, nome_c, trim(esterno_cell), mia, io.nome || ' ' || io.cognome, attesa, auth.uid()) returning id into sua;
    update iscrizioni_evento set compagno_id = sua where id = mia;
  end if;
  if not attesa and e.tipo = 'torneo' then
    select c.id into credito from crediti c where c.iscritto_id = io.id and c.tipo = 'ingresso_torneo' and c.usato_il is null
      and (c.scade_il is null or c.scade_il >= (now() at time zone 'Europe/Rome')::date) order by c.creato_il limit 1 for update;
    if credito is not null then
      update crediti set usato_il = now() where id = credito;
      update iscrizioni_evento set pagata = true, pagata_il = now(), nota = 'Pagata con un ingresso torneo' where id = mia;
    end if;
  end if;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', case when attesa then 'Evento: lista d''attesa' else 'Evento: nuova iscrizione' end,
    format('%s %s: iscrizione a %s%s%s', io.cognome, io.nome, e.nome, case when servono = 2 then ' con ' || nome_c || ' (non iscritto alla scuola)' when nome_c is not null then ' (compagno: ' || nome_c || ')' when e.tipo = 'torneo' then ', cerca compagno' else '' end,
           case when credito is not null then '. Ha usato un ingresso torneo.' else '.' end));
  return jsonb_build_object('lista_attesa', attesa, 'con_ingresso', credito is not null);
end $$;
revoke execute on function iscriviti_evento(uuid, text, boolean, boolean, text) from public;
grant execute on function iscriviti_evento(uuid, text, boolean, boolean, text) to authenticated;

-- Ritiro prima dell'inizio. Nei tornei, a chi aveva pagato resta un ingresso per il prossimo torneo.
create or replace function ritirati_evento(evento uuid) returns int
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; e eventi%rowtype; mia iscrizioni_evento%rowtype; ingressi int := 0; r record;
begin
  select * into io from iscritti where utente_id = auth.uid();
  if io.id is null then raise exception 'Nessuna scheda collegata a questo accesso'; end if;
  select * into e from eventi where id = evento;
  select * into mia from iscrizioni_evento x where x.evento_id = evento and x.iscritto_id = io.id and not x.ritirata;
  if mia.id is null then raise exception 'Non risulti iscritto a questo evento'; end if;
  if e.inizia <= now() then raise exception 'L''evento e'' gia'' iniziato: scrivi alla segreteria'; end if;
  for r in select x.id, x.pagata from iscrizioni_evento x where not x.ritirata and (x.id = mia.id or (x.compagno_id = mia.id and x.iscritto_id is null and x.creata_da = auth.uid())) loop
    update iscrizioni_evento set ritirata = true, ritirata_il = now() where id = r.id;
    if r.pagata and e.tipo = 'torneo' then
      insert into crediti (iscritto_id, tipo, descrizione) values (io.id, 'ingresso_torneo', 'Ritiro da ' || e.nome); ingressi := ingressi + 1;
    end if;
  end loop;
  update iscrizioni_evento set compagno_id = null, cerca_compagno = true where compagno_id = mia.id and not ritirata;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Evento: ritiro',
    format('%s %s: ritiro da %s.%s', io.cognome, io.nome, e.nome, case when ingressi > 0 then format(' Aveva pagato: %s per il prossimo torneo.', case when ingressi = 1 then 'resta un ingresso' else 'restano ' || ingressi || ' ingressi' end)
      when mia.pagata then ' Aveva pagato: decidi tu se rimborsare.' else '' end));
  return ingressi;
end $$;
revoke execute on function ritirati_evento(uuid) from public;
grant execute on function ritirati_evento(uuid) to authenticated;

-- La ricevuta del bonifico della quota.
create or replace function ricevuta_evento(evento uuid, percorso text) returns void
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; quale uuid;
begin
  select * into io from iscritti where utente_id = auth.uid();
  if io.id is null then raise exception 'Nessuna scheda collegata a questo accesso'; end if;
  if percorso is null or position(auth.uid()::text || '/' in percorso) <> 1 then raise exception 'Carica la foto della ricevuta del bonifico'; end if;
  update iscrizioni_evento set ricevuta_path = percorso where evento_id = evento and iscritto_id = io.id and not ritirata returning id into quale;
  if quale is null then raise exception 'Non risulti iscritto a questo evento'; end if;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Evento: bonifico da verificare',
    format('%s %s ha caricato la ricevuta per %s.', io.cognome, io.nome, (select nome from eventi where id = evento)));
end $$;
revoke execute on function ricevuta_evento(uuid, text) from public;
grant execute on function ricevuta_evento(uuid, text) to authenticated;

-- Il responsabile ritira una persona; se vuole le lascia un ingresso per il prossimo torneo.
create or replace function evento_ritira(iscrizione uuid, con_ingresso boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare r iscrizioni_evento%rowtype;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select * into r from iscrizioni_evento where id = iscrizione and not ritirata;
  if r.id is null then raise exception 'Iscrizione non trovata'; end if;
  update iscrizioni_evento set ritirata = true, ritirata_il = now() where id = iscrizione;
  update iscrizioni_evento set compagno_id = null where compagno_id = iscrizione;
  if coalesce(con_ingresso, false) then
    if r.iscritto_id is null then raise exception 'L''ingresso si puo'' lasciare solo a chi e'' iscritto alla scuola'; end if;
    insert into crediti (iscritto_id, tipo, descrizione) values (r.iscritto_id, 'ingresso_torneo', 'Ritiro da ' || (select nome from eventi where id = r.evento_id));
  end if;
end $$;
revoke execute on function evento_ritira(uuid, boolean) from public;
grant execute on function evento_ritira(uuid, boolean) to authenticated;
