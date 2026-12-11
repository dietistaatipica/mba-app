-- 83. PROGETTI (AL POSTO DI TRELLO) E PROMEMORIA
-- Le cose da fare sono di due tipi:
--   progetto  : scheda grande con stato (idee, da fare, in corso, fatto), checklist, aggiornamenti, stellina "importante";
--   promemoria: cosa veloce da una riga (anche quelle che crea l'app).
-- Le schede importate da Trello diventano progetti, con lo stato che avevano su Trello.
-- Si può rieseguire senza danni.

alter table compiti add column if not exists tipo text not null default 'promemoria';
alter table compiti add column if not exists stato text not null default 'da_fare';
alter table compiti add column if not exists importante boolean not null default false;
do $$ begin
  alter table compiti add constraint compiti_tipo_ok check (tipo in ('progetto', 'promemoria'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table compiti add constraint compiti_stato_ok check (stato in ('idee', 'da_fare', 'in_corso', 'fatto'));
exception when duplicate_object then null; end $$;

create table if not exists compiti_aggiornamenti (
  id uuid primary key default gen_random_uuid(),
  compito_id uuid not null references compiti(id) on delete cascade,
  testo text not null,
  autore uuid references utenti(id) on delete set null,
  autore_nome text,
  creato_il timestamptz not null default now()
);
create index if not exists compiti_aggiornamenti_compito on compiti_aggiornamenti (compito_id, creato_il);
alter table compiti_aggiornamenti enable row level security;
revoke all on compiti_aggiornamenti from anon, authenticated;

-- Le schede di Trello: progetti, con lo stato della loro lista su Trello (solo la prima volta).
update compiti c set tipo = 'progetto', stato = case when c.fatto_il is not null then 'fatto' else t.stato end
from (values
  ('trello:QU9OgcgR', 'idee'),
  ('trello:FW8pGwk9', 'idee'),
  ('trello:2nLzA6ko', 'da_fare'),
  ('trello:cga30p9x', 'da_fare'),
  ('trello:8qmDMT2z', 'da_fare'),
  ('trello:RUokbEvj', 'da_fare'),
  ('trello:RbAFR163', 'idee'),
  ('trello:abuxi1l5', 'idee'),
  ('trello:yK9y08bL', 'idee'),
  ('trello:obRXR95a', 'idee'),
  ('trello:i3zUbjCA', 'idee'),
  ('trello:E7PTdnHB', 'da_fare'),
  ('trello:HFGLN064', 'da_fare'),
  ('trello:qOJoasiY', 'da_fare'),
  ('trello:HdBipzF6', 'da_fare'),
  ('trello:bBQgW2KU', 'in_corso'),
  ('trello:T97dJVlx', 'in_corso'),
  ('trello:0RCJcHOi', 'in_corso'),
  ('trello:5A0kW0Zp', 'in_corso'),
  ('trello:m9zuCZPt', 'in_corso')
) as t(chiave, stato)
where c.chiave = t.chiave and c.tipo = 'promemoria';
-- Quelle con una checklist scritta a mano diventano progetti anche loro.
update compiti set tipo = 'progetto' where tipo = 'promemoria' and jsonb_array_length(checklist) >= 2 and (chiave is null or chiave like 'trello:%');
update compiti set stato = 'fatto' where fatto_il is not null and stato <> 'fatto';

create or replace function compito_salva(dati jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare me uuid := mio_collaboratore_id(); adm boolean := ruolo_corrente() = 'admin' or ha_permesso('tutte_le_cose_da_fare'); c compiti%rowtype; nuovo uuid;
  tit text := nullif(trim(coalesce(dati->>'titolo', '')), ''); a uuid := nullif(dati->>'assegnato_a', '')::uuid;
  priv boolean := coalesce((dati->>'privato')::boolean, false); rip text := coalesce(nullif(dati->>'ripeti', ''), 'no');
  scad date := nullif(dati->>'scade_il', '')::date; k collaboratori%rowtype; chi text;
  coin uuid[] := coalesce((select array_agg(distinct x::uuid) from jsonb_array_elements_text(coalesce(dati->'coinvolti', '[]'::jsonb)) x where x <> ''), '{}');
  et text := nullif(trim(coalesce(dati->>'etichetta', '')), ''); prima uuid[] := '{}';
  tp text := coalesce(nullif(dati->>'tipo', ''), 'promemoria'); imp boolean := coalesce((dati->>'importante')::boolean, false);
  st text := nullif(dati->>'stato', '');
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
    update compiti set titolo = left(tit, 200), nota = nullif(trim(coalesce(dati->>'nota', '')), ''), scade_il = scad, assegnato_a = a, coinvolti = coin, etichetta = et, privato = priv, ripeti = rip,
      tipo = case when dati ? 'tipo' then tp else c.tipo end, importante = case when dati ? 'importante' then imp else c.importante end where id = c.id;
    nuovo := c.id;
  else
    insert into compiti (titolo, nota, scade_il, assegnato_a, coinvolti, etichetta, privato, ripeti, creato_da, tipo, importante, stato)
    values (left(tit, 200), nullif(trim(coalesce(dati->>'nota', '')), ''), scad, a, coin, et, priv, rip, auth.uid(), tp, imp, coalesce(st, 'da_fare')) returning id into nuovo;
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

create or replace function compiti_lista() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; me uuid := mio_collaboratore_id();
begin
  if auth.uid() is null or (ruolo_corrente() is distinct from 'admin' and ruolo_corrente() is distinct from 'coach' and me is null) then raise exception 'Area riservata alla squadra'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'titolo', c.titolo, 'nota', c.nota, 'scade_il', c.scade_il, 'assegnato_a', c.assegnato_a,
      'assegnato_nome', k.nome, 'privato', c.privato, 'ripeti', c.ripeti, 'fatto_il', c.fatto_il, 'creato_il', c.creato_il,
      'mio', c.assegnato_a = me or me = any(c.coinvolti) or (c.assegnato_a is null and c.creato_da = auth.uid()), 'scritto_da_me', c.creato_da = auth.uid(),
      'coinvolti', c.coinvolti, 'coinvolti_nomi', (select coalesce(jsonb_agg(x.nome order by x.nome), '[]'::jsonb) from collaboratori x where x.id = any(c.coinvolti)),
      'etichetta', c.etichetta, 'in_ritardo', c.fatto_il is null and c.scade_il < oggi, 'automatico', c.chiave is not null and c.chiave not like 'trello:%', 'da_trello', c.chiave like 'trello:%', 'checklist', coalesce(c.checklist, '[]'::jsonb), 'tipo', c.tipo, 'stato', c.stato, 'importante', c.importante,
      'aggiornamenti', (select count(*) from compiti_aggiornamenti u where u.compito_id = c.id))
      order by (c.fatto_il is not null), c.scade_il nulls last, c.creato_il)
    from compiti c left join collaboratori k on k.id = c.assegnato_a
    where compito_visibile(c) and (c.fatto_il is null or c.fatto_il > now() - interval '30 days')), '[]'::jsonb);
end $$;

-- Sposta un progetto di colonna. "Fatto" lo spunta; tornare indietro lo rimette da fare.
create or replace function compito_stato(compito uuid, nuovo_stato text) returns void
language plpgsql security definer set search_path = public as $$
declare c compiti%rowtype;
begin
  select * into c from compiti where id = compito;
  if c.id is null or not compito_visibile(c) then raise exception 'Cosa da fare non trovata'; end if;
  if nuovo_stato not in ('idee', 'da_fare', 'in_corso', 'fatto') then raise exception 'Stato non valido'; end if;
  if not (ruolo_corrente() = 'admin' or ha_permesso('tutte_le_cose_da_fare') or c.creato_da = auth.uid()
          or c.assegnato_a = mio_collaboratore_id() or mio_collaboratore_id() = any(c.coinvolti) or c.assegnato_a is null) then
    raise exception 'Non puoi spostare questo progetto';
  end if;
  update compiti set stato = nuovo_stato,
    fatto_il = case when nuovo_stato = 'fatto' then coalesce(fatto_il, now()) else null end,
    fatto_da = case when nuovo_stato = 'fatto' then coalesce(fatto_da, auth.uid()) else null end
  where id = compito;
end $$;

-- Gli aggiornamenti di un progetto (come i commenti di Trello).
create or replace function aggiornamenti_compito(compito uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c compiti%rowtype;
begin
  select * into c from compiti where id = compito;
  if c.id is null or not compito_visibile(c) then raise exception 'Cosa da fare non trovata'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', u.id, 'testo', u.testo, 'autore', u.autore_nome, 'creato_il', u.creato_il, 'mio', u.autore = auth.uid()) order by u.creato_il desc)
    from compiti_aggiornamenti u where u.compito_id = compito), '[]'::jsonb);
end $$;

create or replace function aggiungi_aggiornamento(compito uuid, testo_dato text) returns void
language plpgsql security definer set search_path = public as $$
declare c compiti%rowtype; chi text;
begin
  select * into c from compiti where id = compito;
  if c.id is null or not compito_visibile(c) then raise exception 'Cosa da fare non trovata'; end if;
  if nullif(trim(testo_dato), '') is null then raise exception 'Scrivi l''aggiornamento'; end if;
  chi := coalesce((select nome from collaboratori where id = mio_collaboratore_id()), case when ruolo_corrente() = 'admin' then 'Responsabile' else 'Squadra' end);
  insert into compiti_aggiornamenti (compito_id, testo, autore, autore_nome) values (compito, left(trim(testo_dato), 1000), auth.uid(), chi);
end $$;

-- Una cosa da fare spuntata dal pallino: per i progetti vale come "Fatto" (e viceversa).
create or replace function compiti_stato_allineato() returns trigger
language plpgsql as $$
begin
  if new.fatto_il is not null and new.stato <> 'fatto' then new.stato := 'fatto'; end if;
  if new.fatto_il is null and new.stato = 'fatto' then new.stato := 'da_fare'; end if;
  return new;
end $$;
drop trigger if exists compiti_stato_allineato on compiti;
create trigger compiti_stato_allineato before insert or update of fatto_il, stato on compiti for each row execute function compiti_stato_allineato();

do $$ declare f text; begin
  foreach f in array array['compito_salva(jsonb)', 'compiti_lista()', 'compito_stato(uuid, text)', 'aggiornamenti_compito(uuid)', 'aggiungi_aggiornamento(uuid, text)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
