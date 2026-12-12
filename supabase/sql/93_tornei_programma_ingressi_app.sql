-- 93: tornei della scuola piu' chiari e "previsionali" + numeri di chi entra nell'app. Dopo il 92. Si puo' rilanciare.
-- 1) Per ogni torneo il responsabile puo' scrivere quanti campi ci sono, quanti minuti dura una partita e come si divideranno
--    le coppie dopo i gironi (Gold/Silver/Bronze...): l'app calcola orari indicativi e mostra il tabellone previsto.
-- 2) ingressi_app(): quanti iscritti sono entrati nell'app, giorno per giorno (solo il responsabile).

alter table eventi add column if not exists campi smallint;
alter table eventi add column if not exists schema_tabelloni text;

create or replace function torneo_programma(evento uuid, campi_dati int, minuti int, schema text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if campi_dati is not null and (campi_dati < 1 or campi_dati > 20) then raise exception 'I campi vanno da 1 a 20'; end if;
  if minuti is not null and (minuti < 5 or minuti > 120) then raise exception 'I minuti a partita vanno da 5 a 120'; end if;
  if nullif(schema, '') is not null and schema !~ '^(gsb4?|gs2?|gsb2|u[1-4])$' then raise exception 'Divisione dei tabelloni non valida'; end if;
  update eventi set campi = campi_dati, minuti_partita = coalesce(minuti, minuti_partita), schema_tabelloni = nullif(schema, '') where id = evento and tipo = 'torneo';
  if not found then raise exception 'Torneo non trovato'; end if;
end $$;
revoke execute on function torneo_programma(uuid, int, int, text) from public, anon;
grant execute on function torneo_programma(uuid, int, int, text) to authenticated;

create or replace function torneo_vista(evento uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare e eventi%rowtype; tab jsonb;
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  select * into e from eventi where id = evento;
  if e.id is null then raise exception 'Torneo non trovato'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('nome', t.girone,
      'turni', (select jsonb_agg(jsonb_build_object('turno', u.turno, 'nome', nome_turno(u.turno),
          'partite', (select jsonb_agg(jsonb_build_object('id', p.id, 'posto', p.posto, 'a', a.nome, 'b', b.nome, 'punti_a', p.punti_a, 'punti_b', p.punti_b, 'set_a', to_jsonb(p.parziali_a), 'set_b', to_jsonb(p.parziali_b), 'passa_da_sola', p.passa_da_sola) order by p.posto)
                      from tornei_partite p left join tornei_squadre a on a.id = p.squadra_a left join tornei_squadre b on b.id = p.squadra_b
                      where p.evento_id = evento and p.fase = 'finale' and p.girone = t.girone and p.turno = u.turno and not (p.turno = 1 and p.posto = 2))) order by u.turno desc)
                from (select distinct turno from tornei_partite where evento_id = evento and fase = 'finale' and girone = t.girone) u),
      'terzo_posto', (select jsonb_build_object('id', p.id, 'a', a.nome, 'b', b.nome, 'punti_a', p.punti_a, 'punti_b', p.punti_b, 'set_a', to_jsonb(p.parziali_a), 'set_b', to_jsonb(p.parziali_b), 'passa_da_sola', p.passa_da_sola)
                      from tornei_partite p left join tornei_squadre a on a.id = p.squadra_a left join tornei_squadre b on b.id = p.squadra_b
                      where p.evento_id = evento and p.fase = 'finale' and p.girone = t.girone and p.turno = 1 and p.posto = 2),
      'classifica', torneo_classifica_tabellone(evento, t.girone),
      'coppie', (select count(distinct x) from tornei_partite p, unnest(array[p.squadra_a, p.squadra_b]) x where p.evento_id = evento and p.fase = 'finale' and p.girone = t.girone and p.turno = (select max(turno) from tornei_partite where evento_id = evento and fase = 'finale' and girone = t.girone)))
    order by case t.girone when 'Gold' then 1 when 'Silver' then 2 when 'Bronze' then 3 when '' then 0 else 4 end, t.girone), '[]'::jsonb)
  into tab from (select distinct girone from tornei_partite where evento_id = evento and fase = 'finale') t;
  return jsonb_build_object('evento', jsonb_build_object('id', e.id, 'nome', e.nome, 'inizia', e.inizia, 'formato_gironi', e.formato_gironi, 'formato_finali', e.formato_finali,
      'campi', e.campi, 'minuti_partita', e.minuti_partita, 'schema_tabelloni', e.schema_tabelloni),
    'squadre', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nome', s.nome, 'girone', s.girone) order by s.girone nulls last, s.nome) from tornei_squadre s where s.evento_id = evento), '[]'::jsonb),
    'gironi', coalesce((select jsonb_agg(jsonb_build_object('nome', g.girone,
        'classifica', (select jsonb_agg(jsonb_build_object('posizione', c.posizione, 'nome', c.nome, 'giocate', c.giocate, 'vinte', c.vinte, 'perse', c.perse, 'fatti', c.fatti, 'subiti', c.subiti) order by c.posizione) from torneo_classifica(evento) c where c.girone = g.girone),
        'partite', (select jsonb_agg(jsonb_build_object('id', p.id, 'turno', p.turno, 'a', a.nome, 'b', b.nome, 'punti_a', p.punti_a, 'punti_b', p.punti_b, 'set_a', to_jsonb(p.parziali_a), 'set_b', to_jsonb(p.parziali_b)) order by p.turno, p.posto)
                    from tornei_partite p left join tornei_squadre a on a.id = p.squadra_a left join tornei_squadre b on b.id = p.squadra_b where p.evento_id = evento and p.fase = 'girone' and p.girone = g.girone)) order by g.girone)
      from (select distinct girone from tornei_squadre where evento_id = evento and girone is not null) g), '[]'::jsonb),
    'tabelloni', tab,
    -- per le versioni vecchie dell'app: il primo tabellone
    'finali', coalesce(tab -> 0 -> 'turni', '[]'::jsonb), 'terzo_posto', tab -> 0 -> 'terzo_posto',
    'podio', coalesce((select jsonb_agg(x) from jsonb_array_elements(tab -> 0 -> 'classifica') x where (x ->> 'posto')::int <= 4), '[]'::jsonb));
end $$;
revoke execute on function torneo_vista(uuid) from public, anon;
grant execute on function torneo_vista(uuid) to authenticated;

create or replace function ingressi_app() returns jsonb
language plpgsql stable security definer set search_path = public, auth as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() <> 'admin' then raise exception 'Solo il responsabile'; end if;
  return (with attivi as (
      select i.id, i.sede_id, i.utente_id, (u.created_at at time zone 'Europe/Rome')::date as entrato, u.last_sign_in_at
      from iscritti i left join auth.users u on u.id = i.utente_id
      where exists (select 1 from abbonamenti a where a.iscritto_id = i.id and a.al >= oggi))
    select jsonb_build_object(
      'attivi', count(*), 'dentro', count(*) filter (where utente_id is not null),
      'oggi', count(*) filter (where entrato = oggi), 'ieri', count(*) filter (where entrato = oggi - 1),
      'settimana', count(*) filter (where entrato > oggi - 7), 'aperta_7_giorni', count(*) filter (where last_sign_in_at > now() - interval '7 days'),
      'sedi', (select jsonb_object_agg(coalesce(s.sede_id, '?'), jsonb_build_object('attivi', s.n, 'dentro', s.d)) from (select sede_id, count(*) n, count(*) filter (where utente_id is not null) d from attivi group by sede_id) s),
      'giorni', (select jsonb_agg(jsonb_build_object('giorno', g::date, 'entrati', (select count(*) from attivi x where x.entrato = g::date)) order by g)
                 from generate_series(oggi - 13, oggi, interval '1 day') g),
      'buoni_dati', (select count(*) from crediti where codice = 'BENVENUTO'),
      'buoni_usati', (select count(*) from crediti where codice = 'BENVENUTO' and usato_il is not null))
    from attivi);
end $$;
revoke execute on function ingressi_app() from public, anon;
grant execute on function ingressi_app() to authenticated;

select 'ok: programma dei tornei e numeri dell''app pronti' as esito;
