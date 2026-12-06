-- App MBA - Fase 1: struttura del database (Postgres / Supabase)
-- Si esegue una volta sola nel progetto Supabase, da SQL Editor.
-- I nomi sono in italiano apposta, per leggerli senza traduzione.


-- ---------------------------------------------------------------- tipi
create type ruolo        as enum ('iscritto', 'coach', 'admin');
create type formula      as enum ('standard', 'under', 'my6', 'super8');
create type tipo_prodotto as enum ('abbonamento', 'pak11', 'singola', 'supplemento', 'tessera');
create type durata       as enum ('quadrimestre', 'stagione', 'bimestre');
create type livello      as enum ('easy_beach', 'first', 'skill', 'game', 'competition', 'competition_plus');
create type stato_cert   as enum ('valido', 'scaduto', 'mancante');
create type tipo_cert    as enum ('non_agonistico', 'agonistico');
create type stato_lezione as enum ('prevista', 'svolta', 'annullata');
create type stato_presenza as enum ('prenotato', 'presente', 'assente', 'annullato_da_iscritto', 'annullato_da_scuola');
create type metodo_pag   as enum ('sepa', 'carta', 'bonifico', 'satispay', 'contanti', 'pos');
create type stato_rata   as enum ('da_pagare', 'pagata', 'scaduta');
create type tipo_credito as enum ('buono_euro', 'recupero', 'ingresso_torneo', 'lezione_gratuita');
create type stato_proposta as enum ('prova_richiesta', 'prova_fissata', 'in_valutazione', 'proposta_inviata', 'ne_parliamo', 'acquistata', 'non_ha_risposto');
create type tipo_evento  as enum ('torneo', 'camp');
create type stato_sost   as enum ('richiesta', 'accettata', 'senza_risposta', 'annullata');

-- ---------------------------------------------------------------- sedi e campi
create table sedi (
  id text primary key,                 -- 'modena', 'mantova'
  nome text not null,
  indirizzo text
);

create table campi (
  id uuid primary key default gen_random_uuid(),
  sede_id text not null references sedi(id),
  nome text not null,
  solo_tornei boolean not null default false,
  unique (sede_id, nome)
);

-- ---------------------------------------------------------------- persone
-- utenti: collega il login (auth.users di Supabase) al ruolo
create table utenti (
  id uuid primary key,                 -- = auth.users.id
  ruolo ruolo not null default 'iscritto',
  creato_il timestamptz not null default now()
);

create table iscritti (
  id uuid primary key default gen_random_uuid(),
  utente_id uuid unique references utenti(id),   -- vuoto finche' la persona non entra in app
  nome text not null,
  cognome text not null,
  email text,
  cellulare text,
  nato_il date,
  luogo_nascita text,
  codice_fiscale text,
  sesso text check (sesso in ('F', 'M')),          -- da ricontrollare: in APPpalestre e' spesso sbagliato
  via text, civico text, cap text, comune text, provincia text,
  sede_id text references sedi(id),
  livello livello,                                 -- lo assegna lo staff, mai l'iscritto
  taglia text check (taglia in ('XS','S','M','L','XL','XXL')),
  club_series boolean,
  -- minorenni
  genitore_nome text, genitore_cellulare text, genitore_email text, consenso_genitore_il timestamptz,
  -- tesseramento
  tessera_scade_il date,
  fipav_scade_il date,
  prima_iscrizione_il date,
  codice_amico text unique,
  nota text,
  attivo boolean not null default true,
  creato_il timestamptz not null default now()
);
create index on iscritti (lower(email));
create index on iscritti (cognome, nome);

create table certificati (
  id uuid primary key default gen_random_uuid(),
  iscritto_id uuid not null references iscritti(id) on delete cascade,
  tipo tipo_cert not null default 'non_agonistico',
  scade_il date,
  file_path text,                      -- percorso nel bucket privato, mai un link pubblico
  caricato_il timestamptz not null default now(),
  informativa_letta_il timestamptz
);
create index on certificati (iscritto_id, scade_il desc);

create table accessi_certificati (     -- chi ha aperto quale certificato e quando
  id bigint generated always as identity primary key,
  certificato_id uuid not null references certificati(id) on delete cascade,
  utente_id uuid not null references utenti(id),
  aperto_il timestamptz not null default now()
);

create table coach (
  id uuid primary key default gen_random_uuid(),
  utente_id uuid unique references utenti(id),
  nome text not null,
  cognome text,
  attivo boolean not null default true
);

create table coach_sedi (
  coach_id uuid references coach(id) on delete cascade,
  sede_id text references sedi(id),
  primary key (coach_id, sede_id)
);

-- ---------------------------------------------------------------- catalogo e listino
create table prodotti (
  id text primary key,                 -- es. 'standard-1-quadrimestre'
  tipo tipo_prodotto not null,
  formula formula,
  frequenza smallint check (frequenza in (1, 2)),
  durata durata,
  lezioni smallint,                    -- 15, 30, 60, 11, 1
  rate smallint not null default 1,    -- numero massimo di rate
  ripartizione_rate numeric[] not null default '{100}',
  in_vendita boolean not null default true
);

create table listino (
  prodotto_id text references prodotti(id),
  sede_id text references sedi(id),
  stagione text not null default '2026/27',
  prezzo numeric(8,2) not null,
  primary key (prodotto_id, sede_id, stagione)
);

create table impostazioni (            -- numeri che il responsabile puo' cambiare senza toccare il codice
  chiave text primary key,
  valore numeric not null,
  descrizione text
);

-- ---------------------------------------------------------------- calendario
create table blocchi (
  id text primary key,                 -- '2026-27-1', '2026-27-2'
  nome text not null,
  inizia_il date not null,
  finisce_il date not null
);

create table chiusure (
  giorno date primary key,
  motivo text
);

-- ---------------------------------------------------------------- corsi, lezioni, presenze
create table gruppi (
  id uuid primary key default gen_random_uuid(),
  codice text unique,                  -- G01, G02... come nel palinsesto
  sede_id text not null references sedi(id),
  campo_id uuid references campi(id),
  coach_id uuid references coach(id),
  giorno smallint not null check (giorno between 1 and 7),   -- 1 = lunedi'
  inizia time not null,
  finisce time not null,
  formula formula not null,
  livello livello not null,
  posti smallint not null,
  whatsapp_url text,
  attivo boolean not null default true
);

create table abbonamenti (
  id uuid primary key default gen_random_uuid(),
  iscritto_id uuid not null references iscritti(id) on delete cascade,
  prodotto_id text not null references prodotti(id),
  sede_id text not null references sedi(id),
  dal date not null,
  al date not null,
  lezioni_totali smallint,
  prezzo numeric(8,2),
  a_rate boolean not null default false,
  metodo metodo_pag,
  sospeso boolean not null default false,
  origine text,                        -- nome originale in APPpalestre, per controllo
  da_verificare text,                  -- motivo, se l'import ha trovato qualcosa di strano
  creato_il timestamptz not null default now()
);
create index on abbonamenti (iscritto_id, al desc);

create table gruppi_iscritti (
  gruppo_id uuid references gruppi(id) on delete cascade,
  iscritto_id uuid references iscritti(id) on delete cascade,
  abbonamento_id uuid references abbonamenti(id),
  bozza boolean not null default false,            -- true = proposta non ancora pubblicata
  confermato_il timestamptz,
  primary key (gruppo_id, iscritto_id)
);

create table lezioni (
  id uuid primary key default gen_random_uuid(),
  gruppo_id uuid not null references gruppi(id) on delete cascade,
  giorno date not null,
  numero smallint,                     -- 1L ... 15L
  blocco_id text references blocchi(id),
  stato stato_lezione not null default 'prevista',
  motivo_annullamento text,
  coach_effettivo_id uuid references coach(id),    -- chi l'ha tenuta davvero (sostituzioni)
  presenze_salvate_il timestamptz,
  unique (gruppo_id, giorno)
);
create index on lezioni (giorno);

create table presenze (
  lezione_id uuid references lezioni(id) on delete cascade,
  iscritto_id uuid references iscritti(id) on delete cascade,
  stato stato_presenza not null default 'prenotato',
  recupero boolean not null default false,         -- e' li' per recuperare
  aggiornato_il timestamptz not null default now(),
  primary key (lezione_id, iscritto_id)
);

create table sostituzioni (
  id uuid primary key default gen_random_uuid(),
  lezione_id uuid not null references lezioni(id) on delete cascade,
  chiesta_da uuid not null references coach(id),
  richiesta_a uuid references coach(id),           -- vuoto = aperta a tutti i liberi
  accettata_da uuid references coach(id),
  stato stato_sost not null default 'richiesta',
  creata_il timestamptz not null default now()
);

-- ---------------------------------------------------------------- soldi
create table rate (
  id uuid primary key default gen_random_uuid(),
  abbonamento_id uuid not null references abbonamenti(id) on delete cascade,
  numero smallint not null,
  importo numeric(8,2) not null,
  scade_il date,
  stato stato_rata not null default 'da_pagare',
  pagata_il timestamptz,
  metodo metodo_pag,
  riferimento_pagamento text,          -- id del pagamento sul fornitore
  unique (abbonamento_id, numero)
);

create table crediti (                 -- portafoglio: buoni, recuperi, ingressi torneo, lezioni vinte
  id uuid primary key default gen_random_uuid(),
  iscritto_id uuid not null references iscritti(id) on delete cascade,
  tipo tipo_credito not null,
  importo numeric(8,2),                -- solo per buono_euro
  descrizione text,
  scade_il date,
  usato_il timestamptz,
  creato_il timestamptz not null default now()
);

create table compensi_coach (          -- compenso a lezione concordato, con data di inizio validita'
  id uuid primary key default gen_random_uuid(),
  coach_id uuid not null references coach(id) on delete cascade,
  a_lezione numeric(8,2) not null,
  valido_dal date not null,
  unique (coach_id, valido_dal)
);

create table voci_compenso (           -- premi, bonus, tornei, camp: inseriti a mano (anche negativi)
  id uuid primary key default gen_random_uuid(),
  coach_id uuid not null references coach(id) on delete cascade,
  giorno date not null,
  importo numeric(8,2) not null,
  descrizione text not null
);

-- ---------------------------------------------------------------- prova -> proposta -> acquisto
create table proposte (
  id uuid primary key default gen_random_uuid(),
  iscritto_id uuid not null references iscritti(id) on delete cascade,
  stato stato_proposta not null default 'prova_richiesta',
  esperienza text,
  sede_id text references sedi(id),
  prova_lezione_id uuid references lezioni(id),
  nota_coach text,
  gruppo_id uuid references gruppi(id),
  prodotto_id text references prodotti(id),
  lezioni_rimaste smallint,
  prezzo numeric(8,2),
  inviata_il timestamptz,
  promemoria_inviati smallint not null default 0,
  creata_il timestamptz not null default now()
);

-- ---------------------------------------------------------------- tornei e camp
create table eventi (
  id uuid primary key default gen_random_uuid(),
  tipo tipo_evento not null,
  nome text not null,
  sede_id text references sedi(id),
  inizia timestamptz not null,
  quota numeric(8,2),
  max_coppie smallint,
  formula_torneo text,
  minuti_partita smallint default 20,
  iscrizioni_aperte boolean not null default false,
  tally_form_id text
);

create table iscrizioni_evento (
  id uuid primary key default gen_random_uuid(),
  evento_id uuid not null references eventi(id) on delete cascade,
  iscritto_id uuid references iscritti(id),
  nome_esterno text,                   -- per chi non e' iscritto alla scuola
  compagno_id uuid references iscrizioni_evento(id),
  cerca_compagno boolean not null default false,
  pagata boolean not null default false,
  ritirata boolean not null default false,
  creata_il timestamptz not null default now()
);

-- ---------------------------------------------------------------- codici sconto
create table codici (
  codice text primary key,
  descrizione text,
  tipo tipo_credito not null default 'lezione_gratuita',
  importo numeric(8,2),
  solo_non_iscritti boolean not null default false,
  max_utilizzi int,
  scade_il date,
  proprietario_id uuid references iscritti(id)     -- per i codici 'porta un amico'
);

create table utilizzi_codice (
  codice text references codici(codice),
  iscritto_id uuid references iscritti(id),
  usato_il timestamptz not null default now(),
  primary key (codice, iscritto_id)
);

-- ---------------------------------------------------------------- viste utili
create view stato_certificati as
select i.id as iscritto_id, i.cognome, i.nome, c.scade_il,
       case when c.id is null then 'mancante'::stato_cert
            when c.scade_il < current_date then 'scaduto'::stato_cert
            else 'valido'::stato_cert end as stato,
       (c.scade_il - current_date) as giorni_alla_scadenza
from iscritti i
left join lateral (
  select * from certificati c where c.iscritto_id = i.id order by scade_il desc nulls last limit 1
) c on true
where i.attivo;

create view occupazione_gruppi as
select g.id, g.codice, g.sede_id, g.giorno, g.inizia, g.formula, g.livello, g.posti,
       count(gi.iscritto_id) filter (where not gi.bozza) as iscritti,
       count(gi.iscritto_id) filter (where not gi.bozza) > g.posti as sopra_capienza
from gruppi g left join gruppi_iscritti gi on gi.gruppo_id = g.id
where g.attivo
group by g.id;

create view riepilogo_coach as         -- lezioni tenute x compenso valido in quel giorno
select coalesce(l.coach_effettivo_id, g.coach_id) as coach_id,
       date_trunc('month', l.giorno)::date as mese,
       count(*) as lezioni,
       sum((select cc.a_lezione from compensi_coach cc
            where cc.coach_id = coalesce(l.coach_effettivo_id, g.coach_id) and cc.valido_dal <= l.giorno
            order by cc.valido_dal desc limit 1)) as importo
from lezioni l join gruppi g on g.id = l.gruppo_id
where l.stato = 'svolta'
group by 1, 2;

-- ---------------------------------------------------------------- sicurezza (RLS)
create or replace function ruolo_corrente() returns ruolo
language sql stable security definer set search_path = public as
$$ select ruolo from utenti where id = auth.uid() $$;

create or replace function mio_iscritto_id() returns uuid
language sql stable security definer set search_path = public as
$$ select id from iscritti where utente_id = auth.uid() $$;

create or replace function mio_coach_id() returns uuid
language sql stable security definer set search_path = public as
$$ select id from coach where utente_id = auth.uid() $$;

do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table %I enable row level security', t);
    execute format('create policy admin_tutto on %I for all using (ruolo_corrente() = ''admin'') with check (ruolo_corrente() = ''admin'')', t);
  end loop;
end $$;

-- tutti gli utenti entrati leggono dati non personali
create policy leggi on sedi      for select using (auth.uid() is not null);
create policy leggi on campi     for select using (auth.uid() is not null);
create policy leggi on prodotti  for select using (auth.uid() is not null);
create policy leggi on listino   for select using (auth.uid() is not null);
create policy leggi on blocchi   for select using (auth.uid() is not null);
create policy leggi on chiusure  for select using (auth.uid() is not null);
create policy leggi on gruppi    for select using (auth.uid() is not null);
create policy leggi on lezioni   for select using (auth.uid() is not null);
create policy leggi on eventi    for select using (auth.uid() is not null);
create policy leggi on impostazioni for select using (auth.uid() is not null);
create policy leggi on coach     for select using (auth.uid() is not null);

-- l'iscritto vede solo le proprie cose
create policy mio on utenti       for select using (id = auth.uid());
create policy mio on iscritti     for select using (utente_id = auth.uid());
create policy mio on certificati  for select using (iscritto_id = mio_iscritto_id());
create policy mio on abbonamenti  for select using (iscritto_id = mio_iscritto_id());
create policy mio on rate         for select using (abbonamento_id in (select id from abbonamenti where iscritto_id = mio_iscritto_id()));
create policy mio on crediti      for select using (iscritto_id = mio_iscritto_id());
create policy mio on proposte     for select using (iscritto_id = mio_iscritto_id());
create policy mio on gruppi_iscritti for select using (iscritto_id = mio_iscritto_id());
create policy mio on presenze     for select using (iscritto_id = mio_iscritto_id());

-- il coach: i suoi gruppi, le presenze delle sue lezioni, il suo compenso. Mai certificati o pagamenti.
create policy coach_gruppo on gruppi_iscritti for select using (
  ruolo_corrente() = 'coach' and gruppo_id in (select id from gruppi where coach_id = mio_coach_id()));
create policy coach_nomi on iscritti for select using (
  ruolo_corrente() = 'coach' and id in (
    select gi.iscritto_id from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id where g.coach_id = mio_coach_id()
    union
    select p.iscritto_id from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id
    where coalesce(l.coach_effettivo_id, g.coach_id) = mio_coach_id()));
create policy coach_presenze on presenze for all using (
  ruolo_corrente() = 'coach' and lezione_id in (
    select l.id from lezioni l join gruppi g on g.id = l.gruppo_id
    where coalesce(l.coach_effettivo_id, g.coach_id) = mio_coach_id()))
  with check (ruolo_corrente() = 'coach');
create policy coach_compenso on compensi_coach for select using (coach_id = mio_coach_id());
create policy coach_voci on voci_compenso for select using (coach_id = mio_coach_id());
create policy coach_sost on sostituzioni for select using (ruolo_corrente() = 'coach');

-- le viste rispettano le regole qui sopra
alter view stato_certificati set (security_invoker = true);
alter view occupazione_gruppi set (security_invoker = true);
alter view riepilogo_coach set (security_invoker = true);
