-- App MBA - Richiesta tesseramento FIPAV e notifiche al responsabile (dopo schema.sql, seed.sql, early_bird.sql)

create table testi (                    -- testi che il responsabile puo' cambiare (dati bonifico, ecc.)
  chiave text primary key,
  valore text not null
);
alter table testi enable row level security;
create policy admin_tutto on testi for all using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');
create policy leggi on testi for select using (auth.uid() is not null);
insert into testi values
  ('bonifico_intestatario', 'DA COMPILARE: intestatario del conto'),
  ('bonifico_iban', 'DA COMPILARE: IBAN'),
  ('bonifico_causale_fipav', 'Tesseramento FIPAV 2026/27');

create table notifiche (
  id bigint generated always as identity primary key,
  per_ruolo ruolo,                      -- 'admin' = tutti i responsabili
  per_utente uuid references utenti(id),
  titolo text not null,
  testo text,
  creata_il timestamptz not null default now(),
  letta_il timestamptz
);
alter table notifiche enable row level security;
create policy admin_tutto on notifiche for all using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');
create policy mie on notifiche for select using (per_utente = auth.uid());

create type stato_fipav as enum ('in_attesa', 'confermata', 'da_integrare');

create table richieste_fipav (
  id uuid primary key default gen_random_uuid(),
  iscritto_id uuid not null references iscritti(id) on delete cascade,
  stagione text not null default '2026/27',
  metodo metodo_pag not null default 'bonifico',
  importo numeric(8,2) not null,
  pagata boolean not null default false,          -- true se pagata in app; col bonifico la verifica il responsabile
  ricevuta_path text,                             -- foto della ricevuta nel bucket privato 'ricevute'
  riferimento_pagamento text,
  stato stato_fipav not null default 'in_attesa',
  nota_responsabile text,
  tessera_scade_il date,                          -- la inserisce il responsabile alla conferma
  creata_il timestamptz not null default now(),
  gestita_il timestamptz,
  unique (iscritto_id, stagione)
);
alter table richieste_fipav enable row level security;
create policy admin_tutto on richieste_fipav for all using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');
create policy mio on richieste_fipav for select using (iscritto_id = mio_iscritto_id());

-- L'iscritto invia (o reinvia) la richiesta con la ricevuta del bonifico.
create or replace function richiedi_fipav(ricevuta text) returns stato_fipav
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; prezzo numeric; esito stato_fipav;
begin
  select * into io from iscritti where utente_id = auth.uid();
  if io.id is null then raise exception 'Nessuna scheda iscritto collegata a questo accesso'; end if;
  if ricevuta is null or ricevuta = '' then raise exception 'Carica la foto della ricevuta del bonifico'; end if;
  select l.prezzo into prezzo from listino l where l.prodotto_id = 'tessera-fipav' and l.sede_id = coalesce(io.sede_id, 'modena');
  insert into richieste_fipav (iscritto_id, metodo, importo, ricevuta_path)
  values (io.id, 'bonifico', prezzo, ricevuta)
  on conflict (iscritto_id, stagione) do update
    set ricevuta_path = excluded.ricevuta_path, stato = 'in_attesa', nota_responsabile = null, creata_il = now()
    where richieste_fipav.stato <> 'confermata'
  returning stato into esito;
  return coalesce(esito, 'confermata');
end $$;
revoke execute on function richiedi_fipav(text) from public;
grant execute on function richiedi_fipav(text) to authenticated;

-- Notifica al responsabile a ogni richiesta nuova o reinviata; alla conferma aggiorna la scheda dell'iscritto.
create or replace function fipav_dopo_modifica() returns trigger
language plpgsql security definer set search_path = public as $$
declare chi text;
begin
  select cognome || ' ' || nome into chi from iscritti where id = new.iscritto_id;
  if tg_op = 'INSERT' or (new.stato = 'in_attesa' and old.stato is distinct from 'in_attesa')
     or (new.stato = 'in_attesa' and new.ricevuta_path is distinct from old.ricevuta_path) then
    insert into notifiche (per_ruolo, titolo, testo)
    values ('admin', 'Nuova richiesta FIPAV', chi || ' ha chiesto il tesseramento FIPAV ('
      || case when new.pagata then 'pagato in app' else 'bonifico da verificare' end || ').');
  end if;
  if tg_op = 'UPDATE' and new.stato = 'confermata' and old.stato <> 'confermata' then
    update iscritti set fipav_scade_il = coalesce(new.tessera_scade_il, fipav_scade_il) where id = new.iscritto_id;
    insert into notifiche (per_utente, titolo, testo)
    select i.utente_id, 'Tesseramento FIPAV confermato', 'Sei tesserato FIPAV: puoi iscriverti ai tornei federali.'
    from iscritti i where i.id = new.iscritto_id and i.utente_id is not null;
  end if;
  if tg_op = 'UPDATE' and new.stato = 'da_integrare' and old.stato <> 'da_integrare' then
    insert into notifiche (per_utente, titolo, testo)
    select i.utente_id, 'Richiesta FIPAV: manca qualcosa', coalesce(new.nota_responsabile, 'Apri l''app per i dettagli.')
    from iscritti i where i.id = new.iscritto_id and i.utente_id is not null;
  end if;
  return new;
end $$;
create trigger fipav_notifiche after insert or update on richieste_fipav
for each row execute function fipav_dopo_modifica();

-- Archivio privato per le ricevute (solo su Supabase: lo schema "storage" non esiste altrove).
do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public) values ('ricevute', 'ricevute', false) on conflict (id) do nothing;
    execute $p$create policy ricevute_carica on storage.objects for insert to authenticated
      with check (bucket_id = 'ricevute' and (storage.foldername(name))[1] = auth.uid()::text)$p$;
    execute $p$create policy ricevute_leggi on storage.objects for select to authenticated
      using (bucket_id = 'ricevute' and ((storage.foldername(name))[1] = auth.uid()::text or public.ruolo_corrente() = 'admin'))$p$;
  end if;
end $$;
