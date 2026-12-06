-- App MBA - Early bird: promozioni a tempo e rinnovi (si esegue dopo schema.sql e seed.sql)

create table promozioni (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  blocco_id text not null references blocchi(id),      -- il blocco che si sta vendendo
  dal timestamptz not null,
  al timestamptz not null,
  sconto_euro numeric(8,2) not null default 0,
  sconto_percento numeric(5,2) not null default 0,
  solo_rinnovi boolean not null default true,
  vale_a_rate boolean not null default false,
  somma_sconto_iban boolean not null default false,
  attiva boolean not null default true,
  check (al > dal)
);
alter table promozioni enable row level security;
create policy admin_tutto on promozioni for all using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');
create policy leggi on promozioni for select using (auth.uid() is not null);

alter table abbonamenti add column promozione_id uuid references promozioni(id);
alter table abbonamenti add column blocco_id text references blocchi(id);

-- Chi puo' rinnovare: ha un quadrimestrale del primo blocco e non ha gia' comprato il secondo.
create view rinnovi as
select a.iscritto_id, i.cognome, i.nome, a.id as abbonamento_attuale, a.prodotto_id, a.sede_id,
       l.prezzo as prezzo_listino,
       p.id as promozione_id, p.nome as promozione, p.al as offerta_fino_al,
       greatest(0, round(l.prezzo - coalesce(p.sconto_euro, 0) - l.prezzo * coalesce(p.sconto_percento, 0) / 100)) as prezzo_early_bird,
       exists (select 1 from abbonamenti n where n.iscritto_id = a.iscritto_id and n.blocco_id = '2026-27-2') as gia_rinnovato
from abbonamenti a
join iscritti i on i.id = a.iscritto_id
join prodotti pr on pr.id = a.prodotto_id and pr.tipo = 'abbonamento' and pr.durata = 'quadrimestre'
join listino l on l.prodotto_id = a.prodotto_id and l.sede_id = a.sede_id
left join promozioni p on p.attiva and p.blocco_id = '2026-27-2' and now() between p.dal and p.al
where a.al between date '2027-01-01' and date '2027-02-28' and a.dal < date '2027-01-01';
alter view rinnovi set (security_invoker = true);

-- Primo accesso: collega il login alla scheda iscritto che ha la stessa email.
create or replace function collega_utente(uid uuid, email_login text) returns ruolo
language plpgsql security definer set search_path = public as $$
declare trovati int;
begin
  insert into utenti (id) values (uid) on conflict (id) do nothing;
  select count(*) into trovati from iscritti where lower(email) = lower(email_login) and utente_id is null;
  if trovati = 1 then
    update iscritti set utente_id = uid where lower(email) = lower(email_login) and utente_id is null;
  end if;                       -- 0 o piu' di 1: resta scollegato, lo sistema il responsabile
  return (select ruolo from utenti where id = uid);
end $$;
revoke execute on function collega_utente(uuid, text) from public;

-- Chiamata dall'app al primo accesso: usa l'utente e l'email del login, non parametri liberi.
create or replace function collegami() returns ruolo
language sql security definer set search_path = public as
$$ select collega_utente(auth.uid(), auth.jwt() ->> 'email') $$;
revoke execute on function collegami() from public;
grant execute on function collegami() to authenticated;

-- Un pagamento Stripe si registra una volta sola, anche se la notifica arriva due volte.
create unique index rate_riferimento_unico on rate (riferimento_pagamento) where riferimento_pagamento is not null;
