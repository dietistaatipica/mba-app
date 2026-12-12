-- 94: le partite dei tornei della scuola (gironi, tabellone, orari) gli iscritti le vedono solo dopo che il responsabile
-- o un allenatore le pubblica. I tornei gia' iniziati restano visibili. Dopo il 93. Si puo' rilanciare.

do $$ begin
  if not exists (select 1 from information_schema.columns where table_name = 'eventi' and column_name = 'partite_visibili') then
    alter table eventi add column partite_visibili boolean not null default false;
    update eventi set partite_visibili = true where tipo = 'torneo' and inizia < now();
  end if;
end $$;

create or replace function torneo_mostra_partite(evento uuid, si boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  update eventi set partite_visibili = coalesce(si, false) where id = evento and tipo = 'torneo';
  if not found then raise exception 'Torneo non trovato'; end if;
end $$;
revoke execute on function torneo_mostra_partite(uuid, boolean) from public, anon;
grant execute on function torneo_mostra_partite(uuid, boolean) to authenticated;

create or replace function torneo_vista(evento uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare e eventi%rowtype; tab jsonb;
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  select * into e from eventi where id = evento;
  if e.id is null then raise exception 'Torneo non trovato'; end if;
  -- finche' lo staff non le pubblica, gli iscritti vedono solo le coppie iscritte (senza gironi)
  if not coalesce(e.partite_visibili, false) and coalesce(ruolo_corrente()::text, '') not in ('admin', 'coach') then
    return jsonb_build_object('evento', jsonb_build_object('id', e.id, 'nome', e.nome, 'inizia', e.inizia, 'partite_visibili', false),
      'squadre', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nome', s.nome) order by s.nome) from tornei_squadre s where s.evento_id = evento), '[]'::jsonb),
      'gironi', '[]'::jsonb, 'tabelloni', '[]'::jsonb, 'finali', '[]'::jsonb, 'terzo_posto', null, 'podio', '[]'::jsonb, 'nascoste', true);
  end if;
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
      'campi', e.campi, 'minuti_partita', e.minuti_partita, 'schema_tabelloni', e.schema_tabelloni, 'partite_visibili', coalesce(e.partite_visibili, false)),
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

select 'ok: le partite escono solo quando lo staff le pubblica' as esito;
