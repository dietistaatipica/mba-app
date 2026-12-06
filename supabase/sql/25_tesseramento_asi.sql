-- App MBA - Tesseramento ASI dall'app (dopo i file 1-24). Si puo' rieseguire.
-- ATTENZIONE: ASI non ha un ambiente di prova. Ogni tessera creata e' vera. Per questo:
--  - la creazione nasce SPENTA; da spenta l'app puo' solo LEGGERE da ASI (controllare chi e' gia' tesserato);
--  - ogni tessera si crea una persona alla volta, dopo aver visto l'anteprima dei dati;
--  - prima di creare, l'app controlla su ASI che la persona non sia gia' tesserata;
--  - tutto quello che l'app fa su ASI resta scritto nel registro.

alter table iscritti add column if not exists tessera_asi_numero text;
alter table iscritti add column if not exists tessera_asi_stagione text;
alter table iscritti add column if not exists tessera_asi_il timestamptz;

create table if not exists asi_registro (
  id bigint generated always as identity primary key, iscritto_id uuid references iscritti(id) on delete set null, quando timestamptz not null default now(),
  chi uuid, azione text not null, esito text not null, codice_tessera text, dettaglio text
);
alter table asi_registro enable row level security;
drop policy if exists asi_registro_admin on asi_registro;
create policy asi_registro_admin on asi_registro for select using (ruolo_corrente() = 'admin');

insert into testi (chiave, valore) values ('asi_attivo', 'no'), ('asi_codice_affiliazione', ''), ('asi_disciplina_id', ''), ('asi_tipo_tessera', ''), ('asi_qualifica', 'A'), ('asi_stagione', '')
on conflict (chiave) do nothing;

create or replace function asi_valore(quale text) returns text language sql stable security definer set search_path = public as $$ select nullif(trim(valore), '') from testi where chiave = quale $$;
revoke execute on function asi_valore(text) from public, anon, authenticated;

-- Impostazioni, persone da tesserare e ultime operazioni.
create or replace function asi_stato() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; stagione text := asi_valore('asi_stagione');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return jsonb_build_object('attivo', asi_valore('asi_attivo') = 'si',
    'impostazioni', jsonb_build_object('codice_affiliazione', asi_valore('asi_codice_affiliazione'), 'disciplina_id', asi_valore('asi_disciplina_id'), 'tipo_tessera', asi_valore('asi_tipo_tessera'), 'qualifica', asi_valore('asi_qualifica'), 'stagione', stagione),
    'da_fare', coalesce((select jsonb_agg(jsonb_build_object('iscritto_id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'ha_cf', nullif(trim(coalesce(i.codice_fiscale, '')), '') is not null, 'tessera_scade_il', i.tessera_scade_il,
        'certificato_scade_il', (select max(c.scade_il) from certificati c where c.iscritto_id = i.id)) order by i.cognome, i.nome)
      from iscritti i where i.tessera_scade_il >= oggi and (i.tessera_asi_numero is null or i.tessera_asi_stagione is distinct from stagione)), '[]'::jsonb),
    'fatte', (select count(*) from iscritti i where i.tessera_asi_numero is not null and i.tessera_asi_stagione is not distinct from stagione),
    'registro', coalesce((select jsonb_agg(x.j order by x.quando desc) from (select r.quando, jsonb_build_object('quando', r.quando, 'azione', r.azione, 'esito', r.esito, 'codice_tessera', r.codice_tessera, 'dettaglio', r.dettaglio,
        'persona', (select i.cognome || ' ' || i.nome from iscritti i where i.id = r.iscritto_id)) as j from asi_registro r order by r.quando desc limit 12) x), '[]'::jsonb));
end $$;
revoke execute on function asi_stato() from public, anon;
grant execute on function asi_stato() to authenticated;

create or replace function asi_imposta(attivo boolean, codice text, disciplina text, tipo text, qualifica text, stagione text) returns void
language plpgsql security definer set search_path = public as $$
declare c text := nullif(trim(coalesce(codice, '')), ''); d text := nullif(trim(coalesce(disciplina, '')), ''); t text := nullif(trim(coalesce(tipo, '')), ''); q text := nullif(trim(coalesce(qualifica, '')), ''); s text := nullif(trim(coalesce(stagione, '')), '');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if t is not null and t not in ('C1', 'C', 'B', 'A', 'S', 'C1_GOLD', 'Calcio', 'LKR', 'KM', 'VOLONTARIO', 'CALCIO_TORNEI', 'K', 'VOLONTARIO_SPORT') then raise exception 'Tipo di tessera non valido'; end if;
  if q is not null and q not in ('A', 'D', 'S', 'T', 'U', 'V') then raise exception 'Qualifica non valida'; end if;
  if d is not null and d !~ '^[0-9]+$' then raise exception 'La disciplina e'' un numero: lo trovi con "Prova il collegamento"'; end if;
  if s is not null and s !~ '^[0-9]{4}$' then raise exception 'La stagione e'' un anno di 4 cifre, come lo scrive ASI'; end if;
  if coalesce(attivo, false) and (c is null or d is null or t is null or q is null or s is null) then raise exception 'Per accendere la creazione delle tessere vanno compilati tutti i campi'; end if;
  insert into testi (chiave, valore) values ('asi_attivo', case when coalesce(attivo, false) then 'si' else 'no' end), ('asi_codice_affiliazione', coalesce(c, '')), ('asi_disciplina_id', coalesce(d, '')),
    ('asi_tipo_tessera', coalesce(t, '')), ('asi_qualifica', coalesce(q, '')), ('asi_stagione', coalesce(s, ''))
  on conflict (chiave) do update set valore = excluded.valore;
  insert into asi_registro (chi, azione, esito, dettaglio) values (auth.uid(), 'impostazioni', case when coalesce(attivo, false) then 'creazione ACCESA' else 'creazione spenta' end, format('affiliazione %s, disciplina %s, tessera %s, qualifica %s, stagione %s', c, d, t, q, s));
end $$;
revoke execute on function asi_imposta(boolean, text, text, text, text, text) from public, anon;
grant execute on function asi_imposta(boolean, text, text, text, text, text) to authenticated;

-- I dati esatti che partirebbero verso ASI per una persona, e cosa manca. La legge la funzione "tessera-asi" con l'accesso del responsabile.
create or replace function asi_dati_per(iscritto uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare i iscritti%rowtype; cert date; mancano text[] := '{}'; oggi date := (now() at time zone 'Europe/Rome')::date; stagione text := asi_valore('asi_stagione');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select * into i from iscritti where id = iscritto;
  if i.id is null then raise exception 'Persona non trovata'; end if;
  select max(c.scade_il) into cert from certificati c where c.iscritto_id = iscritto;
  if nullif(trim(coalesce(i.codice_fiscale, '')), '') is null then mancano := array_append(mancano, 'il codice fiscale'::text); end if;
  if asi_valore('asi_codice_affiliazione') is null then mancano := array_append(mancano, 'il codice di affiliazione (impostazioni)'::text); end if;
  if asi_valore('asi_disciplina_id') is null then mancano := array_append(mancano, 'la disciplina (impostazioni)'::text); end if;
  if asi_valore('asi_tipo_tessera') is null then mancano := array_append(mancano, 'il tipo di tessera (impostazioni)'::text); end if;
  if stagione is null then mancano := array_append(mancano, 'la stagione (impostazioni)'::text); end if;
  if i.tessera_scade_il is null or i.tessera_scade_il < oggi then mancano := array_append(mancano, 'la quota tessera pagata'::text); end if;
  return jsonb_build_object('attivo', asi_valore('asi_attivo') = 'si', 'stagione', stagione, 'mancano', to_jsonb(mancano), 'persona', i.cognome || ' ' || i.nome,
    'gia', case when i.tessera_asi_numero is not null and i.tessera_asi_stagione is not distinct from stagione then i.tessera_asi_numero end,
    'corpo', jsonb_strip_nulls(jsonb_build_object('disciplina', nullif(asi_valore('asi_disciplina_id'), '')::int, 'qualifica', coalesce(asi_valore('asi_qualifica'), 'A'), 'tipo_tessera', asi_valore('asi_tipo_tessera'),
      'codice_affiliazione', asi_valore('asi_codice_affiliazione'), 'nome', i.nome, 'cognome', i.cognome, 'codice_fiscale', upper(nullif(trim(coalesce(i.codice_fiscale, '')), '')),
      'data_scadenza_certificato', case when cert >= oggi then to_char(cert, 'DD/MM/YYYY') end, 'indirizzo', nullif(trim(concat_ws(' ', i.via, i.civico)), ''), 'cap', nullif(trim(coalesce(i.cap, '')), ''), 'email', nullif(trim(coalesce(i.email, '')), ''))));
end $$;
revoke execute on function asi_dati_per(uuid) from public, anon;
grant execute on function asi_dati_per(uuid) to authenticated;

-- Scrive il numero di tessera (creata dall'app o trovata su ASI) e lascia traccia. Solo il server.
create or replace function asi_salva(iscritto uuid, numero text, come text, chi_e uuid, nota text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if numero is not null then update iscritti set tessera_asi_numero = numero, tessera_asi_stagione = asi_valore('asi_stagione'), tessera_asi_il = now() where id = iscritto; end if;
  insert into asi_registro (iscritto_id, chi, azione, esito, codice_tessera, dettaglio) values (iscritto, chi_e, come, case when numero is not null then 'ok' else 'non riuscito' end, numero, left(nota, 500));
end $$;
revoke execute on function asi_salva(uuid, text, text, uuid, text) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then grant execute on function asi_salva(uuid, text, text, uuid, text) to service_role; end if; end $$;
