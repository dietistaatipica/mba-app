-- 52: nei tornei FIPAV e AIBVC l'app colora le coppie con giocatori della scuola. Dopo il 51. Si puo' rilanciare.
-- Riceve i nomi letti da lista d'ingresso e tabellone e restituisce solo quelli che corrispondono a un iscritto (nome e cognome, in qualsiasi ordine).
create or replace function nostri_giocatori(nomi text[]) returns text[]
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  if coalesce(array_length(nomi, 1), 0) > 600 then nomi := nomi[1:600]; end if;
  return coalesce((select array_agg(distinct n) from unnest(nomi) n
    where chiave_nome(n) is not null and position(' ' in chiave_nome(n)) > 0
      and exists (select 1 from iscritti i where chiave_nome(i.nome || ' ' || i.cognome) = chiave_nome(n))), '{}');
end $$;
revoke execute on function nostri_giocatori(text[]) from public, anon;
grant execute on function nostri_giocatori(text[]) to authenticated;
create index if not exists iscritti_chiave_nome on iscritti (chiave_nome(nome || ' ' || cognome));
select 'ok: giocatori della scuola colorati nei tornei' as esito;

-- =========== DIRETTE YOUTUBE dei tornei della scuola
-- Nell'evento si incolla il link della diretta (quello che YouTube da' quando si programma la live): l'app mostra il riquadro "Diretta" a tutti.
alter table eventi add column if not exists diretta_url text;
do $$ begin
  alter table eventi add constraint eventi_diretta_youtube check (diretta_url is null or diretta_url ~ '^https://(www\.|m\.)?(youtube\.com|youtu\.be)/');
exception when duplicate_object then null; end $$;
insert into testi (chiave, valore) values ('youtube_canale', '') on conflict (chiave) do nothing;

create or replace function dirette() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then null else jsonb_build_object(
    'canale', nullif((select valore from testi where chiave = 'youtube_canale'), ''),
    'dirette', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'nome', e.nome, 'tipo', e.tipo, 'inizia', e.inizia, 'finisce', e.finisce, 'url', e.diretta_url) order by e.inizia)
      from eventi e where e.diretta_url is not null and not e.annullato
        and now() between e.inizia - interval '7 days' and coalesce(e.finisce, e.inizia) + interval '14 hours'), '[]'::jsonb)) end
$$;
revoke execute on function dirette() from public, anon;
grant execute on function dirette() to authenticated;

create or replace function imposta_canale_youtube(url text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if nullif(trim(url), '') is not null and trim(url) !~ '^https://(www\.|m\.)?youtube\.com/' then raise exception 'Incolla il link del canale YouTube (https://www.youtube.com/@...)'; end if;
  insert into testi (chiave, valore) values ('youtube_canale', coalesce(trim(url), '')) on conflict (chiave) do update set valore = excluded.valore;
end $$;
revoke execute on function imposta_canale_youtube(text) from public, anon;
grant execute on function imposta_canale_youtube(text) to authenticated;
select 'ok: dirette YouTube pronte' as esito;
