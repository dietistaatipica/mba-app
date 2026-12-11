-- 79. EXTRA DEGLI ALLENATORI E CONTATORI
-- Gli allenatori segnano un extra (giorno, tipo, cosa hanno fatto: delegato FIPAV, evento/torneo, lezione extra...).
-- Davis lo vede in "Compensi", decide quanto pagarlo e lo approva: solo allora entra nei compensi (diventa una voce).
-- Contatori del mese e della stagione per ogni allenatore: lezioni, di cui in sostituzione, deleghe, eventi, extra.
-- Si può rieseguire senza danni.

create table if not exists extra_allenatori (
  id uuid primary key default gen_random_uuid(),
  coach_id uuid not null references coach(id) on delete cascade,
  giorno date not null,
  tipo text not null default 'altro' check (tipo in ('delegato', 'evento', 'lezione', 'altro')),
  descrizione text not null,
  stato text not null default 'in_attesa' check (stato in ('in_attesa', 'approvato', 'non_pagato')),
  importo numeric(8,2),
  voce_id uuid references voci_compenso(id) on delete set null,
  creato_il timestamptz not null default now(),
  deciso_il timestamptz
);
create index if not exists extra_allenatori_coach on extra_allenatori (coach_id, giorno);
alter table extra_allenatori enable row level security;
revoke all on extra_allenatori from anon, authenticated;

create or replace function tipo_extra_nome(t text) returns text language sql immutable as $$
  select case t when 'delegato' then 'Delegato FIPAV' when 'evento' then 'Evento/torneo' when 'lezione' then 'Lezione extra' else 'Extra' end
$$;

-- L'allenatore segna un extra (per sé). Il responsabile può segnarlo per un allenatore.
create or replace function segna_extra(giorno_dato date, tipo_dato text, descrizione_data text, per_coach uuid default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare chi uuid; nuovo uuid;
begin
  if ruolo_corrente() = 'admin' and per_coach is not null then chi := per_coach; else chi := mio_coach_id(); end if;
  if chi is null then raise exception 'Solo gli allenatori segnano gli extra'; end if;
  if giorno_dato is null then raise exception 'Scegli il giorno'; end if;
  if giorno_dato > (now() at time zone 'Europe/Rome')::date + 60 then raise exception 'Il giorno è troppo avanti'; end if;
  if nullif(trim(descrizione_data), '') is null then raise exception 'Scrivi cosa hai fatto'; end if;
  insert into extra_allenatori (coach_id, giorno, tipo, descrizione)
  values (chi, giorno_dato, coalesce(nullif(tipo_dato, ''), 'altro'), left(trim(descrizione_data), 200)) returning id into nuovo;
  return nuovo;
end $$;

-- L'allenatore toglie un suo extra finché Davis non ha deciso.
create or replace function togli_extra(riga uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from extra_allenatori where id = riga and stato = 'in_attesa' and (coach_id = mio_coach_id() or ruolo_corrente() = 'admin');
  if not found then raise exception 'Non si può più togliere: il responsabile l''ha già deciso'; end if;
end $$;

-- Elenco: l'allenatore vede i suoi; il responsabile (non segreteria) vede tutti.
create or replace function extra_elenco(dal date default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id();
begin
  if r is null or r not in ('admin', 'coach') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  if r = 'admin' and e_segreteria() then raise exception 'Gli extra li vede solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'coach_id', e.coach_id, 'coach', c.nome, 'giorno', e.giorno, 'tipo', e.tipo,
      'tipo_nome', tipo_extra_nome(e.tipo), 'descrizione', e.descrizione, 'stato', e.stato, 'importo', e.importo, 'creato_il', e.creato_il, 'mio', e.coach_id = me)
      order by (e.stato = 'in_attesa') desc, e.giorno desc)
    from extra_allenatori e join coach c on c.id = e.coach_id
    where (r = 'admin' or e.coach_id = me)
      and (e.stato = 'in_attesa' or e.giorno >= coalesce(dal, (now() at time zone 'Europe/Rome')::date - 92))), '[]'::jsonb);
end $$;

-- Davis decide: importo e approvato (diventa una voce dei compensi), oppure non pagato.
create or replace function decidi_extra(riga uuid, approva boolean, importo_dato numeric default null) returns void
language plpgsql security definer set search_path = public as $$
declare e extra_allenatori%rowtype; v uuid;
begin
  if ruolo_corrente() is distinct from 'admin' or e_segreteria() then raise exception 'Decide solo il responsabile'; end if;
  select * into e from extra_allenatori where id = riga for update;
  if e.id is null then raise exception 'Extra non trovato'; end if;
  if e.voce_id is not null then delete from voci_compenso where id = e.voce_id; end if;
  if approva then
    if importo_dato is null or importo_dato < 0 then raise exception 'Scrivi quanto pagarlo'; end if;
    insert into voci_compenso (coach_id, giorno, importo, descrizione)
    values (e.coach_id, e.giorno, importo_dato, tipo_extra_nome(e.tipo) || ': ' || e.descrizione) returning id into v;
    update extra_allenatori set stato = 'approvato', importo = importo_dato, voce_id = v, deciso_il = now() where id = riga;
  else
    update extra_allenatori set stato = 'non_pagato', importo = null, voce_id = null, deciso_il = now() where id = riga;
  end if;
end $$;

-- Contatori per allenatore: mese scelto e stagione (dal 1° settembre).
create or replace function contatori_allenatori(mese date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id();
        dal date := date_trunc('month', mese)::date; al date := (date_trunc('month', mese) + interval '1 month')::date;
        s_dal date := make_date(extract(year from mese)::int - case when extract(month from mese) < 9 then 1 else 0 end, 9, 1);
begin
  if r is null or r not in ('admin', 'coach') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  return coalesce((select jsonb_agg(x.j order by x.nome) from (
    select c.nome, jsonb_build_object('coach_id', c.id, 'nome', c.nome,
      'mese', jsonb_build_object(
        'lezioni', (select count(*) from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id),
        'sostituzioni', (select count(*) from lezioni l where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and l.coach_effettivo_id = c.id),
        'deleghe', (select count(*) from extra_allenatori e where e.coach_id = c.id and e.tipo = 'delegato' and e.stato <> 'non_pagato' and e.giorno >= dal and e.giorno < al),
        'eventi', (select count(*) from extra_allenatori e where e.coach_id = c.id and e.tipo = 'evento' and e.stato <> 'non_pagato' and e.giorno >= dal and e.giorno < al),
        'extra', (select count(*) from extra_allenatori e where e.coach_id = c.id and e.tipo in ('lezione', 'altro') and e.stato <> 'non_pagato' and e.giorno >= dal and e.giorno < al)),
      'stagione', jsonb_build_object(
        'lezioni', (select count(*) from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= s_dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id),
        'sostituzioni', (select count(*) from lezioni l where l.stato = 'svolta' and l.giorno >= s_dal and l.giorno < al and l.coach_effettivo_id = c.id),
        'deleghe', (select count(*) from extra_allenatori e where e.coach_id = c.id and e.tipo = 'delegato' and e.stato <> 'non_pagato' and e.giorno >= s_dal and e.giorno < al),
        'eventi', (select count(*) from extra_allenatori e where e.coach_id = c.id and e.tipo = 'evento' and e.stato <> 'non_pagato' and e.giorno >= s_dal and e.giorno < al),
        'extra', (select count(*) from extra_allenatori e where e.coach_id = c.id and e.tipo in ('lezione', 'altro') and e.stato <> 'non_pagato' and e.giorno >= s_dal and e.giorno < al)),
      'in_attesa', (select count(*) from extra_allenatori e where e.coach_id = c.id and e.stato = 'in_attesa')) as j
    from coach c where c.attivo and (r = 'admin' or c.id = me)) x), '[]'::jsonb);
end $$;

do $$ declare f text; begin
  foreach f in array array['segna_extra(date, text, text, uuid)', 'togli_extra(uuid)', 'extra_elenco(date)', 'decidi_extra(uuid, boolean, numeric)', 'contatori_allenatori(date)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
