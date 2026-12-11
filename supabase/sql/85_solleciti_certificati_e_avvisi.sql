-- 85. CERTIFICATI DA SOLLECITARE e PALLINO ROSSO per gli allenatori.
-- 1) certificati_da_sollecitare(): chi si allena (abbonamento attivo) e ha il certificato scaduto o mancante,
--    con da quanti giorni. Lo vede il responsabile (e la segreteria). Il sollecito parte da WhatsApp, lo manda il responsabile:
--    l'app si ricorda quando (tabella solleciti, chiave "certificato:<id iscritto>").
-- 2) avvisi_iscritti(ids): per ogni iscritto, se ha il certificato scaduto/mancante o rate scadute da pagare.
--    Lo usano le liste presenze per il pallino rosso accanto al nome. Lo vedono allenatori e responsabile.
-- Si può rieseguire senza danni.

create or replace function certificati_da_sollecitare() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((
    select jsonb_agg(x order by (x->>'giorni')::int desc nulls last) from (
      select jsonb_build_object(
        'id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'cellulare', i.cellulare, 'email', i.email, 'sede_id', i.sede_id,
        'stato', case when c.scade is null then 'mancante' else 'scaduto' end,
        'scaduto_il', c.scade,
        'manca_dal', case when c.scade is null then a.dal_primo end,
        'giorni', (oggi - coalesce(c.scade, a.dal_primo))::int,
        'gruppi', (select string_agg(distinct (array['lun','mar','mer','gio','ven','sab','dom'])[g.giorno] || ' ' || to_char(g.inizia, 'HH24:MI') || ' ' || initcap(replace(g.livello::text, '_', ' ')), ', ')
                   from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id where gi.iscritto_id = i.id and not gi.bozza)
      ) as x
      from iscritti i
      cross join lateral (select max(scade_il) as scade from certificati where iscritto_id = i.id) c
      cross join lateral (select min(dal) as dal_primo from abbonamenti where iscritto_id = i.id and al >= oggi and not sospeso) a
      where exists (select 1 from abbonamenti ab where ab.iscritto_id = i.id and oggi between ab.dal and ab.al and not ab.sospeso)
        and coalesce(c.scade, oggi - 1) < oggi
    ) t), '[]'::jsonb);
end $$;

create or replace function avvisi_iscritti(ids uuid[]) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo allenatori e responsabile'; end if;
  return coalesce((
    select jsonb_object_agg(i.id, jsonb_build_object(
      'certificato', case when c.scade is null then 'mancante' when c.scade < oggi then 'scaduto' end,
      'da_pagare', r.tot))
    from iscritti i
    cross join lateral (select max(scade_il) as scade from certificati where iscritto_id = i.id) c
    cross join lateral (select sum(ra.importo) as tot from rate ra join abbonamenti ab on ab.id = ra.abbonamento_id
                        where ab.iscritto_id = i.id and ra.stato <> 'pagata' and ra.scade_il < oggi) r
    where i.id = any(coalesce(ids, '{}')) and (c.scade is null or c.scade < oggi or r.tot > 0)), '{}'::jsonb);
end $$;

do $$ declare f text; begin
  foreach f in array array['certificati_da_sollecitare()', 'avvisi_iscritti(uuid[])'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- 3) Taglie: la "taglia" di prima è quella della CANOTTA; in più la taglia del PANTALONCINO.
alter table iscritti add column if not exists taglia_pantaloncino text;
create or replace function salva_taglia_pantaloncino(taglia_nuova text) returns void
language plpgsql security definer set search_path = public as $$
declare io uuid; t text := nullif(upper(trim(coalesce(taglia_nuova, ''))), '');
begin
  select id into io from iscritti where utente_id = auth.uid();
  if io is null then raise exception 'Nessuna scheda collegata a questo accesso'; end if;
  if t is not null and t not in ('XS', 'S', 'M', 'L', 'XL', 'XXL') then raise exception 'Taglia non valida'; end if;
  update iscritti set taglia_pantaloncino = t where id = io;
end $$;
revoke execute on function salva_taglia_pantaloncino(text) from public, anon;
grant execute on function salva_taglia_pantaloncino(text) to authenticated;

create or replace function taglie_e_club() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('nome', i.nome, 'cognome', i.cognome, 'sede_id', i.sede_id, 'livello', i.livello, 'taglia', i.taglia,
      'pantaloncino', i.taglia_pantaloncino, 'club_series', i.club_series) order by i.cognome, i.nome)
    from iscritti i where i.attivo), '[]'::jsonb);
end $$;
revoke execute on function taglie_e_club() from public, anon;
grant execute on function taglie_e_club() to authenticated;
