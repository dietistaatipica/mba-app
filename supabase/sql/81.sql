-- 81. "Vedi come lo vede lui": il responsabile guarda l'area di un iscritto, in sola lettura.
--
-- Come funziona: la funzione guarda_come(iscritto) (solo responsabile) segna, SOLO dentro la sua
-- transazione, quale iscritto si sta guardando (impostazione locale 'mba.guarda_come').
-- In quella transazione mio_iscritto_id() risponde con l'iscritto guardato, così le stesse
-- funzioni dell'area iscritto (corsi, recuperi, abbonamento, certificato, tornei, premi...)
-- restituiscono i suoi dati. Finita la chiamata l'impostazione sparisce: nessun'altra
-- richiesta (prenotazioni, pagamenti, modifiche) può agire al posto dell'iscritto.
-- Non cambia nessun dato. Si può rieseguire senza danni.

-- Chi sto guardando (null se nessuno o se chi chiama non è il responsabile).
create or replace function guardato_id() returns uuid
language sql stable security definer set search_path = public as $$
  select case when nullif(current_setting('mba.guarda_come', true), '') is null then null
              when exists (select 1 from utenti where id = auth.uid() and ruolo = 'admin') then nullif(current_setting('mba.guarda_come', true), '')::uuid end
$$;
revoke execute on function guardato_id() from public, anon;
grant execute on function guardato_id() to authenticated;

create or replace function mio_iscritto_id() returns uuid
language sql stable security definer set search_path = public as
$$ select coalesce(guardato_id(), (select id from iscritti where utente_id = auth.uid())) $$;

-- L'utente dell'app dell'iscritto guardato (o chi chiama).
create or replace function mio_utente_id() returns uuid
language sql stable security definer set search_path = public as
$$ select case when guardato_id() is not null then (select utente_id from iscritti where id = guardato_id()) else auth.uid() end $$;
revoke execute on function mio_utente_id() from public, anon;
grant execute on function mio_utente_id() to authenticated;

-- Le due funzioni dell'area iscritto che usavano direttamente auth.uid(): le aggiorno
-- partendo dalla versione che c'è adesso nel database (così non perdo correzioni fatte a mano).
do $$
declare d text;
begin
  select pg_get_functiondef('public.area_pak()'::regprocedure) into d;
  if position('utente_id = auth.uid()' in d) > 0 then
    execute replace(d, 'utente_id = auth.uid()', 'id = mio_iscritto_id()');
  end if;
  select pg_get_functiondef('public.eventi_aperti()'::regprocedure) into d;
  if position('creata_da = auth.uid()' in d) > 0 then
    execute replace(d, 'creata_da = auth.uid()', 'creata_da = mio_utente_id()');
  end if;
end $$;

-- Tutto quello che serve per disegnare l'area di un iscritto, in una sola chiamata.
create or replace function guarda_come(iscritto uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare io jsonb; r jsonb;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile può guardare l''app di un iscritto'; end if;
  select jsonb_build_object('id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'sede_id', i.sede_id, 'livello', i.livello, 'taglia', i.taglia,
      'club_series', i.club_series, 'fipav_matricola', i.fipav_matricola, 'invitato_da', i.invitato_da, 'utente_id', i.utente_id)
    into io from iscritti i where i.id = iscritto;
  if io is null then raise exception 'Scheda non trovata'; end if;
  perform set_config('mba.guarda_come', iscritto::text, true);
  r := jsonb_build_object(
    'io', io,
    'proposta', (select mia_proposta()),
    'area', (select area_iscritto()),
    'gratuite', coalesce((select mie_gratuite_prenotate()), '[]'::jsonb),
    'certificato', (select mio_certificato()),
    'pak', (select area_pak()),
    'pak_offerta', (select pak_offerta()),
    'eventi', (select eventi_aperti()),
    'rate', coalesce((select mie_rate()), '[]'::jsonb),
    'premi', (select miei_crediti()),
    'tessera', (select mia_tessera_asi()),
    'amico', (select mio_codice_amico()),
    'coda', (select coda_per_me()),
    'richieste_tornei', coalesce((select jsonb_agg(to_jsonb(x)) from mie_richieste_tornei() x), '[]'::jsonb),
    'fipav', (select to_jsonb(f) from richieste_fipav f where f.iscritto_id = iscritto and f.stagione = '2026/27' limit 1));
  perform set_config('mba.guarda_come', '', true);
  return r;
end $$;
revoke execute on function guarda_come(uuid) from public, anon;
grant execute on function guarda_come(uuid) to authenticated;
