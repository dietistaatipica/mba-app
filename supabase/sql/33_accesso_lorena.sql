-- 33 - Accesso di Lorena (lorena@esempio.it): area responsabile, area allenatori e area iscritto.
-- Si puo' rilanciare senza danni.

-- Elenco delle email che entrano come responsabile. Chi entra con una di queste diventa responsabile
-- anche se non aveva mai fatto l'accesso prima.
create table if not exists responsabili_email (email text primary key, aggiunta_il timestamptz not null default now());
alter table responsabili_email enable row level security;
insert into responsabili_email (email) values ('lorena@esempio.it'), ('mutinabeachacademy@gmail.com') on conflict do nothing;

create or replace function collega_utente(uid uuid, email_login text) returns ruolo
language plpgsql security definer set search_path = public as $$
declare trovati int; c uuid;
begin
  insert into utenti (id) values (uid) on conflict (id) do nothing;
  select count(*) into trovati from iscritti where lower(email) = lower(email_login) and utente_id is null;
  if trovati = 1 then
    update iscritti set utente_id = uid where lower(email) = lower(email_login) and utente_id is null;
  end if;                       -- 0 o piu' di 1: resta scollegato, lo sistema il responsabile
  select id into c from coach where lower(email) = lower(email_login) and attivo and (utente_id is null or utente_id = uid) limit 1;
  if c is not null then
    update coach set utente_id = uid where id = c and utente_id is null;
    update utenti set ruolo = 'coach' where id = uid and ruolo = 'iscritto';
  end if;
  if exists (select 1 from responsabili_email r where r.email = lower(email_login)) then
    update utenti set ruolo = 'admin' where id = uid and ruolo is distinct from 'admin';
  end if;
  return (select ruolo from utenti where id = uid);
end $$;
revoke execute on function collega_utente(uuid, text) from public;

-- Se Lorena ha gia' fatto l'accesso almeno una volta, e' subito responsabile.
update utenti u set ruolo = 'admin' from auth.users a
where a.id = u.id and lower(a.email) = 'lorena@esempio.it' and u.ruolo is distinct from 'admin';

-- Area iscritto: una scheda a suo nome, senza gruppo ne' abbonamento (vede l'app come una persona nuova).
insert into iscritti (nome, cognome, email, sede_id)
select 'Lorena', 'Nania', 'lorena@esempio.it', 'modena'
where not exists (select 1 from iscritti where lower(email) = 'lorena@esempio.it');
update iscritti i set utente_id = a.id from auth.users a
where lower(i.email) = 'lorena@esempio.it' and lower(a.email) = 'lorena@esempio.it' and i.utente_id is null;

-- Controllo
select (select count(*) from responsabili_email) as email_responsabili,
       (select count(*) from iscritti where lower(email) = 'lorena@esempio.it') as scheda_iscritto,
       (select u.ruolo::text from utenti u join auth.users a on a.id = u.id where lower(a.email) = 'lorena@esempio.it') as ruolo_adesso;
