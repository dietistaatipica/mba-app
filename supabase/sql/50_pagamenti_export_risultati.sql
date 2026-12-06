-- 50: sezione Pagamenti (ricevuti, da incassare, rate) con export per i fogli; export di anagrafica e abbonamenti;
--     "Giocati: risultati" del calendario presi dai tornei letti; orologio dei risultati che aspetta la funzione. Dopo il 49. Si puo' rilanciare.

-- =========== 1. COME SI CHIAMA UN ABBONAMENTO (uguale a quello degli incassi per la commercialista)
create or replace function descrivi_abbonamento(ab abbonamenti) returns text
language sql stable security definer set search_path = public as $$
  select case when p.tipo = 'pak11' then 'Pak 11'
              else case p.formula::text when 'my6' then 'My6' when 'super8' then 'Super8' else initcap(coalesce(p.formula::text, p.id)) end
                   || case p.frequenza when 1 then ' · 1 volta a settimana' when 2 then ' · 2 volte a settimana' else '' end
                   || coalesce(' · ' || p.durata::text, '') end
         || ' · ' || to_char(ab.dal, 'DD/MM/YYYY') || '-' || to_char(ab.al, 'DD/MM/YYYY')
  from prodotti p where p.id = ab.prodotto_id
$$;
revoke execute on function descrivi_abbonamento(abbonamenti) from public, anon, authenticated;

-- =========== 2. PAGAMENTI: ricevuti nel periodo (rimborsi in negativo) e tutto quello ancora da incassare
create or replace function pagamenti_quadro(dal_dato date, al_dato date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare da timestamptz; a timestamptz; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if dal_dato is null or al_dato is null or al_dato < dal_dato then raise exception 'Scegli un periodo valido'; end if;
  da := dal_dato::timestamp at time zone 'Europe/Rome';
  a := (al_dato + 1)::timestamp at time zone 'Europe/Rome';
  return jsonb_build_object(
    'ricevuti', coalesce((select jsonb_agg(to_jsonb(x) order by x.quando desc, x.cognome, x.nome) from (
      select r.pagata_il as quando, 'Corso' as tipo,
             descrivi_abbonamento(ab) || case when (select count(*) from rate z where z.abbonamento_id = ab.id) > 1 then ' · rata ' || r.numero || ' di ' || (select count(*) from rate z where z.abbonamento_id = ab.id) else '' end as descrizione,
             ab.sede_id as sede, r.importo, r.metodo::text as metodo, i.id as iscritto_id, i.cognome, i.nome, i.email, i.cellulare
      from rate r join abbonamenti ab on ab.id = r.abbonamento_id join iscritti i on i.id = ab.iscritto_id
      where r.stato = 'pagata' and r.pagata_il >= da and r.pagata_il < a
      union all
      select pr.acquistata_il, 'Quota associativa', 'Tessera associativa', pr.sede_id, pr.tessera, pr.metodo::text, i.id, i.cognome, i.nome, i.email, i.cellulare
      from proposte pr join iscritti i on i.id = pr.iscritto_id
      where pr.stato = 'acquistata' and coalesce(pr.tessera, 0) > 0 and pr.acquistata_il >= da and pr.acquistata_il < a
      union all
      select ie.pagata_il, initcap(e.tipo::text), e.nome || ' · ' || to_char(e.inizia at time zone 'Europe/Rome', 'DD/MM/YYYY'), e.sede_id, e.quota, ie.metodo::text,
             i.id, coalesce(i.cognome, ie.nome_esterno), i.nome, i.email, coalesce(i.cellulare, ie.cellulare_esterno)
      from iscrizioni_evento ie join eventi e on e.id = ie.evento_id left join iscritti i on i.id = ie.iscritto_id
      where ie.pagata and coalesce(e.quota, 0) > 0 and ie.pagata_il >= da and ie.pagata_il < a
      union all
      select coalesce(f.gestita_il, f.creata_il), 'Tesseramento FIPAV', 'Tesseramento FIPAV ' || f.stagione, i.sede_id, f.importo, f.metodo::text, i.id, i.cognome, i.nome, i.email, i.cellulare
      from richieste_fipav f join iscritti i on i.id = f.iscritto_id
      where (f.pagata or f.stato = 'confermata') and coalesce(f.gestita_il, f.creata_il) >= da and coalesce(f.gestita_il, f.creata_il) < a
      union all
      select rb.fatto_il, 'Rimborso', 'Rimborso ' || rb.tipo || coalesce(' · ' || rb.motivo, ''), i.sede_id, -rb.importo, 'rimborso', i.id, coalesce(i.cognome, rb.chi), i.nome, i.email, i.cellulare
      from rimborsi rb left join iscritti i on i.id = rb.iscritto_id
      where rb.fatto_il >= da and rb.fatto_il < a) x), '[]'::jsonb),
    'da_incassare', coalesce((select jsonb_agg(to_jsonb(y) order by y.scadenza nulls first, y.cognome, y.nome) from (
      select r.scade_il as scadenza, 'Corso' as tipo,
             descrivi_abbonamento(ab) || ' · rata ' || r.numero || ' di ' || (select count(*) from rate z where z.abbonamento_id = ab.id) as descrizione,
             ab.sede_id as sede, r.importo,
             case when r.stato = 'scaduta' or r.scade_il < oggi then 'scaduta' when r.riferimento_pagamento is not null then 'in_riscossione' else 'prevista' end as stato,
             case when r.scade_il < oggi then oggi - r.scade_il else 0 end as giorni_ritardo, ab.sospeso,
             i.id as iscritto_id, i.cognome, i.nome, i.email, i.cellulare, r.id as rata_id
      from rate r join abbonamenti ab on ab.id = r.abbonamento_id join iscritti i on i.id = ab.iscritto_id
      where r.stato <> 'pagata'
      union all
      select (e.inizia at time zone 'Europe/Rome')::date, initcap(e.tipo::text), e.nome || ' · ' || to_char(e.inizia at time zone 'Europe/Rome', 'DD/MM/YYYY'), e.sede_id, e.quota,
             case when ie.ricevuta_path is not null then 'in_riscossione' when e.inizia < now() then 'scaduta' else 'prevista' end,
             case when e.inizia < now() then oggi - (e.inizia at time zone 'Europe/Rome')::date else 0 end, false,
             i.id, coalesce(i.cognome, ie.nome_esterno), i.nome, i.email, coalesce(i.cellulare, ie.cellulare_esterno), null::uuid
      from iscrizioni_evento ie join eventi e on e.id = ie.evento_id left join iscritti i on i.id = ie.iscritto_id
      where not ie.pagata and not ie.ritirata and not ie.in_lista_attesa and coalesce(e.quota, 0) > 0 and not e.annullato and e.inizia >= now() - interval '60 days'
      union all
      select f.creata_il::date, 'Tesseramento FIPAV', 'Tesseramento FIPAV ' || f.stagione, i.sede_id, f.importo,
             case when f.ricevuta_path is not null or f.riferimento_pagamento is not null then 'in_riscossione' else 'prevista' end, 0, false,
             i.id, i.cognome, i.nome, i.email, i.cellulare, null::uuid
      from richieste_fipav f join iscritti i on i.id = f.iscritto_id
      where f.stato = 'in_attesa' and not f.pagata) y), '[]'::jsonb),
    'abbonamenti_senza_pagamenti', (select count(*) from abbonamenti ab where ab.al >= oggi and not exists (select 1 from rate r where r.abbonamento_id = ab.id)));
end $$;
revoke execute on function pagamenti_quadro(date, date) from public, anon;
grant execute on function pagamenti_quadro(date, date) to authenticated;

-- =========== 3. EXPORT: anagrafica di tutti gli iscritti e tutti gli abbonamenti
create or replace function export_anagrafica() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'cognome', i.cognome, 'nome', i.nome, 'sesso', i.sesso, 'nato_il', i.nato_il, 'luogo_nascita', i.luogo_nascita, 'codice_fiscale', i.codice_fiscale,
      'email', i.email, 'cellulare', i.cellulare, 'indirizzo', concat_ws(' ', i.via, i.civico), 'cap', i.cap, 'comune', i.comune, 'provincia', i.provincia,
      'sede', s.nome, 'livello', i.livello, 'attivo', i.attivo,
      'gruppi', (select string_agg(nome_gruppo(gi.gruppo_id, true), ' | ') from gruppi_iscritti gi where gi.iscritto_id = i.id and not gi.bozza),
      'abbonamento_fino_al', (select max(ab.al) from abbonamenti ab where ab.iscritto_id = i.id),
      'certificato', (select c.tipo::text from certificati c where c.iscritto_id = i.id order by c.scade_il desc nulls last limit 1),
      'certificato_scade_il', (select max(c.scade_il) from certificati c where c.iscritto_id = i.id),
      'tessera_asi', i.tessera_asi_numero, 'tessera_asi_stagione', i.tessera_asi_stagione, 'tessera_scade_il', i.tessera_scade_il,
      'fipav_matricola', i.fipav_matricola, 'fipav_scade_il', i.fipav_scade_il,
      'genitore', i.genitore_nome, 'genitore_cellulare', i.genitore_cellulare, 'genitore_email', i.genitore_email,
      'taglia', i.taglia, 'club_series', i.club_series, 'prima_iscrizione_il', i.prima_iscrizione_il, 'entrato_in_app', i.utente_id is not null,
      'nota', i.nota, 'creato_il', i.creato_il) order by i.cognome, i.nome)
    from iscritti i left join sedi s on s.id = i.sede_id), '[]'::jsonb);
end $$;
revoke execute on function export_anagrafica() from public, anon;
grant execute on function export_anagrafica() to authenticated;

create or replace function export_abbonamenti() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'cognome', i.cognome, 'nome', i.nome, 'email', i.email, 'cellulare', i.cellulare, 'sede', s.nome,
      'abbonamento', descrivi_abbonamento(ab), 'prodotto', ab.prodotto_id, 'dal', ab.dal, 'al', ab.al, 'lezioni', ab.lezioni_totali,
      'prezzo', ab.prezzo, 'a_rate', ab.a_rate, 'rate', (select count(*) from rate r where r.abbonamento_id = ab.id),
      'rate_pagate', (select count(*) from rate r where r.abbonamento_id = ab.id and r.stato = 'pagata'),
      'pagato', (select coalesce(sum(r.importo), 0) from rate r where r.abbonamento_id = ab.id and r.stato = 'pagata'),
      'da_pagare', (select coalesce(sum(r.importo), 0) from rate r where r.abbonamento_id = ab.id and r.stato <> 'pagata'),
      'prossima_scadenza', (select min(r.scade_il) from rate r where r.abbonamento_id = ab.id and r.stato <> 'pagata'),
      'metodo', ab.metodo, 'stato', case when ab.sospeso then 'sospeso' when ab.al < oggi then 'scaduto' when ab.dal > oggi then 'futuro' else 'attivo' end,
      'origine', case when ab.origine is not null then 'APPpalestre' else 'app' end, 'creato_il', ab.creato_il) order by i.cognome, i.nome, ab.dal desc)
    from abbonamenti ab join iscritti i on i.id = ab.iscritto_id left join sedi s on s.id = ab.sede_id), '[]'::jsonb);
end $$;
revoke execute on function export_abbonamenti() from public, anon;
grant execute on function export_abbonamenti() to authenticated;

-- =========== 4. CALENDARIO "GIOCATI": i tornei degli ultimi 60 giorni li prende da quelli letti per i risultati
-- (il calendario dei tornei in programma toglie quelli passati, quindi la lista "Giocati" restava vuota)
create or replace function calendario_tornei() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  return jsonb_build_object(
    'tornei', coalesce((select jsonb_agg(to_jsonb(t) - 'visto_il' order by t.dal, t.regione, t.citta, t.nome, t.genere) from tornei_esterni t where coalesce(t.al, t.dal) >= oggi), '[]'::jsonb),
    'passati', coalesce((select jsonb_agg(x order by x->>'dal' desc, x->>'regione', x->>'citta', x->>'nome') from (
        select coalesce(to_jsonb(t) - 'visto_il', '{}'::jsonb) || jsonb_strip_nulls(jsonb_build_object('ente', g.ente, 'codice', g.codice, 'nome', coalesce(t.nome, g.nome), 'tipologia', coalesce(t.tipologia, g.tipologia),
                 'livello', g.livello, 'genere', coalesce(t.genere, g.genere), 'regione', coalesce(t.regione, g.regione), 'citta', coalesce(t.citta, g.citta),
                 'dal', g.dal, 'al', g.al, 'link', coalesce(t.link, g.link))) || jsonb_build_object('ha_risultati', g.risultati_il is not null) x
        from tornei_giocati g left join tornei_esterni t on t.ente = g.ente and t.codice = g.codice
        where coalesce(g.al, g.dal) < oggi and g.dal >= oggi - 60) s), '[]'::jsonb),
    'letture', coalesce((select jsonb_object_agg(l.ente, jsonb_build_object('letto_il', l.letto_il, 'quanti', l.quanti, 'errore', l.errore)) from letture_calendario l), '{}'::jsonb),
    'risultati', coalesce((select jsonb_object_agg(l.ente, jsonb_build_object('letto_il', l.letto_il, 'errore', l.errore)) from letture_risultati l), '{}'::jsonb));
end $$;

-- =========== 5. OROLOGIO DEI RISULTATI: aspetta la funzione fino a 2 minuti (prima si arrendeva dopo 5 secondi)
create or replace function sveglia_risultati() returns void
language plpgsql security definer set search_path = public as $$
declare indirizzo text := (select replace(valore, 'manda-email', 'leggi-risultati') from testi where chiave = 'email_funzione_url');
begin
  if to_regnamespace('net') is null or indirizzo is null then return; end if;
  perform net.http_post(url := indirizzo, body := '{}'::jsonb, headers := '{"Content-Type": "application/json"}'::jsonb, timeout_milliseconds := 120000);
exception when others then null;
end $$;
revoke execute on function sveglia_risultati() from public, anon, authenticated;
do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'mba-risultati';
  perform cron.schedule('mba-risultati', '*/15 * * * *', 'select public.sveglia_risultati()');
exception when others then raise notice 'Orologio dei risultati non attivato (%)', sqlerrm;
end $$;

select 'ok: pagamenti, export e risultati pronti' as esito,
  (select count(*) from cron.job where jobname = 'mba-risultati') as orologio_risultati,
  (select count(*) from tornei_giocati where risultati_il is not null) as tornei_con_risultati,
  (select testo from (select left(coalesce(valore, ''), 60) as testo from testi where chiave = 'email_funzione_url') z) as indirizzo_funzioni;
