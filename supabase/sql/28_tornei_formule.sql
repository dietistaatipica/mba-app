-- App MBA - Tornei: formula della partita a scelta, finale per il 3° posto, gestione anche da parte dell'allenatore (dopo i file 1-27). Si puo' rieseguire.

alter table eventi add column if not exists formato_gironi text not null default 'set21';
alter table eventi add column if not exists formato_finali text not null default 'set21';
alter table tornei_partite add column if not exists parziali_a int[];
alter table tornei_partite add column if not exists parziali_b int[];

create or replace function punti_set(parziali int[]) returns int language sql immutable as $$ select case when parziali is null then null else (select coalesce(sum(x), 0)::int from unnest(parziali) x) end $$;
revoke execute on function punti_set(int[]) from public, anon;
grant execute on function punti_set(int[]) to authenticated;

create or replace function torneo_classifica(evento uuid) returns table (girone text, squadra_id uuid, nome text, giocate int, vinte int, perse int, fatti int, subiti int, posizione int)
language sql stable security definer set search_path = public as $$
  with righe as (
    select s.girone, s.id, s.nome,
      count(p.id) filter (where p.punti_a is not null)::int as giocate,
      count(p.id) filter (where p.punti_a is not null and ((p.squadra_a = s.id and p.punti_a > p.punti_b) or (p.squadra_b = s.id and p.punti_b > p.punti_a)))::int as vinte,
      coalesce(sum(case when p.punti_a is null then 0 when p.squadra_a = s.id then coalesce(punti_set(p.parziali_a), p.punti_a) else coalesce(punti_set(p.parziali_b), p.punti_b) end), 0)::int as fatti,
      coalesce(sum(case when p.punti_a is null then 0 when p.squadra_a = s.id then coalesce(punti_set(p.parziali_b), p.punti_b) else coalesce(punti_set(p.parziali_a), p.punti_a) end), 0)::int as subiti
    from tornei_squadre s left join tornei_partite p on p.evento_id = s.evento_id and p.fase = 'girone' and s.id in (p.squadra_a, p.squadra_b)
    where s.evento_id = evento and s.girone is not null group by s.girone, s.id, s.nome)
  select r.girone, r.id, r.nome, r.giocate, r.vinte, r.giocate - r.vinte, r.fatti, r.subiti,
    row_number() over (partition by r.girone order by r.vinte desc, r.fatti - r.subiti desc, r.fatti desc, r.nome)::int
  from righe r
$$;
revoke execute on function torneo_classifica(uuid) from public, anon, authenticated;

create or replace function torneo_vista(evento uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare e eventi%rowtype; finale tornei_partite%rowtype; podio jsonb := '[]'::jsonb;
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  select * into e from eventi where id = evento;
  if e.id is null then raise exception 'Torneo non trovato'; end if;
  select * into finale from tornei_partite p where p.evento_id = evento and p.fase = 'finale' and p.turno = 1 and p.posto = 1 and p.punti_a is not null;
  if finale.id is not null then
    podio := jsonb_build_array(
      jsonb_build_object('posto', 1, 'nome', (select nome from tornei_squadre where id = case when finale.punti_a > finale.punti_b then finale.squadra_a else finale.squadra_b end)),
      jsonb_build_object('posto', 2, 'nome', (select nome from tornei_squadre where id = case when finale.punti_a > finale.punti_b then finale.squadra_b else finale.squadra_a end)))
      || coalesce((select case when z.passa_da_sola then jsonb_build_array(jsonb_build_object('posto', 3, 'nome', (select nome from tornei_squadre where id = coalesce(z.squadra_a, z.squadra_b))))
            when z.punti_a is not null then jsonb_build_array(jsonb_build_object('posto', 3, 'nome', (select nome from tornei_squadre where id = case when z.punti_a > z.punti_b then z.squadra_a else z.squadra_b end)),
              jsonb_build_object('posto', 4, 'nome', (select nome from tornei_squadre where id = case when z.punti_a > z.punti_b then z.squadra_b else z.squadra_a end))) end
          from tornei_partite z where z.evento_id = evento and z.fase = 'finale' and z.turno = 1 and z.posto = 2), '[]'::jsonb);
  end if;
  return jsonb_build_object('evento', jsonb_build_object('id', e.id, 'nome', e.nome, 'inizia', e.inizia, 'formato_gironi', e.formato_gironi, 'formato_finali', e.formato_finali),
    'squadre', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nome', s.nome, 'girone', s.girone) order by s.girone nulls last, s.nome) from tornei_squadre s where s.evento_id = evento), '[]'::jsonb),
    'gironi', coalesce((select jsonb_agg(jsonb_build_object('nome', g.girone,
        'classifica', (select jsonb_agg(jsonb_build_object('posizione', c.posizione, 'nome', c.nome, 'giocate', c.giocate, 'vinte', c.vinte, 'perse', c.perse, 'fatti', c.fatti, 'subiti', c.subiti) order by c.posizione) from torneo_classifica(evento) c where c.girone = g.girone),
        'partite', (select jsonb_agg(jsonb_build_object('id', p.id, 'turno', p.turno, 'a', a.nome, 'b', b.nome, 'punti_a', p.punti_a, 'punti_b', p.punti_b, 'set_a', to_jsonb(p.parziali_a), 'set_b', to_jsonb(p.parziali_b)) order by p.turno, p.posto)
                    from tornei_partite p left join tornei_squadre a on a.id = p.squadra_a left join tornei_squadre b on b.id = p.squadra_b where p.evento_id = evento and p.fase = 'girone' and p.girone = g.girone)) order by g.girone)
      from (select distinct girone from tornei_squadre where evento_id = evento and girone is not null) g), '[]'::jsonb),
    'finali', coalesce((select jsonb_agg(jsonb_build_object('turno', t.turno, 'nome', case t.turno when 1 then 'Finale' when 2 then 'Semifinali' when 4 then 'Quarti di finale' when 8 then 'Ottavi di finale' else 'Primo turno' end,
        'partite', (select jsonb_agg(jsonb_build_object('id', p.id, 'posto', p.posto, 'a', a.nome, 'b', b.nome, 'punti_a', p.punti_a, 'punti_b', p.punti_b, 'set_a', to_jsonb(p.parziali_a), 'set_b', to_jsonb(p.parziali_b), 'passa_da_sola', p.passa_da_sola) order by p.posto)
                    from tornei_partite p left join tornei_squadre a on a.id = p.squadra_a left join tornei_squadre b on b.id = p.squadra_b where p.evento_id = evento and p.fase = 'finale' and p.turno = t.turno and not (p.turno = 1 and p.posto = 2))) order by t.turno desc)
      from (select distinct turno from tornei_partite where evento_id = evento and fase = 'finale') t), '[]'::jsonb),
    'terzo_posto', (select jsonb_build_object('id', p.id, 'a', a.nome, 'b', b.nome, 'punti_a', p.punti_a, 'punti_b', p.punti_b, 'set_a', to_jsonb(p.parziali_a), 'set_b', to_jsonb(p.parziali_b), 'passa_da_sola', p.passa_da_sola)
        from tornei_partite p left join tornei_squadre a on a.id = p.squadra_a left join tornei_squadre b on b.id = p.squadra_b where p.evento_id = evento and p.fase = 'finale' and p.turno = 1 and p.posto = 2),
    'podio', podio);
end $$;
revoke execute on function torneo_vista(uuid) from public, anon;
grant execute on function torneo_vista(uuid) to authenticated;

create or replace function tornei_con_risultati() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'nome', e.nome, 'inizia', e.inizia,
      'vincitori', (select s.nome from tornei_partite p join tornei_squadre s on s.id = case when p.punti_a > p.punti_b then p.squadra_a else p.squadra_b end where p.evento_id = e.id and p.fase = 'finale' and p.turno = 1 and p.posto = 1 and p.punti_a is not null),
      'vuoto', not exists (select 1 from tornei_partite p where p.evento_id = e.id)) order by e.inizia desc)
    from eventi e where exists (select 1 from tornei_partite p where p.evento_id = e.id)
      or (ruolo_corrente() in ('admin', 'coach') and e.tipo = 'torneo' and not e.annullato and e.inizia > now() - interval '7 days')), '[]'::jsonb);
end $$;
revoke execute on function tornei_con_risultati() from public, anon;
grant execute on function tornei_con_risultati() to authenticated;

create or replace function torneo_importa_coppie(evento uuid) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if exists (select 1 from tornei_squadre where evento_id = evento) then raise exception 'Le coppie ci sono gia'': aggiungi o togli a mano'; end if;
  insert into tornei_squadre (evento_id, nome)
  select evento, left(concat_ws(' / ', coalesce(i.cognome || ' ' || left(i.nome, 1) || '.', r.nome_esterno),
           coalesce((select coalesce(ci.cognome || ' ' || left(ci.nome, 1) || '.', c.nome_esterno) from iscrizioni_evento c left join iscritti ci on ci.id = c.iscritto_id where c.id = r.compagno_id and not c.ritirata), nullif(trim(r.compagno_nome), ''), '(cerca compagno)')), 80)
  from iscrizioni_evento r left join iscritti i on i.id = r.iscritto_id
  where r.evento_id = evento and not r.ritirata and not r.in_lista_attesa
    and (r.compagno_id is null or r.id < r.compagno_id or not exists (select 1 from iscrizioni_evento c where c.id = r.compagno_id and not c.ritirata and not c.in_lista_attesa));
  get diagnostics n = row_count; return n;
end $$;
revoke execute on function torneo_importa_coppie(uuid) from public, anon;
grant execute on function torneo_importa_coppie(uuid) to authenticated;

create or replace function torneo_coppia(evento uuid, nome_dato text, squadra uuid default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare pulito text := nullif(trim(coalesce(nome_dato, '')), ''); fatto uuid;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if pulito is null or char_length(pulito) > 80 then raise exception 'Scrivi il nome della coppia (massimo 80 caratteri)'; end if;
  if squadra is not null then update tornei_squadre set nome = pulito where id = squadra and evento_id = evento returning id into fatto; if fatto is null then raise exception 'Coppia non trovata'; end if; return fatto; end if;
  if exists (select 1 from tornei_partite where evento_id = evento) then raise exception 'Gironi o tabellone sono gia'' fatti: per aggiungere una coppia azzera e rifai'; end if;
  insert into tornei_squadre (evento_id, nome) values (evento, pulito) returning id into fatto; return fatto;
end $$;
revoke execute on function torneo_coppia(uuid, text, uuid) from public, anon;
grant execute on function torneo_coppia(uuid, text, uuid) to authenticated;

create or replace function torneo_togli_coppia(squadra uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if exists (select 1 from tornei_partite p where squadra in (p.squadra_a, p.squadra_b)) then raise exception 'Questa coppia e'' gia'' nei gironi o nel tabellone: per toglierla azzera e rifai'; end if;
  delete from tornei_squadre where id = squadra;
end $$;
revoke execute on function torneo_togli_coppia(uuid) from public, anon;
grant execute on function torneo_togli_coppia(uuid) to authenticated;

create or replace function torneo_azzera(evento uuid, cosa text default 'tutto') returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if cosa = 'finali' then delete from tornei_partite where evento_id = evento and fase = 'finale'; return; end if;
  delete from tornei_partite where evento_id = evento;
  if cosa = 'coppie' then delete from tornei_squadre where evento_id = evento; else update tornei_squadre set girone = null where evento_id = evento; end if;
end $$;
revoke execute on function torneo_azzera(uuid, text) from public, anon;
grant execute on function torneo_azzera(uuid, text) to authenticated;

create or replace function torneo_crea_finali(evento uuid, passano int default null) returns int
language plpgsql security definer set search_path = public as $$
declare teste uuid[]; q int; s int := 2; ordine int[]; i int; turno_ora int; r record; ha_gironi boolean;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if exists (select 1 from tornei_partite where evento_id = evento and fase = 'finale') then raise exception 'Il tabellone finale c''e'' gia'': per rifarlo azzera'; end if;
  ha_gironi := exists (select 1 from tornei_partite where evento_id = evento and fase = 'girone');
  if ha_gironi then
    if passano is null or passano < 1 then raise exception 'Scegli quante coppie passano per girone'; end if;
    if exists (select 1 from tornei_partite where evento_id = evento and fase = 'girone' and punti_a is null) then raise exception 'Mancano ancora dei risultati dei gironi'; end if;
    select array_agg(c.squadra_id order by c.posizione, c.vinte desc, c.fatti - c.subiti desc, c.fatti desc, c.girone) into teste from torneo_classifica(evento) c where c.posizione <= passano;
  else
    select array_agg(id order by random()) into teste from tornei_squadre where evento_id = evento;
  end if;
  q := coalesce(array_length(teste, 1), 0);
  if q < 2 then raise exception 'Servono almeno 2 coppie'; end if;
  if q > 16 then raise exception 'Il tabellone arriva fino a 16 coppie: ne passerebbero %', q; end if;
  while s < q loop s := s * 2; end loop;
  ordine := case s when 2 then array[1,2] when 4 then array[1,4,2,3] when 8 then array[1,8,4,5,2,7,3,6] else array[1,16,8,9,4,13,5,12,2,15,7,10,3,14,6,11] end;
  turno_ora := s / 2;
  while turno_ora >= 1 loop
    for i in 1 .. turno_ora loop
      if turno_ora = s / 2 then
        insert into tornei_partite (evento_id, fase, turno, posto, squadra_a, squadra_b, passa_da_sola)
        values (evento, 'finale', turno_ora, i, teste[ordine[2 * i - 1]], case when ordine[2 * i] <= q then teste[ordine[2 * i]] end, ordine[2 * i] > q);
      else
        insert into tornei_partite (evento_id, fase, turno, posto) values (evento, 'finale', turno_ora, i);
      end if;
    end loop;
    turno_ora := turno_ora / 2;
  end loop;
  -- la finale per il 3° posto: la giocano le due perdenti delle semifinali
  if s >= 4 then insert into tornei_partite (evento_id, fase, turno, posto, passa_da_sola) values (evento, 'finale', 1, 2, s = 4 and q = 3); end if;
  for r in select id from tornei_partite where evento_id = evento and fase = 'finale' and passa_da_sola and not (turno = 1 and posto = 2) loop perform torneo_avanza(r.id); end loop;
  return s - 1 + case when s >= 4 then 1 else 0 end;
end $$;
revoke execute on function torneo_crea_finali(uuid, int) from public, anon;
grant execute on function torneo_crea_finali(uuid, int) to authenticated;

-- Le partite dei gironi, tutti contro tutti, con le coppie gia' messe nei gironi. Funzione interna.
create or replace function torneo_partite_gironi(evento uuid) returns int
language plpgsql security definer set search_path = public as $$
declare lettera text; sq uuid[]; n int; giro int; k int; fatte int := 0; ultimo uuid;
begin
  for lettera in select distinct girone from tornei_squadre where evento_id = evento and girone is not null order by 1 loop
    select array_agg(id order by random()) into sq from tornei_squadre where evento_id = evento and girone = lettera;
    if array_length(sq, 1) % 2 = 1 then sq := sq || null::uuid; end if;
    n := array_length(sq, 1);
    for giro in 1 .. n - 1 loop
      for k in 1 .. n / 2 loop
        if sq[k] is not null and sq[n + 1 - k] is not null then
          fatte := fatte + 1;
          insert into tornei_partite (evento_id, fase, girone, turno, posto, squadra_a, squadra_b) values (evento, 'girone', lettera, giro, k, sq[k], sq[n + 1 - k]);
        end if;
      end loop;
      ultimo := sq[n]; sq := sq[1:1] || ultimo || sq[2:n - 1];
    end loop;
  end loop;
  return fatte;
end $$;
revoke execute on function torneo_partite_gironi(uuid) from public, anon, authenticated;

-- Gironi sorteggiati dall'app.
create or replace function torneo_crea_gironi(evento uuid, quanti int) returns int
language plpgsql security definer set search_path = public as $$
declare tot int;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if exists (select 1 from tornei_partite where evento_id = evento) then raise exception 'Gironi o tabellone ci sono gia'': prima azzera'; end if;
  select count(*) into tot from tornei_squadre where evento_id = evento;
  if quanti is null or quanti < 1 or quanti > 8 then raise exception 'I gironi possono essere da 1 a 8'; end if;
  if tot < quanti * 2 then raise exception 'Servono almeno 2 coppie per girone: ne hai % per % gironi', tot, quanti; end if;
  update tornei_squadre s set girone = chr((65 + ((x.riga - 1) % quanti))::int) from (select id, row_number() over (order by random()) as riga from tornei_squadre where evento_id = evento) x where s.id = x.id;
  return torneo_partite_gironi(evento);
end $$;
revoke execute on function torneo_crea_gironi(uuid, int) from public, anon;
grant execute on function torneo_crea_gironi(uuid, int) to authenticated;

-- Gironi composti a mano (per livello, o come decide l'allenatore): "scelte" dice per ogni coppia la lettera del girone, es. {"<id coppia>": "A"}.
create or replace function torneo_crea_gironi_scelti(evento uuid, scelte jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if exists (select 1 from tornei_partite where evento_id = evento) then raise exception 'Gironi o tabellone ci sono gia'': prima azzera'; end if;
  if scelte is null or jsonb_typeof(scelte) <> 'object' then raise exception 'Scegli il girone di ogni coppia'; end if;
  if exists (select 1 from tornei_squadre s where s.evento_id = evento and coalesce(scelte ->> s.id::text, '') !~ '^[A-H]$') then raise exception 'Ogni coppia deve avere il suo girone'; end if;
  update tornei_squadre s set girone = scelte ->> s.id::text where s.evento_id = evento;
  for r in select girone, count(*) as n from tornei_squadre where evento_id = evento group by girone loop
    if r.n < 2 then update tornei_squadre set girone = null where evento_id = evento; raise exception 'Nel girone % c''e'' una coppia sola: ne servono almeno 2', r.girone; end if;
  end loop;
  return torneo_partite_gironi(evento);
end $$;
revoke execute on function torneo_crea_gironi_scelti(uuid, jsonb) from public, anon;
grant execute on function torneo_crea_gironi_scelti(uuid, jsonb) to authenticated;

-- Chi vince va avanti; chi perde la semifinale va alla finale per il 3° posto. Funzione interna.
create or replace function torneo_avanza(partita uuid) returns void
language plpgsql security definer set search_path = public as $$
declare p tornei_partite%rowtype; vince uuid; perde uuid; dopo tornei_partite%rowtype; terzo tornei_partite%rowtype;
begin
  select * into p from tornei_partite where id = partita;
  if p.fase <> 'finale' or p.turno = 1 then return; end if;
  vince := case when p.passa_da_sola then coalesce(p.squadra_a, p.squadra_b) when p.punti_a is null then null when p.punti_a > p.punti_b then p.squadra_a else p.squadra_b end;
  perde := case when p.passa_da_sola or p.punti_a is null then null when p.punti_a > p.punti_b then p.squadra_b else p.squadra_a end;
  select * into dopo from tornei_partite where evento_id = p.evento_id and fase = 'finale' and turno = p.turno / 2 and posto = (p.posto + 1) / 2;
  if dopo.id is not null then
    if p.posto % 2 = 1 and dopo.squadra_a is distinct from vince then
      update tornei_partite set squadra_a = vince, punti_a = null, punti_b = null, parziali_a = null, parziali_b = null where id = dopo.id; perform torneo_avanza(dopo.id);
    elsif p.posto % 2 = 0 and dopo.squadra_b is distinct from vince then
      update tornei_partite set squadra_b = vince, punti_a = null, punti_b = null, parziali_a = null, parziali_b = null where id = dopo.id; perform torneo_avanza(dopo.id);
    end if;
  end if;
  if p.turno = 2 then
    select * into terzo from tornei_partite where evento_id = p.evento_id and fase = 'finale' and turno = 1 and posto = 2;
    if terzo.id is not null then
      if p.posto % 2 = 1 and terzo.squadra_a is distinct from perde then update tornei_partite set squadra_a = perde, punti_a = null, punti_b = null, parziali_a = null, parziali_b = null where id = terzo.id;
      elsif p.posto % 2 = 0 and terzo.squadra_b is distinct from perde then update tornei_partite set squadra_b = perde, punti_a = null, punti_b = null, parziali_a = null, parziali_b = null where id = terzo.id; end if;
    end if;
  end if;
end $$;
revoke execute on function torneo_avanza(uuid) from public, anon, authenticated;

-- La formula delle partite: 'set21' un set a 21; 'due_su_tre_15' due set su tre a 15 con i vantaggi; 'primo_a_16' vince chi arriva prima a 16.
create or replace function torneo_formato(evento uuid, gironi text, finali text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  if gironi not in ('set21', 'due_su_tre_15', 'primo_a_16') or finali not in ('set21', 'due_su_tre_15', 'primo_a_16') then raise exception 'Formula non valida'; end if;
  if gironi is distinct from (select formato_gironi from eventi where id = evento) and exists (select 1 from tornei_partite where evento_id = evento and fase = 'girone' and punti_a is not null) then raise exception 'Nei gironi ci sono gia'' dei risultati: la formula dei gironi non si cambia piu'''; end if;
  if finali is distinct from (select formato_finali from eventi where id = evento) and exists (select 1 from tornei_partite where evento_id = evento and fase = 'finale' and punti_a is not null) then raise exception 'Nel tabellone ci sono gia'' dei risultati: la formula delle finali non si cambia piu'''; end if;
  update eventi set formato_gironi = gironi, formato_finali = finali where id = evento;
  if not found then raise exception 'Torneo non trovato'; end if;
end $$;
revoke execute on function torneo_formato(uuid, text, text) from public, anon;
grant execute on function torneo_formato(uuid, text, text) to authenticated;

-- Scrive il risultato set per set (due liste vuote lo cancellano). Controlla che torni con la formula scelta.
create or replace function torneo_risultato_set(partita uuid, a int[], b int[]) returns void
language plpgsql security definer set search_path = public as $$
declare p tornei_partite%rowtype; formato text; n int := coalesce(array_length(a, 1), 0); k int; va int := 0; vb int := 0; arrivo int; lim int;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo il responsabile o un allenatore'; end if;
  select * into p from tornei_partite where id = partita for update;
  if p.id is null then raise exception 'Partita non trovata'; end if;
  if p.passa_da_sola then raise exception 'Questa coppia non deve giocare questa partita'; end if;
  if p.squadra_a is null or p.squadra_b is null then raise exception 'Mancano ancora le coppie di questa partita'; end if;
  if p.fase = 'girone' and exists (select 1 from tornei_partite where evento_id = p.evento_id and fase = 'finale') then raise exception 'Il tabellone finale e'' gia'' fatto: per correggere i gironi togli prima il tabellone finale'; end if;
  if n <> coalesce(array_length(b, 1), 0) then raise exception 'Scrivi tutti e due i punteggi di ogni set'; end if;
  if n = 0 then update tornei_partite set punti_a = null, punti_b = null, parziali_a = null, parziali_b = null where id = partita; perform torneo_avanza(partita); return; end if;
  select case when p.fase = 'girone' then formato_gironi else formato_finali end into formato from eventi where id = p.evento_id;
  arrivo := case formato when 'due_su_tre_15' then 15 when 'primo_a_16' then 16 else 21 end;
  if formato = 'due_su_tre_15' then if n not in (2, 3) then raise exception 'Con due set su tre servono 2 o 3 set'; end if; elsif n <> 1 then raise exception 'Con questa formula si gioca un set solo'; end if;
  for k in 1 .. n loop
    if a[k] is null or b[k] is null or a[k] < 0 or b[k] < 0 or a[k] > 99 or b[k] > 99 then raise exception 'Punteggio non valido nel set %', k; end if;
    if a[k] = b[k] then raise exception 'Nel set % c''e'' un pareggio: controlla il punteggio', k; end if;
    lim := greatest(a[k], b[k]);
    if lim < arrivo then raise exception 'Set %: con questa formula si arriva almeno a %', k, arrivo; end if;
    if formato = 'primo_a_16' and lim <> 16 then raise exception 'Set %: vince chi arriva prima a 16, quindi il punteggio piu'' alto e'' 16', k; end if;
    if formato <> 'primo_a_16' and abs(a[k] - b[k]) < 2 then raise exception 'Set %: con i vantaggi si vince con due punti di scarto', k; end if;
    if formato <> 'primo_a_16' and lim > arrivo and abs(a[k] - b[k]) <> 2 then raise exception 'Set %: oltre il % si chiude con due punti di scarto esatti', k, arrivo; end if;
    if formato = 'due_su_tre_15' and k = 3 and (va <> 1 or vb <> 1) then raise exception 'Il terzo set si gioca solo sull''uno pari'; end if;
    if a[k] > b[k] then va := va + 1; else vb := vb + 1; end if;
  end loop;
  if formato = 'due_su_tre_15' and greatest(va, vb) <> 2 then raise exception 'Manca il terzo set: siete uno pari'; end if;
  update tornei_partite set parziali_a = a, parziali_b = b, punti_a = case when formato = 'due_su_tre_15' then va else a[1] end, punti_b = case when formato = 'due_su_tre_15' then vb else b[1] end where id = partita;
  perform torneo_avanza(partita);
end $$;
revoke execute on function torneo_risultato_set(uuid, int[], int[]) from public, anon;
grant execute on function torneo_risultato_set(uuid, int[], int[]) to authenticated;

-- La vecchia scrittura con un solo punteggio resta, ma passa dagli stessi controlli.
create or replace function torneo_risultato(partita uuid, a int, b int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if a is null and b is null then perform torneo_risultato_set(partita, '{}'::int[], '{}'::int[]); else perform torneo_risultato_set(partita, array[a], array[b]); end if;
end $$;
revoke execute on function torneo_risultato(uuid, int, int) from public, anon;
grant execute on function torneo_risultato(uuid, int, int) to authenticated;
