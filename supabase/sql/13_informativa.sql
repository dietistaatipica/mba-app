-- App MBA - Informativa privacy da accettare al primo accesso (dopo i file 1-12). Si puo' rieseguire.

create table if not exists accettazioni (
  utente_id uuid not null references utenti(id) on delete cascade,
  versione text not null,
  accettata_il timestamptz not null default now(),
  primary key (utente_id, versione)
);
alter table accettazioni enable row level security;
do $$ begin
  if not exists (select 1 from pg_policies where tablename = 'accettazioni' and policyname = 'mio') then
    create policy mio on accettazioni for select using (utente_id = auth.uid());
  end if;
  if not exists (select 1 from pg_policies where tablename = 'accettazioni' and policyname = 'admin_tutto') then
    create policy admin_tutto on accettazioni for all using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');
  end if;
end $$;

-- Il testo e' una BOZZA: va riletto da un consulente. Cambiando "informativa_versione" tutti la rivedono al prossimo accesso.
insert into testi (chiave, valore) values
  ('informativa_versione', 'bozza-2026-12'),
  ('informativa_testo', E'Chi tratta i tuoi dati\nMutina Beach Academy ASD. Per qualsiasi richiesta: mutinabeachacademy@gmail.com\n\nQuali dati\nNome, contatti e dati anagrafici; abbonamenti e pagamenti; presenze e recuperi; il certificato medico, se lo carichi (è un dato sulla salute).\n\nPerché\nPer gestire la tua iscrizione ai corsi, le lezioni, i tesseramenti sportivi e gli obblighi di legge dell''associazione.\n\nChi li vede\nIl responsabile della scuola vede tutto. Gli allenatori vedono nome, telefono, livello e se il certificato è valido: non vedono il file del certificato né i pagamenti.\n\nDove sono e per quanto\nI dati sono conservati da fornitori che lavorano per l''associazione (archivio dati, pagamenti, invio email). Restano finché sei iscritto e per il tempo richiesto dalla legge. I certificati medici vengono cancellati 2 anni dopo la scadenza.\n\nI tuoi diritti\nPuoi chiedere di vedere, correggere o cancellare i tuoi dati scrivendo all''indirizzo qui sopra.')
on conflict (chiave) do nothing;

create or replace function informativa_da_accettare() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null or v.valore is null then null
    when exists (select 1 from accettazioni a where a.utente_id = auth.uid() and a.versione = v.valore) then null
    else jsonb_build_object('versione', v.valore, 'testo', (select valore from testi where chiave = 'informativa_testo')) end
  from (select (select valore from testi where chiave = 'informativa_versione') as valore) v
$$;
revoke execute on function informativa_da_accettare() from public;
grant execute on function informativa_da_accettare() to authenticated;

create or replace function accetta_informativa(versione_letta text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Devi prima entrare'; end if;
  if versione_letta is distinct from (select valore from testi where chiave = 'informativa_versione') then raise exception 'L''informativa e'' stata aggiornata: ricarica la pagina'; end if;
  insert into utenti (id) values (auth.uid()) on conflict (id) do nothing;
  insert into accettazioni (utente_id, versione) values (auth.uid(), versione_letta) on conflict do nothing;
end $$;
revoke execute on function accetta_informativa(text) from public;
grant execute on function accetta_informativa(text) to authenticated;
