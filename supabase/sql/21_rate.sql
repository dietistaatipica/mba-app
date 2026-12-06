-- App MBA - Pagamento a rate (dopo i file 1-20). Si puo' rieseguire.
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
