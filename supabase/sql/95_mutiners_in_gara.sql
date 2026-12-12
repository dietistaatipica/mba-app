-- 95: "Mutiners in gara". Ogni 15 minuti la funzione cerca-mutiners legge le liste d'ingresso dei tornei FIPAV e AIBVC
-- dei prossimi 14 giorni; quando un utente apre l'app, nostri_giocatori() dice quali sono di MBA (stessa regola dei colori azzurri).
-- L'app mostra in cima a Tornei chi gioca, dove e quando, piu' gli iscritti che la scuola ha iscritto (richieste_tornei).
-- Si salvano solo nomi come li pubblicano gli enti. Dopo il 94. Si puo' rilanciare.

create table if not exists tornei_liste (
  ente text not null, codice text not null, coppia text not null, giocatori text[] not null,
  visto_il timestamptz not null default now(), primary key (ente, codice, coppia));
alter table tornei_liste enable row level security;
create table if not exists letture_mutiners (ente text not null, codice text not null, letto_il timestamptz not null default now(), coppie int, errore text, primary key (ente, codice));
alter table letture_mutiners enable row level security;

-- La chiama solo il server: salva la lista d'ingresso di un torneo (solo nomi, come li pubblica l'ente).
create or replace function mutiners_salva(ente_dato text, codice_dato text, lista jsonb, problema text default null) returns int
language plpgsql security definer set search_path = public as $$
declare n int := 0; c jsonb;
begin
  insert into letture_mutiners (ente, codice, letto_il, coppie, errore) values (ente_dato, codice_dato, now(), jsonb_array_length(coalesce(lista, '[]'::jsonb)), problema)
    on conflict (ente, codice) do update set letto_il = excluded.letto_il, coppie = excluded.coppie, errore = excluded.errore;
  if problema is not null then return 0; end if;
  delete from tornei_liste where ente = ente_dato and codice = codice_dato;
  for c in select * from jsonb_array_elements(coalesce(lista, '[]'::jsonb)) loop
    if jsonb_array_length(coalesce(c -> 'giocatori', '[]'::jsonb)) = 0 then continue; end if;
    insert into tornei_liste (ente, codice, coppia, giocatori)
      values (ente_dato, codice_dato, left(coalesce(nullif(c ->> 'coppia', ''), array_to_string(array(select jsonb_array_elements_text(c -> 'giocatori')), ' / ')), 200),
              array(select left(x, 120) from jsonb_array_elements_text(c -> 'giocatori') x limit 4))
      on conflict (ente, codice, coppia) do update set giocatori = excluded.giocatori, visto_il = now();
    n := n + 1;
  end loop;
  delete from tornei_liste l using tornei_esterni t where t.ente = l.ente and t.codice = l.codice and coalesce(t.al, t.dal) < (now() at time zone 'Europe/Rome')::date - 2;
  return n;
end $$;

-- La chiama solo il server: quali tornei leggere adesso (prima quelli di oggi e domani, poi i meno letti di recente).
create or replace function mutiners_da_leggere(quanti int default 40) returns table (ente text, codice text)
language sql stable security definer set search_path = public as $$
  select t.ente, t.codice from tornei_esterni t left join letture_mutiners l on l.ente = t.ente and l.codice = t.codice
  where coalesce(t.al, t.dal) >= (now() at time zone 'Europe/Rome')::date and t.dal <= (now() at time zone 'Europe/Rome')::date + 14
    and (l.letto_il is null or l.letto_il < now() - case when t.dal <= (now() at time zone 'Europe/Rome')::date + 1 then interval '12 minutes' else interval '3 hours' end)
  order by (t.dal <= (now() at time zone 'Europe/Rome')::date + 1) desc, l.letto_il nulls first, t.dal
  limit greatest(1, least(quanti, 80));
$$;
revoke execute on function mutiners_salva(text, text, jsonb, text), mutiners_da_leggere(int) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then
  grant execute on function mutiners_salva(text, text, jsonb, text), mutiners_da_leggere(int) to service_role;
end if; end $$;

-- Per l'app: i tornei di oggi e dei prossimi 14 giorni con dentro Mutiners (dalle liste d'ingresso o iscritti dalla scuola).
create or replace function mutiners_in_gara() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; noi text[];
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  -- quali nomi delle liste sono di MBA: la stessa regola dei colori azzurri, a pezzi da 500 nomi
  with nomi as (select distinct unnest(l.giocatori) n from tornei_liste l join tornei_esterni t on t.ente = l.ente and t.codice = l.codice
                where coalesce(t.al, t.dal) >= oggi and t.dal <= oggi + 14),
       pezzi as (select n, (row_number() over (order by n) - 1) / 500 as p from nomi)
  select coalesce(array_agg(x), '{}') into noi from (select unnest(nostri_giocatori(array_agg(n))) x from pezzi group by p) s;
  return jsonb_build_object(
    'tornei', coalesce((select jsonb_agg(x order by x ->> 'dal', x ->> 'nome') from (
      select jsonb_build_object('ente', t.ente, 'codice', t.codice, 'nome', t.nome, 'genere', t.genere, 'tipologia', t.tipologia, 'dal', t.dal, 'al', t.al,
          'citta', t.citta, 'provincia', t.provincia, 'regione', t.regione, 'sede', t.sede, 'link', t.link,
          'coppie', coalesce((select jsonb_agg(jsonb_build_object('coppia', l.coppia, 'giocatori', l.giocatori, 'nostri', array(select g from unnest(l.giocatori) g where g = any(noi))) order by l.coppia)
                              from tornei_liste l where l.ente = t.ente and l.codice = t.codice and l.giocatori && noi), '[]'::jsonb),
          'dalla_scuola', coalesce((select jsonb_agg(jsonb_build_object('nome', i.nome || ' ' || i.cognome, 'compagno', r.compagno) order by i.cognome)
                                    from richieste_tornei r join iscritti i on i.id = r.iscritto_id where r.ente = t.ente and r.codice = t.codice and r.stato = 'iscritta'), '[]'::jsonb)) x
      from tornei_esterni t
      where coalesce(t.al, t.dal) >= oggi and t.dal <= oggi + 14
        and (exists (select 1 from tornei_liste l where l.ente = t.ente and l.codice = t.codice and l.giocatori && noi)
             or exists (select 1 from richieste_tornei r where r.ente = t.ente and r.codice = t.codice and r.stato = 'iscritta'))) s), '[]'::jsonb),
    'controllati', (select count(*) from letture_mutiners l join tornei_esterni t on t.ente = l.ente and t.codice = l.codice where coalesce(t.al, t.dal) >= oggi and t.dal <= oggi + 14),
    'da_controllare', (select count(*) from tornei_esterni t where coalesce(t.al, t.dal) >= oggi and t.dal <= oggi + 14),
    'letto_il', (select max(letto_il) from letture_mutiners));
end $$;
revoke execute on function mutiners_in_gara() from public, anon;
grant execute on function mutiners_in_gara() to authenticated;

-- La sveglia: ogni 15 minuti, come i risultati.
create or replace function sveglia_mutiners() returns void
language plpgsql security definer set search_path = public as $$
declare indirizzo text := (select replace(valore, 'manda-email', 'cerca-mutiners') from testi where chiave = 'email_funzione_url');
begin
  if to_regnamespace('net') is null or indirizzo is null then return; end if;
  perform net.http_post(url := indirizzo, headers := '{"Content-Type": "application/json"}'::jsonb, body := '{}'::jsonb, timeout_milliseconds := 120000);
exception when others then null;
end $$;
revoke execute on function sveglia_mutiners() from public, anon, authenticated;
do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'mba-mutiners';
  perform cron.schedule('mba-mutiners', '7,22,37,52 * * * *', 'select public.sveglia_mutiners()');
exception when others then raise notice 'Orologio dei Mutiners non attivato (%)', sqlerrm;
end $$;

select 'ok: Mutiners in gara pronti' as esito;
