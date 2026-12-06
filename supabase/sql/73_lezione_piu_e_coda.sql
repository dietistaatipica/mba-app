-- 73. LEZIONE: "+" PER UN GIORNO, PERSONA IN PROVA E CODA
-- 1) Il responsabile (o l'allenatore di quella lezione) aggiunge una persona solo per quel giorno, per esempio
--    perché sono dispari. Non usa recuperi, non cambia il gruppo, si può togliere fino all'ultimo.
-- 2) Il responsabile può aggiungere anche una persona nuova, in prova (nome, cognome, cellulare).
-- 3) Coda: se una lezione è piena, chi ha un recupero e il livello giusto si mette in coda; il responsabile può mettere in coda chiunque. Quando si libera un posto entra
--    da solo il primo in coda (in ordine di tempo), a meno che il responsabile non abbia dato la priorità a qualcuno.
-- Si può rieseguire senza danni.

alter table presenze add column if not exists extra boolean not null default false;   -- aggiunta solo per quel giorno

-- Chi può toccare questa lezione: il responsabile, l'allenatore del gruppo o chi la sostituisce.
create or replace function puo_gestire_lezione(gruppo uuid, giorno_lezione date) returns boolean
language sql stable security definer set search_path = public as $$
  select ruolo_corrente() = 'admin' or (ruolo_corrente() = 'coach' and mio_coach_id() is not null and (
    exists (select 1 from gruppi g where g.id = gruppo and g.coach_id = mio_coach_id())
    or exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.coach_effettivo_id = mio_coach_id())))
$$;

-- Cerca una persona da aggiungere (nome o cognome).
create or replace function cerca_per_lezione(testo text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' and ruolo_corrente() is distinct from 'coach' then raise exception 'Solo allenatori e responsabile'; end if;
  if length(trim(coalesce(testo, ''))) < 2 then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'livello', i.livello) order by i.cognome, i.nome)
    from (select * from iscritti i
          where (i.cognome || ' ' || i.nome) ilike '%' || trim(testo) || '%' or (i.nome || ' ' || i.cognome) ilike '%' || trim(testo) || '%'
          order by i.cognome, i.nome limit 12) i), '[]'::jsonb);
end $$;

-- Aggiunge la persona solo per quel giorno.
create or replace function aggiungi_per_un_giorno(iscritto uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare g gruppi%rowtype; lez uuid; blocco text;
begin
  if not puo_gestire_lezione(gruppo, giorno_lezione) then raise exception 'Puoi aggiungere persone solo alle tue lezioni'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Questo gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola è chiusa'; end if;
  if not exists (select 1 from iscritti where id = iscritto) then raise exception 'Persona non trovata'; end if;
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = iscritto) then raise exception 'Questa persona è già nel gruppo'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id)
  returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'annullata') then raise exception 'Questa lezione è stata annullata'; end if;
  if exists (select 1 from presenze p where p.lezione_id = lez and p.iscritto_id = iscritto and not p.extra) then raise exception 'Questa persona è già in questa lezione'; end if;
  -- "recupero" = ospite della lezione (così presenze, palinsesto ed email la vedono), ma senza recupero_di: non consuma recuperi
  insert into presenze (lezione_id, iscritto_id, stato, recupero, extra)
  values (lez, iscritto, 'prenotato', true, true)
  on conflict (lezione_id, iscritto_id) do update set stato = 'prenotato', recupero = true, extra = true, aggiornato_il = now();
end $$;

-- La toglie (anche all'ultimo momento).
create or replace function togli_per_un_giorno(iscritto uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not puo_gestire_lezione(gruppo, giorno_lezione) then raise exception 'Puoi togliere persone solo dalle tue lezioni'; end if;
  delete from presenze p using lezioni l
  where l.id = p.lezione_id and l.gruppo_id = gruppo and l.giorno = giorno_lezione and p.iscritto_id = iscritto and p.extra;
  if not found then raise exception 'Questa persona non era stata aggiunta per quel giorno'; end if;
end $$;

-- Persona nuova (non ancora iscritta): basta il nome. Se c'è già una scheda con lo stesso nome e cognome, usa quella.
create or replace function crea_ospite(nome_dato text, cognome_dato text, cellulare_dato text, sede text) returns uuid
language plpgsql security definer set search_path = public as $$
declare nuovo uuid;
begin
  if nullif(trim(nome_dato), '') is null then raise exception 'Scrivi almeno il nome'; end if;
  if nullif(trim(cognome_dato), '') is not null then
    select i.id into nuovo from iscritti i where lower(i.nome) = lower(trim(nome_dato)) and lower(i.cognome) = lower(trim(cognome_dato)) limit 1;
  end if;
  if nuovo is null then
    insert into iscritti (nome, cognome, cellulare, sede_id) values (initcap(trim(nome_dato)), coalesce(initcap(nullif(trim(cognome_dato), '')), ''), nullif(trim(cellulare_dato), ''), sede) returning id into nuovo;
  end if;
  return nuovo;
end $$;

-- Persona nuova, in prova, aggiunta a una lezione dal responsabile.
create or replace function aggiungi_prova_per_un_giorno(nome_dato text, cognome_dato text, cellulare_dato text, gruppo uuid, giorno_lezione date) returns uuid
language plpgsql security definer set search_path = public as $$
declare nuovo uuid; g gruppi%rowtype; lez uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile aggiunge persone nuove'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  nuovo := crea_ospite(nome_dato, cognome_dato, cellulare_dato, g.sede_id);
  perform aggiungi_per_un_giorno(nuovo, gruppo, giorno_lezione);
  select l.id into lez from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione;
  update presenze set prova = true where lezione_id = lez and iscritto_id = nuovo;
  return nuovo;
end $$;

-- ============ CODA ============
create table if not exists coda_lezioni (
  id uuid primary key default gen_random_uuid(),
  gruppo_id uuid not null references gruppi(id) on delete cascade,
  giorno date not null,
  iscritto_id uuid not null references iscritti(id) on delete cascade,
  creata_il timestamptz not null default now(),
  priorita boolean not null default false,
  priorita_il timestamptz,
  stato text not null default 'in_coda' check (stato in ('in_coda', 'entrato', 'uscito', 'scaduto')),
  chiusa_il timestamptz,
  unique (gruppo_id, giorno, iscritto_id)
);
-- Messo in coda dal responsabile: può entrare anche senza recupero e senza il livello (entra "solo per quel giorno").
alter table coda_lezioni add column if not exists da_responsabile boolean not null default false;
alter table coda_lezioni enable row level security;
revoke all on coda_lezioni from anon, authenticated;

-- L'iscritto ha il livello per questo gruppo? (stesso livello o più basso del suo; senza livello in scheda: no)
create or replace function livello_ok(iscritto uuid, gruppo uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select g.livello <= i.livello from iscritti i, gruppi g where i.id = iscritto and g.id = gruppo), false)
$$;

-- La lezione si può ancora prenotare per questa persona? (non iniziata, non annullata, non chiusa, non è già dentro)
create or replace function lezione_aperta_per(iscritto uuid, gruppo uuid, giorno_lezione date) returns boolean
language sql stable security definer set search_path = public as $$
  select g.id is not null and extract(isodow from giorno_lezione)::int = g.giorno and inizio_lezione(giorno_lezione, g.inizia) > now()
    and not exists (select 1 from chiusure where giorno = giorno_lezione)
    and not exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.stato = 'annullata')
    and not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = iscritto)
    and not exists (select 1 from presenze p join lezioni l on l.id = p.lezione_id where l.gruppo_id = gruppo and l.giorno = giorno_lezione and p.iscritto_id = iscritto)
  from (select 1) x left join gruppi g on g.id = gruppo and g.attivo
$$;

-- Da quale lezione saltata recupera questa persona in questo gruppo (null = non può).
create or replace function recupero_valido_per(iscritto uuid, gruppo uuid, giorno_lezione date) returns uuid
language plpgsql stable security definer set search_path = public as $$
declare g gruppi%rowtype; da uuid; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null or extract(isodow from giorno_lezione)::int <> g.giorno then return null; end if;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then return null; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then return null; end if;
  if not exists (select 1 from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il) then return null; end if;
  if exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.stato = 'annullata') then return null; end if;
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = iscritto) then return null; end if;
  if not livello_ok(iscritto, gruppo) then return null; end if;
  if not exists (select 1 from abbonamenti a where a.iscritto_id = iscritto and oggi between a.dal and a.al and not a.sospeso) then return null; end if;
  if exists (select 1 from presenze p join lezioni l on l.id = p.lezione_id where l.gruppo_id = gruppo and l.giorno = giorno_lezione and p.iscritto_id = iscritto) then return null; end if;
  select r.lezione_id into da from recuperi_da_usare(iscritto, giorno_lezione) r where recupero_ammesso(r.formula, r.livello, g.formula, g.livello) limit 1;
  return da;
end $$;

-- Mette dentro una persona dalla coda (con il suo recupero) e la avvisa.
create or replace function entra_dalla_coda(riga uuid, anche_se_pieno boolean default false) returns boolean
language plpgsql security definer set search_path = public as $$
declare c coda_lezioni%rowtype; g gruppi%rowtype; da uuid; lez uuid; blocco text; u uuid;
begin
  select * into c from coda_lezioni where id = riga and stato = 'in_coda' for update;
  if c.id is null then return false; end if;
  select * into g from gruppi where id = c.gruppo_id;
  if not anche_se_pieno and posti_formula(g.formula, g.posti) - occupati(c.gruppo_id, c.giorno) <= 0 then return false; end if;
  da := recupero_valido_per(c.iscritto_id, c.gruppo_id, c.giorno);
  if da is null and not (c.da_responsabile and lezione_aperta_per(c.iscritto_id, c.gruppo_id, c.giorno)) then
    update coda_lezioni set stato = 'scaduto', chiusa_il = now() where id = c.id;
    return false;
  end if;
  select id into blocco from blocchi b where c.giorno between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (c.gruppo_id, c.giorno, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  insert into presenze (lezione_id, iscritto_id, stato, recupero, recupero_di, extra, prova) values (lez, c.iscritto_id, 'prenotato', true, da, da is null,
    da is null and not exists (select 1 from abbonamenti a where a.iscritto_id = c.iscritto_id))
  on conflict (lezione_id, iscritto_id) do nothing;
  update coda_lezioni set stato = 'entrato', chiusa_il = now() where id = c.id;
  select utente_id into u from iscritti where id = c.iscritto_id;
  if u is not null then
    insert into notifiche (per_utente, titolo, testo)
    values (u, 'Sei entrato: si è liberato un posto', 'Si è liberato un posto e sei passato dalla coda alla lezione di ' || data_it(c.giorno) || ' alle ' || to_char(g.inizia, 'HH24:MI')
      || ' (' || nome_gruppo(g.id) || ').' || case when da is not null then ' Usa uno dei tuoi recuperi. Se non puoi più venire, annullalo dall''app prima che inizi.' else ' Se non puoi più venire, avvisa la scuola.' end);
  end if;
  return true;
end $$;

-- Riempie i posti liberi della lezione con chi è in coda: prima chi ha la priorità del responsabile, poi in ordine di tempo.
create or replace function riempi_dalla_coda(gruppo uuid, giorno_lezione date) returns int
language plpgsql security definer set search_path = public as $$
declare g gruppi%rowtype; c record; n int := 0; giri int := 0;
begin
  perform pg_advisory_xact_lock(hashtext(gruppo::text || giorno_lezione::text));
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null or inizio_lezione(giorno_lezione, g.inizia) <= now() then return 0; end if;
  loop
    giri := giri + 1; exit when giri > 30;
    exit when posti_formula(g.formula, g.posti) - occupati(gruppo, giorno_lezione) <= 0;
    select * into c from coda_lezioni q where q.gruppo_id = gruppo and q.giorno = giorno_lezione and q.stato = 'in_coda'
      order by q.priorita desc, q.priorita_il nulls last, q.creata_il limit 1;
    exit when c.id is null;
    if entra_dalla_coda(c.id) then n := n + 1; end if;
  end loop;
  return n;
end $$;

-- Quando qualcuno avvisa che non viene, annulla un recupero o viene tolto: entra il primo in coda.
create or replace function coda_dopo_cambio() returns trigger
language plpgsql security definer set search_path = public as $$
declare l lezioni%rowtype; lid uuid;
begin
  lid := case when tg_op = 'DELETE' then old.lezione_id else new.lezione_id end;
  if tg_op = 'UPDATE' and not (new.stato = 'annullato_da_iscritto' and old.stato is distinct from 'annullato_da_iscritto') then return null; end if;
  if tg_op = 'INSERT' and new.stato <> 'annullato_da_iscritto' then return null; end if;
  select * into l from lezioni where id = lid;
  if l.id is null then return null; end if;
  if exists (select 1 from coda_lezioni q where q.gruppo_id = l.gruppo_id and q.giorno = l.giorno and q.stato = 'in_coda') then
    begin perform riempi_dalla_coda(l.gruppo_id, l.giorno); exception when others then raise warning 'coda: %', sqlerrm; end;
  end if;
  return null;
end $$;
drop trigger if exists coda_su_presenze on presenze;
create trigger coda_su_presenze after insert or update of stato or delete on presenze for each row execute function coda_dopo_cambio();

-- L'iscritto si mette in coda (solo se la lezione è piena e ha un recupero che vale lì).
create or replace function mettiti_in_coda(gruppo uuid, giorno_lezione date) returns int
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); g gruppi%rowtype; pos int;
begin
  if io is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if not livello_ok(io, gruppo) then raise exception 'Questa lezione non è del tuo livello: puoi metterti in coda solo nel tuo livello o in uno più basso'; end if;
  if recupero_valido_per(io, gruppo, giorno_lezione) is null then raise exception 'Non hai un recupero che valga per questa lezione'; end if;
  if posti_formula(g.formula, g.posti) - occupati(gruppo, giorno_lezione) > 0 then raise exception 'C''è ancora posto: prenota direttamente il recupero'; end if;
  insert into coda_lezioni (gruppo_id, giorno, iscritto_id) values (gruppo, giorno_lezione, io)
  on conflict (gruppo_id, giorno, iscritto_id) do update set stato = 'in_coda', creata_il = now(), priorita = false, priorita_il = null, chiusa_il = null
    where coda_lezioni.stato <> 'in_coda';
  select count(*) into pos from coda_lezioni q, coda_lezioni me
  where me.gruppo_id = gruppo and me.giorno = giorno_lezione and me.iscritto_id = io
    and q.gruppo_id = gruppo and q.giorno = giorno_lezione and q.stato = 'in_coda'
    and (q.priorita, coalesce(-extract(epoch from q.priorita_il), 0), -extract(epoch from q.creata_il)) >= (me.priorita, coalesce(-extract(epoch from me.priorita_il), 0), -extract(epoch from me.creata_il));
  return pos;
end $$;

create or replace function esci_dalla_coda(gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
begin
  update coda_lezioni set stato = 'uscito', chiusa_il = now()
  where gruppo_id = gruppo and giorno = giorno_lezione and iscritto_id = mio_iscritto_id() and stato = 'in_coda';
end $$;

-- Per l'iscritto: le lezioni piene dove potrebbe recuperare (prossimi 14 giorni) e le sue code, con la posizione.
create or replace function coda_per_me() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if io is null then return jsonb_build_object('piene', '[]'::jsonb, 'mie', '[]'::jsonb); end if;
  return jsonb_build_object(
    'mie', coalesce((select jsonb_agg(jsonb_build_object('gruppo_id', q.gruppo_id, 'giorno', q.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'), 'sede_id', g.sede_id,
              'formula', g.formula, 'livello', g.livello,
              'posizione', (select count(*) from coda_lezioni q2 where q2.gruppo_id = q.gruppo_id and q2.giorno = q.giorno and q2.stato = 'in_coda'
                              and (q2.priorita and not q.priorita or (q2.priorita = q.priorita and coalesce(q2.priorita_il, q2.creata_il) <= coalesce(q.priorita_il, q.creata_il)))))
              order by q.giorno, g.inizia)
            from coda_lezioni q join gruppi g on g.id = q.gruppo_id
            where q.iscritto_id = io and q.stato = 'in_coda' and q.giorno >= oggi), '[]'::jsonb),
    'piene', case when not exists (select 1 from recuperi_da_usare(io)) then '[]'::jsonb else coalesce((
      select jsonb_agg(x.j order by x.quando) from (
        select inizio_lezione(d::date, g.inizia) as quando, jsonb_build_object('gruppo_id', g.id, 'giorno', d::date, 'inizia', to_char(g.inizia, 'HH24:MI'),
          'finisce', to_char(g.finisce, 'HH24:MI'), 'sede_id', g.sede_id, 'campo', ca.nome, 'coach', co.nome, 'formula', g.formula, 'livello', g.livello,
          'in_coda', (select count(*) from coda_lezioni q where q.gruppo_id = g.id and q.giorno = d::date and q.stato = 'in_coda')) as j
        from gruppi g cross join generate_series(oggi, oggi + 14, interval '1 day') d
        left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
        where g.attivo and extract(isodow from d)::int = g.giorno
          and posti_formula(g.formula, g.posti) - occupati(g.id, d::date) <= 0
          and not exists (select 1 from coda_lezioni q where q.gruppo_id = g.id and q.giorno = d::date and q.iscritto_id = io and q.stato = 'in_coda')
          and recupero_valido_per(io, g.id, d::date) is not null) x), '[]'::jsonb) end);
end $$;

-- Per allenatore e responsabile: chi è in coda in una lezione, in ordine.
create or replace function coda_lezione(gruppo uuid, giorno_lezione date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' and ruolo_corrente() is distinct from 'coach' then raise exception 'Solo allenatori e responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'iscritto_id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'livello', i.livello,
      'priorita', q.priorita, 'creata_il', q.creata_il, 'da_responsabile', q.da_responsabile) order by q.priorita desc, q.priorita_il nulls last, q.creata_il)
    from coda_lezioni q join iscritti i on i.id = q.iscritto_id
    where q.gruppo_id = gruppo and q.giorno = giorno_lezione and q.stato = 'in_coda'), '[]'::jsonb);
end $$;

-- Il responsabile mette in coda chi vuole (anche senza recupero o di un altro livello).
create or replace function metti_in_coda_per(iscritto uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile mette in coda altre persone'; end if;
  if not lezione_aperta_per(iscritto, gruppo, giorno_lezione) then raise exception 'Non si può: la lezione è già iniziata o annullata, oppure la persona è già dentro'; end if;
  insert into coda_lezioni (gruppo_id, giorno, iscritto_id, da_responsabile) values (gruppo, giorno_lezione, iscritto, true)
  on conflict (gruppo_id, giorno, iscritto_id) do update set stato = 'in_coda', da_responsabile = true, chiusa_il = null,
    creata_il = case when coda_lezioni.stato = 'in_coda' then coda_lezioni.creata_il else now() end;
  perform riempi_dalla_coda(gruppo, giorno_lezione);
end $$;

-- Il responsabile mette in coda una persona non ancora iscritta (basta il nome): quando entra, fa la prova.
create or replace function metti_in_coda_nuovo(nome_dato text, cognome_dato text, cellulare_dato text, gruppo uuid, giorno_lezione date) returns uuid
language plpgsql security definer set search_path = public as $$
declare g gruppi%rowtype; nuovo uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile mette in coda altre persone'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  nuovo := crea_ospite(nome_dato, cognome_dato, cellulare_dato, g.sede_id);
  perform metti_in_coda_per(nuovo, gruppo, giorno_lezione);
  return nuovo;
end $$;

-- Il responsabile dà (o toglie) la priorità a chi è in coda.
create or replace function priorita_coda(riga uuid, si boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c coda_lezioni%rowtype;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  update coda_lezioni set priorita = si, priorita_il = case when si then now() end where id = riga and stato = 'in_coda' returning * into c;
  if c.id is null then raise exception 'Non è più in coda'; end if;
  perform riempi_dalla_coda(c.gruppo_id, c.giorno);
end $$;

-- Il responsabile fa entrare subito una persona dalla coda, anche se la lezione è piena.
create or replace function fai_entrare_dalla_coda(riga uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if not entra_dalla_coda(riga, true) then raise exception 'Non può entrare: la lezione è iniziata o la persona non ha più un recupero valido'; end if;
end $$;

-- Le lezioni del giorno ora dicono anche chi è stato aggiunto solo per quel giorno ("extra").
create or replace function lezioni_del_giorno(giorno_richiesto date, tutti boolean default false) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id(); oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if r is null or r not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  return jsonb_build_object(
    'giorno', giorno_richiesto,
    'oggi', oggi,
    'chiusura', (select coalesce(motivo, 'Giorno di chiusura') from chiusure where giorno = giorno_richiesto),
    'in_calendario', exists (select 1 from blocchi b where giorno_richiesto between b.inizia_il and b.finisce_il),
    'gruppi', coalesce((
      select jsonb_agg(s.x order by s.inizia, s.sede_id, s.campo) from (
        select g.inizia, g.sede_id, ca.nome as campo, jsonb_build_object(
          'gruppo_id', g.id, 'codice', g.codice, 'sede_id', g.sede_id, 'campo', ca.nome,
          'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
          'formula', g.formula, 'livello', g.livello, 'posti', g.posti, 'coach', co.nome,
          'in_coda', (select count(*) from coda_lezioni q where q.gruppo_id = g.id and q.giorno = giorno_richiesto and q.stato = 'in_coda'),
          'mio', (r = 'admin' or g.coach_id = me or coalesce(l.coach_effettivo_id = me, false)),
          'mio_gruppo', (me is not null and (g.coach_id = me or coalesce(l.coach_effettivo_id = me, false))),
          'stato', coalesce(l.stato::text, 'prevista'), 'salvate_il', l.presenze_salvate_il,
          'motivo', l.motivo_annullamento, 'titolare', g.coach_id is not distinct from me and me is not null,
          'sostituto', (select c2.nome from coach c2 where c2.id = l.coach_effettivo_id),
          'sostituzione', (select jsonb_build_object('id', s.id, 'stato', s.stato, 'chiesta_da', c3.nome, 'mia', s.chiesta_da is not distinct from me)
                           from sostituzioni s join coach c3 on c3.id = s.chiesta_da
                           where s.lezione_id = l.id and s.stato in ('richiesta', 'accettata') order by s.creata_il desc limit 1),
          'iniziata', inizio_lezione(giorno_richiesto, g.inizia) <= now(),
          'iscritti', coalesce((
            select jsonb_agg(jsonb_build_object(
              'id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'livello', i.livello,
              'cellulare', case when r = 'admin' or g.coach_id = me or coalesce(l.coach_effettivo_id = me, false) then i.cellulare end,
              'certificato', (select case when max(c.scade_il) is null then 'mancante' when max(c.scade_il) < giorno_richiesto then 'scaduto' else 'valido' end
                              from certificati c where c.iscritto_id = i.id),
              'presenza', p.stato, 'recupero', chi.ospite and not coalesce(p.prova, false) and not coalesce(p.ingresso, false) and not coalesce(p.extra, false), 'prova', coalesce(p.prova, false), 'pak', coalesce(p.ingresso, false), 'extra', coalesce(p.extra, false),
              'esperienza', case when coalesce(p.prova, false) then (select pp.esperienza from proposte pp where pp.prova_lezione_id = l.id and pp.iscritto_id = i.id order by pp.creata_il desc limit 1) end)
              order by chi.ospite, i.cognome, i.nome)
            from (select gi.iscritto_id, false as ospite from gruppi_iscritti gi where gi.gruppo_id = g.id and nel_gruppo_il(gi, giorno_richiesto)
                  union all
                  select pr.iscritto_id, true from presenze pr where pr.lezione_id = l.id and (pr.recupero or pr.prova or pr.ingresso)) chi
            join iscritti i on i.id = chi.iscritto_id
            left join presenze p on p.lezione_id = l.id and p.iscritto_id = i.id), '[]'::jsonb)) as x
        from gruppi g
        left join campi ca on ca.id = g.campo_id
        left join coach co on co.id = g.coach_id
        left join lezioni l on l.gruppo_id = g.id and l.giorno = giorno_richiesto
        where g.attivo and g.giorno = extract(isodow from giorno_richiesto)::int
          and (tutti or r = 'admin' or g.coach_id = me or l.coach_effettivo_id = me)
      ) s), '[]'::jsonb));
end $$;
revoke execute on function lezioni_del_giorno(date, boolean) from public;
grant execute on function lezioni_del_giorno(date, boolean) to authenticated;


do $$
declare f text;
begin
  foreach f in array array['puo_gestire_lezione(uuid, date)', 'cerca_per_lezione(text)', 'aggiungi_per_un_giorno(uuid, uuid, date)', 'togli_per_un_giorno(uuid, uuid, date)',
                           'aggiungi_prova_per_un_giorno(text, text, text, uuid, date)', 'mettiti_in_coda(uuid, date)', 'esci_dalla_coda(uuid, date)', 'coda_per_me()',
                           'coda_lezione(uuid, date)', 'priorita_coda(uuid, boolean)', 'fai_entrare_dalla_coda(uuid)', 'metti_in_coda_per(uuid, uuid, date)', 'metti_in_coda_nuovo(text, text, text, uuid, date)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- Funzioni interne: non si chiamano dall'app.
revoke execute on function recupero_valido_per(uuid, uuid, date) from public, anon, authenticated;
revoke execute on function entra_dalla_coda(uuid, boolean) from public, anon, authenticated;
revoke execute on function riempi_dalla_coda(uuid, date) from public, anon, authenticated;
revoke execute on function livello_ok(uuid, uuid) from public, anon, authenticated;
revoke execute on function crea_ospite(text, text, text, text) from public, anon, authenticated;
revoke execute on function lezione_aperta_per(uuid, uuid, date) from public, anon, authenticated;
