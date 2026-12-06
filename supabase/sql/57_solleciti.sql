-- 57: l'app si ricorda dei solleciti su WhatsApp (rate, importi da APPpalestre, early bird):
-- dopo il primo il tasto diventa "Risollecita" con la data dell'ultimo. Dopo il 56. Si puo' rilanciare.
create table if not exists solleciti (
  chiave text primary key, quante int not null default 1, primo_il timestamptz not null default now(), ultimo_il timestamptz not null default now(), da uuid
);
alter table solleciti enable row level security;

create or replace function sollecito_fatto(chiave_data text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s solleciti%rowtype;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile'; end if;
  if chiave_data !~ '^[a-z_]+:[A-Za-z0-9-]{1,60}$' then raise exception 'Sollecito non valido'; end if;
  insert into solleciti (chiave, da) values (chiave_data, auth.uid())
  on conflict (chiave) do update set quante = solleciti.quante + 1, ultimo_il = now(), da = auth.uid()
  returning * into s;
  return jsonb_build_object('quante', s.quante, 'ultimo_il', s.ultimo_il);
end $$;
revoke execute on function sollecito_fatto(text) from public, anon;
grant execute on function sollecito_fatto(text) to authenticated;

create or replace function solleciti_di(chiavi text[]) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_object_agg(chiave, jsonb_build_object('quante', quante, 'ultimo_il', ultimo_il)) from solleciti where chiave = any(chiavi)), '{}'::jsonb);
end $$;
revoke execute on function solleciti_di(text[]) from public, anon;
grant execute on function solleciti_di(text[]) to authenticated;
select 'ok: solleciti ricordati' as esito;
