-- App MBA - Rate, codici e premi (dopo i file 1-20). Si puo' rieseguire.
-- Regole dal Piano Rateale 2026/27: maggiorazione 6% (3% con addebito sul conto), rate 60/40 o 40/35/25,
-- sotto i 200 euro solo soluzione unica, dopo 7 giorni di ritardo l'abbonamento va sospeso.

create table if not exists scadenze_rate (
  blocco_id text not null references blocchi(id), durata text not null, numero smallint not null, scade_il date not null,
  primary key (blocco_id, durata, numero)
);
alter table scadenze_rate enable row level security;
drop policy if exists scadenze_leggi on scadenze_rate;
create policy scadenze_leggi on scadenze_rate for select using (auth.uid() is not null);
drop policy if exists scadenze_admin on scadenze_rate;
create policy scadenze_admin on scadenze_rate for all using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');
grant select, insert, update, delete on scadenze_rate to authenticated;
insert into scadenze_rate (blocco_id, durata, numero, scade_il) values
  ('2026-27-1', 'quadrimestre', 2, '2026-11-24'), ('2026-27-1', 'quadrimestre', 3, '2026-12-20'),
  ('2026-27-2', 'quadrimestre', 2, '2027-03-03'), ('2026-27-2', 'quadrimestre', 3, '2027-04-13'),
  ('2026-27-1', 'stagione', 2, '2026-11-24'), ('2026-27-1', 'stagione', 3, '2027-01-07'), ('2026-27-1', 'stagione', 4, '2027-02-16'), ('2026-27-1', 'stagione', 5, '2027-04-13')
on conflict do nothing;

-- Il piano delle rate di un corso: totale con la maggiorazione, importi e scadenze.
create or replace function piano_rate(prodotto text, sede text, come metodo_pag, blocco text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pr prodotti%rowtype; da_listino numeric; soglia numeric; pct numeric; totale numeric; oggi date := (now() at time zone 'Europe/Rome')::date; righe jsonb;
begin
  select * into pr from prodotti where id = prodotto;
  select l.prezzo into da_listino from listino l where l.prodotto_id = prodotto and l.sede_id = sede;
  if pr.id is null or da_listino is null then return jsonb_build_object('possibile', false, 'motivo', 'Corso non trovato in listino'); end if;
  select valore into soglia from impostazioni where chiave = 'soglia_solo_unica';
  if coalesce(pr.rate, 1) < 2 or pr.ripartizione_rate is null then return jsonb_build_object('possibile', false, 'motivo', 'Per questo corso non sono previste rate'); end if;
  if da_listino < coalesce(soglia, 200) then return jsonb_build_object('possibile', false, 'motivo', format('Sotto i %s euro si paga in un''unica soluzione', coalesce(soglia, 200)::int)); end if;
  select valore into pct from impostazioni where chiave = case when come = 'sepa' then 'maggiorazione_rate_sepa' else 'maggiorazione_rate_carta' end;
  pct := coalesce(pct, 6);
  totale := round(da_listino * (1 + pct / 100), 2);
  select jsonb_agg(jsonb_build_object('numero', n, 'importo', round(totale * pr.ripartizione_rate[n] / 100, 2),
           'scade_il', case when n = 1 then null else greatest(coalesce((select s.scade_il from scadenze_rate s where s.blocco_id = blocco and s.durata = pr.durata::text and s.numero = n), oggi + 30 * (n - 1)), oggi) end) order by n)
    into righe from generate_series(1, pr.rate) n;
  return jsonb_build_object('possibile', true, 'listino', da_listino, 'maggiorazione', pct, 'totale', totale, 'rate', righe);
end $$;
revoke execute on function piano_rate(text, text, metodo_pag, text) from public, anon, authenticated;

-- Il piano per il proprio rinnovo del 2° quadrimestre (a rate non vale l'early bird: gli sconti non si sommano alle rate).
create or replace function piano_rate_rinnovo(abbonamento uuid, come metodo_pag) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare a abbonamenti%rowtype;
begin
  select * into a from abbonamenti where id = abbonamento;
  if a.id is null or not (ruolo_corrente() = 'admin' or a.iscritto_id = mio_iscritto_id()) then raise exception 'Abbonamento non trovato'; end if;
  if exists (select 1 from abbonamenti n where n.iscritto_id = a.iscritto_id and n.blocco_id = '2026-27-2') then return jsonb_build_object('possibile', false, 'motivo', 'Rinnovo già fatto'); end if;
  return piano_rate(a.prodotto_id, a.sede_id, come, '2026-27-2') || jsonb_build_object('prodotto_id', a.prodotto_id, 'sede_id', a.sede_id);
end $$;
revoke execute on function piano_rate_rinnovo(uuid, metodo_pag) from public, anon;
grant execute on function piano_rate_rinnovo(uuid, metodo_pag) to authenticated;

-- Dopo la prima rata, scrive le altre con le loro scadenze. Funzione interna.
create or replace function crea_rate_restanti(abbonamento uuid) returns int
language plpgsql security definer set search_path = public as $$
declare a abbonamenti%rowtype; piano jsonb; x jsonb; quante int := 0;
begin
  select * into a from abbonamenti where id = abbonamento;
  if a.id is null then return 0; end if;
  piano := piano_rate(a.prodotto_id, a.sede_id, a.metodo, coalesce(a.blocco_id, '2026-27-2'));
  if not coalesce((piano ->> 'possibile')::boolean, false) then return 0; end if;
  for x in select * from jsonb_array_elements(piano -> 'rate') loop
    if (x ->> 'numero')::int > 1 then
      insert into rate (abbonamento_id, numero, importo, scade_il, stato) values (abbonamento, (x ->> 'numero')::smallint, (x ->> 'importo')::numeric, (x ->> 'scade_il')::date, 'da_pagare')
      on conflict (abbonamento_id, numero) do nothing;
      quante := quante + 1;
    end if;
  end loop;
  update abbonamenti set a_rate = true, prezzo = (piano ->> 'totale')::numeric where id = abbonamento;
  return quante;
end $$;
revoke execute on function crea_rate_restanti(uuid) from public, anon, authenticated;

-- Le rate ancora da pagare di chi e' entrato.
create or replace function mie_rate() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); oggi date := (now() at time zone 'Europe/Rome')::date; attesa int := coalesce((select valore from impostazioni where chiave = 'giorni_sospensione_rata'), 7)::int;
begin
  if io is null then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'numero', r.numero, 'di', (select count(*) from rate t where t.abbonamento_id = a.id), 'importo', r.importo, 'scade_il', r.scade_il,
      'prodotto_id', a.prodotto_id, 'in_corso', r.stato = 'da_pagare' and r.riferimento_pagamento is not null, 'respinta', r.stato = 'scaduta',
      'in_ritardo', r.scade_il is not null and r.scade_il < oggi, 'sospensione_il', r.scade_il + attesa) order by r.scade_il nulls first, r.numero)
    from rate r join abbonamenti a on a.id = r.abbonamento_id where a.iscritto_id = io and a.a_rate and r.stato <> 'pagata'), '[]'::jsonb);
end $$;
revoke execute on function mie_rate() from public, anon;
grant execute on function mie_rate() to authenticated;

-- L'esito del pagamento di una rata fatto dall'app. La chiama solo il server.
create or replace function rata_incassata(rata uuid, come metodo_pag, riferimento text, esito text) returns text
language plpgsql security definer set search_path = public as $$
declare r rate%rowtype; i iscritti%rowtype;
begin
  select * into r from rate where id = rata for update;
  if r.id is null then return 'rata non trovata'; end if;
  select i2.* into i from abbonamenti a join iscritti i2 on i2.id = a.iscritto_id where a.id = r.abbonamento_id;
  if esito = 'pagata' then
    if r.stato = 'pagata' then return 'gia'' registrata'; end if;
    update rate set stato = 'pagata', pagata_il = now(), metodo = come, riferimento_pagamento = riferimento where id = rata;
    update abbonamenti a set sospeso = false, da_verificare = null where a.id = r.abbonamento_id
      and not exists (select 1 from rate t where t.abbonamento_id = a.id and t.id <> rata and t.stato = 'scaduta');
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Rata pagata in app', format('%s %s ha pagato la rata %s (%s euro).', i.cognome, i.nome, r.numero, r.importo));
    return 'registrata';
  elsif esito = 'in_corso' then
    if r.stato <> 'pagata' then update rate set stato = 'da_pagare', metodo = come, riferimento_pagamento = riferimento where id = rata; end if;
    return 'addebito in corso';
  elsif esito = 'respinta' then
    if r.stato = 'pagata' then return 'gia'' pagata'; end if;
    update rate set stato = 'scaduta', riferimento_pagamento = null where id = rata;
    update abbonamenti set da_verificare = 'addebito della rata respinto' where id = r.abbonamento_id;
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Rata: addebito respinto', format('L''addebito della rata %s di %s %s (%s euro) è stato respinto dalla banca.', r.numero, i.cognome, i.nome, r.importo));
    return 'respinta';
  end if;
  return 'esito sconosciuto';
end $$;
revoke execute on function rata_incassata(uuid, metodo_pag, text, text) from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function rata_incassata(uuid, metodo_pag, text, text) to service_role;
    grant execute on function crea_rate_restanti(uuid) to service_role;
  end if;
end $$;

-- ------------------------------------------------------------------ il responsabile
-- Rinnovo in sede a rate: incassa la prima, le altre restano da pagare con le scadenze del piano.
create or replace function rinnova_in_sede_a_rate(abbonamento uuid, come metodo_pag) returns uuid
language plpgsql security definer set search_path = public as $$
declare a abbonamenti%rowtype; piano jsonb; nuovo uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile puo'' registrare un pagamento in sede'; end if;
  if come is null or come in ('sepa', 'carta') then raise exception 'Carta e addebito sul conto si pagano dall''app, non in sede'; end if;
  select * into a from abbonamenti where id = abbonamento;
  if a.id is null then raise exception 'Abbonamento non trovato'; end if;
  if exists (select 1 from abbonamenti n where n.iscritto_id = a.iscritto_id and n.blocco_id = '2026-27-2') then raise exception 'Questa persona ha gia'' rinnovato'; end if;
  piano := piano_rate(a.prodotto_id, a.sede_id, come, '2026-27-2');
  if not coalesce((piano ->> 'possibile')::boolean, false) then raise exception '%', coalesce(piano ->> 'motivo', 'Rate non previste'); end if;
  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, blocco_id, dal, al, prezzo, metodo, a_rate, origine)
  values (a.iscritto_id, a.prodotto_id, a.sede_id, '2026-27-2', date '2027-01-25', date '2027-05-17', (piano ->> 'totale')::numeric, come, true, 'rinnovo in sede')
  returning id into nuovo;
  insert into rate (abbonamento_id, numero, importo, stato, pagata_il, metodo) values (nuovo, 1, (piano -> 'rate' -> 0 ->> 'importo')::numeric, 'pagata', now(), come);
  perform crea_rate_restanti(nuovo);
  return nuovo;
end $$;
revoke execute on function rinnova_in_sede_a_rate(uuid, metodo_pag) from public, anon;
grant execute on function rinnova_in_sede_a_rate(uuid, metodo_pag) to authenticated;

-- Tutte le rate ancora da incassare, dalle piu' vecchie.
create or replace function rate_aperte() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; attesa int := coalesce((select valore from impostazioni where chiave = 'giorni_sospensione_rata'), 7)::int;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'iscritto_id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'cellulare', i.cellulare, 'prodotto_id', a.prodotto_id, 'sede_id', a.sede_id,
      'numero', r.numero, 'di', (select count(*) from rate t where t.abbonamento_id = a.id), 'importo', r.importo, 'scade_il', r.scade_il, 'respinta', r.stato = 'scaduta',
      'in_corso', r.stato = 'da_pagare' and r.riferimento_pagamento is not null, 'giorni_ritardo', case when r.scade_il < oggi then oggi - r.scade_il else 0 end,
      'da_sospendere', r.scade_il is not null and r.scade_il + attesa < oggi, 'sospeso', a.sospeso) order by r.scade_il nulls first, i.cognome, i.nome)
    from rate r join abbonamenti a on a.id = r.abbonamento_id join iscritti i on i.id = a.iscritto_id where a.a_rate and r.stato <> 'pagata'), '[]'::jsonb);
end $$;
revoke execute on function rate_aperte() from public, anon;
grant execute on function rate_aperte() to authenticated;

create or replace function rata_in_sede(rata uuid, come metodo_pag) returns void
language plpgsql security definer set search_path = public as $$
declare r rate%rowtype;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile puo'' registrare un pagamento in sede'; end if;
  if come is null or come in ('sepa', 'carta') then raise exception 'Carta e addebito sul conto si pagano dall''app, non in sede'; end if;
  select * into r from rate where id = rata;
  if r.id is null then raise exception 'Rata non trovata'; end if;
  if r.stato = 'pagata' then raise exception 'Questa rata risulta gia'' pagata'; end if;
  update rate set stato = 'pagata', pagata_il = now(), metodo = come, riferimento_pagamento = null where id = rata;
  update abbonamenti a set sospeso = false, da_verificare = null where a.id = r.abbonamento_id and not exists (select 1 from rate t where t.abbonamento_id = a.id and t.stato = 'scaduta');
end $$;
revoke execute on function rata_in_sede(uuid, metodo_pag) from public, anon;
grant execute on function rata_in_sede(uuid, metodo_pag) to authenticated;

-- Sospende o riattiva un abbonamento con rate in ritardo (lo decide il responsabile: l'app non sospende da sola).
create or replace function sospendi_abbonamento_di_rata(rata uuid, sospendi boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  update abbonamenti set sospeso = coalesce(sospendi, true) where id = (select abbonamento_id from rate where id = rata);
  if not found then raise exception 'Rata non trovata'; end if;
end $$;
revoke execute on function sospendi_abbonamento_di_rata(uuid, boolean) from public, anon;
grant execute on function sospendi_abbonamento_di_rata(uuid, boolean) to authenticated;
-- App MBA - Codici e premi (dopo i file 1-21). Si puo' rieseguire.
-- Un codice, quando viene usato, mette un premio nel "portafoglio" della persona: lezione gratuita, buono in euro o ingresso torneo.

alter table crediti add column if not exists codice text;
alter table crediti add column if not exists riferimento text;
alter table codici add column if not exists chiuso boolean not null default false;
alter table codici add column if not exists creato_il timestamptz not null default now();
alter table codici enable row level security;
alter table utilizzi_codice enable row level security;
drop policy if exists codici_admin on codici;
create policy codici_admin on codici for all using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');
drop policy if exists utilizzi_admin on utilizzi_codice;
create policy utilizzi_admin on utilizzi_codice for select using (ruolo_corrente() = 'admin');
drop policy if exists crediti_admin on crediti;
create policy crediti_admin on crediti for all using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');

create or replace function nome_premio(tipo tipo_credito, importo numeric) returns text language sql immutable as $$
  select case tipo when 'lezione_gratuita' then 'Lezione gratuita' when 'ingresso_torneo' then 'Ingresso torneo'
    when 'buono_euro' then 'Buono da ' || case when coalesce(importo, 0) = trunc(coalesce(importo, 0)) then trunc(coalesce(importo, 0))::int::text
      else replace(to_char(importo, 'FM999990.00'), '.', ',') end || ' euro' else 'Recupero' end
$$;

revoke execute on function nome_premio(tipo_credito, numeric) from public, anon;
grant execute on function nome_premio(tipo_credito, numeric) to authenticated;

-- ------------------------------------------------------------------ chi e' iscritto
create or replace function usa_codice(codice_dato text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; c codici%rowtype; oggi date := (now() at time zone 'Europe/Rome')::date; pulito text := upper(regexp_replace(coalesce(codice_dato, ''), '\s', '', 'g')); usi int;
begin
  select * into io from iscritti where id = mio_iscritto_id();
  if io.id is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  if pulito = '' then raise exception 'Scrivi il codice'; end if;
  perform pg_advisory_xact_lock(hashtext('codice' || pulito));
  select * into c from codici where codice = pulito;
  if c.codice is null then raise exception 'Codice non valido: controlla di averlo scritto giusto'; end if;
  if c.chiuso or (c.scade_il is not null and c.scade_il < oggi) then raise exception 'Questo codice e'' scaduto'; end if;
  if c.proprietario_id = io.id then raise exception 'Questo e'' il tuo codice: e'' da dare a un amico'; end if;
  if exists (select 1 from utilizzi_codice u where u.codice = pulito and u.iscritto_id = io.id) then raise exception 'Hai gia'' usato questo codice'; end if;
  select count(*) into usi from utilizzi_codice u where u.codice = pulito;
  if c.max_utilizzi is not null and usi >= c.max_utilizzi then raise exception 'Questo codice e'' gia'' stato usato da tutti quelli che potevano'; end if;
  if c.solo_non_iscritti and exists (select 1 from abbonamenti a join prodotti p on p.id = a.prodotto_id where a.iscritto_id = io.id and p.tipo = 'abbonamento') then
    raise exception 'Questo codice vale solo per chi non ha ancora fatto un corso con noi';
  end if;
  insert into utilizzi_codice (codice, iscritto_id) values (pulito, io.id);
  insert into crediti (iscritto_id, tipo, importo, descrizione, scade_il, codice)
  values (io.id, c.tipo, c.importo, coalesce(nullif(trim(c.descrizione), ''), 'Codice ' || pulito), fine_stagione(oggi), pulito);
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Codice usato', format('%s %s ha usato il codice %s (%s).%s', io.cognome, io.nome, pulito, nome_premio(c.tipo, c.importo),
    case when c.proprietario_id is null then '' else ' È il codice amico di ' || (select p.nome || ' ' || p.cognome from iscritti p where p.id = c.proprietario_id) || '.' end));
  return jsonb_build_object('premio', nome_premio(c.tipo, c.importo), 'tipo', c.tipo, 'importo', c.importo);
end $$;
revoke execute on function usa_codice(text) from public, anon;
grant execute on function usa_codice(text) to authenticated;

create or replace function miei_crediti() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if io is null then return jsonb_build_object('premi', '[]'::jsonb, 'codici_amico', '[]'::jsonb); end if;
  return jsonb_build_object(
    'premi', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'tipo', c.tipo, 'importo', c.importo, 'nome', nome_premio(c.tipo, c.importo), 'descrizione', c.descrizione, 'scade_il', c.scade_il) order by c.creato_il)
      from crediti c where c.iscritto_id = io and c.tipo <> 'recupero' and c.usato_il is null and (c.scade_il is null or c.scade_il >= oggi)), '[]'::jsonb),
    'codici_amico', coalesce((select jsonb_agg(jsonb_build_object('codice', k.codice, 'premio', nome_premio(k.tipo, k.importo), 'usato', (select count(*) from utilizzi_codice u where u.codice = k.codice)) order by k.creato_il)
      from codici k where k.proprietario_id = io and not k.chiuso and (k.scade_il is null or k.scade_il >= oggi)), '[]'::jsonb));
end $$;
revoke execute on function miei_crediti() from public, anon;
grant execute on function miei_crediti() to authenticated;

-- Quanti buoni in euro si scalano da un pagamento: interi, dal piu' vecchio, lasciando almeno 1 euro da pagare.
create or replace function buoni_scalabili(prezzo numeric) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); oggi date := (now() at time zone 'Europe/Rome')::date; r record; somma numeric := 0; presi uuid[] := '{}';
begin
  if io is null or prezzo is null then return jsonb_build_object('sconto', 0, 'ids', '[]'::jsonb); end if;
  for r in select c.id, c.importo from crediti c where c.iscritto_id = io and c.tipo = 'buono_euro' and c.usato_il is null and coalesce(c.importo, 0) > 0
             and (c.scade_il is null or c.scade_il >= oggi) order by c.creato_il loop
    if somma + r.importo <= prezzo - 1 then somma := somma + r.importo; presi := presi || r.id; end if;
  end loop;
  return jsonb_build_object('sconto', somma, 'ids', to_jsonb(presi));
end $$;
revoke execute on function buoni_scalabili(numeric) from public, anon;
grant execute on function buoni_scalabili(numeric) to authenticated;

-- Segna usati i buoni scalati da un pagamento fatto in app. La chiama solo il server.
create or replace function buoni_usati(quali uuid[], pagamento text) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update crediti set usato_il = now(), riferimento = pagamento where id = any(quali) and tipo = 'buono_euro' and usato_il is null;
  get diagnostics n = row_count; return n;
end $$;
revoke execute on function buoni_usati(uuid[], text) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then grant execute on function buoni_usati(uuid[], text) to service_role; end if; end $$;

-- ------------------------------------------------------------------ il responsabile
create or replace function salva_codice(codice_nuovo text, descrizione_nuova text, tipo_nuovo tipo_credito, importo_nuovo numeric default null,
  utilizzi int default null, scadenza date default null, solo_nuovi boolean default false, proprietario uuid default null) returns text
language plpgsql security definer set search_path = public as $$
declare pulito text := upper(regexp_replace(coalesce(codice_nuovo, ''), '\s', '', 'g'));
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if pulito !~ '^[A-Z0-9_-]{3,24}$' then raise exception 'Il codice deve avere da 3 a 24 lettere o numeri, senza spazi'; end if;
  if tipo_nuovo is null or tipo_nuovo = 'recupero' then raise exception 'Scegli cosa regala il codice'; end if;
  if tipo_nuovo = 'buono_euro' and coalesce(importo_nuovo, 0) <= 0 then raise exception 'Scrivi di quanti euro e'' il buono'; end if;
  if utilizzi is not null and utilizzi < 1 then raise exception 'Il numero di utilizzi deve essere almeno 1'; end if;
  insert into codici (codice, descrizione, tipo, importo, max_utilizzi, scade_il, solo_non_iscritti, proprietario_id)
  values (pulito, nullif(trim(coalesce(descrizione_nuova, '')), ''), tipo_nuovo, case when tipo_nuovo = 'buono_euro' then importo_nuovo end, utilizzi, scadenza, coalesce(solo_nuovi, false), proprietario)
  on conflict (codice) do update set descrizione = excluded.descrizione, tipo = excluded.tipo, importo = excluded.importo, max_utilizzi = excluded.max_utilizzi,
    scade_il = excluded.scade_il, solo_non_iscritti = excluded.solo_non_iscritti, proprietario_id = excluded.proprietario_id, chiuso = false;
  return pulito;
end $$;
revoke execute on function salva_codice(text, text, tipo_credito, numeric, int, date, boolean, uuid) from public, anon;
grant execute on function salva_codice(text, text, tipo_credito, numeric, int, date, boolean, uuid) to authenticated;

create or replace function chiudi_codice(codice_dato text, chiudi boolean default true) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  update codici set chiuso = coalesce(chiudi, true) where codice = upper(trim(codice_dato));
  if not found then raise exception 'Codice non trovato'; end if;
end $$;
revoke execute on function chiudi_codice(text, boolean) from public, anon;
grant execute on function chiudi_codice(text, boolean) to authenticated;

-- Codici e premi ancora da usare, in un colpo solo.
create or replace function codici_e_premi() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return jsonb_build_object(
    'codici', coalesce((select jsonb_agg(jsonb_build_object('codice', k.codice, 'descrizione', k.descrizione, 'tipo', k.tipo, 'importo', k.importo, 'premio', nome_premio(k.tipo, k.importo),
        'max_utilizzi', k.max_utilizzi, 'scade_il', k.scade_il, 'solo_non_iscritti', k.solo_non_iscritti, 'chiuso', k.chiuso or (k.scade_il is not null and k.scade_il < oggi),
        'proprietario', (select p.nome || ' ' || p.cognome from iscritti p where p.id = k.proprietario_id),
        'usato_da', coalesce((select jsonb_agg(i.nome || ' ' || i.cognome order by u.usato_il) from utilizzi_codice u join iscritti i on i.id = u.iscritto_id where u.codice = k.codice), '[]'::jsonb)) order by k.chiuso, k.creato_il desc)
      from codici k), '[]'::jsonb),
    'premi', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'iscritto_id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'cellulare', i.cellulare, 'tipo', c.tipo, 'importo', c.importo,
        'premio', nome_premio(c.tipo, c.importo), 'descrizione', c.descrizione, 'scade_il', c.scade_il, 'codice', c.codice) order by i.cognome, i.nome, c.creato_il)
      from crediti c join iscritti i on i.id = c.iscritto_id where c.tipo <> 'recupero' and c.usato_il is null and (c.scade_il is null or c.scade_il >= oggi)), '[]'::jsonb));
end $$;
revoke execute on function codici_e_premi() from public, anon;
grant execute on function codici_e_premi() to authenticated;

create or replace function dai_premio(iscritto uuid, tipo_dato tipo_credito, importo_dato numeric default null, descrizione_data text default null, scadenza date default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype; nuovo uuid; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select * into i from iscritti where id = iscritto;
  if i.id is null then raise exception 'Persona non trovata'; end if;
  if tipo_dato is null or tipo_dato = 'recupero' then raise exception 'Scegli il premio'; end if;
  if tipo_dato = 'buono_euro' and coalesce(importo_dato, 0) <= 0 then raise exception 'Scrivi di quanti euro e'' il buono'; end if;
  insert into crediti (iscritto_id, tipo, importo, descrizione, scade_il)
  values (iscritto, tipo_dato, case when tipo_dato = 'buono_euro' then importo_dato end, nullif(trim(coalesce(descrizione_data, '')), ''), coalesce(scadenza, fine_stagione(oggi))) returning id into nuovo;
  begin
    if i.email is not null then
      perform accoda_email(i.email, i.nome, 'Hai un premio: ' || nome_premio(tipo_dato, importo_dato),
        format('Ciao %s, la Mutina Beach Academy ti ha dato un premio: %s%s. Lo trovi nell''app, alla voce "Codici e premi".', i.nome, nome_premio(tipo_dato, importo_dato),
          case when nullif(trim(coalesce(descrizione_data, '')), '') is null then '' else ' (' || trim(descrizione_data) || ')' end), 'premio', false);
    end if;
  exception when undefined_function then null;   -- le email (file 20) non sono ancora installate
  end;
  return nuovo;
end $$;
revoke execute on function dai_premio(uuid, tipo_credito, numeric, text, date) from public, anon;
grant execute on function dai_premio(uuid, tipo_credito, numeric, text, date) to authenticated;

-- Segna un premio come usato (o lo rimette disponibile), oppure lo toglie se dato per sbaglio.
create or replace function segna_premio(credito uuid, usato boolean default true, nota text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  update crediti set usato_il = case when coalesce(usato, true) then now() end, riferimento = case when coalesce(usato, true) then coalesce(nullif(trim(coalesce(nota, '')), ''), 'segnato dal responsabile') end
  where id = credito and tipo <> 'recupero';
  if not found then raise exception 'Premio non trovato'; end if;
end $$;
revoke execute on function segna_premio(uuid, boolean, text) from public, anon;
grant execute on function segna_premio(uuid, boolean, text) to authenticated;

create or replace function togli_premio(credito uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  delete from crediti where id = credito and usato_il is null and tipo <> 'recupero';
  if not found then raise exception 'Premio non trovato, o gia'' usato'; end if;
end $$;
revoke execute on function togli_premio(uuid) from public, anon;
grant execute on function togli_premio(uuid) to authenticated;

-- La lezione gratuita: il responsabile mette la persona nella lezione scelta e il premio risulta usato.
create or replace function prenota_gratuita_per(credito uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare c crediti%rowtype; g gruppi%rowtype; lez uuid; blocco text; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select * into c from crediti where id = credito for update;
  if c.id is null or c.tipo <> 'lezione_gratuita' then raise exception 'Lezione gratuita non trovata'; end if;
  if c.usato_il is not null then raise exception 'Questa lezione gratuita e'' gia'' stata usata'; end if;
  if c.scade_il is not null and c.scade_il < oggi then raise exception 'Questa lezione gratuita e'' scaduta'; end if;
  perform pg_advisory_xact_lock(hashtext(gruppo::text || giorno_lezione::text));
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = c.iscritto_id and nel_gruppo_il(gi, giorno_lezione)) then raise exception 'In questo gruppo c''e'' gia'''; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  if posti_formula(g.formula, g.posti) - occupati(gruppo, giorno_lezione) <= 0 then raise exception 'Non c''e'' piu'' posto in questa lezione'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'annullata') then raise exception 'Questa lezione e'' stata annullata'; end if;
  insert into presenze (lezione_id, iscritto_id, stato, recupero) values (lez, c.iscritto_id, 'prenotato', true);
  update crediti set usato_il = now(), riferimento = format('Lezione %s del %s', g.codice, to_char(giorno_lezione, 'DD/MM/YYYY')) where id = credito;
exception when unique_violation then raise exception 'Ha gia'' una prenotazione in questa lezione';
end $$;
revoke execute on function prenota_gratuita_per(uuid, uuid, date) from public, anon;
grant execute on function prenota_gratuita_per(uuid, uuid, date) to authenticated;
