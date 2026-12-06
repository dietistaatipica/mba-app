-- 53: collegamenti a Instagram e YouTube della scuola, impostati dal responsabile. Dopo il 52. Si puo' rilanciare.
insert into testi (chiave, valore) values ('instagram', '') on conflict (chiave) do nothing;

create or replace function social() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('instagram', nullif((select valore from testi where chiave = 'instagram'), ''), 'youtube', nullif((select valore from testi where chiave = 'youtube_canale'), ''))
$$;
grant execute on function social() to anon, authenticated;

create or replace function imposta_social(instagram_url text, youtube_url text) returns void
language plpgsql security definer set search_path = public as $$
declare ig text := nullif(trim(coalesce(instagram_url, '')), ''); yt text := nullif(trim(coalesce(youtube_url, '')), '');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  -- "@mutinabeach" o "mutinabeach" diventano il link completo
  if ig is not null and ig !~ '^https://' then ig := 'https://www.instagram.com/' || regexp_replace(ig, '^@', '') || '/'; end if;
  if ig is not null and ig !~ '^https://(www\.)?instagram\.com/[A-Za-z0-9_.]+/?$' then raise exception 'Scrivi il nome della pagina Instagram (es. @mutinabeachacademy) o il suo link'; end if;
  if yt is not null and yt !~ '^https://(www\.|m\.)?youtube\.com/' then raise exception 'Incolla il link del canale YouTube (https://www.youtube.com/@...)'; end if;
  insert into testi (chiave, valore) values ('instagram', coalesce(ig, '')), ('youtube_canale', coalesce(yt, '')) on conflict (chiave) do update set valore = excluded.valore;
end $$;
revoke execute on function imposta_social(text, text) from public, anon;
grant execute on function imposta_social(text, text) to authenticated;
select 'ok: Instagram e YouTube collegati' as esito, social() as collegamenti;
