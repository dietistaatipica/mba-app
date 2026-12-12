-- 90: sezione "Solleciti": chi si allena ma non e' ancora entrato nell'app. Dopo l'89. Si puo' rilanciare. Solo lettura.
-- "Si allena" = ha un abbonamento che non e' ancora finito (anche quello del 2° quadrimestre gia' comprato).
create or replace function senza_app() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; fino text;
begin
  if ruolo_corrente() <> 'admin' then raise exception 'Solo il responsabile'; end if;
  begin fino := (select valore from testi where chiave = 'benvenuto_fino_al'); exception when others then fino := null; end;
  return jsonb_build_object('buono_fino_al', fino, 'persone', coalesce((select jsonb_agg(jsonb_build_object(
      'id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'sede_id', i.sede_id,
      'cellulare', coalesce(nullif(trim(i.cellulare), ''), nullif(trim(i.genitore_cellulare), '')),
      'del_genitore', nullif(trim(coalesce(i.cellulare, '')), '') is null and nullif(trim(coalesce(i.genitore_cellulare, '')), '') is not null,
      'senza_email', nullif(trim(coalesce(i.email, '')), '') is null) order by i.cognome, i.nome)
    from iscritti i
    where i.utente_id is null
      and exists (select 1 from abbonamenti a where a.iscritto_id = i.id and a.al >= oggi)), '[]'::jsonb));
end $$;
revoke execute on function senza_app() from public, anon;
grant execute on function senza_app() to authenticated;
