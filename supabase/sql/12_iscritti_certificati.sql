-- App MBA - Gestione iscritti dall'app e certificati medici (dopo i file 1-11). Si puo' rieseguire.

alter table certificati add column if not exists scade_dichiarata date;       -- la data scritta dall'iscritto: vale solo dopo la verifica
alter table certificati add column if not exists verificato_il timestamptz;
alter table certificati add column if not exists rifiutato_il timestamptz;
alter table certificati add column if not exists nota_responsabile text;

-- Archivio privato dei certificati: ognuno carica nella sua cartella, legge solo il responsabile (e chi l'ha caricato).
do $$ begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public) values ('certificati', 'certificati', false) on conflict (id) do nothing;
    if not exists (select 1 from pg_policies where schemaname = 'storage' and policyname = 'certificati_carica') then
      execute $p$create policy certificati_carica on storage.objects for insert to authenticated
        with check (bucket_id = 'certificati' and (storage.foldername(name))[1] = auth.uid()::text)$p$;
    end if;
    if not exists (select 1 from pg_policies where schemaname = 'storage' and policyname = 'certificati_leggi') then
      execute $p$create policy certificati_leggi on storage.objects for select to authenticated
        using (bucket_id = 'certificati' and ((storage.foldername(name))[1] = auth.uid()::text or public.ruolo_corrente() = 'admin'))$p$;
    end if;
  end if;
end $$;

-- L'iscritto registra il certificato appena caricato. Resta "in verifica" finche' il responsabile non lo controlla.
create or replace function carica_certificato(percorso text, tipo_certificato tipo_cert, scadenza date, informativa boolean) returns void
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); chi iscritti%rowtype;
begin
  if io is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  if not coalesce(informativa, false) then raise exception 'Per caricare il certificato serve confermare di aver letto l''informativa'; end if;
  if percorso is null or split_part(percorso, '/', 1) <> auth.uid()::text then raise exception 'File non valido'; end if;
  if scadenza is null or scadenza < (now() at time zone 'Europe/Rome')::date then raise exception 'La data di scadenza deve essere futura'; end if;
  if scadenza > (now() at time zone 'Europe/Rome')::date + 400 then raise exception 'Un certificato vale al massimo un anno: controlla la data'; end if;
  delete from certificati where iscritto_id = io and file_path is not null and verificato_il is null;   -- un solo caricamento in attesa per volta
  insert into certificati (iscritto_id, tipo, scade_il, scade_dichiarata, file_path, informativa_letta_il)
  values (io, tipo_certificato, null, scadenza, percorso, now());
  select * into chi from iscritti where id = io;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Certificato da verificare', format('%s %s ha caricato un certificato medico.', chi.cognome, chi.nome));
end $$;
revoke execute on function carica_certificato(text, tipo_cert, date, boolean) from public;
grant execute on function carica_certificato(text, tipo_cert, date, boolean) to authenticated;

create or replace function mio_certificato() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when mio_iscritto_id() is null then null else jsonb_build_object(
    'valido_fino_al', (select max(c.scade_il) from certificati c where c.iscritto_id = mio_iscritto_id() and c.rifiutato_il is null),
    'in_verifica', exists (select 1 from certificati c where c.iscritto_id = mio_iscritto_id() and c.file_path is not null and c.verificato_il is null and c.rifiutato_il is null),
    'da_rifare', (select c.nota_responsabile from certificati c where c.iscritto_id = mio_iscritto_id() and c.rifiutato_il is not null
                  and not exists (select 1 from certificati n where n.iscritto_id = c.iscritto_id and n.caricato_il > c.caricato_il)
                  order by c.caricato_il desc limit 1)) end
$$;
revoke execute on function mio_certificato() from public;
grant execute on function mio_certificato() to authenticated;

-- Il responsabile apre un certificato: ogni apertura viene registrata.
create or replace function apri_certificato(certificato uuid) returns text
language plpgsql security definer set search_path = public as $$
declare p text;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile puo'' aprire i certificati'; end if;
  select file_path into p from certificati where id = certificato;
  if p is null then raise exception 'Questo certificato non ha un file'; end if;
  insert into accessi_certificati (certificato_id, utente_id) values (certificato, auth.uid());
  return p;
end $$;
revoke execute on function apri_certificato(uuid) from public;
grant execute on function apri_certificato(uuid) to authenticated;

create or replace function verifica_certificato(certificato uuid, scadenza date, tipo_certificato tipo_cert) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile puo'' verificare i certificati'; end if;
  if scadenza is null then raise exception 'Scrivi la data di scadenza che leggi sul certificato'; end if;
  update certificati set scade_il = scadenza, tipo = tipo_certificato, verificato_il = now(), rifiutato_il = null, nota_responsabile = null where id = certificato;
  if not found then raise exception 'Certificato non trovato'; end if;
end $$;
revoke execute on function verifica_certificato(uuid, date, tipo_cert) from public;
grant execute on function verifica_certificato(uuid, date, tipo_cert) to authenticated;

create or replace function rifiuta_certificato(certificato uuid, nota text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile puo'' rifiutare un certificato'; end if;
  if nullif(trim(nota), '') is null then raise exception 'Scrivi cosa non va: lo legge l''iscritto'; end if;
  update certificati set rifiutato_il = now(), scade_il = null, verificato_il = null, nota_responsabile = trim(nota) where id = certificato;
  if not found then raise exception 'Certificato non trovato'; end if;
end $$;
revoke execute on function rifiuta_certificato(uuid, text) from public;
grant execute on function rifiuta_certificato(uuid, text) to authenticated;

create or replace function certificati_da_verificare() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile vede i certificati'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'iscritto_id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'tipo', c.tipo,
      'scade_dichiarata', c.scade_dichiarata, 'caricato_il', c.caricato_il) order by c.caricato_il)
    from certificati c join iscritti i on i.id = c.iscritto_id
    where c.file_path is not null and c.verificato_il is null and c.rifiutato_il is null), '[]'::jsonb);
end $$;
revoke execute on function certificati_da_verificare() from public;
grant execute on function certificati_da_verificare() to authenticated;

-- La scheda completa di una persona, per il responsabile.
create or replace function scheda_iscritto(iscritto uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile apre le schede'; end if;
  return (select jsonb_build_object('id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'email', i.email, 'cellulare', i.cellulare, 'sede_id', i.sede_id,
    'livello', i.livello, 'attivo', i.attivo, 'nota', i.nota, 'entrato_in_app', i.utente_id is not null,
    'gruppi', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'codice', g.codice, 'giorno', g.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'formula', g.formula, 'livello', g.livello, 'sede_id', g.sede_id) order by g.giorno, g.inizia)
                        from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id where gi.iscritto_id = i.id), '[]'::jsonb),
    'abbonamenti', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'prodotto_id', a.prodotto_id, 'sede_id', a.sede_id, 'dal', a.dal, 'al', a.al, 'prezzo', a.prezzo, 'metodo', a.metodo,
                             'sospeso', a.sospeso, 'da_verificare', a.da_verificare) order by a.dal desc) from abbonamenti a where a.iscritto_id = i.id), '[]'::jsonb),
    'certificati', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'tipo', c.tipo, 'scade_il', c.scade_il, 'scade_dichiarata', c.scade_dichiarata, 'ha_file', c.file_path is not null,
                             'verificato', c.verificato_il is not null, 'rifiutato', c.rifiutato_il is not null, 'nota', c.nota_responsabile, 'caricato_il', c.caricato_il) order by c.caricato_il desc)
                             from certificati c where c.iscritto_id = i.id), '[]'::jsonb))
    from iscritti i where i.id = iscritto);
end $$;
revoke execute on function scheda_iscritto(uuid) from public;
grant execute on function scheda_iscritto(uuid) to authenticated;

-- Aggiunge una persona o ne corregge i dati. Se cambia l'email, il vecchio accesso viene scollegato: la persona rientra con la nuova.
create or replace function salva_iscritto(iscritto uuid, nome_nuovo text, cognome_nuovo text, email_nuova text, cellulare_nuovo text, sede text, livello_nuovo livello) returns uuid
language plpgsql security definer set search_path = public as $$
declare pulita text := nullif(lower(trim(email_nuova)), ''); prima iscritti%rowtype; nuovo uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile modifica le schede'; end if;
  if nullif(trim(nome_nuovo), '') is null or nullif(trim(cognome_nuovo), '') is null then raise exception 'Nome e cognome sono obbligatori'; end if;
  if pulita is not null and pulita !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Email non valida'; end if;
  if sede is not null and not exists (select 1 from sedi where id = sede) then raise exception 'Sede non valida'; end if;
  if pulita is not null and exists (select 1 from iscritti x where lower(x.email) = pulita and x.id is distinct from iscritto) then
    raise exception 'Questa email e'' gia'' di un altro iscritto: con la stessa email l''app non sa chi far entrare';
  end if;
  if iscritto is null then
    insert into iscritti (nome, cognome, email, cellulare, sede_id, livello, prima_iscrizione_il)
    values (trim(nome_nuovo), trim(cognome_nuovo), pulita, nullif(trim(cellulare_nuovo), ''), sede, livello_nuovo, (now() at time zone 'Europe/Rome')::date) returning id into nuovo;
    return nuovo;
  end if;
  select * into prima from iscritti where id = iscritto;
  if prima.id is null then raise exception 'Iscritto non trovato'; end if;
  update iscritti set nome = trim(nome_nuovo), cognome = trim(cognome_nuovo), email = pulita, cellulare = nullif(trim(cellulare_nuovo), ''), sede_id = sede, livello = livello_nuovo,
    utente_id = case when lower(coalesce(prima.email, '')) is distinct from coalesce(pulita, '') then null else utente_id end
  where id = iscritto;
  return iscritto;
end $$;
revoke execute on function salva_iscritto(uuid, text, text, text, text, text, livello) from public;
grant execute on function salva_iscritto(uuid, text, text, text, text, text, livello) to authenticated;

-- Abbonamento registrato a mano dal responsabile (pagato in sede), con la sua ricevuta di pagamento.
create or replace function nuovo_abbonamento(iscritto uuid, prodotto text, sede text, dal_giorno date, al_giorno date, prezzo_pagato numeric, come metodo_pag) returns uuid
language plpgsql security definer set search_path = public as $$
declare nuovo uuid; lez smallint;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile registra un abbonamento'; end if;
  if come in ('sepa', 'carta') then raise exception 'Carta e addebito sul conto si pagano dall''app'; end if;
  if not exists (select 1 from iscritti where id = iscritto) then raise exception 'Iscritto non trovato'; end if;
  if not exists (select 1 from listino l where l.prodotto_id = prodotto and l.sede_id = sede) then raise exception 'Questo corso non e'' in listino per quella sede'; end if;
  if dal_giorno is null or al_giorno is null or al_giorno < dal_giorno then raise exception 'Controlla le date'; end if;
  if prezzo_pagato is null or prezzo_pagato < 0 then raise exception 'Importo non valido'; end if;
  select p.lezioni into lez from prodotti p where p.id = prodotto;
  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, dal, al, lezioni_totali, prezzo, metodo, a_rate, origine,
                           blocco_id)
  values (iscritto, prodotto, sede, dal_giorno, al_giorno, lez, prezzo_pagato, come, false, 'registrato dal responsabile',
          (select b.id from blocchi b where dal_giorno between b.inizia_il and b.finisce_il order by b.inizia_il limit 1))
  returning id into nuovo;
  insert into rate (abbonamento_id, numero, importo, stato, pagata_il, metodo) values (nuovo, 1, prezzo_pagato, 'pagata', now(), come);
  return nuovo;
end $$;
revoke execute on function nuovo_abbonamento(uuid, text, text, date, date, numeric, metodo_pag) from public;
grant execute on function nuovo_abbonamento(uuid, text, text, date, date, numeric, metodo_pag) to authenticated;
