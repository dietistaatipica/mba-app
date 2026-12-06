-- App MBA - Tessera automatica, pagamenti con carta per nuovi iscritti, tornei/camp e Pak 11, e protezione delle funzioni interne
-- (dopo i file 1-16). Si puo' rieseguire.

-- ------------------------------------------------------------------ PROTEZIONE
-- Su Supabase ogni funzione nuova e' chiamabile anche da chi non e' entrato ("anon") e da qualsiasi utente entrato,
-- a meno di toglierlo in modo esplicito. Qui si chiude: chi non e' entrato non chiama nessuna funzione,
-- e le funzioni interne (usate solo da altre funzioni) non sono chiamabili direttamente da nessun utente.
revoke execute on all functions in schema public from anon;
alter default privileges in schema public revoke execute on functions from anon;
do $$
declare f text;
begin
  foreach f in array array[
    'collega_utente(uuid, text)', 'occupati(uuid, date)', 'recuperi_da_usare(uuid, date)', 'puo_gestire_lezione(uuid, date)',
    'stato_proposta_ora(proposte)', 'pak_conto(uuid)', 'pak_attivo(uuid, date)', 'pak_lezione(uuid, date)', 'occupati_evento(uuid)'] loop
    if to_regprocedure('public.' || f) is not null then
      execute format('revoke execute on function public.%s from public, anon, authenticated', f);
    end if;
  end loop;
end $$;

-- ------------------------------------------------------------------ TESSERA
-- La tessera associativa vale fino al 31 agosto della stagione.
create or replace function fine_stagione(giorno date) returns date language sql immutable as
$$ select make_date(extract(year from giorno)::int + case when extract(month from giorno) >= 9 then 1 else 0 end, 8, 31) $$;

alter table rate add column if not exists nota text;
alter table iscrizioni_evento add column if not exists riferimento_pagamento text;
alter table proposte add column if not exists riferimento_pagamento text;

-- L'elenco dei nuovi dice anche fino a quando vale la tessera, cosi' la proposta la aggiunge solo a chi non ce l'ha.
create or replace function nuovi_iscritti() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(x.j order by x.quando) from (
    select p.creata_il as quando, jsonb_build_object(
      'id', p.id, 'stato', so.s, 'iscritto_id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'email', i.email, 'cellulare', i.cellulare, 'nato_il', i.nato_il,
      'minorenne', coalesce(i.nato_il > oggi - interval '18 years', false), 'genitore_nome', i.genitore_nome, 'genitore_cellulare', i.genitore_cellulare,
      'livello', i.livello, 'tessera_scade_il', i.tessera_scade_il, 'esperienza', p.esperienza, 'sede_id', p.sede_id, 'creata_il', p.creata_il,
      'prova', (select jsonb_build_object('gruppo_id', g.id, 'codice', g.codice, 'giorno', l.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
                  'campo', ca.nome, 'sede_id', g.sede_id, 'coach', co.nome, 'annullata', l.stato = 'annullata',
                  'presenza', (select pr.stato from presenze pr where pr.lezione_id = l.id and pr.iscritto_id = i.id and pr.prova))
                from lezioni l join gruppi g on g.id = l.gruppo_id left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
                where l.id = p.prova_lezione_id),
      'proposta', case when p.inviata_il is not null then jsonb_build_object('gruppi', to_jsonb(array_remove(array[p.gruppo_id, p.gruppo2_id], null)),
                  'codici', (select string_agg(g.codice, ' + ' order by g.giorno, g.inizia) from gruppi g where g.id in (p.gruppo_id, p.gruppo2_id)),
                  'prodotto_id', p.prodotto_id, 'lezioni', p.lezioni_rimaste, 'dal', p.dal, 'al', p.al, 'prezzo', p.prezzo, 'tessera', coalesce(p.tessera, 0),
                  'nota', p.nota_proposta, 'inviata_il', p.inviata_il, 'giorni', oggi - (p.inviata_il at time zone 'Europe/Rome')::date) end,
      'messaggio', p.messaggio, 'ricevuta_path', p.ricevuta_path, 'ricevuta_il', p.ricevuta_il, 'acquistata_il', p.acquistata_il, 'metodo', p.metodo) as j
    from proposte p join iscritti i on i.id = p.iscritto_id cross join lateral (select stato_proposta_ora(p) as s) so
    where p.chiusa_il is null and (p.stato <> 'acquistata' or p.acquistata_il > now() - interval '14 days')) x), '[]'::jsonb);
end $$;
revoke execute on function nuovi_iscritti() from public, anon;
grant execute on function nuovi_iscritti() to authenticated;

-- Il lavoro vero dell'iscrizione di un nuovo: abbonamento, rata pagata, ingresso nel gruppo, tessera.
-- Funzione interna: la usano "conferma_acquisto" (pagato in sede) e "acquisto_online" (pagato con carta).
create or replace function registra_acquisto(proposta uuid, come metodo_pag, riferimento text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare p proposte%rowtype; i iscritti%rowtype; nuovo uuid; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  select * into p from proposte where id = proposta for update;
  if p.id is null then raise exception 'Richiesta non trovata'; end if;
  if p.stato = 'acquistata' then return p.abbonamento_id; end if;
  if p.inviata_il is null or p.prodotto_id is null or p.gruppo_id is null or p.prezzo is null then raise exception 'Prima manda la proposta'; end if;
  select * into i from iscritti where id = p.iscritto_id;
  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, dal, al, lezioni_totali, prezzo, metodo, a_rate, origine, blocco_id)
  values (p.iscritto_id, p.prodotto_id, p.sede_id, p.dal, p.al, p.lezioni_rimaste, p.prezzo, come, false, 'nuovo iscritto',
          (select b.id from blocchi b where b.finisce_il >= p.dal order by b.inizia_il limit 1))
  returning id into nuovo;
  insert into rate (abbonamento_id, numero, importo, stato, pagata_il, metodo, riferimento_pagamento, nota)
  values (nuovo, 1, p.prezzo, 'pagata', now(), come, riferimento, case when coalesce(p.tessera, 0) > 0 then format('Pagata insieme alla tessera associativa (%s euro)', p.tessera) end);
  insert into gruppi_iscritti (gruppo_id, iscritto_id, abbonamento_id, confermato_il)
  select q, p.iscritto_id, nuovo, now() from unnest(array[p.gruppo_id, p.gruppo2_id]) q where q is not null
  on conflict (gruppo_id, iscritto_id) do update set bozza = false, abbonamento_id = excluded.abbonamento_id, confermato_il = now();
  update iscritti set prima_iscrizione_il = coalesce(prima_iscrizione_il, oggi), sede_id = p.sede_id, attivo = true,
    tessera_scade_il = case when coalesce(p.tessera, 0) > 0 then greatest(coalesce(tessera_scade_il, date '1900-01-01'), fine_stagione(p.dal)) else tessera_scade_il end
  where id = p.iscritto_id;
  update proposte set stato = 'acquistata', acquistata_il = now(), abbonamento_id = nuovo, metodo = come, riferimento_pagamento = riferimento, chiusa_il = null where id = proposta;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', case when coalesce(p.tessera, 0) > 0 then 'Nuovo iscritto da tesserare' else 'Nuovo abbonamento pagato' end,
    format('%s %s ha pagato l''iscrizione%s: %s euro di corso, %s di tessera.%s', i.cognome, i.nome, case when come in ('carta', 'sepa') then ' dall''app' else '' end,
           p.prezzo, coalesce(p.tessera, 0), case when coalesce(p.tessera, 0) > 0 then ' Ricorda il tesseramento ASI.' else '' end));
  return nuovo;
end $$;
revoke execute on function registra_acquisto(uuid, metodo_pag, text) from public, anon, authenticated;

create or replace function conferma_acquisto(proposta uuid, come metodo_pag) returns uuid
language plpgsql security definer set search_path = public as $$
declare p proposte%rowtype;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile registra un pagamento'; end if;
  if come is null or come in ('sepa', 'carta') then raise exception 'Carta e addebito sul conto si pagano dall''app'; end if;
  select * into p from proposte where id = proposta and chiusa_il is null;
  if p.id is null then raise exception 'Richiesta non trovata'; end if;
  if p.stato = 'acquistata' then raise exception 'Pagamento gia'' registrato'; end if;
  return registra_acquisto(proposta, come, null);
end $$;
revoke execute on function conferma_acquisto(uuid, metodo_pag) from public, anon;
grant execute on function conferma_acquisto(uuid, metodo_pag) to authenticated;

-- ------------------------------------------------------------------ PAGAMENTI CON CARTA: li registra solo il server (funzione stripe-webhook)
-- Nuovo iscritto che paga la proposta dall'app.
create or replace function acquisto_online(proposta uuid, come metodo_pag, riferimento text, pagato numeric) returns text
language plpgsql security definer set search_path = public as $$
declare p proposte%rowtype; i iscritti%rowtype; atteso numeric;
begin
  select * into p from proposte where id = proposta;
  if p.id is null then return 'proposta non trovata'; end if;
  if p.stato = 'acquistata' then return 'gia'' registrata'; end if;
  select * into i from iscritti where id = p.iscritto_id;
  atteso := p.prezzo + coalesce(p.tessera, 0);
  perform registra_acquisto(proposta, come, riferimento);
  if pagato is distinct from atteso then
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Pagamento da controllare',
      format('%s %s ha pagato %s euro dall''app, ma la proposta ora e'' di %s euro: e'' stata cambiata mentre pagava.', i.cognome, i.nome, pagato, atteso));
  end if;
  return 'registrata';
end $$;
revoke execute on function acquisto_online(uuid, metodo_pag, text, numeric) from public, anon, authenticated;

-- Quota di un torneo o di un camp pagata dall'app (la propria e quella del compagno iscritto da se').
create or replace function evento_pagato_online(evento uuid, iscritto uuid, come metodo_pag, riferimento text, pagato numeric) returns text
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype; e eventi%rowtype; mia iscrizioni_evento%rowtype; quante int;
begin
  if exists (select 1 from iscrizioni_evento where riferimento_pagamento = riferimento) then return 'gia'' registrata'; end if;
  select * into i from iscritti where id = iscritto;
  select * into e from eventi where id = evento;
  select * into mia from iscrizioni_evento r where r.evento_id = evento and r.iscritto_id = iscritto and not r.ritirata;
  if mia.id is null then
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Pagamento da controllare',
      format('%s %s ha pagato %s euro per %s, ma non risulta piu'' iscritto: da rimborsare o da riscrivere.', i.cognome, i.nome, pagato, e.nome));
    return 'iscrizione non trovata';
  end if;
  update iscrizioni_evento r set pagata = true, metodo = come, pagata_il = now(), riferimento_pagamento = riferimento
  where r.evento_id = evento and not r.ritirata and not r.pagata
    and (r.id = mia.id or (r.iscritto_id is null and r.compagno_id = mia.id and r.creata_da = i.utente_id));
  get diagnostics quante = row_count;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Evento: quota pagata in app',
    format('%s %s ha pagato %s euro per %s (%s).', i.cognome, i.nome, pagato, e.nome, case when quante = 1 then '1 quota' else quante || ' quote' end));
  return 'registrata';
end $$;
revoke execute on function evento_pagato_online(uuid, uuid, metodo_pag, text, numeric) from public, anon, authenticated;

-- PAK 11 NUOVO. Si puo' comprare dall'app quando quello in corso e' finito, scaduto o quasi finito (2 ingressi o meno).
-- Vale 8 mesi dal giorno dell'acquisto, come quelli venduti finora.
create or replace function pak_offerta_per(iscritto uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare i iscritti%rowtype; oggi date := (now() at time zone 'Europe/Rome')::date; rimasti int; prod text; sede text; costo numeric;
begin
  select * into i from iscritti where id = iscritto;
  if i.id is null then return null; end if;
  if not exists (select 1 from abbonamenti a join prodotti p on p.id = a.prodotto_id where a.iscritto_id = iscritto and p.tipo = 'pak11') then return null; end if;
  select coalesce(sum(c.rimasti), 0) into rimasti from abbonamenti a join prodotti p on p.id = a.prodotto_id cross join lateral pak_conto(a.id) c
  where a.iscritto_id = iscritto and p.tipo = 'pak11' and not a.sospeso and oggi between a.dal and a.al;
  prod := case when i.nato_il >= date '2009-01-01' then 'pak11-under' else 'pak11-standard' end;
  sede := coalesce(i.sede_id, 'modena');
  select l.prezzo into costo from listino l where l.prodotto_id = prod and l.sede_id = sede;
  if costo is null then return null; end if;
  return jsonb_build_object('puo', coalesce(rimasti, 0) <= 2, 'prodotto_id', prod, 'sede_id', sede, 'prezzo', costo,
    'fino_al', (oggi + interval '8 months' - interval '1 day')::date);
end $$;
revoke execute on function pak_offerta_per(uuid) from public, anon, authenticated;

create or replace function pak_offerta() returns jsonb
language sql stable security definer set search_path = public as
$$ select pak_offerta_per(mio_iscritto_id()) $$;
revoke execute on function pak_offerta() from public, anon;
grant execute on function pak_offerta() to authenticated;

create or replace function pak_pagato_online(iscritto uuid, come metodo_pag, riferimento text, pagato numeric) returns text
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype; o jsonb; nuovo uuid; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if exists (select 1 from rate where riferimento_pagamento = riferimento) then return 'gia'' registrato'; end if;
  select * into i from iscritti where id = iscritto;
  if i.id is null then return 'iscritto non trovato'; end if;
  o := pak_offerta_per(iscritto);
  if o is null then return 'offerta non trovata'; end if;
  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, dal, al, lezioni_totali, prezzo, metodo, a_rate, origine, ingressi_usati_prima, ingressi_contati_al)
  values (iscritto, o ->> 'prodotto_id', o ->> 'sede_id', oggi, (o ->> 'fino_al')::date, 11, pagato, come, false, 'comprato dall''app', 0, oggi - 1)
  returning id into nuovo;
  insert into rate (abbonamento_id, numero, importo, stato, pagata_il, metodo, riferimento_pagamento) values (nuovo, 1, pagato, 'pagata', now(), come, riferimento);
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Pak 11 comprato dall''app',
    format('%s %s ha comprato un Pak 11 (%s euro), valido fino al %s.', i.cognome, i.nome, pagato, to_char((o ->> 'fino_al')::date, 'DD/MM/YYYY')));
  return 'registrato';
end $$;
revoke execute on function pak_pagato_online(uuid, metodo_pag, text, numeric) from public, anon, authenticated;

-- Il conto di un pacchetto quando una persona ne ha piu' di uno (quello vecchio quasi finito e quello nuovo):
-- ogni presenza si scala da un pacchetto solo, partendo da quello che scade prima.
create or replace function pak_conto(abbonamento uuid) returns table (totali int, usati int, prenotati int, rimasti int)
language plpgsql stable security definer set search_path = public as $f$
declare io uuid; k record; pr record; n int := 0; j int; mio int := 0;
        tot int[] := '{}'; us int[] := '{}'; pre int[] := '{}'; conta_dal date[] := '{}'; inizio date[] := '{}'; fine date[] := '{}';
begin
  select a.iscritto_id into io from abbonamenti a where a.id = abbonamento;
  if io is null then return; end if;
  for k in select a.id, coalesce(a.lezioni_totali, 11)::int as t, coalesce(a.ingressi_usati_prima, 0)::int as prima,
                  greatest(a.dal, coalesce(a.ingressi_contati_al + 1, a.dal)) as da, a.dal, a.al
           from abbonamenti a join prodotti p on p.id = a.prodotto_id
           where a.iscritto_id = io and p.tipo = 'pak11' and (not a.sospeso or a.id = abbonamento) order by a.al, a.dal, a.id loop
    n := n + 1; tot[n] := k.t; us[n] := k.prima; pre[n] := 0; conta_dal[n] := k.da; inizio[n] := k.dal; fine[n] := k.al;
    if k.id = abbonamento then mio := n; end if;
  end loop;
  if mio = 0 then return; end if;
  for pr in select l.giorno from presenze p join lezioni l on l.id = p.lezione_id
            where p.iscritto_id = io and p.stato = 'presente' and not p.prova and not p.recupero order by l.giorno loop
    for j in 1..n loop
      if pr.giorno between conta_dal[j] and fine[j] and us[j] < tot[j] then us[j] := us[j] + 1; exit; end if;
    end loop;
  end loop;
  for pr in select l.giorno from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id
            where p.iscritto_id = io and p.ingresso and p.stato = 'prenotato' and l.stato <> 'annullata' and inizio_lezione(l.giorno, g.finisce) > now() order by l.giorno loop
    for j in 1..n loop
      if pr.giorno between inizio[j] and fine[j] and us[j] + pre[j] < tot[j] then pre[j] := pre[j] + 1; exit; end if;
    end loop;
  end loop;
  return query select tot[mio], us[mio], pre[mio], greatest(tot[mio] - us[mio] - pre[mio], 0);
end $f$;
revoke execute on function pak_conto(uuid) from public, anon, authenticated;

-- Chi ha due pacchetti validi insieme vede il totale degli ingressi.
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
  select sum(x.totali)::int as totali, sum(x.usati)::int as usati, sum(x.prenotati)::int as prenotati, sum(x.rimasti)::int as rimasti into c
  from abbonamenti a2 join prodotti p2 on p2.id = a2.prodotto_id cross join lateral pak_conto(a2.id) x
  where a2.iscritto_id = io.id and p2.tipo = 'pak11' and not a2.sospeso and oggi between a2.dal and a2.al;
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
revoke execute on function area_pak() from public, anon;
grant execute on function area_pak() to authenticated;

-- Solo il server (chiave di servizio) registra i pagamenti con carta.
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function acquisto_online(uuid, metodo_pag, text, numeric) to service_role;
    grant execute on function evento_pagato_online(uuid, uuid, metodo_pag, text, numeric) to service_role;
    grant execute on function pak_pagato_online(uuid, metodo_pag, text, numeric) to service_role;
  end if;
end $$;
