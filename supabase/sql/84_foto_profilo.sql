-- 84. FOTO PROFILO per iscritti e squadra (allenatori e collaboratori).
-- Ognuno carica la sua foto dalla sua pagina. La vedono tutti quelli che entrano nell'app.
-- Per chi ha meno di 18 anni serve la spunta "il genitore è d'accordo".
-- Le foto stanno nella cartella privata "foto-profilo": si aprono solo con link temporanei,
-- e solo da chi è entrato nell'app. Si può rieseguire senza danni.

alter table iscritti add column if not exists foto text;
alter table iscritti add column if not exists foto_genitore_ok boolean not null default false;
alter table collaboratori add column if not exists foto text;

insert into storage.buckets (id, name, public) values ('foto-profilo', 'foto-profilo', false) on conflict (id) do nothing;
do $$ begin
  update storage.buckets set file_size_limit = 3145728, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'] where id = 'foto-profilo';
exception when undefined_column then null; end $$;
drop policy if exists "foto profilo: chi e' nell'app le vede" on storage.objects;
create policy "foto profilo: chi e' nell'app le vede" on storage.objects for select to authenticated using (bucket_id = 'foto-profilo');
drop policy if exists "foto profilo: ognuno carica la sua" on storage.objects;
create policy "foto profilo: ognuno carica la sua" on storage.objects for insert to authenticated
  with check (bucket_id = 'foto-profilo' and split_part(name, '/', 1) = auth.uid()::text);
drop policy if exists "foto profilo: ognuno sostituisce la sua" on storage.objects;
create policy "foto profilo: ognuno sostituisce la sua" on storage.objects for update to authenticated
  using (bucket_id = 'foto-profilo' and split_part(name, '/', 1) = auth.uid()::text);
drop policy if exists "foto profilo: ognuno toglie la sua" on storage.objects;
create policy "foto profilo: ognuno toglie la sua" on storage.objects for delete to authenticated
  using (bucket_id = 'foto-profilo' and (split_part(name, '/', 1) = auth.uid()::text or ruolo_corrente() = 'admin'));

-- La mia foto: quella della mia scheda iscritto e/o della mia scheda in squadra (sempre la persona vera, mai "guarda come").
create or replace function mia_foto() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare i iscritti%rowtype; col uuid := mio_collaboratore_id(); fc text;
begin
  select * into i from iscritti where utente_id = auth.uid();
  if col is not null then select foto into fc from collaboratori where id = col; end if;
  return jsonb_build_object(
    'percorso', coalesce(i.foto, fc),
    'iscritto', i.id is not null, 'squadra', col is not null,
    'minorenne', i.nato_il is not null and i.nato_il > (now() at time zone 'Europe/Rome')::date - interval '18 years',
    'genitore_ok', coalesce(i.foto_genitore_ok, false),
    'nome', coalesce(i.nome, (select nome from collaboratori where id = col)), 'cognome', i.cognome);
end $$;

-- Metto (o tolgo, con percorso vuoto) la mia foto.
create or replace function imposta_mia_foto(percorso text, genitore_ok boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype; col uuid := mio_collaboratore_id(); p text := nullif(trim(coalesce(percorso, '')), '');
begin
  if auth.uid() is null then raise exception 'Entra nell''app per mettere la foto'; end if;
  if p is not null and split_part(p, '/', 1) <> auth.uid()::text then raise exception 'Foto non valida: caricala di nuovo'; end if;
  select * into i from iscritti where utente_id = auth.uid();
  if i.id is null and col is null then raise exception 'Non trovo la tua scheda'; end if;
  if p is not null and i.id is not null and i.nato_il is not null
     and i.nato_il > (now() at time zone 'Europe/Rome')::date - interval '18 years' and not coalesce(genitore_ok, false) then
    raise exception 'Hai meno di 18 anni: serve la spunta "il genitore è d''accordo"';
  end if;
  if i.id is not null then update iscritti set foto = p, foto_genitore_ok = case when p is null then false else coalesce(genitore_ok, false) end where id = i.id; end if;
  if col is not null then update collaboratori set foto = p where id = col; end if;
end $$;

-- Le foto di più iscritti insieme (per le liste presenze, i gruppi, le schede): { id: percorso }.
create or replace function foto_iscritti(ids uuid[]) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(id, foto), '{}'::jsonb) from iscritti
  where auth.uid() is not null and id = any(coalesce(ids, '{}')) and foto is not null
$$;

-- Le foto della squadra: { id collaboratore: percorso }.
create or replace function foto_squadra() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(id, foto), '{}'::jsonb) from collaboratori where auth.uid() is not null and foto is not null
$$;

do $$ declare f text; begin
  foreach f in array array['mia_foto()', 'imposta_mia_foto(text, boolean)', 'foto_iscritti(uuid[])', 'foto_squadra()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
