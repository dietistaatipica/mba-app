-- 51: tornei della scuola con piu' tabelloni finali (Gold, Silver, Bronze), ognuno con finale 3°/4° posto, podio e classifica finale;
--     fino a 16 gironi e fino a 64 coppie per tabellone. Dopo il 50. Si puo' rilanciare.
-- Nelle partite del tabellone la colonna "girone" contiene il nome del tabellone ('' = tabellone unico).

-- L'ordine delle teste di serie in un tabellone da s posti: 1-2, poi 1-4-2-3, poi 1-8-4-5-2-7-3-6 e cosi' via.
create or replace function ordine_tabellone(s int) returns int[]
language plpgsql immutable as $$
declare o int[] := array[1, 2]; nuovo int[]; x int; n int;
begin
  while array_length(o, 1) < s loop
    n := array_length(o, 1) * 2; nuovo := '{}';
    foreach x in array o loop nuovo := nuovo || x || (n + 1 - x); end loop;
    o := nuovo;
  end loop;
  return o;
end $$;

create or replace function nome_turno(turno int) returns text language sql immutable as $$
  select case turno when 1 then 'Finale' when 2 then 'Semifinali' when 4 then 'Quarti di finale' when 8 then 'Ottavi di finale'
                    when 16 then 'Sedicesimi di finale' when 32 then 'Trentaduesimi di finale' else 'Primo turno' end $$;

-- Crea un tabellone. Con i gironi: entrano le coppie arrivate dalla posizione "da" alla posizione "a" del proprio girone
-- (es. Gold 1-1, Silver 2-2, Bronze 3-3). Senza gironi: tutte le coppie, sorteggiate.
create or replace function torneo_crea_tabellone(evento uuid, nome_dato text, da int, a int) returns int
language plpgsql security definer set search_path = public as $$
declare teste uuid[]; q int; s int := 2; ordine int[]; i int; turno_ora int; r record; ha_gironi boolean; nome text := coalesce(trim(nome_dato), '');
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if char_length(nome) > 20 then raise exception 'Nome del tabellone troppo lungo'; end if;
  if exists (select 1 from tornei_partite where evento_id = evento and fase = 'finale' and girone = nome) then
    raise exception 'Il tabellone % c''e'' gia'': per rifarlo togli i tabelloni', coalesce(nullif(nome, ''), 'finale'); end if;
  ha_gironi := exists (select 1 from tornei_partite where evento_id = evento and fase = 'girone');
  if ha_gironi then
    if da is null or a is null or da < 1 or a < da then raise exception 'Scegli quali posizioni dei gironi entrano nel tabellone'; end if;
    if exists (select 1 from tornei_partite where evento_id = evento and fase = 'girone' and punti_a is null) then raise exception 'Mancano ancora dei risultati dei gironi'; end if;
    select array_agg(c.squadra_id order by c.posizione, c.vinte desc, c.fatti - c.subiti desc, c.fatti desc, c.girone) into teste
    from torneo_classifica(evento) c
    where c.posizione between da and a
      and not exists (select 1 from tornei_partite p where p.evento_id = evento and p.fase = 'finale' and c.squadra_id in (p.squadra_a, p.squadra_b));
  else
    if exists (select 1 from tornei_partite where evento_id = evento and fase = 'finale') then raise exception 'Senza gironi c''e'' un tabellone solo'; end if;
    select array_agg(id order by random()) into teste from tornei_squadre where evento_id = evento;
  end if;
  q := coalesce(array_length(teste, 1), 0);
  if q < 2 then raise exception 'Nel tabellone % entrerebbero % coppie: ne servono almeno 2', coalesce(nullif(nome, ''), 'finale'), q; end if;
  if q > 64 then raise exception 'Un tabellone arriva fino a 64 coppie: ne entrerebbero %', q; end if;
  while s < q loop s := s * 2; end loop;
  ordine := ordine_tabellone(s);
  turno_ora := s / 2;
  while turno_ora >= 1 loop
    for i in 1 .. turno_ora loop
      if turno_ora = s / 2 then
        insert into tornei_partite (evento_id, fase, girone, turno, posto, squadra_a, squadra_b, passa_da_sola)
        values (evento, 'finale', nome, turno_ora, i, teste[ordine[2 * i - 1]], case when ordine[2 * i] <= q then teste[ordine[2 * i]] end, ordine[2 * i] > q);
      else
        insert into tornei_partite (evento_id, fase, girone, turno, posto) values (evento, 'finale', nome, turno_ora, i);
      end if;
    end loop;
    turno_ora := turno_ora / 2;
  end loop;
  -- finale per il 3° e 4° posto: la giocano le due perdenti delle semifinali
  if s >= 4 then insert into tornei_partite (evento_id, fase, girone, turno, posto, passa_da_sola) values (evento, 'finale', nome, 1, 2, s = 4 and q = 3); end if;
  for r in select id from tornei_partite where evento_id = evento and fase = 'finale' and girone = nome and passa_da_sola and not (turno = 1 and posto = 2) loop perform torneo_avanza(r.id); end loop;
  return q;
end $$;
revoke execute on function torneo_crea_tabellone(uuid, text, int, int) from public, anon;
grant execute on function torneo_crea_tabellone(uuid, text, int, int) to authenticated;

-- Il vecchio "crea il tabellone finale" ora fa un tabellone unico con le prime "passano" di ogni girone.
create or replace function torneo_crea_finali(evento uuid, passano int default null) returns int
language plpgsql security definer set search_path = public as $$
begin
  return torneo_crea_tabellone(evento, '', 1, passano);
end $$;
revoke execute on function torneo_crea_finali(uuid, int) from public, anon;
grant execute on function torneo_crea_finali(uuid, int) to authenticated;

-- Chi vince va avanti nel suo tabellone; chi perde la semifinale va alla finale per il 3° posto.
create or replace function torneo_avanza(partita uuid) returns void
language plpgsql security definer set search_path = public as $$
declare p tornei_partite%rowtype; vince uuid; perde uuid; dopo tornei_partite%rowtype; terzo tornei_partite%rowtype;
begin
  select * into p from tornei_partite where id = partita;
  if p.fase <> 'finale' or p.turno = 1 then return; end if;
  vince := case when p.passa_da_sola then coalesce(p.squadra_a, p.squadra_b) when p.punti_a is null then null when p.punti_a > p.punti_b then p.squadra_a else p.squadra_b end;
  perde := case when p.passa_da_sola or p.punti_a is null then null when p.punti_a > p.punti_b then p.squadra_b else p.squadra_a end;
  select * into dopo from tornei_partite where evento_id = p.evento_id and fase = 'finale' and girone = p.girone and turno = p.turno / 2 and posto = (p.posto + 1) / 2;
  if dopo.id is not null then
    if p.posto % 2 = 1 and dopo.squadra_a is distinct from vince then
      update tornei_partite set squadra_a = vince, punti_a = null, punti_b = null, parziali_a = null, parziali_b = null where id = dopo.id; perform torneo_avanza(dopo.id);
    elsif p.posto % 2 = 0 and dopo.squadra_b is distinct from vince then
      update tornei_partite set squadra_b = vince, punti_a = null, punti_b = null, parziali_a = null, parziali_b = null where id = dopo.id; perform torneo_avanza(dopo.id);
    end if;
  end if;
  if p.turno = 2 then
    select * into terzo from tornei_partite where evento_id = p.evento_id and fase = 'finale' and girone = p.girone and turno = 1 and posto = 2;
    if terzo.id is not null then
      if p.posto % 2 = 1 and terzo.squadra_a is distinct from perde then update tornei_partite set squadra_a = perde, punti_a = null, punti_b = null, parziali_a = null, parziali_b = null where id = terzo.id;
      elsif p.posto % 2 = 0 and terzo.squadra_b is distinct from perde then update tornei_partite set squadra_b = perde, punti_a = null, punti_b = null, parziali_a = null, parziali_b = null where id = terzo.id; end if;
    end if;
  end if;
end $$;
revoke execute on function torneo_avanza(uuid) from public, anon, authenticated;

-- Fino a 16 gironi (dalla A alla P).
create or replace function torneo_crea_gironi(evento uuid, quanti int) returns int
language plpgsql security definer set search_path = public as $$
declare tot int;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if exists (select 1 from tornei_partite where evento_id = evento) then raise exception 'Gironi o tabellone ci sono gia'': prima azzera'; end if;
  select count(*) into tot from tornei_squadre where evento_id = evento;
  if quanti is null or quanti < 1 or quanti > 16 then raise exception 'I gironi possono essere da 1 a 16'; end if;
  if tot < quanti * 2 then raise exception 'Servono almeno 2 coppie per girone: ne hai % per % gironi', tot, quanti; end if;
  update tornei_squadre s set girone = chr((65 + ((x.riga - 1) % quanti))::int) from (select id, row_number() over (order by random()) as riga from tornei_squadre where evento_id = evento) x where s.id = x.id;
  return torneo_partite_gironi(evento);
end $$;
revoke execute on function torneo_crea_gironi(uuid, int) from public, anon;
grant execute on function torneo_crea_gironi(uuid, int) to authenticated;

create or replace function torneo_crea_gironi_scelti(evento uuid, scelte jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if exists (select 1 from tornei_partite where evento_id = evento) then raise exception 'Gironi o tabellone ci sono gia'': prima azzera'; end if;
  if scelte is null or jsonb_typeof(scelte) <> 'object' then raise exception 'Scegli il girone di ogni coppia'; end if;
  if exists (select 1 from tornei_squadre s where s.evento_id = evento and coalesce(scelte ->> s.id::text, '') !~ '^[A-P]$') then raise exception 'Ogni coppia deve avere il suo girone'; end if;
  update tornei_squadre s set girone = scelte ->> s.id::text where s.evento_id = evento;
  for r in select girone, count(*) as n from tornei_squadre where evento_id = evento group by girone loop
    if r.n < 2 then update tornei_squadre set girone = null where evento_id = evento; raise exception 'Nel girone % c''e'' una coppia sola: ne servono almeno 2', r.girone; end if;
  end loop;
  return torneo_partite_gironi(evento);
end $$;
revoke execute on function torneo_crea_gironi_scelti(uuid, jsonb) from public, anon;
grant execute on function torneo_crea_gironi_scelti(uuid, jsonb) to authenticated;

-- Classifica finale di un tabellone: 1° e 2° dalla finale, 3° e 4° dalla finalina, poi a pari merito chi perde ai quarti (5°), agli ottavi (9°)...
create or replace function torneo_classifica_tabellone(evento uuid, nome text) returns jsonb
language sql stable security definer set search_path = public as $$
  with partite as (
    select p.*, case when p.punti_a is null then null when p.punti_a > p.punti_b then p.squadra_a else p.squadra_b end as vince,
                case when p.punti_a is null then null when p.punti_a > p.punti_b then p.squadra_b else p.squadra_a end as perde
    from tornei_partite p where p.evento_id = evento and p.fase = 'finale' and p.girone = nome),
  posti as (
    select 1 as posto, vince as squadra from partite where turno = 1 and posto = 1 and vince is not null
    union all select 2, perde from partite where turno = 1 and posto = 1 and perde is not null
    union all select 3, case when passa_da_sola then coalesce(squadra_a, squadra_b) else vince end from partite where turno = 1 and posto = 2 and (vince is not null or passa_da_sola)
    union all select 4, perde from partite where turno = 1 and posto = 2 and perde is not null
    -- senza finalina (tabellone da 2) i semifinalisti non ci sono; con la finalina i perdenti delle semifinali sono gia' 3° e 4°
    union all select turno + 1, perde from partite where turno >= 4 and perde is not null)
  select coalesce(jsonb_agg(jsonb_build_object('posto', x.posto, 'nome', s.nome) order by x.posto, s.nome), '[]'::jsonb)
  from posti x join tornei_squadre s on s.id = x.squadra
$$;
revoke execute on function torneo_classifica_tabellone(uuid, text) from public, anon, authenticated;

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
  return jsonb_build_object('evento', jsonb_build_object('id', e.id, 'nome', e.nome, 'inizia', e.inizia, 'formato_gironi', e.formato_gironi, 'formato_finali', e.formato_finali),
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

create or replace function tornei_con_risultati() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'nome', e.nome, 'inizia', e.inizia,
      'vincitori', (select string_agg(case when p.girone = '' then '' else p.girone || ': ' end || s.nome, ' · ' order by case p.girone when 'Gold' then 1 when 'Silver' then 2 when 'Bronze' then 3 else 0 end)
                    from tornei_partite p join tornei_squadre s on s.id = case when p.punti_a > p.punti_b then p.squadra_a else p.squadra_b end
                    where p.evento_id = e.id and p.fase = 'finale' and p.turno = 1 and p.posto = 1 and p.punti_a is not null),
      'vuoto', not exists (select 1 from tornei_partite p where p.evento_id = e.id)) order by e.inizia desc)
    from eventi e where exists (select 1 from tornei_partite p where p.evento_id = e.id)
      or (ruolo_corrente() in ('admin', 'coach') and e.tipo = 'torneo' and not e.annullato and e.inizia > now() - interval '7 days')), '[]'::jsonb);
end $$;
revoke execute on function tornei_con_risultati() from public, anon;
grant execute on function tornei_con_risultati() to authenticated;

select 'ok: tabelloni Gold, Silver e Bronze pronti' as esito;
