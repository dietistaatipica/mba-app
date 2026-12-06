-- 75. COSA PUÒ FARE OGNI PERSONA DELLA SQUADRA
-- Davis decide, dalla sezione "Squadra", cosa può fare ogni collaboratore (allenatori, segreteria, project manager...).
-- Permessi:
--   tutte_le_cose_da_fare : vede tutte le cose da fare della squadra (non quelle "solo per me"), le crea e le affida a chiunque,
--                           le modifica e le spunta. Cancella solo quelle scritte da lui.
--   email_scadenze        : ogni mattina riceve un'email con le scadenze di tutti (in ritardo, oggi, prossimi 7 giorni).
-- La "segreteria" (vede tutto come il responsabile tranne i compensi) resta com'era (imposta_segreteria).
-- Si può rieseguire senza danni.

alter table collaboratori add column if not exists permessi text[] not null default '{}';

create or replace function ha_permesso(permesso text) returns boolean
language sql stable security definer set search_path = public as $$
  select ruolo_corrente() = 'admin'
      or exists (select 1 from collaboratori k where k.id = mio_collaboratore_id() and k.attivo and permesso = any(k.permessi))
$$;

-- Davis sceglie i permessi di una persona.
create or replace function collaboratore_permessi(collaboratore uuid, permessi_dati text[]) returns void
language plpgsql security definer set search_path = public as $$
declare ammessi text[] := array['tutte_le_cose_da_fare', 'email_scadenze'];
begin
  if ruolo_corrente() is distinct from 'admin' or e_segreteria() then raise exception 'Solo il responsabile'; end if;
  if exists (select 1 from unnest(coalesce(permessi_dati, '{}')) x where not (x = any(ammessi))) then raise exception 'Permesso sconosciuto'; end if;
  update collaboratori set permessi = (select coalesce(array_agg(distinct x order by x), '{}') from unnest(coalesce(permessi_dati, '{}')) x) where id = collaboratore;
  if not found then raise exception 'Persona non trovata'; end if;
end $$;

-- Chi ha "tutte le cose da fare" le vede come il responsabile (tranne quelle "solo per me" degli altri).
create or replace function compito_visibile(c compiti) returns boolean
language sql stable security definer set search_path = public as $$
  select case when c.privato then c.creato_da = auth.uid()
              when ruolo_corrente() = 'admin' or ha_permesso('tutte_le_cose_da_fare') then true
              else c.creato_da = auth.uid() or (c.assegnato_a is not null and c.assegnato_a = mio_collaboratore_id()) or mio_collaboratore_id() = any(c.coinvolti) end
$$;

create or replace function compito_salva(dati jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare me uuid := mio_collaboratore_id(); adm boolean := ruolo_corrente() = 'admin' or ha_permesso('tutte_le_cose_da_fare'); c compiti%rowtype; nuovo uuid;
  tit text := nullif(trim(coalesce(dati->>'titolo', '')), ''); a uuid := nullif(dati->>'assegnato_a', '')::uuid;
  priv boolean := coalesce((dati->>'privato')::boolean, false); rip text := coalesce(nullif(dati->>'ripeti', ''), 'no');
  scad date := nullif(dati->>'scade_il', '')::date; k collaboratori%rowtype; chi text;
  coin uuid[] := coalesce((select array_agg(distinct x::uuid) from jsonb_array_elements_text(coalesce(dati->'coinvolti', '[]'::jsonb)) x where x <> ''), '{}');
  et text := nullif(trim(coalesce(dati->>'etichetta', '')), ''); prima uuid[] := '{}';
begin
  if auth.uid() is null or (not adm and ruolo_corrente() is distinct from 'coach' and me is null) then raise exception 'Area riservata alla squadra'; end if;
  if tit is null then raise exception 'Scrivi cosa c''è da fare'; end if;
  if rip <> 'no' and scad is null then raise exception 'Per ripetere un compito serve una scadenza'; end if;
  if priv then a := me; coin := '{}'; end if;                 -- le cose personali restano a chi le scrive
  if a is null and array_length(coin, 1) > 0 then a := coin[1]; end if;
  coin := array_remove(coin, a);
  if not adm and (a is distinct from me or array_length(coin, 1) > 0) then raise exception 'Puoi segnare solo cose da fare per te'; end if;
  if exists (select 1 from unnest(coin) x where not exists (select 1 from collaboratori where id = x)) then raise exception 'Persona non trovata'; end if;
  if a is not null and not exists (select 1 from collaboratori where id = a) then raise exception 'Persona non trovata'; end if;
  if nullif(dati->>'id', '') is not null then
    select * into c from compiti where id = (dati->>'id')::uuid;
    if c.id is null or not compito_visibile(c) or not (adm or c.creato_da = auth.uid()) then raise exception 'Compito non trovato'; end if;
    prima := c.coinvolti || coalesce(c.assegnato_a, '00000000-0000-0000-0000-000000000000'::uuid);
    update compiti set titolo = left(tit, 200), nota = nullif(trim(coalesce(dati->>'nota', '')), ''), scade_il = scad, assegnato_a = a, coinvolti = coin, etichetta = et, privato = priv, ripeti = rip where id = c.id;
    nuovo := c.id;
  else
    insert into compiti (titolo, nota, scade_il, assegnato_a, coinvolti, etichetta, privato, ripeti, creato_da)
    values (left(tit, 200), nullif(trim(coalesce(dati->>'nota', '')), ''), scad, a, coin, et, priv, rip, auth.uid()) returning id into nuovo;
  end if;
  -- chi riceve un compito nuovo (non suo) lo sa subito
  chi := coalesce((select nome from collaboratori where id = me), 'Il responsabile');
  for k in select * from collaboratori where (id = a or id = any(coin)) and id is distinct from me and not (id = any(prima)) loop
    perform accoda_email(k.email, split_part(k.nome, ' ', 1), 'Nuova cosa da fare: ' || left(tit, 80),
      format(E'Ciao %s,\n%s ti ha affidato una cosa da fare:\n\n%s%s%s\n\nLa trovi nell''app, alla voce "Cose da fare": quando l''hai fatta, toccala per spuntarla.',
        split_part(k.nome, ' ', 1), chi, tit, case when scad is not null then E'\nEntro ' || data_it(scad) else '' end,
        case when nullif(trim(coalesce(dati->>'nota', '')), '') is not null then E'\n' || trim(dati->>'nota') else '' end), 'compito_nuovo');
  end loop;
  return nuovo;
end $$;

create or replace function compito_fatto(compito uuid, fatto boolean default true) returns void
language plpgsql security definer set search_path = public as $$
declare c compiti%rowtype; me uuid := mio_collaboratore_id(); oggi date := (now() at time zone 'Europe/Rome')::date; prossima date;
begin
  select * into c from compiti where id = compito for update;
  if c.id is null or not compito_visibile(c) then raise exception 'Compito non trovato'; end if;
  if not (ruolo_corrente() = 'admin' or ha_permesso('tutte_le_cose_da_fare') or c.creato_da = auth.uid() or c.assegnato_a = me or me = any(c.coinvolti)) then raise exception 'Lo può spuntare solo chi lo deve fare'; end if;
  if fatto then
    if c.fatto_il is not null then return; end if;
    update compiti set fatto_il = now(), fatto_da = auth.uid() where id = c.id;
    if c.ripeti <> 'no' and not exists (select 1 from compiti where origine_id = c.id) then
      prossima := c.scade_il;
      loop
        prossima := (prossima + case c.ripeti when 'giornaliero' then interval '1 day' when 'settimanale' then interval '7 days' else interval '1 month' end)::date;
        exit when prossima > oggi;
      end loop;
      insert into compiti (titolo, nota, scade_il, assegnato_a, coinvolti, etichetta, privato, ripeti, origine_id, creato_da)
      values (c.titolo, c.nota, prossima, c.assegnato_a, c.coinvolti, c.etichetta, c.privato, c.ripeti, c.id, c.creato_da);
    end if;
  else
    update compiti set fatto_il = null, fatto_da = null where id = c.id;
    delete from compiti where origine_id = c.id and fatto_il is null;
  end if;
end $$;

-- La squadra ora dice anche i permessi di ognuno.
create or replace function squadra() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then
    if mio_collaboratore_id() is null then raise exception 'Area riservata alla squadra'; end if;
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'nome', c.nome, 'email', case when ruolo_corrente() = 'admin' then c.email end, 'cosa_fa', c.cosa_fa,
      'allenatore', c.coach_id is not null, 'attivo', c.attivo, 'io', c.id = mio_collaboratore_id(), 'permessi', c.permessi,
      'in_app', exists (select 1 from auth.users u where lower(u.email) = lower(c.email)) or (c.coach_id is not null and exists (select 1 from coach k where k.id = c.coach_id and k.utente_id is not null)),
      'segreteria', exists (select 1 from auth.users u join utenti t on t.id = u.id where lower(u.email) = lower(c.email) and t.segreteria))
      order by c.attivo desc, (c.coach_id is null), c.nome) from collaboratori c where c.attivo or ruolo_corrente() = 'admin'), '[]'::jsonb);
end $$;

create or replace function mia_squadra() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('segreteria', e_segreteria(), 'collaboratore_id', mio_collaboratore_id(), 'coach_id', mio_coach_id(),
    'riepilogo', exists (select 1 from riepilogo_mattino r where r.utente_id = auth.uid()),
    'permessi', coalesce((select k.permessi from collaboratori k where k.id = mio_collaboratore_id()), '{}'))
$$;

-- Ogni mattina, a chi ha "email_scadenze": le scadenze di tutta la squadra.
create or replace function manda_scadenze_squadra() returns int
language plpgsql security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; k record; ritardo text; adesso text; presto text; n int := 0;
begin
  select string_agg('• ' || c.titolo || ' – ' || coalesce(p.nome, 'tutta la squadra') || ', era per ' || data_it(c.scade_il), E'\n' order by c.scade_il) into ritardo
  from compiti c left join collaboratori p on p.id = c.assegnato_a where c.fatto_il is null and not c.privato and c.scade_il < oggi;
  select string_agg('• ' || c.titolo || ' – ' || coalesce(p.nome, 'tutta la squadra'), E'\n' order by c.titolo) into adesso
  from compiti c left join collaboratori p on p.id = c.assegnato_a where c.fatto_il is null and not c.privato and c.scade_il = oggi;
  select string_agg('• ' || to_char(c.scade_il, 'DD/MM') || ' ' || c.titolo || ' – ' || coalesce(p.nome, 'tutta la squadra'), E'\n' order by c.scade_il, c.titolo) into presto
  from compiti c left join collaboratori p on p.id = c.assegnato_a where c.fatto_il is null and not c.privato and c.scade_il between oggi + 1 and oggi + 7;
  if ritardo is null and adesso is null and presto is null then return 0; end if;
  for k in select id, nome, email from collaboratori where attivo and email is not null and 'email_scadenze' = any(permessi) loop
    if promemoria_uno('scadenze', k.id || ':' || oggi, k.email, split_part(k.nome, ' ', 1), 'Le scadenze della squadra',
        format(E'Ciao %s,\necco le scadenze di tutta la squadra MBA.\n%s%s%s\nLe trovi tutte nell''app, alla voce "Cose da fare" → "Tutte".',
          split_part(k.nome, ' ', 1),
          case when ritardo is not null then E'\n❗ IN RITARDO\n' || ritardo || E'\n' else '' end,
          case when adesso is not null then E'\n👉 OGGI\n' || adesso || E'\n' else '' end,
          case when presto is not null then E'\n📅 PROSSIMI 7 GIORNI\n' || presto || E'\n' else '' end)) then n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke execute on function manda_scadenze_squadra() from public, anon, authenticated;

do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'mba-scadenze';
  perform cron.schedule('mba-scadenze', '35 6 * * *', 'select public.manda_scadenze_squadra()');   -- 7:35 d'inverno in Italia
exception when others then raise notice 'Email delle scadenze non programmata (%).', sqlerrm;
end $$;

do $$ declare f text; begin
  foreach f in array array['ha_permesso(text)', 'collaboratore_permessi(uuid, text[])', 'compito_visibile(compiti)', 'compito_salva(jsonb)', 'compito_fatto(uuid, boolean)', 'squadra()', 'mia_squadra()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
