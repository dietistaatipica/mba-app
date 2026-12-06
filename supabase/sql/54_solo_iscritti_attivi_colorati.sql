-- 54: nei tornei FIPAV e AIBVC si colorano solo gli iscritti veri della Mutina Beach Academy:
-- chi ha un abbonamento o un Pak 11 in corso adesso (anche sospeso). Non chi ha solo una scheda (ex iscritti, prove, responsabili). Dopo il 53.
create or replace function nostri_giocatori(nomi text[]) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  if coalesce(array_length(nomi, 1), 0) > 600 then nomi := nomi[1:600]; end if;
  return coalesce((select array_agg(distinct n) from unnest(nomi) n
    where chiave_nome(n) is not null and position(' ' in chiave_nome(n)) > 0
      and exists (select 1 from iscritti i join abbonamenti ab on ab.iscritto_id = i.id
                  where chiave_nome(i.nome || ' ' || i.cognome) = chiave_nome(n) and ab.dal <= oggi and ab.al >= oggi)), '{}');
end $$;
revoke execute on function nostri_giocatori(text[]) from public, anon;
grant execute on function nostri_giocatori(text[]) to authenticated;
select 'ok: colorati solo gli iscritti con abbonamento in corso' as esito,
  (select count(distinct i.id) from iscritti i join abbonamenti ab on ab.iscritto_id = i.id where ab.dal <= current_date and ab.al >= current_date) as iscritti_colorabili;
