-- App MBA - Prova gratuita e proposta del corso per i nuovi (dopo i file 1-13). Si puo' rieseguire.

alter table presenze add column if not exists prova boolean not null default false;      -- e' li' per la lezione di prova
alter table proposte add column if not exists gruppo2_id uuid references gruppi(id);    -- secondo gruppo, per chi fa 2 volte a settimana
alter table proposte add column if not exists tessera numeric(8,2);
alter table proposte add column if not exists dal date;
alter table proposte add column if not exists al date;
alter table proposte add column if not exists nota_proposta text;                        -- la legge la persona
alter table proposte add column if not exists messaggio text;                            -- cosa ha risposto la persona
alter table proposte add column if not exists ricevuta_path text;
alter table proposte add column if not exists ricevuta_il timestamptz;
alter table proposte add column if not exists acquistata_il timestamptz;
alter table proposte add column if not exists abbonamento_id uuid references abbonamenti(id) on delete set null;
alter table proposte add column if not exists metodo metodo_pag;
alter table proposte add column if not exists chiusa_il timestamptz;
alter table proposte add column if not exists motivo_chiusura text;
create unique index if not exists una_proposta_aperta on proposte (iscritto_id) where chiusa_il is null and stato <> 'acquistata';

insert into testi (chiave, valore) values ('segreteria_whatsapp', '393514509110') on conflict (chiave) do nothing;

-- Chi entra in un gruppo con un abbonamento che parte piu' avanti compare nel gruppo solo da quel giorno.
create or replace function nel_gruppo_il(gi gruppi_iscritti, giorno date) returns boolean
language sql stable security definer set search_path = public as $$
  select not gi.bozza and (gi.abbonamento_id is null or giorno >= coalesce((select a.dal from abbonamenti a where a.id = gi.abbonamento_id), giorno))
$$;
revoke execute on function nel_gruppo_il(gruppi_iscritti, date) from public;
grant execute on function nel_gruppo_il(gruppi_iscritti, date) to authenticated;

-- Lo stato vero di una richiesta: dopo l'ora della prova passa da sola a "in valutazione".
create or replace function stato_proposta_ora(p proposte) returns stato_proposta
language sql stable security definer set search_path = public as $$
  select case when p.stato = 'prova_fissata' and exists (
      select 1 from lezioni l join gruppi g on g.id = l.gruppo_id
      where l.id = p.prova_lezione_id and l.stato <> 'annullata' and inizio_lezione(l.giorno, g.finisce) <= now())
    then 'in_valutazione'::stato_proposta else p.stato end
$$;
revoke execute on function stato_proposta_ora(proposte) from public;

-- ------------------------------------------------------------------ la persona nuova
-- Chi entra con un'email che la scuola non conosce puo' chiedere la prova gratuita: nasce la sua scheda.
create or replace function richiedi_prova(nome_nuovo text, cognome_nuovo text, cellulare_nuovo text, nato date, esperienza_detta text, sede text,
  genitore text default null, genitore_tel text default null, consenso boolean default false) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); posta text := nullif(lower(trim(auth.jwt() ->> 'email')), ''); oggi date := (now() at time zone 'Europe/Rome')::date;
        io iscritti%rowtype; minorenne boolean; nuova uuid;
begin
  if uid is null or posta is null then raise exception 'Devi prima entrare con la tua email'; end if;
  if nullif(trim(nome_nuovo), '') is null or nullif(trim(cognome_nuovo), '') is null then raise exception 'Scrivi nome e cognome'; end if;
  if length(regexp_replace(coalesce(cellulare_nuovo, ''), '[^0-9]', '', 'g')) < 8 then raise exception 'Scrivi un numero di cellulare valido'; end if;
  if nato is null or nato > oggi - interval '5 years' or nato < date '1930-01-01' then raise exception 'Controlla la data di nascita'; end if;
  if sede is null or not exists (select 1 from sedi where id = sede) then raise exception 'Scegli la sede'; end if;
  if nullif(trim(esperienza_detta), '') is null then raise exception 'Dicci quanto hai giocato finora'; end if;
  minorenne := nato > oggi - interval '18 years';
  if minorenne and (nullif(trim(genitore), '') is null or length(regexp_replace(coalesce(genitore_tel, ''), '[^0-9]', '', 'g')) < 8 or not coalesce(consenso, false)) then
    raise exception 'Per i minorenni servono nome, cellulare e consenso di un genitore';
  end if;
  insert into utenti (id) values (uid) on conflict (id) do nothing;
  select * into io from iscritti where utente_id = uid;
  if io.id is not null then
    if exists (select 1 from proposte p where p.iscritto_id = io.id and p.chiusa_il is null and p.stato <> 'acquistata') then raise exception 'Hai gia'' una richiesta in corso'; end if;
    if exists (select 1 from abbonamenti a where a.iscritto_id = io.id) then raise exception 'Risulti gia'' iscritto: per cambiare corso scrivi alla segreteria'; end if;
    update iscritti set nome = trim(nome_nuovo), cognome = trim(cognome_nuovo), cellulare = trim(cellulare_nuovo), nato_il = nato, sede_id = sede, attivo = true,
      genitore_nome = case when minorenne then trim(genitore) end, genitore_cellulare = case when minorenne then trim(genitore_tel) end,
      consenso_genitore_il = case when minorenne then now() end
    where id = io.id;
  else
    if exists (select 1 from iscritti x where lower(x.email) = posta) then raise exception 'Con questa email c''e'' gia'' una scheda: scrivi alla segreteria e la colleghiamo noi'; end if;
    insert into iscritti (utente_id, nome, cognome, email, cellulare, nato_il, sede_id, genitore_nome, genitore_cellulare, consenso_genitore_il, nota)
    values (uid, trim(nome_nuovo), trim(cognome_nuovo), posta, trim(cellulare_nuovo), nato, sede,
            case when minorenne then trim(genitore) end, case when minorenne then trim(genitore_tel) end, case when minorenne then now() end, 'Arrivato dalla prova gratuita')
    returning * into io;
  end if;
  insert into proposte (iscritto_id, stato, esperienza, sede_id) values (io.id, 'prova_richiesta', left(trim(esperienza_detta), 200), sede) returning id into nuova;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Nuova richiesta di prova',
    format('%s %s (%s): %s', trim(cognome_nuovo), trim(nome_nuovo), (select nome from sedi where id = sede), left(trim(esperienza_detta), 200)));
  return nuova;
end $$;
revoke execute on function richiedi_prova(text, text, text, date, text, text, text, text, boolean) from public;
grant execute on function richiedi_prova(text, text, text, date, text, text, text, text, boolean) to authenticated;

-- Quello che vede la persona: a che punto e' la sua richiesta.
create or replace function mia_proposta() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); p proposte%rowtype; segreteria text := (select valore from testi where chiave = 'segreteria_whatsapp');
begin
  if io is null then return null; end if;
  select * into p from proposte where iscritto_id = io and stato <> 'acquistata' order by (chiusa_il is null) desc, creata_il desc limit 1;
  if p.id is null then return null; end if;
  if p.chiusa_il is not null then
    if exists (select 1 from abbonamenti a where a.iscritto_id = io) then return null; end if;
    return jsonb_build_object('stato', 'chiusa', 'segreteria', segreteria);
  end if;
  return jsonb_build_object('id', p.id, 'stato', stato_proposta_ora(p), 'esperienza', p.esperienza, 'sede_id', p.sede_id, 'creata_il', p.creata_il, 'segreteria', segreteria,
    'prova', (select jsonb_build_object('giorno', l.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'), 'campo', ca.nome,
                'sede_id', g.sede_id, 'coach', co.nome, 'annullata', l.stato = 'annullata')
              from lezioni l join gruppi g on g.id = l.gruppo_id left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
              where l.id = p.prova_lezione_id),
    'proposta', case when p.inviata_il is not null and p.stato in ('proposta_inviata', 'ne_parliamo') then jsonb_build_object(
        'prodotto_id', p.prodotto_id, 'lezioni', p.lezioni_rimaste, 'dal', p.dal, 'al', p.al, 'prezzo', p.prezzo, 'tessera', coalesce(p.tessera, 0),
        'totale', p.prezzo + coalesce(p.tessera, 0), 'nota', p.nota_proposta, 'inviata_il', p.inviata_il,
        'gruppi', (select jsonb_agg(jsonb_build_object('giorno', g.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'), 'campo', ca.nome,
                     'sede_id', g.sede_id, 'coach', co.nome, 'formula', g.formula) order by g.giorno, g.inizia)
                   from gruppi g left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id where g.id in (p.gruppo_id, p.gruppo2_id))) end,
    'messaggio', p.messaggio, 'ricevuta_inviata', p.ricevuta_path is not null,
    'bonifico', jsonb_build_object('intestatario', (select valore from testi where chiave = 'bonifico_intestatario'), 'iban', (select valore from testi where chiave = 'bonifico_iban')));
end $$;
revoke execute on function mia_proposta() from public;
grant execute on function mia_proposta() to authenticated;

-- "Vorrei un altro giorno": la persona chiede di parlarne.
create or replace function proposta_ne_parliamo(testo_messaggio text) returns void
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; quale uuid;
begin
  select * into io from iscritti where utente_id = auth.uid();
  if io.id is null then raise exception 'Nessuna scheda collegata a questo accesso'; end if;
  update proposte set stato = 'ne_parliamo', messaggio = nullif(left(trim(coalesce(testo_messaggio, '')), 400), '')
  where iscritto_id = io.id and chiusa_il is null and stato = 'proposta_inviata' returning id into quale;
  if quale is null then raise exception 'Non c''e'' una proposta a cui rispondere'; end if;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Proposta: ne parliamo',
    format('%s %s vorrebbe cambiare qualcosa%s', io.cognome, io.nome, coalesce(': ' || nullif(left(trim(coalesce(testo_messaggio, '')), 400), ''), '.')));
end $$;
revoke execute on function proposta_ne_parliamo(text) from public;
grant execute on function proposta_ne_parliamo(text) to authenticated;

-- La persona ha fatto il bonifico e carica la ricevuta: il responsabile la verifica e registra il pagamento.
create or replace function proposta_ricevuta(percorso text) returns void
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; quale uuid;
begin
  select * into io from iscritti where utente_id = auth.uid();
  if io.id is null then raise exception 'Nessuna scheda collegata a questo accesso'; end if;
  if percorso is null or position(auth.uid()::text || '/' in percorso) <> 1 then raise exception 'Carica la foto della ricevuta del bonifico'; end if;
  update proposte set ricevuta_path = percorso, ricevuta_il = now()
  where iscritto_id = io.id and chiusa_il is null and stato in ('proposta_inviata', 'ne_parliamo') and inviata_il is not null returning id into quale;
  if quale is null then raise exception 'Non c''e'' una proposta da pagare'; end if;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Iscrizione: bonifico da verificare',
    format('%s %s ha caricato la ricevuta del bonifico.', io.cognome, io.nome));
end $$;
revoke execute on function proposta_ricevuta(text) from public;
grant execute on function proposta_ricevuta(text) to authenticated;

-- ------------------------------------------------------------------ il responsabile
-- Le prossime date di un gruppo (senza chiusure e lezioni annullate), con i posti liberi.
create or replace function prossime_lezioni(gruppo uuid, quante int default 6) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('giorno', x.d, 'liberi', x.liberi) order by x.d) from (
    select d::date as d, posti_formula(g.formula, g.posti) - occupati(g.id, d::date) as liberi
    from gruppi g cross join generate_series(oggi, oggi + 150, interval '1 day') d
    left join lezioni l on l.gruppo_id = g.id and l.giorno = d::date
    where g.id = gruppo and g.attivo and extract(isodow from d)::int = g.giorno
      and inizio_lezione(d::date, g.inizia) > now()
      and coalesce(l.stato, 'prevista') <> 'annullata'
      and not exists (select 1 from chiusure c where c.giorno = d::date)
      and exists (select 1 from blocchi b where d::date between b.inizia_il and b.finisce_il)
    order by d limit greatest(1, least(coalesce(quante, 6), 20))) x), '[]'::jsonb);
end $$;
revoke execute on function prossime_lezioni(uuid, int) from public;
grant execute on function prossime_lezioni(uuid, int) to authenticated;

-- Tutte le richieste aperte, piu' gli acquisti degli ultimi 14 giorni.
create or replace function nuovi_iscritti() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(x.j order by x.quando) from (
    select p.creata_il as quando, jsonb_build_object(
      'id', p.id, 'stato', so.s, 'iscritto_id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'email', i.email, 'cellulare', i.cellulare, 'nato_il', i.nato_il,
      'minorenne', coalesce(i.nato_il > oggi - interval '18 years', false), 'genitore_nome', i.genitore_nome, 'genitore_cellulare', i.genitore_cellulare,
      'livello', i.livello, 'esperienza', p.esperienza, 'sede_id', p.sede_id, 'creata_il', p.creata_il,
      'prova', (select jsonb_build_object('gruppo_id', g.id, 'codice', g.codice, 'giorno', l.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
                  'campo', ca.nome, 'sede_id', g.sede_id, 'coach', co.nome, 'annullata', l.stato = 'annullata',
                  'presenza', (select pr.stato from presenze pr where pr.lezione_id = l.id and pr.iscritto_id = i.id and pr.prova))
                from lezioni l join gruppi g on g.id = l.gruppo_id left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
                where l.id = p.prova_lezione_id),
      'proposta', case when p.inviata_il is not null then jsonb_build_object('gruppi', to_jsonb(array_remove(array[p.gruppo_id, p.gruppo2_id], null)),
                  'codici', (select string_agg(g.codice, ' + ' order by g.giorno, g.inizia) from gruppi g where g.id in (p.gruppo_id, p.gruppo2_id)),
                  'prodotto_id', p.prodotto_id, 'lezioni', p.lezioni_rimaste, 'dal', p.dal, 'al', p.al, 'prezzo', p.prezzo, 'tessera', coalesce(p.tessera, 0),
                  'nota', p.nota_proposta, 'inviata_il', p.inviata_il, 'giorni', oggi - (p.inviata_il at time zone 'Europe/Rome')::date) end,
      'messaggio', p.messaggio, 'ricevuta_path', p.ricevuta_path, 'ricevuta_il', p.ricevuta_il, 'acquistata_il', p.acquistata_il, 'metodo', p.metodo) as j
    from proposte p join iscritti i on i.id = p.iscritto_id cross join lateral (select stato_proposta_ora(p) as s) so
    where p.chiusa_il is null and (p.stato <> 'acquistata' or p.acquistata_il > now() - interval '14 days')) x), '[]'::jsonb);
end $$;
revoke execute on function nuovi_iscritti() from public;
grant execute on function nuovi_iscritti() to authenticated;

-- Il responsabile fissa (o sposta) la lezione di prova: la persona compare nell'elenco dell'allenatore con l'etichetta "Prova".
create or replace function fissa_prova(proposta uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare p proposte%rowtype; g gruppi%rowtype; lez uuid; blocco text;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile fissa le prove'; end if;
  select * into p from proposte where id = proposta and chiusa_il is null;
  if p.id is null then raise exception 'Richiesta non trovata'; end if;
  if p.stato not in ('prova_richiesta', 'prova_fissata', 'in_valutazione') then raise exception 'A questa persona e'' gia'' stata mandata la proposta'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if giorno_lezione is null or extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Questo gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'La prova va fissata in una lezione che deve ancora iniziare'; end if;
  if exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.stato = 'annullata') then raise exception 'Quella lezione e'' stata annullata'; end if;
  if p.prova_lezione_id is not null then delete from presenze where lezione_id = p.prova_lezione_id and iscritto_id = p.iscritto_id and prova; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  insert into presenze (lezione_id, iscritto_id, stato, prova) values (lez, p.iscritto_id, 'prenotato', true)
  on conflict (lezione_id, iscritto_id) do update set prova = true, stato = 'prenotato', aggiornato_il = now();
  update proposte set stato = 'prova_fissata', prova_lezione_id = lez where id = proposta;
end $$;
revoke execute on function fissa_prova(uuid, uuid, date) from public;
grant execute on function fissa_prova(uuid, uuid, date) to authenticated;

-- Il conto per chi inizia a corsi gia' partiti: listino x lezioni rimaste / lezioni del corso, arrotondato all'euro.
create or replace function calcola_proposta(gruppi_scelti uuid[], prodotto text, dal_giorno date default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; pr prodotti%rowtype; g1 gruppi%rowtype; n int := coalesce(array_length(gruppi_scelti, 1), 0);
        inizio date := dal_giorno; fine date; b blocchi%rowtype; rimaste int; da_listino numeric; conto numeric; avvisi text[] := '{}'; minimo int; soglia numeric; x record;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile prepara le proposte'; end if;
  select * into pr from prodotti where id = prodotto and tipo = 'abbonamento' and in_vendita;
  if pr.id is null then raise exception 'Scegli un corso in vendita'; end if;
  if n = 0 or gruppi_scelti[1] is null then raise exception 'Scegli il gruppo'; end if;
  if n <> pr.frequenza then raise exception 'Per questo corso servono % gruppi', pr.frequenza; end if;
  if n = 2 and gruppi_scelti[1] = gruppi_scelti[2] then raise exception 'Scegli due gruppi diversi'; end if;
  if exists (select 1 from unnest(gruppi_scelti) q where not exists (select 1 from gruppi g where g.id = q and g.attivo)) then raise exception 'Gruppo non trovato'; end if;
  select * into g1 from gruppi where id = gruppi_scelti[1];
  select l.prezzo into da_listino from listino l where l.prodotto_id = prodotto and l.sede_id = g1.sede_id;
  if da_listino is null then raise exception 'Questo corso non e'' in listino per quella sede'; end if;
  if inizio is null then
    select min(d::date) into inizio from generate_series(oggi + 1, oggi + 200, interval '1 day') d
      join gruppi g on g.id = any (gruppi_scelti) and extract(isodow from d)::int = g.giorno
    where not exists (select 1 from chiusure c where c.giorno = d::date) and exists (select 1 from blocchi k where d::date between k.inizia_il and k.finisce_il);
  end if;
  if inizio is null then raise exception 'Non ci sono lezioni in calendario'; end if;
  select * into b from blocchi where finisce_il >= inizio order by inizia_il limit 1;
  if b.id is null then raise exception 'Dopo quella data non ci sono corsi in calendario'; end if;
  fine := case when pr.durata = 'stagione' then (select max(finisce_il) from blocchi) else b.finisce_il end;
  select count(*) into rimaste from generate_series(inizio, fine, interval '1 day') d
    join gruppi g on g.id = any (gruppi_scelti) and extract(isodow from d)::int = g.giorno
  where not exists (select 1 from chiusure c where c.giorno = d::date) and exists (select 1 from blocchi k where d::date between k.inizia_il and k.finisce_il);
  rimaste := least(rimaste, pr.lezioni);
  conto := round(da_listino * rimaste / pr.lezioni);
  select valore into minimo from impostazioni where chiave = 'min_lezioni_quadrimestre';
  select valore into soglia from impostazioni where chiave = 'soglia_solo_unica';
  if rimaste < coalesce(minimo, 4) then avvisi := avvisi || format('Restano solo %s lezioni: valuta di far partire il corso dal prossimo quadrimestre.', rimaste); end if;
  for x in select g.codice, g.formula, g.sede_id, posti_formula(g.formula, g.posti) as posti, occupati(g.id, inizio) as dentro from gruppi g where g.id = any (gruppi_scelti) loop
    if x.formula <> pr.formula and not (pr.formula = 'under' and x.formula = 'standard') then avvisi := avvisi || format('%s e'' un gruppo %s, ma il corso scelto e'' %s.', x.codice, x.formula, pr.formula); end if;
    if x.dentro >= x.posti then avvisi := avvisi || format('%s e'' gia'' pieno (%s su %s).', x.codice, x.dentro, x.posti); end if;
    if x.sede_id <> g1.sede_id then avvisi := avvisi || 'I due gruppi sono in sedi diverse: il prezzo e'' quello della sede del primo.'; end if;
  end loop;
  return jsonb_build_object('dal', inizio, 'al', fine, 'sede_id', g1.sede_id, 'lezioni_rimaste', rimaste, 'lezioni_totali', pr.lezioni, 'listino', da_listino, 'prezzo', conto,
    'tessera', (select l.prezzo from listino l where l.prodotto_id = 'tessera' and l.sede_id = g1.sede_id), 'solo_unica', conto < coalesce(soglia, 200), 'avvisi', to_jsonb(avvisi));
end $$;
revoke execute on function calcola_proposta(uuid[], text, date) from public;
grant execute on function calcola_proposta(uuid[], text, date) to authenticated;

-- Il responsabile decide livello, gruppo e prezzo e manda la proposta: solo ora la persona puo' comprare.
create or replace function invia_proposta(proposta uuid, livello_dato livello, gruppi_scelti uuid[], prodotto text, dal_giorno date,
  prezzo_corso numeric, quota_tessera numeric, nota text) returns void
language plpgsql security definer set search_path = public as $$
declare p proposte%rowtype; c jsonb;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile manda le proposte'; end if;
  select * into p from proposte where id = proposta and chiusa_il is null;
  if p.id is null then raise exception 'Richiesta non trovata'; end if;
  if p.stato = 'acquistata' then raise exception 'Questa persona ha gia'' comprato'; end if;
  if livello_dato is null then raise exception 'Scegli il livello'; end if;
  c := calcola_proposta(gruppi_scelti, prodotto, dal_giorno);
  if prezzo_corso is null or prezzo_corso < 0 or coalesce(quota_tessera, 0) < 0 then raise exception 'Importo non valido'; end if;
  update iscritti set livello = livello_dato where id = p.iscritto_id;
  update proposte set stato = 'proposta_inviata', gruppo_id = gruppi_scelti[1], gruppo2_id = gruppi_scelti[2], prodotto_id = prodotto,
    lezioni_rimaste = (c ->> 'lezioni_rimaste')::smallint, prezzo = prezzo_corso, tessera = coalesce(quota_tessera, 0),
    dal = (c ->> 'dal')::date, al = (c ->> 'al')::date, sede_id = c ->> 'sede_id', nota_proposta = nullif(left(trim(coalesce(nota, '')), 400), ''),
    inviata_il = now(), promemoria_inviati = 0, messaggio = null
  where id = proposta;
end $$;
revoke execute on function invia_proposta(uuid, livello, uuid[], text, date, numeric, numeric, text) from public;
grant execute on function invia_proposta(uuid, livello, uuid[], text, date, numeric, numeric, text) to authenticated;

-- Pagamento ricevuto (in sede o bonifico verificato): nasce l'abbonamento e la persona entra nel gruppo.
create or replace function conferma_acquisto(proposta uuid, come metodo_pag) returns uuid
language plpgsql security definer set search_path = public as $$
declare p proposte%rowtype; i iscritti%rowtype; nuovo uuid; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile registra un pagamento'; end if;
  if come is null or come in ('sepa', 'carta') then raise exception 'Carta e addebito sul conto si pagano dall''app'; end if;
  select * into p from proposte where id = proposta and chiusa_il is null;
  if p.id is null then raise exception 'Richiesta non trovata'; end if;
  if p.stato = 'acquistata' then raise exception 'Pagamento gia'' registrato'; end if;
  if p.inviata_il is null or p.prodotto_id is null or p.gruppo_id is null or p.prezzo is null then raise exception 'Prima manda la proposta'; end if;
  select * into i from iscritti where id = p.iscritto_id;
  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, dal, al, lezioni_totali, prezzo, metodo, a_rate, origine, blocco_id)
  values (p.iscritto_id, p.prodotto_id, p.sede_id, p.dal, p.al, p.lezioni_rimaste, p.prezzo, come, false, 'nuovo iscritto',
          (select b.id from blocchi b where b.finisce_il >= p.dal order by b.inizia_il limit 1))
  returning id into nuovo;
  insert into rate (abbonamento_id, numero, importo, stato, pagata_il, metodo) values (nuovo, 1, p.prezzo, 'pagata', now(), come);
  insert into gruppi_iscritti (gruppo_id, iscritto_id, abbonamento_id, confermato_il)
  select q, p.iscritto_id, nuovo, now() from unnest(array[p.gruppo_id, p.gruppo2_id]) q where q is not null
  on conflict (gruppo_id, iscritto_id) do update set bozza = false, abbonamento_id = excluded.abbonamento_id, confermato_il = now();
  update iscritti set prima_iscrizione_il = coalesce(prima_iscrizione_il, oggi), sede_id = p.sede_id, attivo = true where id = p.iscritto_id;
  update proposte set stato = 'acquistata', acquistata_il = now(), abbonamento_id = nuovo, metodo = come where id = proposta;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Nuovo iscritto da tesserare',
    format('%s %s ha pagato l''iscrizione (%s euro di corso, %s di tessera). Ricorda il tesseramento ASI.', i.cognome, i.nome, p.prezzo, coalesce(p.tessera, 0)));
  return nuovo;
end $$;
revoke execute on function conferma_acquisto(uuid, metodo_pag) from public;
grant execute on function conferma_acquisto(uuid, metodo_pag) to authenticated;

-- Chiude una richiesta che non va avanti. Chi non ha mai comprato esce dall'elenco degli iscritti.
create or replace function chiudi_proposta(proposta uuid, motivo text) returns void
language plpgsql security definer set search_path = public as $$
declare p proposte%rowtype;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile chiude le richieste'; end if;
  select * into p from proposte where id = proposta and chiusa_il is null;
  if p.id is null then raise exception 'Richiesta non trovata'; end if;
  if p.stato = 'acquistata' then raise exception 'Questa persona ha comprato: la richiesta e'' gia'' conclusa'; end if;
  if p.prova_lezione_id is not null then
    delete from presenze pr using lezioni l join gruppi g on g.id = l.gruppo_id
    where pr.lezione_id = l.id and l.id = p.prova_lezione_id and pr.iscritto_id = p.iscritto_id and pr.prova and inizio_lezione(l.giorno, g.inizia) > now();
  end if;
  update proposte set chiusa_il = now(), motivo_chiusura = nullif(left(trim(coalesce(motivo, '')), 300), ''),
    stato = case when stato in ('proposta_inviata', 'ne_parliamo') then 'non_ha_risposto'::stato_proposta else stato end
  where id = proposta;
  update iscritti set attivo = false where id = p.iscritto_id and not exists (select 1 from abbonamenti a where a.iscritto_id = p.iscritto_id);
end $$;
revoke execute on function chiudi_proposta(uuid, text) from public;
grant execute on function chiudi_proposta(uuid, text) to authenticated;

-- Per una persona gia' in elenco (aggiunta a mano): apre una richiesta pronta per la proposta, senza prova.
create or replace function apri_proposta(iscritto uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype; nuova uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select * into i from iscritti where id = iscritto;
  if i.id is null then raise exception 'Persona non trovata'; end if;
  select id into nuova from proposte where iscritto_id = iscritto and chiusa_il is null and stato <> 'acquistata';
  if nuova is not null then return nuova; end if;
  insert into proposte (iscritto_id, stato, esperienza, sede_id) values (iscritto, 'in_valutazione', 'Inserita dal responsabile', i.sede_id) returning id into nuova;
  update iscritti set attivo = true where id = iscritto;
  return nuova;
end $$;
revoke execute on function apri_proposta(uuid) from public;
grant execute on function apri_proposta(uuid) to authenticated;

-- ------------------------------------------------------------------ funzioni gia' esistenti, aggiornate
-- Posti occupati: contano anche le prove.
create or replace function occupati(gruppo uuid, giorno_lezione date) returns int language sql stable security definer set search_path = public as $$
  select (select count(*) from gruppi_iscritti gi where gi.gruppo_id = gruppo and nel_gruppo_il(gi, giorno_lezione))::int
       - (select count(*) from presenze p join lezioni l on l.id = p.lezione_id
          where l.gruppo_id = gruppo and l.giorno = giorno_lezione and p.stato = 'annullato_da_iscritto' and not p.recupero)::int
       + (select count(*) from presenze p join lezioni l on l.id = p.lezione_id
          where l.gruppo_id = gruppo and l.giorno = giorno_lezione and (p.recupero or p.prova) and p.stato in ('prenotato', 'presente'))::int
$$;
revoke execute on function occupati(uuid, date) from public;

-- L'iscritto vede le lezioni di un gruppo solo da quando parte il suo abbonamento.
create or replace function area_iscritto() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); adesso timestamptz := now(); oggi date := (now() at time zone 'Europe/Rome')::date; fine date := oggi + 14;
        attivo boolean; crediti jsonb; n_crediti int;
begin
  if io is null then return null; end if;
  attivo := exists (select 1 from abbonamenti a where a.iscritto_id = io and oggi between a.dal and a.al and not a.sospeso);
  select count(*), coalesce(jsonb_agg(jsonb_build_object('formula', r.formula, 'livello', r.livello, 'scade_il', r.scade_il)), '[]'::jsonb)
    into n_crediti, crediti from recuperi_da_usare(io) r;
  return jsonb_build_object(
    'oggi', oggi, 'abbonamento_attivo', attivo, 'recuperi', n_crediti,
    'scade_il', (select min(r.scade_il) from recuperi_da_usare(io) r),
    'gruppi', (select count(*) from gruppi_iscritti gi where gi.iscritto_id = io and not gi.bozza),
    'allenamenti', coalesce((
      select jsonb_agg(x.j order by x.quando) from (
        -- le lezioni dei miei gruppi
        select inizio_lezione(d::date, g.inizia) as quando, jsonb_build_object(
          'gruppo_id', g.id, 'codice', g.codice, 'giorno', d::date, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
          'sede_id', g.sede_id, 'campo', ca.nome, 'coach', co.nome, 'formula', g.formula, 'livello', g.livello, 'recupero', false,
          'iniziata', inizio_lezione(d::date, g.inizia) <= adesso,
          'annullata', coalesce(l.stato = 'annullata', false),
          'avvisato', coalesce(p.stato = 'annullato_da_iscritto', false),
          'recuperata', exists (select 1 from presenze r where r.iscritto_id = io and r.recupero and r.recupero_di = l.id)) as j
        from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id and g.attivo
        cross join generate_series(oggi, fine, interval '1 day') d
        left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
        left join lezioni l on l.gruppo_id = g.id and l.giorno = d::date
        left join presenze p on p.lezione_id = l.id and p.iscritto_id = io and not p.recupero
        where gi.iscritto_id = io and nel_gruppo_il(gi, d::date) and extract(isodow from d)::int = g.giorno
          and not exists (select 1 from chiusure c where c.giorno = d::date)
          and exists (select 1 from blocchi b where d::date between b.inizia_il and b.finisce_il)
        union all
        -- i recuperi che ho prenotato
        select inizio_lezione(l.giorno, g.inizia), jsonb_build_object(
          'gruppo_id', g.id, 'codice', g.codice, 'giorno', l.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
          'sede_id', g.sede_id, 'campo', ca.nome, 'coach', co.nome, 'formula', g.formula, 'livello', g.livello, 'recupero', true,
          'iniziata', inizio_lezione(l.giorno, g.inizia) <= adesso, 'annullata', l.stato = 'annullata', 'avvisato', false, 'recuperata', false)
        from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id
        left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
        where p.iscritto_id = io and p.recupero and p.stato = 'prenotato' and l.giorno >= oggi
      ) x), '[]'::jsonb),
    'dove_recuperare', case when n_crediti = 0 or not attivo then '[]'::jsonb else coalesce((
      select jsonb_agg(y.j order by y.quando) from (
        select inizio_lezione(d::date, g.inizia) as quando, jsonb_build_object(
          'gruppo_id', g.id, 'codice', g.codice, 'giorno', d::date, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
          'sede_id', g.sede_id, 'campo', ca.nome, 'coach', co.nome, 'formula', g.formula, 'livello', g.livello,
          'liberi', posti_formula(g.formula, g.posti) - occupati(g.id, d::date)) as j
        from gruppi g cross join generate_series(oggi, fine, interval '1 day') d
        left join campi ca on ca.id = g.campo_id left join coach co on co.id = g.coach_id
        left join lezioni l on l.gruppo_id = g.id and l.giorno = d::date
        where g.attivo and extract(isodow from d)::int = g.giorno
          and inizio_lezione(d::date, g.inizia) > adesso
          and coalesce(l.stato, 'prevista') <> 'annullata'
          and not exists (select 1 from chiusure c where c.giorno = d::date)
          and exists (select 1 from blocchi b where d::date between b.inizia_il and b.finisce_il)
          and not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = g.id and gi.iscritto_id = io)
          and not exists (select 1 from presenze p where p.lezione_id = l.id and p.iscritto_id = io and p.recupero)
          and exists (select 1 from recuperi_da_usare(io, d::date) r where recupero_ammesso(r.formula, r.livello, g.formula, g.livello))
          and posti_formula(g.formula, g.posti) - occupati(g.id, d::date) > 0
      ) y), '[]'::jsonb) end);
end $$;
revoke execute on function area_iscritto() from public;
grant execute on function area_iscritto() to authenticated;

-- Nell'elenco della lezione entra anche chi fa la prova.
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
              'presenza', p.stato, 'recupero', chi.ospite and not coalesce(p.prova, false), 'prova', coalesce(p.prova, false),
              'esperienza', case when coalesce(p.prova, false) then (select pp.esperienza from proposte pp where pp.prova_lezione_id = l.id and pp.iscritto_id = i.id order by pp.creata_il desc limit 1) end)
              order by chi.ospite, i.cognome, i.nome)
            from (select gi.iscritto_id, false as ospite from gruppi_iscritti gi where gi.gruppo_id = g.id and nel_gruppo_il(gi, giorno_richiesto)
                  union all
                  select pr.iscritto_id, true from presenze pr where pr.lezione_id = l.id and (pr.recupero or pr.prova)) chi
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

-- Si possono segnare presente o assente anche le persone in prova.
create or replace function salva_presenze(gruppo uuid, giorno_lezione date, presenti uuid[], assenti uuid[]) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id(); g gruppi%rowtype; lez uuid; adesso timestamptz := now();
        oggi date := (now() at time zone 'Europe/Rome')::date; tutti uuid[] := coalesce(presenti, '{}') || coalesce(assenti, '{}');
begin
  if r is null or r not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if giorno_lezione > oggi then raise exception 'Non si possono segnare presenze di una lezione futura'; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Questo gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  if exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.stato = 'annullata') then raise exception 'Questa lezione e'' stata annullata: ripristinala prima di segnare le presenze'; end if;
  if r = 'coach' then
    if not (g.coach_id is not distinct from me or exists (select 1 from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione and l.coach_effettivo_id = me)) or me is null then
      raise exception 'Puoi segnare le presenze solo dei tuoi gruppi';
    end if;
    if giorno_lezione < oggi - 7 then raise exception 'Sono passati piu'' di 7 giorni: chiedi al responsabile di correggere'; end if;
  end if;
  if exists (select 1 from unnest(coalesce(presenti, '{}')) p where p = any (coalesce(assenti, '{}'))) then raise exception 'Una persona non puo'' essere presente e assente insieme'; end if;
  if exists (select 1 from unnest(tutti) p where not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = p)
             and not exists (select 1 from presenze pr join lezioni l on l.id = pr.lezione_id
                             where l.gruppo_id = gruppo and l.giorno = giorno_lezione and pr.iscritto_id = p and (pr.recupero or pr.prova))) then
    raise exception 'C''e'' una persona che non fa parte di questo gruppo';
  end if;
  insert into lezioni (gruppo_id, giorno, blocco_id, stato, presenze_salvate_il)
  values (gruppo, giorno_lezione, (select id from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1), 'svolta', adesso)
  on conflict (gruppo_id, giorno) do update set stato = 'svolta', presenze_salvate_il = adesso
  returning id into lez;
  insert into presenze (lezione_id, iscritto_id, stato, aggiornato_il)
  select lez, p, 'presente'::stato_presenza, adesso from unnest(coalesce(presenti, '{}')) p
  union all select lez, p, 'assente'::stato_presenza, adesso from unnest(coalesce(assenti, '{}')) p
  on conflict (lezione_id, iscritto_id) do update set stato = excluded.stato, aggiornato_il = adesso
    where presenze.stato not in ('annullato_da_iscritto', 'annullato_da_scuola') or excluded.stato = 'presente';
  return adesso;
end $$;
revoke execute on function salva_presenze(uuid, date, uuid[], uuid[]) from public;
grant execute on function salva_presenze(uuid, date, uuid[], uuid[]) to authenticated;
