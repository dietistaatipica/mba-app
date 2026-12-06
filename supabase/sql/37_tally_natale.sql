-- 37 - Iscrizioni al Torneo di Natale dal modulo Tally (PR9BPV) dentro l'app, e lezione gratuita solo nella propria sede.
-- 1) torneo_da_tally: riceve una risposta del modulo (una coppia) e crea le due iscrizioni collegate tra loro.
--    Le chiama la funzione tally-torneo ad ogni nuova iscrizione; qui sotto carico le 12 coppie gia' nello sheet.
--    Chi e' gia' iscritto alla scuola viene riconosciuto da nome e cognome (e dal cellulare, se ci sono omonimi); gli altri entrano col nome scritto.
--    La stessa risposta non entra due volte; se nello sheet una riga viene corretta, l'iscrizione si aggiorna. Pagamento: segnato pagato con il metodo scelto, perche' il modulo chiede la ricevuta.
-- 2) dove_gratuita: la lezione gratuita si sceglie tra le lezioni della propria sede.
-- Si puo' rilanciare senza danni.

alter table iscrizioni_evento add column if not exists tally_id text;
alter table iscrizioni_evento add column if not exists tally_dati jsonb;   -- la risposta com'era, per capire se nello sheet e' cambiata
create unique index if not exists iscrizioni_evento_tally on iscrizioni_evento (tally_id) where tally_id is not null;

create or replace function trova_iscritto(nome_intero text, cellulare text) returns uuid
language sql stable security definer set search_path = public as $$
  -- serve che nome e cognome corrispondano; a parita', vince chi ha lo stesso cellulare
  select i.id from iscritti i
  where position(lower(i.cognome) in lower(coalesce(nome_intero, ''))) > 0
    and position(lower(split_part(i.nome, ' ', 1)) in lower(coalesce(nome_intero, ''))) > 0
  order by (length(regexp_replace(coalesce(cellulare, ''), '\D', '', 'g')) >= 9
            and right(regexp_replace(coalesce(i.cellulare, ''), '\D', '', 'g'), 9) = right(regexp_replace(coalesce(cellulare, ''), '\D', '', 'g'), 9)) desc,
           (lower(regexp_replace(trim(nome_intero), '\s+', ' ', 'g')) in (lower(i.nome || ' ' || i.cognome), lower(i.cognome || ' ' || i.nome))) desc
  limit 1
$$;
revoke execute on function trova_iscritto(text, text) from public, anon, authenticated;

create or replace function torneo_da_tally(r jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare ev uuid; a uuid; b uuid; ia uuid; ib uuid; m metodo_pag; quando timestamptz; nota_c text; prima iscrizioni_evento%rowtype; pulita jsonb;
begin
  select id into ev from eventi where tally_form_id = coalesce(nullif(r ->> 'form', ''), 'PR9BPV') and not annullato order by inizia desc limit 1;
  if ev is null then raise exception 'Nessun torneo collegato al modulo %', coalesce(r ->> 'form', 'PR9BPV'); end if;
  if nullif(r ->> 'id', '') is null then raise exception 'Risposta senza id'; end if;
  if nullif(trim(coalesce(r ->> 'lei_nome', '')), '') is null or nullif(trim(coalesce(r ->> 'lui_nome', '')), '') is null then return 'senza nomi'; end if;
  -- confronto solo i dati che contano (non l'ordine dei campi)
  pulita := jsonb_build_object('coppia', trim(coalesce(r ->> 'coppia', '')), 'livello', trim(coalesce(r ->> 'livello', '')), 'lei_nome', trim(r ->> 'lei_nome'), 'lei_tel', trim(coalesce(r ->> 'lei_tel', '')),
    'lei_tessera', trim(coalesce(r ->> 'lei_tessera', '')), 'lui_nome', trim(r ->> 'lui_nome'), 'lui_tel', trim(coalesce(r ->> 'lui_tel', '')), 'lui_tessera', trim(coalesce(r ->> 'lui_tessera', '')),
    'fazione', trim(coalesce(r ->> 'fazione', '')), 'pizzata', trim(coalesce(r ->> 'pizzata', '')), 'intolleranze', trim(coalesce(r ->> 'intolleranze', '')),
    'importo', trim(coalesce(r ->> 'importo', '')), 'metodo', trim(coalesce(r ->> 'metodo', '')));
  select * into prima from iscrizioni_evento where tally_id = (r ->> 'id') || '-1';
  if prima.id is not null and prima.tally_dati = pulita then return 'gia presente'; end if;
  m := case when (r ->> 'metodo') ilike '%satispay%' then 'satispay'::metodo_pag when (r ->> 'metodo') ilike '%bonifico%' then 'bonifico'::metodo_pag end;
  quando := coalesce(nullif(r ->> 'quando', '')::timestamptz, now());
  ia := trova_iscritto(r ->> 'lei_nome', r ->> 'lei_tel');
  ib := trova_iscritto(r ->> 'lui_nome', r ->> 'lui_tel');
  if ib is not null and ib = ia then ib := null; end if;
  -- chi risulta gia' iscritto a questo torneo con un'altra coppia entra col nome scritto, senza doppioni
  if ia is not null and exists (select 1 from iscrizioni_evento x where x.evento_id = ev and x.iscritto_id = ia and not x.ritirata and coalesce(x.tally_id, '') not like (r ->> 'id') || '-%') then ia := null; end if;
  if ib is not null and exists (select 1 from iscrizioni_evento x where x.evento_id = ev and x.iscritto_id = ib and not x.ritirata and coalesce(x.tally_id, '') not like (r ->> 'id') || '-%') then ib := null; end if;
  nota_c := concat_ws(' · ', 'Coppia: ' || nullif(trim(r ->> 'coppia'), ''), 'Livello ' || nullif(left(trim(coalesce(r ->> 'livello', '')), 1), ''),
    'Team ' || nullif(trim(coalesce(r ->> 'fazione', '')), ''), 'Pizzata: ' || nullif(trim(coalesce(r ->> 'pizzata', '')), ''),
    'Intolleranze: ' || nullif(nullif(nullif(nullif(lower(trim(coalesce(r ->> 'intolleranze', ''))), 'no'), 'nessuna'), '/'), ''),
    'Versati ' || nullif(trim(coalesce(r ->> 'importo', '')), ''), 'dal modulo');
  if prima.id is not null then
    -- la riga dello sheet e' stata corretta: aggiorno le due iscrizioni, senza toccare ritiri e lista d'attesa
    update iscrizioni_evento set iscritto_id = ia, nome_esterno = case when ia is null then initcap(trim(r ->> 'lei_nome')) end,
      cellulare_esterno = case when ia is null then nullif(trim(coalesce(r ->> 'lei_tel', '')), '') end, compagno_nome = initcap(trim(r ->> 'lui_nome')),
      metodo = coalesce(m, metodo), nota = nota_c || ' · ' || coalesce(nullif(trim(coalesce(r ->> 'lei_tessera', '')), ''), 'tesseramento non indicato'), tally_dati = pulita
    where tally_id = (r ->> 'id') || '-1';
    update iscrizioni_evento set iscritto_id = ib, nome_esterno = case when ib is null then initcap(trim(r ->> 'lui_nome')) end,
      cellulare_esterno = case when ib is null then nullif(trim(coalesce(r ->> 'lui_tel', '')), '') end, compagno_nome = initcap(trim(r ->> 'lei_nome')),
      metodo = coalesce(m, metodo), nota = nota_c || ' · ' || coalesce(nullif(trim(coalesce(r ->> 'lui_tessera', '')), ''), 'tesseramento non indicato'), tally_dati = pulita
    where tally_id = (r ->> 'id') || '-2';
    return 'aggiornata';
  end if;
  insert into iscrizioni_evento (evento_id, iscritto_id, nome_esterno, cellulare_esterno, compagno_nome, pagata, metodo, pagata_il, nota, creata_il, tally_id, tally_dati)
  values (ev, ia, case when ia is null then initcap(trim(r ->> 'lei_nome')) end, case when ia is null then nullif(trim(coalesce(r ->> 'lei_tel', '')), '') end,
          initcap(trim(r ->> 'lui_nome')), true, m, quando, nota_c || ' · ' || coalesce(nullif(trim(coalesce(r ->> 'lei_tessera', '')), ''), 'tesseramento non indicato'), quando, (r ->> 'id') || '-1', pulita)
  returning id into a;
  insert into iscrizioni_evento (evento_id, iscritto_id, nome_esterno, cellulare_esterno, compagno_nome, compagno_id, pagata, metodo, pagata_il, nota, creata_il, tally_id, tally_dati)
  values (ev, ib, case when ib is null then initcap(trim(r ->> 'lui_nome')) end, case when ib is null then nullif(trim(coalesce(r ->> 'lui_tel', '')), '') end,
          initcap(trim(r ->> 'lei_nome')), a, true, m, quando, nota_c || ' · ' || coalesce(nullif(trim(coalesce(r ->> 'lui_tessera', '')), ''), 'tesseramento non indicato'), quando, (r ->> 'id') || '-2', pulita)
  returning id into b;
  update iscrizioni_evento set compagno_id = b where id = a;
  return 'inserita';
end $$;
revoke execute on function torneo_da_tally(jsonb) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then grant execute on function torneo_da_tally(jsonb) to service_role; end if; end $$;

-- Le 12 coppie dello sheet collegato al modulo (6 dal vecchio Google Form, 6 da Tally), al 3 dicembre 2026 alle 22.
-- I dati sono quelli dello sheet, che ha anche le correzioni fatte a mano (es. Cambi/Venturelli).
select r ->> 'coppia' as coppia, torneo_da_tally(r) as esito from jsonb_array_elements($$[
 {"id": "gform-20261111160306", "quando": "2026-11-11T16:03:06Z", "coppia": "Gli elfi", "livello": "5 - competiamo in tornei ufficiali fipav/aibvc", "lei_nome": "Lorena Nania", "lei_tel": "", "lei_tessera": "Tesserata MBA - sede di Modena", "lui_nome": "Davis Krumins", "lui_tel": "3445838598", "lui_tessera": "Tesserato MBA - sede di Modena", "fazione": "", "pizzata": "2", "intolleranze": "no", "importo": "50", "metodo": "Bonifico a IBAN MBA"},
 {"id": "gform-20261112125437", "quando": "2026-11-12T12:54:37Z", "coppia": "Fasotti", "livello": "3 - giochiamo qualche torneo", "lei_nome": "Alice Faso", "lei_tel": "+39 329 0479371", "lei_tessera": "Nessuna delle precedenti", "lui_nome": "Andrea Faso", "lui_tel": "3407490558", "lui_tessera": "Nessuna delle precedenti", "fazione": "", "pizzata": "Nessuno", "intolleranze": "", "importo": "50", "metodo": "Satispay MBA"},
 {"id": "gform-20261112133021", "quando": "2026-11-12T13:30:21Z", "coppia": "I babbi", "livello": "5 - competiamo in tornei ufficiali fipav/aibvc", "lei_nome": "Chiara Soli", "lei_tel": "3485540004", "lei_tessera": "Tesserata Mutina Beach", "lui_nome": "Andrea Filippelli", "lui_tel": "3661950908", "lui_tessera": "Nessuna delle precedenti", "fazione": "", "pizzata": "Nessuno", "intolleranze": "", "importo": "50", "metodo": "Bonifico a IBAN MBA"},
 {"id": "gform-20261112185442", "quando": "2026-11-12T18:54:42Z", "coppia": "DENZELINI", "livello": "4 - frequentiamo corsi di beach e giochiamo tornei", "lei_nome": "Sara Allegretti", "lei_tel": "393394885300", "lei_tessera": "Tesserata Mutina Beach", "lui_nome": "Davide Baraldi", "lui_tel": "3716930107", "lui_tessera": "Tesserato Mutina Beach", "fazione": "", "pizzata": "Nessuno", "intolleranze": "", "importo": "50", "metodo": "Bonifico a IBAN MBA"},
 {"id": "gform-20261113121536", "quando": "2026-11-13T12:15:36Z", "coppia": "Renne alcolizzate", "livello": "3 - giochiamo qualche torneo", "lei_nome": "Chiara Lugli", "lei_tel": "+39 366 873 0790", "lei_tessera": "Nessuna delle precedenti", "lui_nome": "Federico Franciosi", "lui_tel": "3663972664", "lui_tessera": "Nessuna delle precedenti", "fazione": "", "pizzata": "Nessuno", "intolleranze": "", "importo": "50", "metodo": "Bonifico a IBAN MBA"},
 {"id": "gform-20261113182519", "quando": "2026-11-13T18:25:19Z", "coppia": "I cocchi", "livello": "3 - giochiamo qualche torneo", "lei_nome": "Laura Bacchelli", "lei_tel": "", "lei_tessera": "Tesserata MBA - sede di Modena", "lui_nome": "Nicholas Fregni", "lui_tel": "3466840442", "lui_tessera": "Tesserato MBA - sede di Modena", "fazione": "", "pizzata": "Nessuno", "intolleranze": "", "importo": "50 euro", "metodo": "Bonifico a IBAN MBA"},
 {"id": "Kp96LMz", "quando": "2026-11-22T15:12:13Z", "coppia": "Cambi/Venturelli", "livello": "4 - frequentiamo corsi di beach e giochiamo tornei", "lei_nome": "Vittoria Venturelli", "lei_tel": "", "lei_tessera": "Tesserata MBA - sede di Modena", "lui_nome": "Alessandro Cambi", "lui_tel": "393406038281", "lui_tessera": "Tesserato Mutina Beach", "fazione": "", "pizzata": "Nessuno", "intolleranze": "No", "importo": "50", "metodo": "Bonifico a IBAN MBA"},
 {"id": "9NeQbaY", "quando": "2026-11-28T10:13:25Z", "coppia": "Dario's friends", "livello": "3 - giochiamo qualche torneo", "lei_nome": "Cavani Martina", "lei_tel": "393338779620", "lei_tessera": "Nessuna delle precedenti", "lui_nome": "Sebastiano Carta", "lui_tel": "393478409214", "lui_tessera": "Tesserato MBA - sede di Modena", "fazione": "Babbo Natale", "pizzata": "Nessuno", "intolleranze": "No", "importo": "55", "metodo": "Bonifico a IBAN MBA"},
 {"id": "lapREeo", "quando": "2026-11-29T07:21:59Z", "coppia": "pandoro e panettone", "livello": "5 - competiamo in tornei ufficiali fipav/aibvc", "lei_nome": "Laura Pizzatti", "lei_tel": "393406740443", "lei_tessera": "Nessuna delle precedenti", "lui_nome": "Luca Carpita", "lui_tel": "393203157208", "lui_tessera": "Nessuna delle precedenti", "fazione": "Grinch", "pizzata": "Nessuno", "intolleranze": "No", "importo": "50", "metodo": "Satispay MBA"},
 {"id": "rDXJ5xX", "quando": "2026-11-30T10:44:40Z", "coppia": "Babolin/Bottini", "livello": "5 - competiamo in tornei ufficiali fipav/aibvc", "lei_nome": "Valeria Bottini", "lei_tel": "393898351665", "lei_tessera": "Tesserata MBA - sede di Modena", "lui_nome": "Marco Babolin", "lui_tel": "393202939558", "lui_tessera": "Tesserato MBA - sede di Modena", "fazione": "Grinch", "pizzata": "Nessuno", "intolleranze": "No", "importo": "50", "metodo": "Satispay MBA"},
 {"id": "aOWvZJ9", "quando": "2026-11-30T15:44:10Z", "coppia": "Ciccio benzina", "livello": "4 - frequentiamo corsi di beach e giochiamo tornei", "lei_nome": "Chiara Pizzatti", "lei_tel": "393401495254", "lei_tessera": "Nessuna delle precedenti", "lui_nome": "Francesco Burbello", "lui_tel": "393393271175", "lui_tessera": "Tesserato Mutina Beach", "fazione": "Grinch", "pizzata": "2", "intolleranze": "Nessuna", "importo": "50", "metodo": "Satispay MBA"},
 {"id": "o9J1DeM", "quando": "2026-12-01T09:44:51Z", "coppia": "Davide e Golia", "livello": "2 - ci alleniamo con easy beach ma pochi tornei", "lei_nome": "Sofia Pignattari", "lei_tel": "393333106513", "lei_tessera": "Tesserata Mutina Beach", "lui_nome": "Davide Baraldi", "lui_tel": "393669826495", "lui_tessera": "Tesserato Mutina Beach", "fazione": "Babbo Natale", "pizzata": "Nessuno", "intolleranze": "/", "importo": "50€", "metodo": "Bonifico a IBAN MBA"}
]$$::jsonb) r;

-- La lezione gratuita si sceglie nella propria sede.
create or replace function dove_gratuita() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io iscritti%rowtype; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  select * into io from iscritti where id = mio_iscritto_id();
  if io.id is null then return jsonb_build_object('lezioni', '[]'::jsonb, 'motivo', 'Non trovo la tua scheda iscritto'); end if;
  if io.livello is null then return jsonb_build_object('lezioni', '[]'::jsonb, 'motivo', 'Non hai ancora un livello: per scegliere la lezione scrivi alla segreteria'); end if;
  return jsonb_build_object('lezioni', coalesce((select jsonb_agg(x.j order by x.giorno, x.inizia) from (
    select d::date as giorno, g.inizia, jsonb_build_object('gruppo_id', g.id, 'codice', g.codice, 'giorno', d::date, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'), 'sede_id', g.sede_id,
        'campo', (select ca.nome from campi ca where ca.id = g.campo_id), 'coach', (select co.nome from coach co where co.id = g.coach_id), 'liberi', posti_formula(g.formula, g.posti) - occupati(g.id, d::date)) as j
    from gruppi g cross join generate_series(oggi, oggi + 14, interval '1 day') d
    where g.attivo and g.livello = io.livello and (io.sede_id is null or g.sede_id = io.sede_id) and extract(isodow from d)::int = g.giorno and inizio_lezione(d::date, g.inizia) > now()
      and not exists (select 1 from chiusure c where c.giorno = d::date) and exists (select 1 from blocchi b where d::date between b.inizia_il and b.finisce_il)
      and not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = g.id and gi.iscritto_id = io.id)
      and not exists (select 1 from lezioni l where l.gruppo_id = g.id and l.giorno = d::date and l.stato = 'annullata')
      and not exists (select 1 from presenze p join lezioni l on l.id = p.lezione_id where l.gruppo_id = g.id and l.giorno = d::date and p.iscritto_id = io.id)
      and posti_formula(g.formula, g.posti) - occupati(g.id, d::date) > 0) x), '[]'::jsonb), 'motivo', null);
end $$;
revoke execute on function dove_gratuita() from public, anon;
grant execute on function dove_gratuita() to authenticated;

-- Il Torneo di Natale ha ora la sua scheda: tolgo il vecchio riquadro "Prossimo evento" che lo ripeteva.
update testi set valore = '' where chiave = 'evento_link' and valore ilike '%PR9BPV%';
