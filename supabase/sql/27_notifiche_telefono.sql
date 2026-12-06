-- App MBA - Notifiche sul telefono (dopo i file 1-26). Si puo' rieseguire.
-- Chi attiva le notifiche su un telefono riceve li' gli stessi avvisi che partono via email. L'email resta per tutti.

create table if not exists push_chiavi (id int primary key check (id = 1), pubblica text not null, privata jsonb not null, creata_il timestamptz not null default now());
create table if not exists push_iscrizioni (endpoint text primary key, utente uuid not null, p256dh text not null, auth text not null, dispositivo text, creato_il timestamptz not null default now());
create index if not exists push_iscrizioni_utente on push_iscrizioni (utente);
create table if not exists push_coda (id bigint generated always as identity primary key, utente uuid not null, titolo text not null, testo text, creata_il timestamptz not null default now(), presa_il timestamptz);
alter table push_chiavi enable row level security;       -- nessuna regola: queste tabelle le legge solo il server
alter table push_iscrizioni enable row level security;
alter table push_coda enable row level security;

-- ------------------------------------------------------------------ chi usa l'app
create or replace function push_iscrivi(endpoint_dato text, p256dh_dato text, auth_dato text, dispositivo_dato text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  if endpoint_dato is null or endpoint_dato !~ '^https://[^ ]+$' or char_length(endpoint_dato) not between 20 and 1000 or char_length(coalesce(p256dh_dato, '')) not between 40 and 200 or char_length(coalesce(auth_dato, '')) not between 10 and 100 then raise exception 'Questo telefono non ha dato i dati giusti per le notifiche'; end if;
  insert into push_iscrizioni (endpoint, utente, p256dh, auth, dispositivo) values (endpoint_dato, auth.uid(), p256dh_dato, auth_dato, left(dispositivo_dato, 120))
  on conflict (endpoint) do update set utente = excluded.utente, p256dh = excluded.p256dh, auth = excluded.auth, dispositivo = excluded.dispositivo;
end $$;
revoke execute on function push_iscrivi(text, text, text, text) from public, anon;
grant execute on function push_iscrivi(text, text, text, text) to authenticated;

create or replace function push_disiscrivi(endpoint_dato text) returns void
language sql security definer set search_path = public as $$ delete from push_iscrizioni where endpoint = endpoint_dato and utente = auth.uid() $$;
revoke execute on function push_disiscrivi(text) from public, anon;
grant execute on function push_disiscrivi(text) to authenticated;

-- Manda una notifica di prova ai propri telefoni.
create or replace function push_prova() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  select count(*) into n from push_iscrizioni where utente = auth.uid();
  if n = 0 then raise exception 'Su questo accesso non ci sono telefoni con le notifiche attive'; end if;
  insert into push_coda (utente, titolo, testo) values (auth.uid(), 'Prova riuscita', 'Le notifiche della Mutina Beach Academy arrivano su questo telefono.');
  return n;
end $$;
revoke execute on function push_prova() from public, anon;
grant execute on function push_prova() to authenticated;

-- ------------------------------------------------------------------ dal database al telefono
-- Ogni email messa in coda diventa anche una notifica, per chi ha un telefono attivo.
create or replace function push_da_email() returns trigger
language plpgsql security definer set search_path = public as $$
declare chi uuid; righe text[]; corpo text;
begin
  if new.a is null or not exists (select 1 from push_iscrizioni) then return null; end if;
  righe := array(select trim(r) from unnest(string_to_array(new.testo, E'\n')) r where trim(r) <> '');
  corpo := left(case when array_length(righe, 1) > 1 and righe[1] ~* '^ciao' then righe[2] else coalesce(righe[1], '') end, 180);
  corpo := upper(left(corpo, 1)) || substr(corpo, 2);
  -- la persona si riconosce dall'email: iscritto, allenatore, oppure l'accesso stesso (il responsabile)
  for chi in execute $q$
    select distinct x.u from (
      select i.utente_id as u from public.iscritti i where lower(i.email) = lower($1) and i.utente_id is not null
      union select c.utente_id from public.coach c where lower(c.email) = lower($1) and c.utente_id is not null
      union select u.id from auth.users u where lower(u.email) = lower($1)) x
    where exists (select 1 from public.push_iscrizioni p where p.utente = x.u) $q$ using new.a loop
    insert into push_coda (utente, titolo, testo) values (chi, left(new.oggetto, 100), corpo);
  end loop;
  return null;
exception when others then return null;   -- una notifica che non parte non deve mai bloccare l'email
end $$;
revoke execute on function push_da_email() from public, anon, authenticated;
drop trigger if exists email_anche_sul_telefono on email_coda;
create trigger email_anche_sul_telefono after insert on email_coda for each row execute function push_da_email();

create or replace function sveglia_push() returns trigger
language plpgsql security definer set search_path = public as $$
declare indirizzo text := (select replace(valore, 'manda-email', 'manda-push') from testi where chiave = 'email_funzione_url');
begin
  if to_regnamespace('net') is null or indirizzo is null then return null; end if;
  begin perform net.http_post(url := indirizzo, headers := '{"Content-Type": "application/json"}'::jsonb, body := '{}'::jsonb); exception when others then null; end;
  return null;
end $$;
revoke execute on function sveglia_push() from public, anon, authenticated;
drop trigger if exists push_coda_sveglia on push_coda;
create trigger push_coda_sveglia after insert on push_coda for each statement execute function sveglia_push();

-- ------------------------------------------------------------------ solo il server
create or replace function push_chiavi_leggi() returns jsonb language sql stable security definer set search_path = public as $$ select jsonb_build_object('pubblica', pubblica, 'privata', privata) from push_chiavi where id = 1 $$;
create or replace function push_chiavi_salva(pubblica_data text, privata_data jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  insert into push_chiavi (id, pubblica, privata) values (1, pubblica_data, privata_data) on conflict (id) do nothing;
  return (select jsonb_build_object('pubblica', pubblica, 'privata', privata) from push_chiavi where id = 1);
end $$;
-- Prende le notifiche da spedire (una riga per ogni telefono) e le segna come prese. Quelle piu' vecchie di un giorno non partono piu'.
create or replace function push_prendi(quante int default 60) returns jsonb
language plpgsql security definer set search_path = public as $$
declare prese bigint[]; fuori jsonb;
begin
  delete from push_coda where creata_il < now() - interval '7 days';
  update push_coda set presa_il = now() where presa_il is null and creata_il < now() - interval '1 day';
  select array_agg(id) into prese from (select id from push_coda where presa_il is null order by id limit greatest(1, least(coalesce(quante, 60), 200)) for update skip locked) x;
  if prese is null then return '[]'::jsonb; end if;
  update push_coda set presa_il = now() where id = any(prese);
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'titolo', c.titolo, 'testo', c.testo, 'endpoint', p.endpoint, 'p256dh', p.p256dh, 'auth', p.auth) order by c.id), '[]'::jsonb) into fuori
    from push_coda c join push_iscrizioni p on p.utente = c.utente where c.id = any(prese);
  return fuori;
end $$;
create or replace function push_scaduta(endpoint_dato text) returns void language sql security definer set search_path = public as $$ delete from push_iscrizioni where endpoint = endpoint_dato $$;
revoke execute on function push_chiavi_leggi() from public, anon, authenticated;
revoke execute on function push_chiavi_salva(text, jsonb) from public, anon, authenticated;
revoke execute on function push_prendi(int) from public, anon, authenticated;
revoke execute on function push_scaduta(text) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then
  grant execute on function push_chiavi_leggi() to service_role; grant execute on function push_chiavi_salva(text, jsonb) to service_role;
  grant execute on function push_prendi(int) to service_role; grant execute on function push_scaduta(text) to service_role;
end if; end $$;
