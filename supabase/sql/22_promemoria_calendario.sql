-- App MBA - Promemoria automatici e calendario tornei FIPAV/AIBVC (dopo i file 1-21). Si puo' rieseguire.
-- Ogni mattina l'app guarda cosa scade e mette in coda le email. Ogni promemoria parte una volta sola.
-- Funziona solo con le email accese (Avvisi -> Email automatiche).

create table if not exists promemoria_inviati (
  tipo text not null, chiave text not null, inviato_il timestamptz not null default now(), primary key (tipo, chiave)
);
alter table promemoria_inviati enable row level security;
drop policy if exists promemoria_admin_legge on promemoria_inviati;
create policy promemoria_admin_legge on promemoria_inviati for select using (ruolo_corrente() = 'admin');

-- Un promemoria: se non e' gia' partito, lo segna e lo mette in coda. Funzione interna.
create or replace function promemoria_uno(tipo_dato text, chiave_data text, a_chi text, nome_chi text, oggetto text, testo text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if a_chi is null or trim(a_chi) = '' then return false; end if;
  insert into promemoria_inviati (tipo, chiave) values (tipo_dato, chiave_data) on conflict do nothing;
  if not found then return false; end if;
  perform accoda_email(a_chi, nome_chi, oggetto, testo, 'promemoria_' || tipo_dato);
  return true;
end $$;
revoke execute on function promemoria_uno(text, text, text, text, text, text) from public, anon, authenticated;

-- Il giro del mattino. Lo chiama l'orologio del database; il responsabile lo puo' far partire a mano con promemoria_adesso().
create or replace function manda_promemoria() returns int
language plpgsql security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; r record; n int := 0;
  g1 int := coalesce((select valore from impostazioni where chiave = 'promemoria_1_giorni'), 3)::int;
  g2 int := coalesce((select valore from impostazioni where chiave = 'promemoria_2_giorni'), 7)::int;
  attesa int := coalesce((select valore from impostazioni where chiave = 'giorni_sospensione_rata'), 7)::int;
begin
  if not email_attive() then return 0; end if;

  -- 1) rate: 7 e 3 giorni prima, e il giorno dopo la scadenza
  for r in select ra.id, ra.numero, ra.importo, ra.scade_il, (ra.scade_il - oggi) as mancano, i.email, i.nome, (select count(*) from rate t where t.abbonamento_id = a.id) as di
      from rate ra join abbonamenti a on a.id = ra.abbonamento_id join iscritti i on i.id = a.iscritto_id
      where a.a_rate and ra.stato <> 'pagata' and ra.riferimento_pagamento is null and ra.scade_il is not null and (ra.scade_il - oggi) in (7, 3, -1) loop
    if promemoria_uno('rata', r.id || ':' || r.mancano, r.email, r.nome,
        case when r.mancano < 0 then format('Rata %s di %s scaduta', r.numero, r.di) else format('Rata %s di %s: scade %s', r.numero, r.di, data_it(r.scade_il)) end,
        case when r.mancano < 0 then format(E'Ciao %s,\nla rata %s di %s del tuo corso (%s euro) è scaduta %s e non risulta pagata.\nPuoi pagarla dall''app, alla voce "Le tue rate", oppure in sede. Da %s l''abbonamento viene sospeso.\nSe hai già pagato, non tenere conto di questo messaggio.',
            r.nome, r.numero, r.di, replace(to_char(r.importo, 'FM999990.00'), '.', ','), data_it(r.scade_il), data_it(r.scade_il + attesa))
          else format(E'Ciao %s,\nti ricordiamo la rata %s di %s del tuo corso: %s euro, entro %s.\nPuoi pagarla dall''app, alla voce "Le tue rate", oppure in sede (contanti, POS, Satispay o bonifico).',
            r.nome, r.numero, r.di, replace(to_char(r.importo, 'FM999990.00'), '.', ','), data_it(r.scade_il)) end) then n := n + 1; end if;
  end loop;

  -- 2) certificato medico: 30 e 7 giorni prima, e il giorno dopo (solo chi ha un abbonamento in corso)
  for r in select c.id, c.scade_il, (c.scade_il - oggi) as mancano, i.email, i.nome
      from (select distinct on (iscritto_id) id, iscritto_id, scade_il from certificati order by iscritto_id, scade_il desc nulls last) c join iscritti i on i.id = c.iscritto_id
      where c.scade_il is not null and (c.scade_il - oggi) in (30, 7, -1)
        and exists (select 1 from abbonamenti a where a.iscritto_id = i.id and oggi between a.dal and a.al) loop
    if promemoria_uno('certificato', r.id || ':' || r.mancano, r.email, r.nome,
        case when r.mancano < 0 then 'Il tuo certificato medico è scaduto' else 'Il tuo certificato medico scade ' || data_it(r.scade_il) end,
        format(E'Ciao %s,\nil tuo certificato medico %s.\nSenza un certificato valido non puoi allenarti: quando hai quello nuovo, caricalo dall''app alla voce "Certificato medico" oppure portalo in sede.',
          r.nome, case when r.mancano < 0 then 'è scaduto ' || data_it(r.scade_il) else 'scade ' || data_it(r.scade_il) end)) then n := n + 1; end if;
  end loop;

  -- 3) quadrimestrale che finisce e non e' ancora rinnovato: 21 e 7 giorni prima
  for r in select a.id, a.al, (a.al - oggi) as mancano, i.email, i.nome
      from rinnovi v join abbonamenti a on a.id = v.abbonamento_attuale join iscritti i on i.id = v.iscritto_id
      where not v.gia_rinnovato and (a.al - oggi) in (21, 7) loop
    if promemoria_uno('rinnovo', r.id || ':' || r.mancano, r.email, r.nome, 'Il tuo corso finisce ' || data_it(r.al) || ': rinnova il posto',
        format(E'Ciao %s,\nil tuo quadrimestre finisce %s e non risulta ancora il rinnovo per il secondo.\nPer tenere il tuo posto rinnova dall''app (in un''unica soluzione o a rate), oppure passa in sede.', r.nome, data_it(r.al))) then n := n + 1; end if;
  end loop;

  -- 4) Pak 11: restano pochi ingressi (una volta), oppure scade tra 30 o 7 giorni con ingressi ancora da usare
  for r in select a.id, a.al, (a.al - oggi) as mancano, c.rimasti, i.email, i.nome
      from abbonamenti a join prodotti p on p.id = a.prodotto_id join iscritti i on i.id = a.iscritto_id cross join lateral pak_conto(a.id) c
      where p.tipo = 'pak11' and not a.sospeso and a.al >= oggi loop
    if r.rimasti between 1 and 2 and not exists (select 1 from abbonamenti b join prodotti q on q.id = b.prodotto_id where b.iscritto_id = (select iscritto_id from abbonamenti where id = r.id) and q.tipo = 'pak11' and b.id <> r.id and b.al >= oggi) then
      if promemoria_uno('pak_pochi', r.id::text, r.email, r.nome, case when r.rimasti = 1 then 'Ti resta 1 ingresso del Pak 11' else 'Ti restano 2 ingressi del Pak 11' end,
          format(E'Ciao %s,\ndel tuo Pak 11 %s, da usare entro %s.\nQuando vuoi puoi comprare il nuovo Pak 11 direttamente dall''app.', r.nome, case when r.rimasti = 1 then 'resta 1 ingresso' else 'restano 2 ingressi' end, data_it(r.al))) then n := n + 1; end if;
    end if;
    if r.mancano in (30, 7) and r.rimasti > 0 then
      if promemoria_uno('pak_scade', r.id || ':' || r.mancano, r.email, r.nome, 'Il tuo Pak 11 scade ' || data_it(r.al),
          format(E'Ciao %s,\nil tuo Pak 11 scade %s e hai ancora %s da usare.\nPrenota le lezioni dall''app: dopo la scadenza gli ingressi non usati si perdono.', r.nome, data_it(r.al), case when r.rimasti = 1 then '1 ingresso' else r.rimasti || ' ingressi' end)) then n := n + 1; end if;
    end if;
  end loop;

  -- 5) proposta senza risposta: dopo 3 e dopo 7 giorni (i giorni stanno nelle impostazioni)
  for r in select p.id, p.promemoria_inviati, (oggi - (p.inviata_il at time zone 'Europe/Rome')::date) as passati, i.email, i.nome
      from proposte p join iscritti i on i.id = p.iscritto_id where p.stato = 'proposta_inviata' and p.inviata_il is not null loop
    if (r.passati >= g2 and r.promemoria_inviati < 2) or (r.passati >= g1 and r.promemoria_inviati < 1) then
      if promemoria_uno('proposta', r.id || ':' || (case when r.passati >= g2 then 2 else 1 end), r.email, r.nome, 'La tua proposta per i corsi ti aspetta',
          format(E'Ciao %s,\nla proposta che ti abbiamo preparato dopo la prova è ancora lì: la trovi nell''app, con il gruppo, i giorni e il prezzo.\nSe vuoi cambiare qualcosa, tocca "Ne parliamo" e ti contattiamo noi.', r.nome)) then n := n + 1; end if;
      update proposte set promemoria_inviati = case when r.passati >= g2 then 2 else 1 end where id = r.id;
    end if;
  end loop;

  -- 6) prova gratuita domani
  for r in select p.id, l.giorno, to_char(g.inizia, 'HH24:MI') as ora, concat_ws(', ', ca.nome, s.nome) as dove, i.email, i.nome
      from proposte p join lezioni l on l.id = p.prova_lezione_id join gruppi g on g.id = l.gruppo_id left join campi ca on ca.id = g.campo_id join sedi s on s.id = g.sede_id join iscritti i on i.id = p.iscritto_id
      where p.stato = 'prova_fissata' and l.giorno = oggi + 1 and l.stato is distinct from 'annullata' loop
    if promemoria_uno('prova_domani', r.id || ':' || r.giorno, r.email, r.nome, 'Domani la tua prova gratuita alle ' || r.ora,
        format(E'Ciao %s,\nti aspettiamo domani, %s, alle %s: %s.\nPorta abbigliamento sportivo e una borraccia. Se non puoi venire, scrivi alla segreteria.', r.nome, data_it(r.giorno), r.ora, r.dove)) then n := n + 1; end if;
  end loop;

  -- 7) torneo o camp domani: a chi e' iscritto (non in lista d'attesa)
  for r in select q.id, e.nome as evento, (e.inizia at time zone 'Europe/Rome') as quando, q.pagata, i.email, i.nome
      from iscrizioni_evento q join eventi e on e.id = q.evento_id join iscritti i on i.id = q.iscritto_id
      where not q.ritirata and not q.in_lista_attesa and not e.annullato and (e.inizia at time zone 'Europe/Rome')::date = oggi + 1 loop
    if promemoria_uno('evento_domani', r.id::text, r.email, r.nome, 'Domani: ' || r.evento,
        format(E'Ciao %s,\ndomani c''è %s: si comincia alle %s.%s', r.nome, r.evento, to_char(r.quando, 'HH24:MI'),
          case when r.pagata then '' else E'\nLa quota non risulta ancora pagata: puoi farlo dall''app oppure in sede prima di iniziare.' end)) then n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke execute on function manda_promemoria() from public, anon, authenticated;

-- ------------------------------------------------------------------ il responsabile
create or replace function promemoria_adesso() returns int
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if not email_attive() then raise exception 'Le email sono spente: accendile, poi riprova'; end if;
  return manda_promemoria();
end $$;
revoke execute on function promemoria_adesso() from public, anon;
grant execute on function promemoria_adesso() to authenticated;

create or replace function promemoria_stato() returns jsonb
language plpgsql security definer set search_path = public as $$
declare programmato boolean := false;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  begin execute 'select exists (select 1 from cron.job where jobname = ''mba-promemoria'' and active)' into programmato; exception when others then programmato := false; end;
  return jsonb_build_object('programmato', programmato,
    'ultimi_7_giorni', (select count(*) from promemoria_inviati where inviato_il > now() - interval '7 days'),
    'per_tipo', coalesce((select jsonb_object_agg(tipo, quanti) from (select tipo, count(*) as quanti from promemoria_inviati where inviato_il > now() - interval '7 days' group by tipo) x), '{}'::jsonb));
end $$;
revoke execute on function promemoria_stato() from public, anon;
grant execute on function promemoria_stato() to authenticated;

-- Si libera un posto in un torneo o camp con la lista d'attesa: avviso al responsabile (che lo riceve anche via email).
create or replace function avviso_posto_liberato() returns trigger
language plpgsql security definer set search_path = public as $$
declare e eventi%rowtype; primo text; quanti int;
begin
  if not (new.ritirata and not old.ritirata and not old.in_lista_attesa) then return null; end if;
  select count(*), (array_agg(coalesce(i.nome || ' ' || i.cognome, q.nome_esterno) order by q.creata_il))[1] into quanti, primo
    from iscrizioni_evento q left join iscritti i on i.id = q.iscritto_id where q.evento_id = new.evento_id and q.in_lista_attesa and not q.ritirata;
  if quanti = 0 then return null; end if;
  select * into e from eventi where id = new.evento_id;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Posto liberato: ' || e.nome,
    format('Si è liberato un posto in %s. In lista d''attesa %s: la prima è %s.', e.nome, case when quanti = 1 then 'c''è 1 iscrizione' else 'ci sono ' || quanti || ' iscrizioni' end, coalesce(primo, 'senza nome')));
  return null;
end $$;
revoke execute on function avviso_posto_liberato() from public, anon, authenticated;
drop trigger if exists posto_liberato on iscrizioni_evento;
create trigger posto_liberato after update of ritirata on iscrizioni_evento for each row execute function avviso_posto_liberato();

-- L'orologio: ogni mattina alle 8:00 UTC (le 9 d'inverno, le 10 d'estate in Italia).
do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'mba-promemoria';
  perform cron.schedule('mba-promemoria', '0 8 * * *', 'select public.manda_promemoria()');
exception when others then raise notice 'Orologio non attivato (%): i promemoria partono solo a mano dal tasto nell''app.', sqlerrm;
end $$;

-- ====================================================================================================
-- CALENDARIO DEI TORNEI FIPAV E AIBVC
-- Una funzione ("leggi-calendari") legge ogni giorno i calendari pubblici dei due enti e li salva qui.
-- Si salvano solo i dati del torneo: niente nomi, email o telefoni di organizzatori e delegati.

create table if not exists tornei_esterni (
  ente text not null check (ente in ('fipav', 'aibvc')), codice text not null, nome text not null, tipologia text, genere text,
  regione text, provincia text, citta text, sede text, dal date not null, al date, scadenza_iscrizioni timestamptz,
  quota numeric(8,2), montepremi numeric(10,2), coppie_iscritte int, coppie_max int, stato text, al_coperto boolean, link text,
  visto_il timestamptz not null default now(), primary key (ente, codice)
);
create index if not exists tornei_esterni_per_data on tornei_esterni (dal);
alter table tornei_esterni enable row level security;
drop policy if exists tornei_esterni_leggi on tornei_esterni;
create policy tornei_esterni_leggi on tornei_esterni for select using (auth.uid() is not null);
grant select on tornei_esterni to authenticated;

create table if not exists letture_calendario (ente text primary key, letto_il timestamptz, quanti int, errore text, provato_il timestamptz);
alter table letture_calendario enable row level security;
drop policy if exists letture_calendario_leggi on letture_calendario;
create policy letture_calendario_leggi on letture_calendario for select using (auth.uid() is not null);
grant select on letture_calendario to authenticated;

-- Salva la lettura di un ente. La chiama solo il server.
create or replace function calendario_salva(ente_dato text, righe jsonb, problema text default null) returns int
language plpgsql security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; n int := 0;
begin
  if ente_dato not in ('fipav', 'aibvc') then raise exception 'Ente sconosciuto'; end if;
  if problema is not null or righe is null or jsonb_typeof(righe) <> 'array' or jsonb_array_length(righe) = 0 then
    insert into letture_calendario (ente, errore, provato_il) values (ente_dato, coalesce(problema, 'Nessun torneo letto'), now())
    on conflict (ente) do update set errore = excluded.errore, provato_il = now();
    return 0;   -- lettura non riuscita: restano i tornei letti l'ultima volta
  end if;
  insert into tornei_esterni (ente, codice, nome, tipologia, genere, regione, provincia, citta, sede, dal, al, scadenza_iscrizioni, quota, montepremi, coppie_iscritte, coppie_max, stato, al_coperto, link, visto_il)
  select ente_dato, x.codice, left(x.nome, 160), left(x.tipologia, 120), x.genere, left(x.regione, 60), left(x.provincia, 60), left(x.citta, 80), left(x.sede, 120), x.dal, coalesce(x.al, x.dal),
         x.scadenza_iscrizioni, x.quota, x.montepremi, x.coppie_iscritte, x.coppie_max, left(x.stato, 40), x.al_coperto, left(x.link, 300), now()
  from jsonb_to_recordset(righe) as x(codice text, nome text, tipologia text, genere text, regione text, provincia text, citta text, sede text, dal date, al date, scadenza_iscrizioni timestamptz,
       quota numeric, montepremi numeric, coppie_iscritte int, coppie_max int, stato text, al_coperto boolean, link text)
  where x.codice is not null and x.nome is not null and x.dal is not null
  on conflict (ente, codice) do update set nome = excluded.nome, tipologia = excluded.tipologia, genere = excluded.genere, regione = excluded.regione, provincia = excluded.provincia, citta = excluded.citta,
    sede = excluded.sede, dal = excluded.dal, al = excluded.al, scadenza_iscrizioni = excluded.scadenza_iscrizioni, quota = excluded.quota, montepremi = excluded.montepremi,
    coppie_iscritte = excluded.coppie_iscritte, coppie_max = excluded.coppie_max, stato = excluded.stato, al_coperto = excluded.al_coperto, link = excluded.link, visto_il = now();
  get diagnostics n = row_count;
  -- i tornei futuri che l'ente non pubblica piu' si tolgono; quelli passati si tengono un mese
  delete from tornei_esterni t where t.ente = ente_dato and t.dal >= oggi and t.visto_il < now() - interval '5 minutes';
  delete from tornei_esterni t where coalesce(t.al, t.dal) < oggi - 30;
  insert into letture_calendario (ente, letto_il, quanti, errore, provato_il) values (ente_dato, now(), n, null, now())
  on conflict (ente) do update set letto_il = now(), quanti = excluded.quanti, errore = null, provato_il = now();
  return n;
end $$;
revoke execute on function calendario_salva(text, jsonb, text) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then grant execute on function calendario_salva(text, jsonb, text) to service_role; grant select on letture_calendario, tornei_esterni to service_role; end if; end $$;

-- Il calendario per l'app: i tornei da oggi in poi, e quando e' stato letto l'ultima volta.
create or replace function calendario_tornei() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  return jsonb_build_object(
    'tornei', coalesce((select jsonb_agg(to_jsonb(t) - 'visto_il' order by t.dal, t.regione, t.citta, t.nome, t.genere) from tornei_esterni t where coalesce(t.al, t.dal) >= oggi), '[]'::jsonb),
    'letture', coalesce((select jsonb_object_agg(l.ente, jsonb_build_object('letto_il', l.letto_il, 'quanti', l.quanti, 'errore', l.errore)) from letture_calendario l), '{}'::jsonb));
end $$;
revoke execute on function calendario_tornei() from public, anon;
grant execute on function calendario_tornei() to authenticated;

-- L'orologio del calendario: ogni giorno alle 5:15 UTC sveglia la funzione "leggi-calendari".
create or replace function sveglia_calendari() returns void
language plpgsql security definer set search_path = public as $$
declare indirizzo text := (select replace(valore, 'manda-email', 'leggi-calendari') from testi where chiave = 'email_funzione_url');
begin
  if to_regnamespace('net') is null or indirizzo is null then return; end if;
  perform net.http_post(url := indirizzo, headers := '{"Content-Type": "application/json"}'::jsonb, body := '{}'::jsonb);
exception when others then null;
end $$;
revoke execute on function sveglia_calendari() from public, anon, authenticated;
do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'mba-calendari';
  perform cron.schedule('mba-calendari', '15 5 * * *', 'select public.sveglia_calendari()');
exception when others then raise notice 'Orologio del calendario non attivato (%): si aggiorna solo dal tasto nell''app.', sqlerrm;
end $$;
