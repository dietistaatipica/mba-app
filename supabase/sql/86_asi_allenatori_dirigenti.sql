-- 86. TESSERA ASI PER ALLENATORI E DIRIGENTI.
-- Ogni scheda iscritto può dire con che qualifica va tesserata su ASI: Atleta (A, quella di sempre), Allenatore/tecnico (T), Dirigente (D).
-- Allenatori e dirigenti non pagano la quota tessera: per loro l'app non la chiede.
-- Il responsabile può scrivere il codice fiscale dalla scheda (serve ad ASI). Si può rieseguire senza danni.

alter table iscritti add column if not exists asi_qualifica text;
do $$ begin
  alter table iscritti add constraint iscritti_asi_qualifica_ok check (asi_qualifica is null or asi_qualifica in ('A', 'D', 'T'));
exception when duplicate_object then null; end $$;

create or replace function asi_persona(iscritto uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return (select jsonb_build_object('codice_fiscale', i.codice_fiscale, 'qualifica', coalesce(i.asi_qualifica, 'A'), 'tessera', i.tessera_asi_numero, 'stagione', i.tessera_asi_stagione)
          from iscritti i where i.id = iscritto);
end $$;

create or replace function asi_persona_imposta(iscritto uuid, cf text, qualifica text) returns void
language plpgsql security definer set search_path = public as $$
declare c text := nullif(upper(regexp_replace(coalesce(cf, ''), '\s', '', 'g')), ''); q text := nullif(upper(trim(coalesce(qualifica, ''))), '');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if c is not null and c !~ '^[A-Z0-9]{16}$' then raise exception 'Il codice fiscale ha 16 tra lettere e numeri'; end if;
  if q is not null and q not in ('A', 'D', 'T') then raise exception 'Qualifica non valida'; end if;
  update iscritti set codice_fiscale = coalesce(c, codice_fiscale), asi_qualifica = case when q = 'A' then null else q end where id = iscritto;
  if not found then raise exception 'Persona non trovata'; end if;
end $$;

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
  -- allenatori e dirigenti non pagano la quota: per loro non serve
  if coalesce(i.asi_qualifica, 'A') not in ('D', 'T') and (i.tessera_scade_il is null or i.tessera_scade_il < oggi) then mancano := array_append(mancano, 'la quota tessera pagata'::text); end if;
  return jsonb_build_object('attivo', asi_valore('asi_attivo') = 'si', 'stagione', stagione, 'mancano', to_jsonb(mancano), 'persona', i.cognome || ' ' || i.nome,
    'gia', case when i.tessera_asi_numero is not null and i.tessera_asi_stagione is not distinct from stagione then i.tessera_asi_numero end,
    'corpo', jsonb_strip_nulls(jsonb_build_object('disciplina', nullif(asi_valore('asi_disciplina_id'), '')::int, 'qualifica', coalesce(i.asi_qualifica, asi_valore('asi_qualifica'), 'A'), 'tipo_tessera', asi_valore('asi_tipo_tessera'),
      'codice_affiliazione', asi_valore('asi_codice_affiliazione'), 'nome', i.nome, 'cognome', i.cognome, 'codice_fiscale', upper(nullif(trim(coalesce(i.codice_fiscale, '')), '')),
      'data_scadenza_certificato', case when cert >= oggi then to_char(cert, 'DD/MM/YYYY') end, 'indirizzo', nullif(trim(concat_ws(' ', i.via, i.civico)), ''), 'cap', nullif(trim(coalesce(i.cap, '')), ''), 'email', nullif(trim(coalesce(i.email, '')), ''))));
end $$;


create or replace function asi_stato() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; stagione text := asi_valore('asi_stagione');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return jsonb_build_object('attivo', asi_valore('asi_attivo') = 'si',
    'impostazioni', jsonb_build_object('codice_affiliazione', asi_valore('asi_codice_affiliazione'), 'disciplina_id', asi_valore('asi_disciplina_id'), 'tipo_tessera', asi_valore('asi_tipo_tessera'), 'qualifica', asi_valore('asi_qualifica'), 'stagione', stagione),
    'da_fare', coalesce((select jsonb_agg(jsonb_build_object('iscritto_id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'ha_cf', nullif(trim(coalesce(i.codice_fiscale, '')), '') is not null, 'tessera_scade_il', i.tessera_scade_il, 'qualifica', i.asi_qualifica,
        'certificato_scade_il', (select max(c.scade_il) from certificati c where c.iscritto_id = i.id)) order by i.cognome, i.nome)
      from iscritti i where (i.tessera_scade_il >= oggi or i.asi_qualifica in ('D', 'T')) and (i.tessera_asi_numero is null or i.tessera_asi_stagione is distinct from stagione)), '[]'::jsonb),
    'fatte', (select count(*) from iscritti i where i.tessera_asi_numero is not null and i.tessera_asi_stagione is not distinct from stagione),
    'registro', coalesce((select jsonb_agg(x.j order by x.quando desc) from (select r.quando, jsonb_build_object('quando', r.quando, 'azione', r.azione, 'esito', r.esito, 'codice_tessera', r.codice_tessera, 'dettaglio', r.dettaglio,
        'persona', (select i.cognome || ' ' || i.nome from iscritti i where i.id = r.iscritto_id)) as j from asi_registro r order by r.quando desc limit 12) x), '[]'::jsonb));
end $$;


do $$ declare f text; begin
  foreach f in array array['asi_persona(uuid)', 'asi_persona_imposta(uuid, text, text)', 'asi_dati_per(uuid)', 'asi_stato()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
