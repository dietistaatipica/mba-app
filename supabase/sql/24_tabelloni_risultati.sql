-- App MBA - Gironi, tabellone e risultati dei tornei della scuola (dopo i file 1-23). Si puo' rieseguire.
-- Il responsabile crea le coppie, i gironi e il tabellone finale e scrive i punteggi; tutti gli iscritti li vedono.

create table if not exists tornei_squadre (
  id uuid primary key default gen_random_uuid(), evento_id uuid not null references eventi(id) on delete cascade,
  nome text not null, girone text, creato_il timestamptz not null default now()
);
create index if not exists tornei_squadre_evento on tornei_squadre (evento_id);
create table if not exists tornei_partite (
  id uuid primary key default gen_random_uuid(), evento_id uuid not null references eventi(id) on delete cascade,
  fase text not null check (fase in ('girone', 'finale')), girone text not null default '', turno int not null, posto int not null,
  squadra_a uuid references tornei_squadre(id) on delete set null, squadra_b uuid references tornei_squadre(id) on delete set null,
  punti_a int, punti_b int, passa_da_sola boolean not null default false,
  unique (evento_id, fase, girone, turno, posto)
);
alter table tornei_squadre enable row level security;
alter table tornei_partite enable row level security;

-- Classifica dei gironi: prima chi ha vinto di piu', poi la differenza punti, poi i punti fatti.
create or replace function torneo_classifica(evento uuid) returns table (girone text, squadra_id uuid, nome text, giocate int, vinte int, perse int, fatti int, subiti int, posizione int)
language sql stable security definer set search_path = public as $$
  with righe as (
    select s.girone, s.id, s.nome,
      count(p.id) filter (where p.punti_a is not null)::int as giocate,
      count(p.id) filter (where p.punti_a is not null and ((p.squadra_a = s.id and p.punti_a > p.punti_b) or (p.squadra_b = s.id and p.punti_b > p.punti_a)))::int as vinte,
      coalesce(sum(case when p.punti_a is null then 0 when p.squadra_a = s.id then p.punti_a else p.punti_b end), 0)::int as fatti,
      coalesce(sum(case when p.punti_a is null then 0 when p.squadra_a = s.id then p.punti_b else p.punti_a end), 0)::int as subiti
    from tornei_squadre s left join tornei_partite p on p.evento_id = s.evento_id and p.fase = 'girone' and s.id in (p.squadra_a, p.squadra_b)
    where s.evento_id = evento and s.girone is not null group by s.girone, s.id, s.nome)
  select r.girone, r.id, r.nome, r.giocate, r.vinte, r.giocate - r.vinte, r.fatti, r.subiti,
    row_number() over (partition by r.girone order by r.vinte desc, r.fatti - r.subiti desc, r.fatti desc, r.nome)::int
  from righe r
$$;
revoke execute on function torneo_classifica(uuid) from public, anon, authenticated;

-- Tutto il torneo in un colpo solo: coppie, gironi con classifica e partite, tabellone finale, podio. Lo vede chiunque sia entrato nell'app.
create or replace function torneo_vista(evento uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare e eventi%rowtype; finale tornei_partite%rowtype; podio jsonb := '[]'::jsonb;
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  select * into e from eventi where id = evento;
  if e.id is null then raise exception 'Torneo non trovato'; end if;
  select * into finale from tornei_partite p where p.evento_id = evento and p.fase = 'finale' and p.turno = 1 and p.punti_a is not null;
  if finale.id is not null then
    podio := jsonb_build_array(
      jsonb_build_object('posto', 1, 'nome', (select nome from tornei_squadre where id = case when finale.punti_a > finale.punti_b then finale.squadra_a else finale.squadra_b end)),
      jsonb_build_object('posto', 2, 'nome', (select nome from tornei_squadre where id = case when finale.punti_a > finale.punti_b then finale.squadra_b else finale.squadra_a end)))
      || coalesce((select jsonb_agg(jsonb_build_object('posto', 3, 'nome', s.nome) order by s.nome) from tornei_partite p join tornei_squadre s on s.id = case when p.punti_a > p.punti_b then p.squadra_b else p.squadra_a end
          where p.evento_id = evento and p.fase = 'finale' and p.turno = 2 and p.punti_a is not null), '[]'::jsonb);
  end if;
  return jsonb_build_object('evento', jsonb_build_object('id', e.id, 'nome', e.nome, 'inizia', e.inizia),
    'squadre', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nome', s.nome, 'girone', s.girone) order by s.girone nulls last, s.nome) from tornei_squadre s where s.evento_id = evento), '[]'::jsonb),
    'gironi', coalesce((select jsonb_agg(jsonb_build_object('nome', g.girone,
        'classifica', (select jsonb_agg(jsonb_build_object('posizione', c.posizione, 'nome', c.nome, 'giocate', c.giocate, 'vinte', c.vinte, 'perse', c.perse, 'fatti', c.fatti, 'subiti', c.subiti) order by c.posizione) from torneo_classifica(evento) c where c.girone = g.girone),
        'partite', (select jsonb_agg(jsonb_build_object('id', p.id, 'turno', p.turno, 'a', a.nome, 'b', b.nome, 'punti_a', p.punti_a, 'punti_b', p.punti_b) order by p.turno, p.posto)
                    from tornei_partite p left join tornei_squadre a on a.id = p.squadra_a left join tornei_squadre b on b.id = p.squadra_b where p.evento_id = evento and p.fase = 'girone' and p.girone = g.girone)) order by g.girone)
      from (select distinct girone from tornei_squadre where evento_id = evento and girone is not null) g), '[]'::jsonb),
    'finali', coalesce((select jsonb_agg(jsonb_build_object('turno', t.turno, 'nome', case t.turno when 1 then 'Finale' when 2 then 'Semifinali' when 4 then 'Quarti di finale' when 8 then 'Ottavi di finale' else 'Primo turno' end,
        'partite', (select jsonb_agg(jsonb_build_object('id', p.id, 'posto', p.posto, 'a', a.nome, 'b', b.nome, 'punti_a', p.punti_a, 'punti_b', p.punti_b, 'passa_da_sola', p.passa_da_sola) order by p.posto)
                    from tornei_partite p left join tornei_squadre a on a.id = p.squadra_a left join tornei_squadre b on b.id = p.squadra_b where p.evento_id = evento and p.fase = 'finale' and p.turno = t.turno)) order by t.turno desc)
      from (select distinct turno from tornei_partite where evento_id = evento and fase = 'finale') t), '[]'::jsonb),
    'podio', podio);
end $$;
revoke execute on function torneo_vista(uuid) from public, anon;
grant execute on function torneo_vista(uuid) to authenticated;

-- I tornei che hanno gironi o tabellone, dal piu' recente: per la pagina degli iscritti e per l'albo d'oro.
create or replace function tornei_con_risultati() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'nome', e.nome, 'inizia', e.inizia,
      'vincitori', (select s.nome from tornei_partite p join tornei_squadre s on s.id = case when p.punti_a > p.punti_b then p.squadra_a else p.squadra_b end where p.evento_id = e.id and p.fase = 'finale' and p.turno = 1 and p.punti_a is not null)) order by e.inizia desc)
    from eventi e where exists (select 1 from tornei_partite p where p.evento_id = e.id)), '[]'::jsonb);
end $$;
revoke execute on function tornei_con_risultati() from public, anon;
grant execute on function tornei_con_risultati() to authenticated;

-- ------------------------------------------------------------------ il responsabile
-- Prende le coppie dalle iscrizioni (non ritirate e non in lista d'attesa). Chi cerca ancora compagno entra da solo: il nome si corregge a mano.
create or replace function torneo_importa_coppie(evento uuid) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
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
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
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
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if exists (select 1 from tornei_partite p where squadra in (p.squadra_a, p.squadra_b)) then raise exception 'Questa coppia e'' gia'' nei gironi o nel tabellone: per toglierla azzera e rifai'; end if;
  delete from tornei_squadre where id = squadra;
end $$;
revoke execute on function torneo_togli_coppia(uuid) from public, anon;
grant execute on function torneo_togli_coppia(uuid) to authenticated;

-- Azzera: 'finali' toglie solo il tabellone finale (i gironi restano), 'tutto' toglie gironi e tabellone, 'coppie' toglie anche le coppie.
create or replace function torneo_azzera(evento uuid, cosa text default 'tutto') returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if cosa = 'finali' then delete from tornei_partite where evento_id = evento and fase = 'finale'; return; end if;
  delete from tornei_partite where evento_id = evento;
  if cosa = 'coppie' then delete from tornei_squadre where evento_id = evento; else update tornei_squadre set girone = null where evento_id = evento; end if;
end $$;
drop function if exists torneo_azzera(uuid, boolean);
revoke execute on function torneo_azzera(uuid, text) from public, anon;
grant execute on function torneo_azzera(uuid, text) to authenticated;

-- Crea i gironi all'italiana: coppie sorteggiate, tutti contro tutti dentro ogni girone.
create or replace function torneo_crea_gironi(evento uuid, quanti int) returns int
language plpgsql security definer set search_path = public as $$
declare tot int; g int; lettera text; sq uuid[]; n int; giro int; k int; fatte int := 0; a uuid; b uuid; ultimo uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if exists (select 1 from tornei_partite where evento_id = evento) then raise exception 'Gironi o tabellone ci sono gia'': prima azzera'; end if;
  select count(*) into tot from tornei_squadre where evento_id = evento;
  if quanti is null or quanti < 1 or quanti > 8 then raise exception 'I gironi possono essere da 1 a 8'; end if;
  if tot < quanti * 2 then raise exception 'Servono almeno 2 coppie per girone: ne hai % per % gironi', tot, quanti; end if;
  update tornei_squadre s set girone = chr((65 + ((x.riga - 1) % quanti))::int) from (select id, row_number() over (order by random()) as riga from tornei_squadre where evento_id = evento) x where s.id = x.id;
  for g in 0 .. quanti - 1 loop
    lettera := chr(65 + g);
    select array_agg(id order by random()) into sq from tornei_squadre where evento_id = evento and girone = lettera;
    if array_length(sq, 1) % 2 = 1 then sq := sq || null::uuid; end if;
    n := array_length(sq, 1);
    for giro in 1 .. n - 1 loop
      for k in 1 .. n / 2 loop
        a := sq[k]; b := sq[n + 1 - k];
        if a is not null and b is not null then
          fatte := fatte + 1;
          insert into tornei_partite (evento_id, fase, girone, turno, posto, squadra_a, squadra_b) values (evento, 'girone', lettera, giro, k, a, b);
        end if;
      end loop;
      ultimo := sq[n]; sq := sq[1:1] || ultimo || sq[2:n - 1];   -- la prima resta ferma, le altre girano
    end loop;
  end loop;
  return fatte;
end $$;
revoke execute on function torneo_crea_gironi(uuid, int) from public, anon;
grant execute on function torneo_crea_gironi(uuid, int) to authenticated;

-- Mette una coppia nel posto giusto del turno dopo. Funzione interna.
create or replace function torneo_avanza(partita uuid) returns void
language plpgsql security definer set search_path = public as $$
declare p tornei_partite%rowtype; vince uuid; dopo tornei_partite%rowtype;
begin
  select * into p from tornei_partite where id = partita;
  if p.fase <> 'finale' or p.turno = 1 then return; end if;
  vince := case when p.passa_da_sola then coalesce(p.squadra_a, p.squadra_b) when p.punti_a is null then null when p.punti_a > p.punti_b then p.squadra_a else p.squadra_b end;
  select * into dopo from tornei_partite where evento_id = p.evento_id and fase = 'finale' and turno = p.turno / 2 and posto = (p.posto + 1) / 2;
  if dopo.id is null then return; end if;
  if p.posto % 2 = 1 then
    if dopo.squadra_a is distinct from vince then update tornei_partite set squadra_a = vince, punti_a = null, punti_b = null where id = dopo.id; perform torneo_avanza(dopo.id); end if;
  else
    if dopo.squadra_b is distinct from vince then update tornei_partite set squadra_b = vince, punti_a = null, punti_b = null where id = dopo.id; perform torneo_avanza(dopo.id); end if;
  end if;
end $$;
revoke execute on function torneo_avanza(uuid) from public, anon, authenticated;

-- Tabellone a eliminazione diretta. Con i gironi: passano le prime "passano" di ogni girone. Senza gironi: tutte le coppie, sorteggiate.
create or replace function torneo_crea_finali(evento uuid, passano int default null) returns int
language plpgsql security definer set search_path = public as $$
declare teste uuid[]; q int; s int := 2; ordine int[]; i int; turno_ora int; r record; ha_gironi boolean;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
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
  for r in select id from tornei_partite where evento_id = evento and fase = 'finale' and passa_da_sola loop perform torneo_avanza(r.id); end loop;
  return s - 1;
end $$;
revoke execute on function torneo_crea_finali(uuid, int) from public, anon;
grant execute on function torneo_crea_finali(uuid, int) to authenticated;

-- Scrive (o corregge, o cancella con due vuoti) il punteggio di una partita.
create or replace function torneo_risultato(partita uuid, a int, b int) returns void
language plpgsql security definer set search_path = public as $$
declare p tornei_partite%rowtype;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select * into p from tornei_partite where id = partita for update;
  if p.id is null then raise exception 'Partita non trovata'; end if;
  if p.passa_da_sola then raise exception 'Questa coppia passa il turno senza giocare'; end if;
  if p.squadra_a is null or p.squadra_b is null then raise exception 'Mancano ancora le coppie di questa partita'; end if;
  if (a is null) <> (b is null) then raise exception 'Scrivi tutti e due i punteggi'; end if;
  if a is not null and (a < 0 or b < 0 or a > 99 or b > 99) then raise exception 'Punteggio non valido'; end if;
  if a is not null and a = b then raise exception 'Nel beach volley non c''e'' il pareggio: controlla il punteggio'; end if;
  if p.fase = 'girone' and exists (select 1 from tornei_partite where evento_id = p.evento_id and fase = 'finale') then raise exception 'Il tabellone finale e'' gia'' fatto: per correggere i gironi togli prima il tabellone finale'; end if;
  update tornei_partite set punti_a = a, punti_b = b where id = partita;
  perform torneo_avanza(partita);
end $$;
revoke execute on function torneo_risultato(uuid, int, int) from public, anon;
grant execute on function torneo_risultato(uuid, int, int) to authenticated;
