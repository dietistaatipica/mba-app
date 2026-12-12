-- 96: notifiche personali sul telefono per chi gioca e promemoria early bird. Dopo il 95. Si puo' rilanciare.
-- Partono solo a chi ha attivato le notifiche nell'app (push_coda), mai due volte la stessa (avvisi_mandati).
-- 1) Tornei interni (partite pubblicate): "Preparati, tra poco giochi contro…" quando la tua partita e' tra le prossime,
--    e il risultato appena lo staff lo salva.
-- 2) Tornei FIPAV e AIBVC: la funzione cerca-mutiners manda al Mutiner la sua prossima gara (ora, campo, avversari) e l'ultimo risultato;
--    per i Mutiners seguiti da tutti (Davis e Bigarelli) "in campo ora" e risultato a chiunque abbia le notifiche.
-- 3) Early bird: 3 giorni prima della fine dell'offerta, a chi non ha ancora rinnovato.

create table if not exists avvisi_mandati (chiave text not null, utente uuid not null, mandato_il timestamptz not null default now(), primary key (chiave, utente));
alter table avvisi_mandati enable row level security;

-- Manda una notifica a una persona una volta sola per chiave.
create or replace function avvisa_una_volta(chi uuid, chiave_data text, titolo_dato text, testo_dato text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if chi is null or not exists (select 1 from push_iscrizioni where utente = chi) then return false; end if;
  insert into avvisi_mandati (chiave, utente) values (chiave_data, chi) on conflict do nothing;
  if not found then return false; end if;
  insert into push_coda (utente, titolo, testo) values (chi, left(titolo_dato, 100), left(testo_dato, 180));
  return true;
end $$;
revoke execute on function avvisa_una_volta(uuid, text, text, text) from public, anon, authenticated;

-- ======================================================= 1. TORNEI INTERNI
-- Chi gioca in una coppia: gli iscritti del torneo il cui "Cognome N." compare nel nome della coppia.
create or replace function giocatori_coppia(squadra uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct i.utente_id), '{}') from tornei_squadre s
  join iscrizioni_evento r on r.evento_id = s.evento_id and not r.ritirata
  join iscritti i on i.id = r.iscritto_id and i.utente_id is not null
  where s.id = squadra and (i.cognome || ' ' || left(i.nome, 1) || '.') = any (string_to_array(s.nome, ' / '));
$$;
revoke execute on function giocatori_coppia(uuid) from public, anon, authenticated;

-- Le prossime partite da giocare (nell'ordine dell'app: gironi giro per giro, poi il tabellone dal primo turno alla finale)
-- avvisano le due coppie. Si avvisano tante partite quanti sono i campi, per due giri.
create or replace function torneo_avvisa(evento uuid) returns int
language plpgsql security definer set search_path = public as $$
declare e eventi%rowtype; p record; n int := 0; quante int; chi uuid; contro text; dove text;
begin
  select * into e from eventi where id = evento;
  if e.id is null or not coalesce(e.partite_visibili, false) then return 0; end if;
  quante := greatest(1, coalesce(e.campi, 2)) * 2;
  for p in
    select x.*, a.nome as nome_a, b.nome as nome_b from tornei_partite x join tornei_squadre a on a.id = x.squadra_a join tornei_squadre b on b.id = x.squadra_b
    where x.evento_id = evento and x.punti_a is null and not x.passa_da_sola
    order by (x.fase = 'finale'), case when x.fase = 'girone' then x.turno else -x.turno end, (x.turno = 1 and x.posto = 1),
             case x.girone when 'Gold' then 1 when 'Silver' then 2 when 'Bronze' then 3 else 0 end, x.girone, x.posto
    limit quante loop
    dove := case when p.fase = 'girone' then 'girone ' || p.girone
                 else trim(both ' ' from p.girone || ' ' || case when p.turno = 1 and p.posto = 2 then 'finale 3° posto' else lower(nome_turno(p.turno)) end) end;
    foreach chi in array giocatori_coppia(p.squadra_a) loop
      if avvisa_una_volta(chi, 'interno:prossima:' || p.id, 'Preparati: tra poco giochi', format('%s: contro %s (%s).', e.nome, p.nome_b, dove)) then n := n + 1; end if;
    end loop;
    foreach chi in array giocatori_coppia(p.squadra_b) loop
      if avvisa_una_volta(chi, 'interno:prossima:' || p.id, 'Preparati: tra poco giochi', format('%s: contro %s (%s).', e.nome, p.nome_a, dove)) then n := n + 1; end if;
    end loop;
  end loop;
  return n;
end $$;
revoke execute on function torneo_avvisa(uuid) from public, anon, authenticated;

-- Quando lo staff salva un punteggio: risultato alle due coppie e avviso alle prossime partite.
create or replace function torneo_dopo_punteggio() returns trigger
language plpgsql security definer set search_path = public as $$
declare e eventi%rowtype; a text; b text; chi uuid;
begin
  if new.punti_a is null or new.punti_b is null or (old.punti_a is not distinct from new.punti_a and old.punti_b is not distinct from new.punti_b) then return null; end if;
  select * into e from eventi where id = new.evento_id;
  if e.id is null or not coalesce(e.partite_visibili, false) then return null; end if;
  select nome into a from tornei_squadre where id = new.squadra_a;
  select nome into b from tornei_squadre where id = new.squadra_b;
  foreach chi in array giocatori_coppia(new.squadra_a) loop
    perform avvisa_una_volta(chi, 'interno:risultato:' || new.id, case when new.punti_a > new.punti_b then 'Partita vinta! 🏐' else 'Partita finita' end,
      format('%s %s-%s contro %s · le prossime partite sono nell''app.', case when new.punti_a > new.punti_b then 'Vinta' else 'Persa' end, new.punti_a, new.punti_b, b));
  end loop;
  foreach chi in array giocatori_coppia(new.squadra_b) loop
    perform avvisa_una_volta(chi, 'interno:risultato:' || new.id, case when new.punti_b > new.punti_a then 'Partita vinta! 🏐' else 'Partita finita' end,
      format('%s %s-%s contro %s · le prossime partite sono nell''app.', case when new.punti_b > new.punti_a then 'Vinta' else 'Persa' end, new.punti_b, new.punti_a, a));
  end loop;
  perform torneo_avvisa(new.evento_id);
  return null;
exception when others then return null;   -- un avviso non riuscito non blocca mai il punteggio
end $$;
drop trigger if exists tornei_partite_avvisi on tornei_partite;
create trigger tornei_partite_avvisi after update of punti_a, punti_b on tornei_partite for each row execute function torneo_dopo_punteggio();

-- Quando le partite vengono pubblicate: avviso a chi gioca le prime.
create or replace function torneo_dopo_pubblicazione() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.tipo = 'torneo' and coalesce(new.partite_visibili, false) and not coalesce(old.partite_visibili, false) then perform torneo_avvisa(new.id); end if;
  return null;
exception when others then return null;
end $$;
drop trigger if exists eventi_partite_pubblicate on eventi;
create trigger eventi_partite_pubblicate after update of partite_visibili on eventi for each row execute function torneo_dopo_pubblicazione();

-- ======================================================= 2. TORNEI FIPAV E AIBVC
-- La chiama solo il server (cerca-mutiners): [{giocatori: [...], chiave, titolo, testo}]. Arriva solo agli iscritti
-- con abbonamento o Pak 11 in corso che hanno quel nome e cognome.
create or replace function mutiners_avvisa(avvisi jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; x jsonb; chi uuid; n int := 0;
begin
  for x in select * from jsonb_array_elements(coalesce(avvisi, '[]'::jsonb)) loop
    for chi in select distinct i.utente_id from iscritti i join abbonamenti ab on ab.iscritto_id = i.id
               where i.utente_id is not null and ab.dal <= oggi and ab.al >= oggi
                 and chiave_nome(i.nome || ' ' || i.cognome) in (select chiave_nome(g) from jsonb_array_elements_text(coalesce(x -> 'giocatori', '[]'::jsonb)) g) loop
      if avvisa_una_volta(chi, left(x ->> 'chiave', 200), x ->> 'titolo', x ->> 'testo') then n := n + 1; end if;
    end loop;
  end loop;
  return n;
end $$;
revoke execute on function mutiners_avvisa(jsonb) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then
  grant execute on function mutiners_avvisa(jsonb) to service_role;
end if; end $$;

-- Mutiners seguiti da tutti (dirette e risultati a chiunque abbia le notifiche attive): cognomi in testi.mutiners_seguiti,
-- separati da virgola; li cambia il responsabile dall'app.
insert into testi (chiave, valore) values ('mutiners_seguiti', 'Krumins, Bigarelli') on conflict (chiave) do nothing;
create or replace function mutiners_seguiti() returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(lower(trim(x))) filter (where trim(x) <> ''), '{}') from testi t, unnest(string_to_array(t.valore, ',')) x where t.chiave = 'mutiners_seguiti';
$$;
-- La chiama solo il server: [{chiave, titolo, testo}] a tutti quelli con le notifiche attive, una volta sola.
create or replace function avvisa_tutti(avvisi jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare x jsonb; chi uuid; n int := 0;
begin
  for x in select * from jsonb_array_elements(coalesce(avvisi, '[]'::jsonb)) loop
    for chi in select distinct utente from push_iscrizioni loop
      if avvisa_una_volta(chi, left(x ->> 'chiave', 200), x ->> 'titolo', x ->> 'testo') then n := n + 1; end if;
    end loop;
  end loop;
  return n;
end $$;
revoke execute on function mutiners_seguiti(), avvisa_tutti(jsonb) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then
  grant execute on function mutiners_seguiti(), avvisa_tutti(jsonb) to service_role;
end if; end $$;

-- ======================================================= 3. EARLY BIRD
-- Ogni mattina: se un'offerta early bird finisce entro 3 giorni, avviso a chi non ha ancora rinnovato.
create or replace function promemoria_early_bird() returns int
language plpgsql security definer set search_path = public as $$
declare r record; n int := 0; giorni int;
begin
  for r in select distinct on (v.iscritto_id) v.iscritto_id, v.promozione_id, v.offerta_fino_al, v.prezzo_listino, v.prezzo_early_bird, i.utente_id
           from rinnovi v join iscritti i on i.id = v.iscritto_id
           where v.promozione_id is not null and not v.gia_rinnovato and i.utente_id is not null
             and v.offerta_fino_al > now() and v.offerta_fino_al <= now() + interval '3 days 12 hours'
             and not exists (select 1 from abbonamenti n where n.iscritto_id = v.iscritto_id and n.blocco_id = '2026-27-2') loop
    giorni := greatest(1, ceil(extract(epoch from (r.offerta_fino_al - now())) / 86400)::int);
    if avvisa_una_volta(r.utente_id, 'early:' || r.promozione_id, '⏰ Early bird: ultimi giorni',
         format('Rinnovi a %s € invece di %s € fino al %s. Dall''app, in un''unica soluzione, usi anche il buono di 5 €: Corsi → Rinnova ora.',
                to_char(r.prezzo_early_bird, 'FM999990'), to_char(r.prezzo_listino, 'FM999990'), to_char(r.offerta_fino_al at time zone 'Europe/Rome', 'DD/MM'))) then n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke execute on function promemoria_early_bird() from public, anon, authenticated;
do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'mba-early-bird';
  perform cron.schedule('mba-early-bird', '35 8 * * *', 'select public.promemoria_early_bird()');
exception when others then raise notice 'Orologio early bird non attivato (%)', sqlerrm;
end $$;

select 'ok: avvisi tornei ed early bird pronti' as esito;
