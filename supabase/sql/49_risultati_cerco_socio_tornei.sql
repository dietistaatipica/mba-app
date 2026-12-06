-- 49: risultati FIPAV e AIBVC dentro l'app, "Cerco socio" per i tornei aperto a tutti, con foto e storico dei piazzamenti.
-- Dopo il 48. Si puo' rilanciare.

-- =========== 1. NOMI CONFRONTABILI: "DRAGO GUGLIELMO", "Guglielmo Drago" e "Guglielmo  Dragò" diventano tutti "drago guglielmo"
create or replace function chiave_nome(t text) returns text
language sql immutable as $$
  select nullif(array_to_string(array(
    select w from regexp_split_to_table(regexp_replace(translate(lower(coalesce(t, '')), 'àáâäãèéêëìíîïòóôöõùúûüçñ''’', 'aaaaaeeeeiiiiooooouuuucn  '), '[^a-z ]', ' ', 'g'), '\s+') w
    where w <> '' order by w), ' '), '')
$$;

-- =========== 2. TORNEI GIOCATI, CLASSIFICHE E PARTITE (letti dai siti ufficiali dalla funzione "leggi-risultati")
-- Restano separati dal calendario: il calendario dopo un mese si svuota, lo storico dei piazzamenti resta.
create table if not exists tornei_giocati (
  ente text not null check (ente in ('fipav', 'aibvc')), codice text not null,
  nome text, tipologia text, livello text, genere text, regione text, citta text, dal date, al date, link text,
  fonte text,                       -- FIPAV: il file pubblico con le partite
  coppie int, risultati_il timestamptz, provato_il timestamptz, tentativi int not null default 0,
  primary key (ente, codice)
);
create index if not exists tornei_giocati_da_leggere on tornei_giocati (ente, dal desc) where risultati_il is null;
alter table tornei_giocati enable row level security;

create table if not exists risultati_esterni (
  ente text not null, codice text not null, posizione int, coppia text not null, giocatori text[] not null default '{}', chiavi text[] not null default '{}',
  punti numeric(8,2), eliminato text,
  primary key (ente, codice, coppia),
  foreign key (ente, codice) references tornei_giocati (ente, codice) on delete cascade
);
create index if not exists risultati_esterni_per_nome on risultati_esterni using gin (chiavi);
alter table risultati_esterni enable row level security;

create table if not exists partite_esterne (
  ente text not null, codice text not null, n int not null, fase text, ordine_fase int, coppia_a text, coppia_b text,
  set_a int[], set_b int[], vince smallint, campo text, quando text,
  primary key (ente, codice, n),
  foreign key (ente, codice) references tornei_giocati (ente, codice) on delete cascade
);
alter table partite_esterne enable row level security;

create table if not exists letture_risultati (
  ente text primary key, pagina int not null default 1, finito boolean not null default false, elenco_il date,
  letto_il timestamptz, quanti int, errore text, provato_il timestamptz
);
alter table letture_risultati enable row level security;
insert into letture_risultati (ente) values ('fipav'), ('aibvc') on conflict (ente) do nothing;

-- Il server mette in coda i tornei finiti (senza toccare quelli gia' letti).
create or replace function risultati_coda(ente_dato text, righe jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare n int := 0;
begin
  if ente_dato not in ('fipav', 'aibvc') or righe is null or jsonb_typeof(righe) <> 'array' then return 0; end if;
  insert into tornei_giocati (ente, codice, nome, tipologia, livello, genere, regione, citta, dal, al, link, fonte)
  select ente_dato, x.codice, left(x.nome, 160), left(x.tipologia, 120), left(x.livello, 20), x.genere, left(x.regione, 60), left(x.citta, 80), x.dal, coalesce(x.al, x.dal), left(x.link, 300), left(x.fonte, 200)
  from jsonb_to_recordset(righe) as x(codice text, nome text, tipologia text, livello text, genere text, regione text, citta text, dal date, al date, link text, fonte text)
  where x.codice is not null and x.dal is not null
  on conflict (ente, codice) do update set nome = coalesce(excluded.nome, tornei_giocati.nome), tipologia = coalesce(excluded.tipologia, tornei_giocati.tipologia),
    livello = coalesce(excluded.livello, tornei_giocati.livello), genere = coalesce(excluded.genere, tornei_giocati.genere), regione = coalesce(excluded.regione, tornei_giocati.regione),
    citta = coalesce(excluded.citta, tornei_giocati.citta), dal = excluded.dal, al = excluded.al, link = coalesce(excluded.link, tornei_giocati.link), fonte = coalesce(excluded.fonte, tornei_giocati.fonte);
  get diagnostics n = row_count;
  return n;
end $$;

-- Quali tornei leggere adesso: prima i piu' recenti. Chi non ha ancora risultati si riprova una volta al giorno per due settimane.
create or replace function risultati_da_leggere(ente_dato text, quanti int) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('codice', t.codice, 'fonte', t.fonte, 'dal', t.dal) order by t.dal desc), '[]'::jsonb)
  from (select * from tornei_giocati t
        where t.ente = ente_dato and t.risultati_il is null and coalesce(t.al, t.dal) < (now() at time zone 'Europe/Rome')::date
          and (t.provato_il is null or t.provato_il < now() - interval '20 hours')
          and (t.tentativi < 2 or t.dal >= (now() at time zone 'Europe/Rome')::date - 14)
        order by t.dal desc limit greatest(1, least(quanti, 80))) t
$$;

-- AIBVC: quali tornei dell'elenco abbiamo gia' letto.
create or replace function risultati_gia_letti(ente_dato text, codici text[]) returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(codice), '{}') from tornei_giocati where ente = ente_dato and codice = any(codici)
    and (risultati_il is not null or provato_il > now() - interval '20 hours' or (tentativi >= 2 and dal < (now() at time zone 'Europe/Rome')::date - 14))
$$;

-- Salva classifica e partite di un torneo. Senza nulla da salvare, segna solo il tentativo.
create or replace function risultati_salva(ente_dato text, codice_dato text, torneo jsonb, classifica jsonb, partite jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare n int := 0;
begin
  if ente_dato not in ('fipav', 'aibvc') or codice_dato is null then raise exception 'Torneo sconosciuto'; end if;
  if torneo is not null and torneo ? 'dal' then
    perform risultati_coda(ente_dato, jsonb_build_array(torneo || jsonb_build_object('codice', codice_dato)));
  end if;
  if not exists (select 1 from tornei_giocati where ente = ente_dato and codice = codice_dato) then return 0; end if;
  if coalesce(jsonb_array_length(case when jsonb_typeof(classifica) = 'array' then classifica end), 0) = 0
     and coalesce(jsonb_array_length(case when jsonb_typeof(partite) = 'array' then partite end), 0) = 0 then
    update tornei_giocati set provato_il = now(), tentativi = tentativi + 1 where ente = ente_dato and codice = codice_dato;
    return 0;
  end if;
  delete from risultati_esterni where ente = ente_dato and codice = codice_dato;
  insert into risultati_esterni (ente, codice, posizione, coppia, giocatori, chiavi, punti, eliminato)
  select distinct on (left(x.coppia, 120)) ente_dato, codice_dato, x.posizione, left(x.coppia, 120),
         coalesce((select array_agg(left(g, 80)) from jsonb_array_elements_text(coalesce(x.giocatori, '[]')) g), '{}'),
         coalesce((select array_agg(chiave_nome(g)) from jsonb_array_elements_text(coalesce(x.giocatori, '[]')) g where chiave_nome(g) is not null), '{}'),
         x.punti, left(x.eliminato, 60)
  from jsonb_to_recordset(coalesce(classifica, '[]')) as x(posizione int, coppia text, giocatori jsonb, punti numeric, eliminato text)
  where nullif(trim(x.coppia), '') is not null
  order by left(x.coppia, 120), x.posizione nulls last;
  get diagnostics n = row_count;
  delete from partite_esterne where ente = ente_dato and codice = codice_dato;
  insert into partite_esterne (ente, codice, n, fase, ordine_fase, coppia_a, coppia_b, set_a, set_b, vince, campo, quando)
  select ente_dato, codice_dato, x.n, left(x.fase, 80), x.ordine_fase, left(x.coppia_a, 120), left(x.coppia_b, 120),
         (select array_agg(v::int) from jsonb_array_elements_text(coalesce(x.set_a, '[]')) v where v ~ '^[0-9]+$'),
         (select array_agg(v::int) from jsonb_array_elements_text(coalesce(x.set_b, '[]')) v where v ~ '^[0-9]+$'),
         x.vince, left(x.campo, 20), left(x.quando, 30)
  from jsonb_to_recordset(coalesce(partite, '[]')) as x(n int, fase text, ordine_fase int, coppia_a text, coppia_b text, set_a jsonb, set_b jsonb, vince smallint, campo text, quando text)
  where x.n is not null
  on conflict do nothing;
  update tornei_giocati set risultati_il = now(), provato_il = now(), tentativi = tentativi + 1, coppie = nullif(n, 0) where ente = ente_dato and codice = codice_dato;
  -- le partite partita per partita si tengono 3 mesi; le classifiche restano
  delete from partite_esterne p using tornei_giocati t where t.ente = p.ente and t.codice = p.codice and t.dal < (now() at time zone 'Europe/Rome')::date - 90;
  return n;
end $$;

-- Il punto a cui e' arrivata la lettura (lo usa solo il server).
create or replace function risultati_segna(ente_dato text, pagina_data int, finito_dato boolean, elenco_dato date, quanti_dato int, problema text) returns void
language sql security definer set search_path = public as $$
  update letture_risultati set pagina = coalesce(pagina_data, pagina), finito = coalesce(finito_dato, finito), elenco_il = coalesce(elenco_dato, elenco_il),
    provato_il = now(), letto_il = case when problema is null then now() else letto_il end, quanti = coalesce(quanti_dato, quanti), errore = problema
  where ente = ente_dato
$$;

revoke execute on function risultati_coda(text, jsonb), risultati_da_leggere(text, int), risultati_gia_letti(text, text[]), risultati_salva(text, text, jsonb, jsonb, jsonb),
  risultati_segna(text, int, boolean, date, int, text) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then
  grant execute on function risultati_coda(text, jsonb), risultati_da_leggere(text, int), risultati_gia_letti(text, text[]), risultati_salva(text, text, jsonb, jsonb, jsonb),
    risultati_segna(text, int, boolean, date, int, text) to service_role;
  grant select on letture_risultati, tornei_giocati to service_role;
end if; end $$;

-- =========== 3. RISULTATI NELL'APP
-- Il calendario dice anche quali tornei giocati hanno classifica e tabellone dentro l'app.
create or replace function calendario_tornei() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  return jsonb_build_object(
    'tornei', coalesce((select jsonb_agg(to_jsonb(t) - 'visto_il' order by t.dal, t.regione, t.citta, t.nome, t.genere) from tornei_esterni t where coalesce(t.al, t.dal) >= oggi), '[]'::jsonb),
    'passati', coalesce((select jsonb_agg((to_jsonb(t) - 'visto_il') || jsonb_build_object('ha_risultati', g.risultati_il is not null)
                           order by t.dal desc, t.regione, t.citta, t.nome, t.genere)
                         from tornei_esterni t left join tornei_giocati g on g.ente = t.ente and g.codice = t.codice
                         where coalesce(t.al, t.dal) < oggi and t.dal >= oggi - 60), '[]'::jsonb),
    'letture', coalesce((select jsonb_object_agg(l.ente, jsonb_build_object('letto_il', l.letto_il, 'quanti', l.quanti, 'errore', l.errore)) from letture_calendario l), '{}'::jsonb),
    'risultati', coalesce((select jsonb_object_agg(l.ente, jsonb_build_object('letto_il', l.letto_il, 'errore', l.errore)) from letture_risultati l), '{}'::jsonb));
end $$;

create or replace function risultati_torneo(ente_dato text, codice_dato text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  return (select jsonb_build_object(
    'torneo', jsonb_build_object('ente', t.ente, 'codice', t.codice, 'nome', t.nome, 'tipologia', t.tipologia, 'livello', t.livello, 'genere', t.genere,
                                 'citta', t.citta, 'regione', t.regione, 'dal', t.dal, 'al', t.al, 'link', t.link, 'letto_il', t.risultati_il),
    'classifica', coalesce((select jsonb_agg(jsonb_build_object('posizione', r.posizione, 'coppia', r.coppia, 'giocatori', to_jsonb(r.giocatori), 'punti', r.punti, 'eliminato', r.eliminato)
                              order by r.posizione nulls last, r.coppia) from risultati_esterni r where r.ente = t.ente and r.codice = t.codice), '[]'::jsonb),
    'partite', coalesce((select jsonb_agg(jsonb_build_object('n', p.n, 'fase', p.fase, 'coppia_a', p.coppia_a, 'coppia_b', p.coppia_b, 'set_a', to_jsonb(p.set_a), 'set_b', to_jsonb(p.set_b),
                              'vince', p.vince, 'campo', p.campo, 'quando', p.quando) order by p.ordine_fase, p.n) from partite_esterne p where p.ente = t.ente and p.codice = t.codice), '[]'::jsonb))
    from tornei_giocati t where t.ente = ente_dato and t.codice = codice_dato);
end $$;
revoke execute on function risultati_torneo(text, text) from public, anon;
grant execute on function risultati_torneo(text, text) to authenticated;

-- Lo storico di un giocatore: i piazzamenti dal 1° al 5° posto nei tornei FIPAV e AIBVC.
create or replace function storico_di(chiave text, quanti int default 12) returns jsonb
language sql stable security definer set search_path = public as $$
  select case when chiave is null then null else jsonb_build_object(
    'podi', (select count(*) from risultati_esterni r where chiave = any(r.chiavi) and r.posizione between 1 and 3),
    'vittorie', (select count(*) from risultati_esterni r where chiave = any(r.chiavi) and r.posizione = 1),
    'top5', (select count(*) from risultati_esterni r where chiave = any(r.chiavi) and r.posizione between 1 and 5),
    'tornei', (select count(*) from risultati_esterni r where chiave = any(r.chiavi)),
    'piazzamenti', coalesce((select jsonb_agg(x order by (x->>'dal') desc) from (
        select jsonb_build_object('ente', t.ente, 'codice', t.codice, 'torneo', t.nome, 'tipologia', t.tipologia, 'livello', t.livello, 'genere', t.genere, 'citta', t.citta,
                                  'dal', t.dal, 'posizione', r.posizione, 'coppia', r.coppia, 'link', t.link) x
        from risultati_esterni r join tornei_giocati t on t.ente = r.ente and t.codice = r.codice
        where chiave = any(r.chiavi) and r.posizione between 1 and 5 order by t.dal desc limit greatest(1, least(quanti, 40))) s), '[]'::jsonb)) end
$$;
revoke execute on function storico_di(text, int) from public, anon, authenticated;

create or replace function storico_giocatore(nome_dato text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  if chiave_nome(nome_dato) is null or position(' ' in chiave_nome(nome_dato)) = 0 then raise exception 'Scrivi nome e cognome'; end if;
  return storico_di(chiave_nome(nome_dato), 40);
end $$;
revoke execute on function storico_giocatore(text) from public, anon;
grant execute on function storico_giocatore(text) to authenticated;

-- =========== 4. FOTO PER "CERCO SOCIO": cartella "foto-soci", ognuno carica solo nella propria cartella (<utente>/...)
insert into storage.buckets (id, name, public) values ('foto-soci', 'foto-soci', false) on conflict (id) do nothing;
do $$ begin
  update storage.buckets set file_size_limit = 6291456, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'] where id = 'foto-soci';
exception when undefined_column then null; end $$;
drop policy if exists "foto soci: chi e' nell'app le vede" on storage.objects;
create policy "foto soci: chi e' nell'app le vede" on storage.objects for select to authenticated using (bucket_id = 'foto-soci');
drop policy if exists "foto soci: ognuno carica le sue" on storage.objects;
create policy "foto soci: ognuno carica le sue" on storage.objects for insert to authenticated
  with check (bucket_id = 'foto-soci' and split_part(name, '/', 1) = auth.uid()::text);
drop policy if exists "foto soci: ognuno sostituisce le sue" on storage.objects;
create policy "foto soci: ognuno sostituisce le sue" on storage.objects for update to authenticated
  using (bucket_id = 'foto-soci' and split_part(name, '/', 1) = auth.uid()::text);
drop policy if exists "foto soci: ognuno toglie le sue" on storage.objects;
create policy "foto soci: ognuno toglie le sue" on storage.objects for delete to authenticated
  using (bucket_id = 'foto-soci' and (split_part(name, '/', 1) = auth.uid()::text or ruolo_corrente() = 'admin'));

-- =========== 5. CERCO SOCIO PER I TORNEI: aperto a tutti quelli che entrano nell'app, anche senza scheda
create table if not exists socio_annunci (
  utente_id uuid primary key, iscritto_id uuid references iscritti(id) on delete cascade,
  nome text not null, cognome text not null, email text, cellulare text,
  genere text not null check (genere in ('M', 'F', 'X')),
  livello_gioco text not null check (livello_gioco in ('principiante', 'amatoriali', 'podi_amatoriali', 'podi_l1', 'podi_l2')),
  torneo_ente text check (torneo_ente in ('fipav', 'aibvc', 'mba')), torneo_codice text, torneo_nome text, torneo_dal date, torneo_dove text,
  nota text, foto_profilo text not null, foto text[] not null default '{}',
  mostra_numero boolean not null default true, mostra_storico boolean not null default true, nome_classifiche text,
  creato_il timestamptz not null default now(), scade_il date not null
);
alter table socio_annunci enable row level security;
do $$ begin if to_regclass('auth.users') is not null then
  begin alter table socio_annunci add constraint socio_annunci_utente foreign key (utente_id) references auth.users(id) on delete cascade; exception when duplicate_object then null; end;
end if; end $$;

-- Le vecchie ricerche (senza foto) non si possono portare: chi le aveva viene avvisato di rifarle.
do $$ declare r record; begin
  if to_regclass('public.cerca_socio') is not null then
    for r in select i.email, i.nome from cerca_socio c join iscritti i on i.id = c.iscritto_id
             where c.scade_il >= (now() at time zone 'Europe/Rome')::date and i.email is not null loop
      begin
        perform accoda_email(r.email, r.nome, 'Cerco socio è cambiato: rifai la tua ricerca',
          format(E'Ciao %s,\n"Cerco socio" ora vale per tutti i tornei FIPAV, AIBVC e della scuola, con il tuo livello di gioco, una foto e i tuoi piazzamenti.\nLa tua ricerca di prima è stata chiusa: apri l''app e rifalla in un minuto.', r.nome),
          'cerca_socio', false);
      exception when undefined_function then null; end;
    end loop;
    drop function if exists cerca_socio_stato();
    drop function if exists cerco_socio(text, livello, text, boolean);
    drop table cerca_socio;
  end if;
end $$;

-- La scheda di chi cerca: nome, livello, torneo, foto, numero (se lo mostra), piazzamenti (se li mostra).
create or replace function socio_scheda(a socio_annunci, per_me boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', a.utente_id, 'nome', a.nome, 'cognome', a.cognome, 'genere', a.genere, 'livello', a.livello_gioco,
    'torneo', case when a.torneo_codice is null then null else jsonb_build_object('ente', a.torneo_ente, 'codice', a.torneo_codice, 'nome', a.torneo_nome, 'dal', a.torneo_dal, 'dove', a.torneo_dove) end,
    'nota', a.nota, 'foto_profilo', a.foto_profilo, 'foto', to_jsonb(a.foto), 'dal', a.creato_il, 'scade_il', a.scade_il,
    'cellulare', case when a.mostra_numero or per_me then a.cellulare end,
    'storico', case when a.mostra_storico or per_me then storico_di(chiave_nome(coalesce(nullif(trim(a.nome_classifiche), ''), a.nome || ' ' || a.cognome)), 12) end)
  || case when per_me then jsonb_build_object('mostra_numero', a.mostra_numero, 'mostra_storico', a.mostra_storico, 'nome_classifiche', a.nome_classifiche) else '{}'::jsonb end
$$;
revoke execute on function socio_scheda(socio_annunci, boolean) from public, anon, authenticated;

create or replace function socio_bacheca() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare tu uuid := auth.uid(); oggi date := (now() at time zone 'Europe/Rome')::date; i iscritti%rowtype; mia socio_annunci%rowtype;
begin
  if tu is null then raise exception 'Devi entrare nell''app'; end if;
  select * into i from iscritti where id = mio_iscritto_id();
  select * into mia from socio_annunci where utente_id = tu and scade_il >= oggi;
  return jsonb_build_object(
    'io', jsonb_build_object('ospite', i.id is null, 'nome', i.nome, 'cognome', i.cognome, 'cellulare', i.cellulare,
                             'minorenne', i.nato_il is not null and i.nato_il > oggi - interval '18 years', 'utente', tu, 'admin', ruolo_corrente() = 'admin'),
    'mia', case when mia.utente_id is null then null else socio_scheda(mia, true) end,
    'annunci', coalesce((select jsonb_agg(socio_scheda(a, false) order by a.creato_il desc) from socio_annunci a where a.scade_il >= oggi and a.utente_id <> tu), '[]'::jsonb),
    'tornei', coalesce((select jsonb_agg(x order by x->>'dal', x->>'nome') from (
        select jsonb_build_object('ente', t.ente, 'codice', t.codice, 'nome', coalesce(t.nome, t.tipologia), 'tipologia', t.tipologia, 'genere', t.genere, 'dal', t.dal,
                                  'dove', concat_ws(' · ', t.citta, t.regione), 'regione', t.regione) x
        from tornei_esterni t where t.dal between oggi and oggi + 120
        union all
        select jsonb_build_object('ente', 'mba', 'codice', e.id::text, 'nome', e.nome, 'tipologia', 'Torneo Mutina Beach Academy', 'genere', null,
                                  'dal', (e.inizia at time zone 'Europe/Rome')::date, 'dove', coalesce(s.nome, 'Modena'), 'regione', 'Emilia Romagna')
        from eventi e left join sedi s on s.id = e.sede_id
        where e.tipo = 'torneo' and not e.annullato and e.inizia >= now() - interval '12 hours') q), '[]'::jsonb));
end $$;
revoke execute on function socio_bacheca() from public, anon;
grant execute on function socio_bacheca() to authenticated;

create or replace function socio_pubblica(dati jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare tu uuid := auth.uid(); oggi date := (now() at time zone 'Europe/Rome')::date; i iscritti%rowtype; prima socio_annunci%rowtype; nuova socio_annunci%rowtype;
  v_nome text; v_cognome text; v_email text; v_cell text; v_genere text := dati->>'genere'; v_livello text := dati->>'livello';
  t_ente text := nullif(dati->>'torneo_ente', ''); t_codice text := nullif(dati->>'torneo_codice', ''); t_nome text; t_dal date; t_dove text;
  v_foto text := nullif(dati->>'foto_profilo', ''); v_altre text[]; v_nota text := nullif(trim(coalesce(dati->>'nota', '')), '');
  r record; avvisati int := 0; categoria text;
  livelli constant jsonb := '{"principiante":"Principiante","amatoriali":"Tornei amatoriali","podi_amatoriali":"Podi tornei amatoriali","podi_l1":"Podi L1","podi_l2":"Podi L2"}';
begin
  if tu is null then raise exception 'Devi entrare nell''app'; end if;
  select * into i from iscritti where id = mio_iscritto_id();
  if i.id is not null then
    if i.nato_il is not null and i.nato_il > oggi - interval '18 years' then raise exception 'Per chi ha meno di 18 anni il socio lo cerca la segreteria: scrivici'; end if;
    v_nome := i.nome; v_cognome := i.cognome; v_email := i.email;
    v_cell := coalesce(nullif(regexp_replace(coalesce(dati->>'cellulare', ''), '[^0-9+]', '', 'g'), ''), i.cellulare);
  else
    if coalesce((dati->>'maggiorenne')::boolean, false) is not true then raise exception 'Cerco socio è solo per chi ha almeno 18 anni'; end if;
    v_nome := initcap(trim(coalesce(dati->>'nome', ''))); v_cognome := initcap(trim(coalesce(dati->>'cognome', '')));
    v_email := (select email from auth.users where id = tu);
    v_cell := nullif(regexp_replace(coalesce(dati->>'cellulare', ''), '[^0-9+]', '', 'g'), '');
    if v_nome = '' or v_cognome = '' then raise exception 'Scrivi nome e cognome'; end if;
  end if;
  if v_genere not in ('M', 'F', 'X') then raise exception 'Scegli la categoria del torneo'; end if;
  if not (livelli ? coalesce(v_livello, '')) then raise exception 'Scegli il tuo livello di gioco'; end if;
  if char_length(coalesce(v_nota, '')) > 140 then raise exception 'La nota e'' troppo lunga: massimo 140 caratteri'; end if;
  if coalesce((dati->>'mostra_numero')::boolean, true) and (v_cell is null or char_length(v_cell) < 8) then raise exception 'Scrivi il tuo numero WhatsApp, oppure togli la spunta "mostra il mio numero"'; end if;
  -- la foto profilo e' obbligatoria e deve essere nella propria cartella
  if v_foto is null or split_part(v_foto, '/', 1) <> tu::text then raise exception 'Carica la tua foto profilo: è obbligatoria'; end if;
  if not exists (select 1 from storage.objects o where o.bucket_id = 'foto-soci' and o.name = v_foto) then raise exception 'La foto profilo non è stata caricata: riprova'; end if;
  select coalesce(array_agg(f order by k), '{}') into v_altre from (
    select f, k from jsonb_array_elements_text(case when jsonb_typeof(dati->'foto') = 'array' then dati->'foto' else '[]' end) with ordinality as x(f, k)
    where split_part(f, '/', 1) = tu::text and f <> v_foto and exists (select 1 from storage.objects o where o.bucket_id = 'foto-soci' and o.name = f) limit 4) s;
  -- il torneo scelto (facoltativo)
  if t_codice is not null then
    if t_ente = 'mba' then
      select e.nome, (e.inizia at time zone 'Europe/Rome')::date, coalesce(s.nome, 'Modena') into t_nome, t_dal, t_dove
      from eventi e left join sedi s on s.id = e.sede_id where e.id::text = t_codice and e.tipo = 'torneo';
    else
      select coalesce(t.nome, t.tipologia), t.dal, concat_ws(' · ', t.citta, t.regione) into t_nome, t_dal, t_dove from tornei_esterni t where t.ente = t_ente and t.codice = t_codice;
    end if;
    if t_nome is null then raise exception 'Non trovo il torneo scelto: sceglilo di nuovo'; end if;
  else t_ente := null;
  end if;
  select * into prima from socio_annunci where utente_id = tu;
  insert into socio_annunci (utente_id, iscritto_id, nome, cognome, email, cellulare, genere, livello_gioco, torneo_ente, torneo_codice, torneo_nome, torneo_dal, torneo_dove,
                             nota, foto_profilo, foto, mostra_numero, mostra_storico, nome_classifiche, creato_il, scade_il)
  values (tu, i.id, v_nome, v_cognome, v_email, v_cell, v_genere, v_livello, t_ente, t_codice, t_nome, t_dal, t_dove, v_nota, v_foto, v_altre,
          coalesce((dati->>'mostra_numero')::boolean, true), coalesce((dati->>'mostra_storico')::boolean, true), nullif(trim(coalesce(dati->>'nome_classifiche', '')), ''),
          now(), greatest(oggi + 21, coalesce(t_dal, oggi)))
  on conflict (utente_id) do update set iscritto_id = excluded.iscritto_id, nome = excluded.nome, cognome = excluded.cognome, email = excluded.email, cellulare = excluded.cellulare,
    genere = excluded.genere, livello_gioco = excluded.livello_gioco, torneo_ente = excluded.torneo_ente, torneo_codice = excluded.torneo_codice, torneo_nome = excluded.torneo_nome,
    torneo_dal = excluded.torneo_dal, torneo_dove = excluded.torneo_dove, nota = excluded.nota, foto_profilo = excluded.foto_profilo, foto = excluded.foto,
    mostra_numero = excluded.mostra_numero, mostra_storico = excluded.mostra_storico, nome_classifiche = excluded.nome_classifiche, creato_il = now(), scade_il = excluded.scade_il
  returning * into nuova;
  -- avvisa chi cerca la stessa cosa, solo alla prima ricerca o quando cambiano categoria, livello o torneo
  if prima.utente_id is not null and prima.scade_il >= oggi and prima.genere = v_genere and prima.livello_gioco = v_livello
     and coalesce(prima.torneo_codice, '') = coalesce(t_codice, '') then return 0; end if;
  categoria := case v_genere when 'M' then 'maschile' when 'F' then 'femminile' else 'misto' end;
  for r in select a.email, a.nome from socio_annunci a
           where a.utente_id <> tu and a.scade_il >= oggi and a.genere = v_genere and a.livello_gioco = v_livello and a.email is not null
             and (a.torneo_codice is null or t_codice is null or (a.torneo_ente = t_ente and a.torneo_codice = t_codice)) loop
    begin
      perform accoda_email(r.email, r.nome, v_nome || ' cerca socio come te',
        format(E'Ciao %s,\nanche %s %s cerca socio: torneo %s, livello %s%s.%s\nApri l''app e guarda "Cerco socio": trovi la sua foto, i suoi piazzamenti e come contattarvi.',
          r.nome, v_nome, left(v_cognome, 1) || '.', categoria, livelli->>v_livello,
          case when t_nome is null then '' else ', per ' || t_nome || ' del ' || to_char(t_dal, 'DD/MM') end,
          case when v_nota is null then '' else E'\nHa scritto: "' || v_nota || '"' end), 'cerca_socio', false);
      avvisati := avvisati + 1;
    exception when undefined_function then null;
    end;
  end loop;
  return avvisati;
end $$;
revoke execute on function socio_pubblica(jsonb) from public, anon;
grant execute on function socio_pubblica(jsonb) to authenticated;

create or replace function socio_trovato() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from socio_annunci where utente_id = auth.uid();
end $$;
revoke execute on function socio_trovato() from public, anon;
grant execute on function socio_trovato() to authenticated;

-- Il responsabile puo' togliere una ricerca (foto non adatta, nome falso...).
create or replace function socio_togli(utente uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() <> 'admin' then raise exception 'Solo il responsabile'; end if;
  delete from socio_annunci where utente_id = utente;
end $$;
revoke execute on function socio_togli(uuid) from public, anon;
grant execute on function socio_togli(uuid) to authenticated;

-- =========== 6. OROLOGIO DEI RISULTATI: la funzione "leggi-risultati" ogni 15 minuti legge un po' di tornei alla volta
create or replace function sveglia_risultati() returns void
language plpgsql security definer set search_path = public as $$
declare indirizzo text := (select replace(valore, 'manda-email', 'leggi-risultati') from testi where chiave = 'email_funzione_url');
begin
  if to_regnamespace('net') is null or indirizzo is null then return; end if;
  perform net.http_post(url := indirizzo, headers := '{"Content-Type": "application/json"}'::jsonb, body := '{}'::jsonb);
exception when others then null;
end $$;
revoke execute on function sveglia_risultati() from public, anon, authenticated;
do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'mba-risultati';
  perform cron.schedule('mba-risultati', '*/15 * * * *', 'select public.sveglia_risultati()');
exception when others then raise notice 'Orologio dei risultati non attivato (%): si aggiornano solo dal tasto nell''app.', sqlerrm;
end $$;

select 'ok' as fatto,
  (select count(*) from tornei_giocati) as tornei_giocati,
  (select count(*) from socio_annunci) as ricerche_socio;
