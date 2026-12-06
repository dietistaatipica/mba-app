-- 69. RICHIESTE DI ISCRIZIONE AI TORNEI FIPAV DEL CAMPIONATO PER SOCIETÀ
-- L'iscritto sceglie una tappa del "Campionato Italiano per società" (Beginners, Bronze, Silver, Gold, Under, Master)
-- dal calendario dell'app e chiede alla scuola di iscriverlo. Le richieste arrivano tutte insieme al responsabile,
-- raggruppate per torneo. Le altre tappe (B1, B2, campionato classico, giovanili regionali) restano escluse.
-- Si può rieseguire senza danni.

create table if not exists richieste_tornei (
  id uuid primary key default gen_random_uuid(),
  iscritto_id uuid not null references iscritti(id) on delete cascade,
  ente text not null default 'fipav',
  codice text not null,
  torneo text not null,
  tipologia text,
  genere text,
  dal date not null,
  citta text,
  compagno text,
  nota text,
  stato text not null default 'nuova' check (stato in ('nuova', 'iscritta', 'rifiutata', 'annullata')),
  risposta text,
  creata_il timestamptz not null default now(),
  gestita_il timestamptz,
  unique (iscritto_id, ente, codice)
);
create index if not exists richieste_tornei_per_data on richieste_tornei (dal);
alter table richieste_tornei enable row level security;
drop policy if exists admin_tutto on richieste_tornei;
create policy admin_tutto on richieste_tornei for all using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');
drop policy if exists mie on richieste_tornei;
create policy mie on richieste_tornei for select using (iscritto_id = mio_iscritto_id());

-- Quali tornei si possono chiedere: solo il campionato per società della FIPAV.
create or replace function torneo_richiedibile(ente_dato text, tipologia_data text) returns boolean
language sql immutable as $$
  select ente_dato = 'fipav' and coalesce(tipologia_data, '') ilike 'Campionato Italiano per societ%'
$$;

-- L'iscritto chiede l'iscrizione (o la richiede di nuovo dopo averla annullata).
create or replace function richiedi_torneo(codice_dato text, compagno_dato text default null, nota_data text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; t tornei_esterni%rowtype; nuovo uuid;
begin
  select * into io from iscritti where utente_id = auth.uid();
  if io.id is null then raise exception 'Solo gli iscritti alla scuola possono chiedere l''iscrizione ai tornei'; end if;
  select * into t from tornei_esterni where ente = 'fipav' and codice = codice_dato;
  if t.codice is null then raise exception 'Torneo non trovato'; end if;
  if not torneo_richiedibile(t.ente, t.tipologia) then raise exception 'Per questo torneo l''iscrizione non passa dalla scuola'; end if;
  if coalesce(t.al, t.dal) < (now() at time zone 'Europe/Rome')::date then raise exception 'Il torneo è già passato'; end if;
  if t.scadenza_iscrizioni is not null and t.scadenza_iscrizioni < now() then raise exception 'Le iscrizioni a questo torneo sono chiuse'; end if;
  insert into richieste_tornei (iscritto_id, ente, codice, torneo, tipologia, genere, dal, citta, compagno, nota)
  values (io.id, 'fipav', t.codice, coalesce(t.tipologia, t.nome), t.tipologia, t.genere, t.dal, t.citta, nullif(left(trim(compagno_dato), 120), ''), nullif(left(trim(nota_data), 500), ''))
  on conflict (iscritto_id, ente, codice) do update
    set compagno = excluded.compagno, nota = excluded.nota, stato = 'nuova', risposta = null, creata_il = now(), gestita_il = null
    where richieste_tornei.stato in ('annullata', 'rifiutata')
  returning id into nuovo;
  if nuovo is null then raise exception 'Hai già chiesto l''iscrizione a questo torneo'; end if;
  insert into notifiche (per_ruolo, titolo, testo)
  values ('admin', 'Richiesta torneo FIPAV', io.cognome || ' ' || io.nome || ' chiede l''iscrizione a ' || coalesce(t.tipologia, t.nome)
    || ' del ' || to_char(t.dal, 'DD/MM') || coalesce(' a ' || t.citta, '') || coalesce(' con ' || nullif(trim(compagno_dato), ''), '') || '.');
  return nuovo;
end $$;

-- Le mie richieste (per mostrare "Richiesta inviata" nel calendario).
create or replace function mie_richieste_tornei() returns setof richieste_tornei
language sql stable security definer set search_path = public as $$
  select * from richieste_tornei where iscritto_id = mio_iscritto_id() order by dal
$$;

-- L'iscritto annulla una richiesta non ancora gestita.
create or replace function annulla_richiesta_torneo(richiesta uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update richieste_tornei set stato = 'annullata', gestita_il = now()
  where id = richiesta and iscritto_id = mio_iscritto_id() and stato = 'nuova';
  if not found then raise exception 'Richiesta non trovata o già gestita dal responsabile'; end if;
end $$;

-- Il responsabile vede tutte le richieste dei tornei non ancora passati, con tessera FIPAV e certificato agonistico.
create or replace function richieste_tornei_elenco() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() <> 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', r.id, 'codice', r.codice, 'torneo', r.torneo, 'genere', r.genere, 'dal', r.dal, 'citta', r.citta,
      'compagno', r.compagno, 'nota', r.nota, 'stato', r.stato, 'risposta', r.risposta, 'creata_il', r.creata_il,
      'nome', i.nome, 'cognome', i.cognome, 'cellulare', i.cellulare, 'matricola', i.fipav_matricola, 'fipav_scade_il', i.fipav_scade_il,
      'cert_agonistico', (select max(c.scade_il) from certificati c where c.iscritto_id = i.id and c.tipo = 'agonistico'),
      'scadenza_iscrizioni', t.scadenza_iscrizioni, 'link', t.link)
      order by r.dal, r.codice, i.cognome, i.nome)
    from richieste_tornei r join iscritti i on i.id = r.iscritto_id
    left join tornei_esterni t on t.ente = r.ente and t.codice = r.codice
    where r.dal >= oggi - 1 and r.stato <> 'annullata'), '[]'::jsonb);
end $$;

-- Il responsabile segna "iscritta" o "non possibile" (con un messaggio per l'iscritto).
create or replace function gestisci_richiesta_torneo(richiesta uuid, nuovo_stato text, messaggio text default null) returns void
language plpgsql security definer set search_path = public as $$
declare r richieste_tornei%rowtype;
begin
  if ruolo_corrente() <> 'admin' then raise exception 'Solo il responsabile'; end if;
  if nuovo_stato not in ('nuova', 'iscritta', 'rifiutata') then raise exception 'Stato non valido'; end if;
  update richieste_tornei set stato = nuovo_stato, risposta = nullif(trim(messaggio), ''), gestita_il = now()
  where id = richiesta returning * into r;
  if r.id is null then raise exception 'Richiesta non trovata'; end if;
  if nuovo_stato in ('iscritta', 'rifiutata') then
    insert into notifiche (per_utente, titolo, testo)
    select i.utente_id,
      case when nuovo_stato = 'iscritta' then 'Sei iscritto al torneo' else 'Iscrizione al torneo non possibile' end,
      r.torneo || ' del ' || to_char(r.dal, 'DD/MM') || coalesce(' a ' || r.citta, '') || ': '
        || case when nuovo_stato = 'iscritta' then 'la scuola ti ha iscritto.' else 'la scuola non ha potuto iscriverti.' end
        || coalesce(' ' || nullif(trim(messaggio), ''), '')
    from iscritti i where i.id = r.iscritto_id and i.utente_id is not null;
  end if;
end $$;

do $$
declare f text;
begin
  foreach f in array array['richiedi_torneo(text, text, text)', 'mie_richieste_tornei()', 'annulla_richiesta_torneo(uuid)',
                           'richieste_tornei_elenco()', 'gestisci_richiesta_torneo(uuid, text, text)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
grant select on richieste_tornei to authenticated;
