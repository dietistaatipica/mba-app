-- App MBA - Bacheca (foto e video degli iscritti) e "Cerco socio" (dopo i file 1-22). Si puo' rieseguire.

-- ====================================================================================================
-- BACHECA: la vede solo chi e' entrato nell'app. Il responsabile elimina; chiunque puo' segnalare.
create table if not exists bacheca (
  id uuid primary key default gen_random_uuid(), iscritto_id uuid references iscritti(id) on delete cascade, utente uuid not null,
  percorso text not null unique, tipo text not null check (tipo in ('foto', 'video')), testo text,
  creato_il timestamptz not null default now(), segnalazioni int not null default 0, nascosto boolean not null default false
);
create index if not exists bacheca_recenti on bacheca (creato_il desc);
create table if not exists bacheca_segnalazioni (post_id uuid not null references bacheca(id) on delete cascade, utente uuid not null, quando timestamptz not null default now(), primary key (post_id, utente));
alter table bacheca enable row level security;
alter table bacheca_segnalazioni enable row level security;

-- Lo spazio dei file: privato, 20 MB al massimo, solo foto e video.
do $$ begin
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets (id, name, public) values ('bacheca', 'bacheca', false) on conflict (id) do nothing;
    begin update storage.buckets set file_size_limit = 20971520, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'video/quicktime', 'video/webm'] where id = 'bacheca';
    exception when others then null; end;
    execute 'drop policy if exists bacheca_carica on storage.objects';
    execute $p$create policy bacheca_carica on storage.objects for insert to authenticated with check (bucket_id = 'bacheca' and (storage.foldername(name))[1] = auth.uid()::text)$p$;
    execute 'drop policy if exists bacheca_leggi on storage.objects';
    execute $p$create policy bacheca_leggi on storage.objects for select to authenticated using (bucket_id = 'bacheca')$p$;
    execute 'drop policy if exists bacheca_togli on storage.objects';
    execute $p$create policy bacheca_togli on storage.objects for delete to authenticated using (bucket_id = 'bacheca' and ((storage.foldername(name))[1] = auth.uid()::text or public.ruolo_corrente() = 'admin'))$p$;
  end if;
end $$;

create or replace function bacheca_pubblica(percorso_dato text, tipo_dato text, testo_dato text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; chi uuid := auth.uid(); oggi date := (now() at time zone 'Europe/Rome')::date; nuovo uuid;
begin
  if chi is null then raise exception 'Devi entrare nell''app'; end if;
  select * into io from iscritti where id = mio_iscritto_id();
  if io.id is null and ruolo_corrente() is distinct from 'admin' and ruolo_corrente() is distinct from 'coach' then raise exception 'Non trovo la tua scheda iscritto'; end if;
  if io.id is not null and io.nato_il is not null and io.nato_il > oggi - interval '18 years' and ruolo_corrente() is distinct from 'admin' then raise exception 'Chi ha meno di 18 anni puo'' guardare la bacheca ma non pubblicare'; end if;
  if tipo_dato not in ('foto', 'video') then raise exception 'Si pubblicano solo foto o video'; end if;
  if percorso_dato is null or position(chi::text || '/' in percorso_dato) <> 1 or percorso_dato like '%..%' then raise exception 'File non valido'; end if;
  if char_length(coalesce(testo_dato, '')) > 300 then raise exception 'Il testo e'' troppo lungo: massimo 300 caratteri'; end if;
  if (select count(*) from bacheca b where b.utente = chi and b.creato_il > now() - interval '24 hours') >= 5 and ruolo_corrente() is distinct from 'admin' then raise exception 'Hai gia'' pubblicato 5 volte oggi: riprova domani'; end if;
  insert into bacheca (iscritto_id, utente, percorso, tipo, testo) values (io.id, chi, percorso_dato, tipo_dato, nullif(trim(coalesce(testo_dato, '')), '')) returning id into nuovo;
  return nuovo;
end $$;
revoke execute on function bacheca_pubblica(text, text, text) from public, anon;
grant execute on function bacheca_pubblica(text, text, text) to authenticated;

create or replace function bacheca_leggi() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare chi uuid := auth.uid(); capo boolean := ruolo_corrente() = 'admin'; io iscritti%rowtype; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if chi is null then raise exception 'Devi entrare nell''app'; end if;
  select * into io from iscritti where id = mio_iscritto_id();
  return jsonb_build_object(
    'posso_pubblicare', capo or ruolo_corrente() = 'coach' or (io.id is not null and not (io.nato_il is not null and io.nato_il > oggi - interval '18 years')),
    'post', coalesce((select jsonb_agg(x.j order by x.quando desc) from (
      select b.creato_il as quando, jsonb_build_object('id', b.id, 'percorso', b.percorso, 'tipo', b.tipo, 'testo', b.testo, 'creato_il', b.creato_il,
        'autore', coalesce(i.nome || ' ' || left(i.cognome, 1) || '.', 'Mutina Beach Academy'), 'mio', b.utente = chi,
        'segnalato_da_me', exists (select 1 from bacheca_segnalazioni s where s.post_id = b.id and s.utente = chi),
        'segnalazioni', case when capo then b.segnalazioni end, 'nascosto', case when capo then b.nascosto end) as j
      from bacheca b left join iscritti i on i.id = b.iscritto_id where capo or not b.nascosto or b.utente = chi order by b.creato_il desc limit 40) x), '[]'::jsonb));
end $$;
revoke execute on function bacheca_leggi() from public, anon;
grant execute on function bacheca_leggi() to authenticated;

-- Segnalare un post: avvisa il responsabile; alla terza segnalazione il post si nasconde da solo finche' il responsabile non decide.
create or replace function bacheca_segnala(post uuid) returns void
language plpgsql security definer set search_path = public as $$
declare chi uuid := auth.uid(); b bacheca%rowtype; quante int;
begin
  if chi is null then raise exception 'Devi entrare nell''app'; end if;
  select * into b from bacheca where id = post for update;
  if b.id is null then raise exception 'Post non trovato'; end if;
  insert into bacheca_segnalazioni (post_id, utente) values (post, chi) on conflict do nothing;
  if not found then return; end if;
  select count(*) into quante from bacheca_segnalazioni where post_id = post;
  update bacheca set segnalazioni = quante, nascosto = nascosto or quante >= 3 where id = post;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Bacheca: post segnalato',
    format('Un post di %s è stato segnalato (%s).%s Lo trovi in Avvisi, nella bacheca.', coalesce((select i.nome || ' ' || i.cognome from iscritti i where i.id = b.iscritto_id), 'un allenatore'),
      case when quante = 1 then '1 segnalazione' else quante || ' segnalazioni' end, case when quante >= 3 then ' È stato nascosto in attesa della tua decisione.' else '' end));
end $$;
revoke execute on function bacheca_segnala(uuid) from public, anon;
grant execute on function bacheca_segnala(uuid) to authenticated;

-- Elimina un post (l'autore o il responsabile). Restituisce il percorso del file, che l'app cancella dallo spazio dei file.
create or replace function bacheca_elimina(post uuid) returns text
language plpgsql security definer set search_path = public as $$
declare b bacheca%rowtype;
begin
  select * into b from bacheca where id = post;
  if b.id is null then raise exception 'Post non trovato'; end if;
  if b.utente is distinct from auth.uid() and ruolo_corrente() is distinct from 'admin' then raise exception 'Puoi eliminare solo i tuoi post'; end if;
  delete from bacheca where id = post;
  return b.percorso;
end $$;
revoke execute on function bacheca_elimina(uuid) from public, anon;
grant execute on function bacheca_elimina(uuid) to authenticated;

create or replace function bacheca_ripristina(post uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  delete from bacheca_segnalazioni where post_id = post;
  update bacheca set nascosto = false, segnalazioni = 0 where id = post;
  if not found then raise exception 'Post non trovato'; end if;
end $$;
revoke execute on function bacheca_ripristina(uuid) from public, anon;
grant execute on function bacheca_ripristina(uuid) to authenticated;

-- ====================================================================================================
-- CERCO SOCIO: chi cerca un compagno per un torneo sceglie categoria e livello; chi cerca la stessa cosa viene avvisato.
create table if not exists cerca_socio (
  iscritto_id uuid primary key references iscritti(id) on delete cascade, genere text not null check (genere in ('M', 'F', 'X')), livello livello not null,
  nota text, mostra_numero boolean not null default true, creato_il timestamptz not null default now(), scade_il date not null
);
alter table cerca_socio enable row level security;

create or replace function cerca_socio_stato() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); oggi date := (now() at time zone 'Europe/Rome')::date; mia cerca_socio%rowtype;
begin
  if io is null then return null; end if;
  select * into mia from cerca_socio where iscritto_id = io and scade_il >= oggi;
  return jsonb_build_object(
    'mia', case when mia.iscritto_id is null then null else jsonb_build_object('genere', mia.genere, 'livello', mia.livello, 'nota', mia.nota, 'mostra_numero', mia.mostra_numero, 'scade_il', mia.scade_il) end,
    'in_tutto', (select count(*) from cerca_socio c where c.scade_il >= oggi and c.iscritto_id <> io),
    'come_me', case when mia.iscritto_id is null then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object('nome', i.nome || ' ' || i.cognome, 'livello', c.livello, 'genere', c.genere, 'nota', c.nota,
        'dal', c.creato_il, 'cellulare', case when c.mostra_numero then i.cellulare end) order by c.creato_il desc)
      from cerca_socio c join iscritti i on i.id = c.iscritto_id where c.iscritto_id <> io and c.scade_il >= oggi and c.genere = mia.genere and c.livello = mia.livello), '[]'::jsonb) end);
end $$;
revoke execute on function cerca_socio_stato() from public, anon;
grant execute on function cerca_socio_stato() to authenticated;

create or replace function cerco_socio(genere_dato text, livello_dato livello, nota_data text default null, mostra boolean default true) returns int
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; oggi date := (now() at time zone 'Europe/Rome')::date; prima cerca_socio%rowtype; r record; avvisati int := 0; categoria text;
begin
  select * into io from iscritti where id = mio_iscritto_id();
  if io.id is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  if io.nato_il is not null and io.nato_il > oggi - interval '18 years' then raise exception 'Per chi ha meno di 18 anni il socio lo cerca la segreteria: scrivici'; end if;
  if genere_dato not in ('M', 'F', 'X') or livello_dato is null then raise exception 'Scegli categoria e livello'; end if;
  if char_length(coalesce(nota_data, '')) > 140 then raise exception 'La nota e'' troppo lunga: massimo 140 caratteri'; end if;
  select * into prima from cerca_socio where iscritto_id = io.id;
  insert into cerca_socio (iscritto_id, genere, livello, nota, mostra_numero, creato_il, scade_il) values (io.id, genere_dato, livello_dato, nullif(trim(coalesce(nota_data, '')), ''), coalesce(mostra, true), now(), oggi + 14)
  on conflict (iscritto_id) do update set genere = excluded.genere, livello = excluded.livello, nota = excluded.nota, mostra_numero = excluded.mostra_numero, creato_il = now(), scade_il = excluded.scade_il;
  -- si avvisa solo alla prima ricerca o quando cambia la categoria: rinnovare la stessa ricerca non rimanda email
  if prima.iscritto_id is not null and prima.scade_il >= oggi and prima.genere = genere_dato and prima.livello = livello_dato then return 0; end if;
  categoria := case genere_dato when 'M' then 'maschile' when 'F' then 'femminile' else 'misto' end;
  for r in select i.email, i.nome from cerca_socio c join iscritti i on i.id = c.iscritto_id where c.iscritto_id <> io.id and c.scade_il >= oggi and c.genere = genere_dato and c.livello = livello_dato and i.email is not null loop
    begin
      perform accoda_email(r.email, r.nome, io.nome || ' cerca socio come te',
        format(E'Ciao %s,\nanche %s %s cerca socio per il %s, livello %s.%s\nApri l''app e guarda "Cerco socio": trovi come contattarvi.', r.nome, io.nome, left(io.cognome, 1) || '.', categoria,
          initcap(replace(livello_dato::text, '_', ' ')), case when nullif(trim(coalesce(nota_data, '')), '') is null then '' else E'\nHa scritto: "' || trim(nota_data) || '"' end), 'cerca_socio', false);
      avvisati := avvisati + 1;
    exception when undefined_function then null;
    end;
  end loop;
  return avvisati;
end $$;
revoke execute on function cerco_socio(text, livello, text, boolean) from public, anon;
grant execute on function cerco_socio(text, livello, text, boolean) to authenticated;

create or replace function socio_trovato() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from cerca_socio where iscritto_id = mio_iscritto_id();
end $$;
revoke execute on function socio_trovato() from public, anon;
grant execute on function socio_trovato() to authenticated;
