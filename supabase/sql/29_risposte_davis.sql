-- App MBA - File 29: le risposte di Davis del 2 dicembre 2026.
-- Dati (allenatori, compensi, gruppi, livelli, abbonamenti, Pak 11) e regole nuove. Si puo' rieseguire.

-- =============================================================== 1. RAGIONE SOCIALE
-- Non e' un'ASD: e' Mutina Beach Academy SSDaRL.
update testi set valore = replace(valore, 'Mutina Beach Academy ASD', 'Mutina Beach Academy SSDaRL') where valore like '%Mutina Beach Academy ASD%';
update testi set valore = 'Mutina Beach Academy SSDaRL' where chiave = 'bonifico_intestatario';
-- Nell'informativa cambia il titolare: chi l'aveva gia' accettata la rivede al prossimo accesso.
update testi set valore = 'bozza-2026-12-ssd' where chiave = 'informativa_versione' and valore <> 'bozza-2026-12-ssd';

-- =============================================================== 2. ALLENATORI
alter table coach add column if not exists email text;
alter table coach add column if not exists premio_incassi_pct numeric(5,2);       -- premio mensile in % sugli incassi del mese
alter table coach add column if not exists forfait_giorno_singolo numeric(8,2);   -- a forfait per ogni giornata con un solo allenamento

update coach set cognome = 'Krumins' where nome = 'Davis' and cognome is null;
-- Davis entra come responsabile e allenatore con un solo account: la casella della scuola.
update coach set email = 'mutinabeachacademy@gmail.com' where nome = 'Davis' and email is null;
update coach c set utente_id = u.id from auth.users u
where c.nome = 'Davis' and c.utente_id is null and lower(u.email) = 'mutinabeachacademy@gmail.com'
  and not exists (select 1 from coach x where x.utente_id = u.id);

update coach c set email = v.email
from (values ('Biga', 'biga@esempio.it'), ('Claudio', 'claudio@esempio.it'), ('Stefania', 'stefania@esempio.it')) v(nome, email)
where c.nome = v.nome and c.email is null;

-- "Guado" era un refuso.
update coach set attivo = false where nome = 'Guado' and not exists (select 1 from gruppi g where g.coach_id = coach.id and g.attivo);

-- Compenso a lezione = tariffa oraria lorda x 1,5 (lezioni da 90 minuti), arrotondato al centesimo. Vale da inizio stagione.
insert into compensi_coach (coach_id, a_lezione, valido_dal)
select c.id, v.a_lezione, date '2026-09-01'
from (values ('Davis', 30.00), ('Biga', 30.00), ('Bedo', 24.99), ('Claudio', 23.00), ('Babolin', 23.00),
             ('Simone', 20.00), ('Max', 20.00), ('Stefania', 20.00)) v(nome, a_lezione)
join coach c on c.nome = v.nome
on conflict (coach_id, valido_dal) do update set a_lezione = excluded.a_lezione;

update coach set premio_incassi_pct = 3 where nome = 'Biga';
update coach set forfait_giorno_singolo = 15 where nome = 'Bedo';

-- =============================================================== 3. GRUPPI E LIVELLI
-- Il gruppo Under del giovedi' alle 17 a Modena non era nel palinsesto: lo creo. Allenatore, campo e posti li completa Davis.
insert into gruppi (codice, sede_id, giorno, inizia, finisce, formula, livello, posti)
select 'U01', 'modena', 4, '17:00', '18:30', 'under', 'first', 10
where not exists (select 1 from gruppi where codice = 'U01');

insert into gruppi_iscritti (gruppo_id, iscritto_id)
select g.id, i.id
from (values ('U01', 'amoruso', 'nicolas'), ('U01', 'covino', 'maria'), ('U01', 'minarini', 'valentina'), ('U01', 'rossi', 'matilde'),
             ('G07', 'bortolamasi', 'emanuele'), ('G29', 'gracin', 'matija'), ('G11', 'trudu', 'federica')) v(codice, cognome, nome)
join gruppi g on g.codice = v.codice
join iscritti i on lower(i.cognome) = v.cognome and lower(i.nome) = v.nome
where not exists (select 1 from gruppi_iscritti x where x.gruppo_id = g.id and x.iscritto_id = i.id);

update iscritti i set livello = v.livello::livello
from (values
  ('bottura', 'letizia', 'skill'), ('caiaffa', 'lorenzo', 'skill'), ('cerreto', 'domenico', 'skill'), ('dini', 'luca', 'skill'), ('martinelli', 'lara', 'skill'), ('manzini', 'andrea', 'skill'),
  ('pera', 'paolo', 'game'), ('polacchini', 'filippo', 'game'), ('palermo', 'sandro', 'game'), ('velluti', 'fabrizio', 'game'), ('gibellini', 'maurizio', 'game'), ('gibertoni', 'fabio', 'game'),
  ('garini', 'roberto', 'competition'), ('corradi', 'marcello', 'competition'), ('carletti', 'stefano', 'competition'), ('fallucca', 'ivano', 'competition'),
  ('messori', 'giulio', 'competition_plus')) v(cognome, nome, livello)
where lower(i.cognome) = v.cognome and lower(i.nome) = v.nome and i.livello is null;

-- =============================================================== 4. ABBONAMENTI ANOMALI
-- Da tenere cosi' (congelamento per infortunio o accordi personali): tolgo il segnale "da verificare".
update abbonamenti a set da_verificare = null
from iscritti i
where i.id = a.iscritto_id and a.da_verificare is not null
  and lower(i.cognome) in ('ubaldi', 'rinaldi', 'vezzali', 'palermo', 'malagoli', 'sighinolfi', 'goldoni', 'ottaviani', 'superti');

-- Iattici: lo stagionale comincia ad agosto 2026 (giorno non indicato: metto il 1°).
update abbonamenti a set dal = date '2026-08-01', da_verificare = null
from iscritti i
where i.id = a.iscritto_id and lower(i.cognome) = 'iattici' and a.prodotto_id like '%-stagione' and a.dal < date '2026-08-01';

-- Pak 11 con date sbagliate: valgono per questa stagione.
-- Marchio' e Salvatori: quello vecchio era della stagione scorsa; quello buono e' del 23/10 e del 15/09.
update abbonamenti a set al = date '2026-08-31', da_verificare = null
from iscritti i, prodotti p
where i.id = a.iscritto_id and p.id = a.prodotto_id and p.tipo = 'pak11' and a.dal < date '2026-08-01'
  and lower(i.cognome) in ('marchiò', 'marchio''', 'marchio', 'salvatori');
update abbonamenti a set dal = date '2026-10-23'
from iscritti i, prodotti p
where i.id = a.iscritto_id and p.id = a.prodotto_id and p.tipo = 'pak11' and lower(i.cognome) in ('marchiò', 'marchio') and a.dal = date '2026-10-22';
update abbonamenti a set dal = date '2026-09-15'
from iscritti i, prodotti p
where i.id = a.iscritto_id and p.id = a.prodotto_id and p.tipo = 'pak11' and lower(i.cognome) = 'salvatori' and a.dal = date '2026-09-21';
-- Menziani: data d'inizio non nota, metto l'inizio dei corsi.
update abbonamenti a set dal = date '2026-09-21', da_verificare = 'Pak 11: data di acquisto da confermare'
from iscritti i, prodotti p
where i.id = a.iscritto_id and p.id = a.prodotto_id and p.tipo = 'pak11' and lower(i.cognome) = 'menziani' and a.al > date '2030-01-01';

-- Il Pak 11 vale tutta la stagione (fino al 31 agosto), non 8 mesi.
update abbonamenti a set al = fine_stagione(a.dal)
from prodotti p
where p.id = a.prodotto_id and p.tipo = 'pak11' and a.dal >= date '2026-08-01' and a.al <> fine_stagione(a.dal);

-- Ingressi ancora disponibili al 2 dicembre, indicati da Davis. Contano le presenze da domani.
update abbonamenti a set ingressi_usati_prima = coalesce(a.lezioni_totali, 11) - v.rimasti, ingressi_contati_al = date '2026-12-02'
from (values ('caiaffa', 'lorenzo', 9), ('cerreto', 'domenico', 4), ('corradi', 'marcello', 0), ('dini', 'luca', 6), ('garini', 'roberto', 11),
             ('gibellini', 'maurizio', 2), ('manzini', 'andrea', 3), ('martinelli', 'lara', 5), ('orsatti', 'matteo', 7), ('pera', 'paolo', 7),
             ('polacchini', 'filippo', 6), ('gibertoni', 'fabio', 3)) v(cognome, nome, rimasti),
     iscritti i
where lower(i.cognome) = v.cognome and lower(i.nome) = v.nome and a.iscritto_id = i.id
  and a.id = (select x.id from abbonamenti x join prodotti p on p.id = x.prodotto_id
              where x.iscritto_id = i.id and p.tipo = 'pak11' and x.al >= date '2026-12-02' order by x.dal desc limit 1);

-- =============================================================== 5. IMPOSTAZIONI
-- Due settimane di tolleranza dopo la scadenza di una rata, poi sospensione.
insert into impostazioni (chiave, valore, descrizione) values ('giorni_sospensione_rata', '14', 'Giorni di tolleranza dopo la scadenza di una rata, poi si sospende')
on conflict (chiave) do update set valore = excluded.valore;
-- Tessera ASI di tipo B (35 euro).
update testi set valore = 'B' where chiave = 'asi_tipo_tessera' and coalesce(valore, '') = '';

-- =============================================================== 6. RECUPERI NEI MY6
-- Nessuno entra in un My6 da solo, nemmeno chi viene da un altro My6: il recupero in un My6 lo mette il responsabile a mano.
create or replace function recupero_ammesso(da_formula formula, da_livello livello, a_formula formula, a_livello livello) returns boolean language sql immutable as
$$ select a_livello <= da_livello and a_formula <> 'my6' $$;

-- Chi ha recuperi da usare per un certo giorno, per sceglierlo nel menu del responsabile.
create or replace function chi_ha_recuperi(giorno_lezione date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'nome', x.nome, 'cognome', x.cognome, 'livello', x.livello, 'quanti', x.n) order by x.cognome, x.nome)
    from (select i.id, i.nome, i.cognome, i.livello, (select count(*) from recuperi_da_usare(i.id, giorno_lezione)) as n from iscritti i) x where x.n > 0), '[]'::jsonb);
end $$;
revoke execute on function chi_ha_recuperi(date) from public, anon;
grant execute on function chi_ha_recuperi(date) to authenticated;

-- Il responsabile mette un recupero in qualsiasi lezione (anche un My6, anche di un altro livello): usa uno dei recuperi della persona.
create or replace function recupero_a_mano(iscritto uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare g gruppi%rowtype; lez uuid; blocco text; da uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile mette i recuperi a mano'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if not exists (select 1 from iscritti where id = iscritto) then raise exception 'Iscritto non trovato'; end if;
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = iscritto) then raise exception 'Fa gia'' parte di questo gruppo'; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  select r.lezione_id into da from recuperi_da_usare(iscritto, giorno_lezione) r order by r.scade_il, r.lezione_id limit 1;
  if da is null then raise exception 'Questa persona non ha recuperi da usare'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'annullata') then raise exception 'Questa lezione e'' stata annullata'; end if;
  insert into presenze (lezione_id, iscritto_id, stato, recupero, recupero_di) values (lez, iscritto, 'prenotato', true, da);
exception when unique_violation then raise exception 'Ha gia'' una prenotazione in questa lezione';
end $$;
revoke execute on function recupero_a_mano(uuid, uuid, date) from public, anon;
grant execute on function recupero_a_mano(uuid, uuid, date) to authenticated;

-- =============================================================== 7. COSA SI PUO' VENDERE
-- Ultimo giorno per vendere uno stagionale: 31 ottobre della stagione.
create or replace function ultimo_giorno_stagionale(giorno date) returns date language sql immutable as
$$ select make_date(extract(year from fine_stagione(giorno))::int - 1, 10, 31) $$;

-- La proposta dice anche se il corso non si puo' vendere (stagionale dopo il 31 ottobre, quadrimestrale con meno di 4 lezioni).
create or replace function calcola_proposta(gruppi_scelti uuid[], prodotto text, dal_giorno date default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; pr prodotti%rowtype; g1 gruppi%rowtype; n int := coalesce(array_length(gruppi_scelti, 1), 0);
        inizio date := dal_giorno; fine date; b blocchi%rowtype; rimaste int; da_listino numeric; conto numeric; avvisi text[] := '{}'; minimo int; soglia numeric; x record; blocco_vendita text;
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
  if pr.durata = 'stagione' and oggi > ultimo_giorno_stagionale(oggi) then
    blocco_vendita := format('Lo stagionale si vende solo fino al %s: dopo, solo quadrimestrali e altri pacchetti.', to_char(ultimo_giorno_stagionale(oggi), 'DD/MM/YYYY'));
  elsif pr.durata = 'quadrimestre' and rimaste < coalesce(minimo, 4) then
    blocco_vendita := format('Restano solo %s lezioni: un quadrimestrale con meno di %s lezioni non si vende. Fallo partire dal prossimo quadrimestre.', rimaste, coalesce(minimo, 4));
  end if;
  if blocco_vendita is not null then avvisi := avvisi || blocco_vendita; end if;
  for x in select g.codice, g.formula, g.sede_id, posti_formula(g.formula, g.posti) as posti, occupati(g.id, inizio) as dentro from gruppi g where g.id = any (gruppi_scelti) loop
    if x.formula <> pr.formula and not (pr.formula = 'under' and x.formula = 'standard') then avvisi := avvisi || format('%s e'' un gruppo %s, ma il corso scelto e'' %s.', x.codice, x.formula, pr.formula); end if;
    if x.dentro >= x.posti then avvisi := avvisi || format('%s e'' gia'' pieno (%s su %s).', x.codice, x.dentro, x.posti); end if;
    if x.sede_id <> g1.sede_id then avvisi := avvisi || 'I due gruppi sono in sedi diverse: il prezzo e'' quello della sede del primo.'; end if;
  end loop;
  return jsonb_build_object('dal', inizio, 'al', fine, 'sede_id', g1.sede_id, 'lezioni_rimaste', rimaste, 'lezioni_totali', pr.lezioni, 'listino', da_listino, 'prezzo', conto,
    'tessera', (select l.prezzo from listino l where l.prodotto_id = 'tessera' and l.sede_id = g1.sede_id), 'solo_unica', conto < coalesce(soglia, 200),
    'non_vendibile', blocco_vendita, 'avvisi', to_jsonb(avvisi));
end $$;
revoke execute on function calcola_proposta(uuid[], text, date) from public, anon;
grant execute on function calcola_proposta(uuid[], text, date) to authenticated;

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
  if c ->> 'non_vendibile' is not null then raise exception '%', c ->> 'non_vendibile'; end if;
  if prezzo_corso is null or prezzo_corso < 0 or coalesce(quota_tessera, 0) < 0 then raise exception 'Importo non valido'; end if;
  update iscritti set livello = livello_dato where id = p.iscritto_id;
  update proposte set stato = 'proposta_inviata', gruppo_id = gruppi_scelti[1], gruppo2_id = gruppi_scelti[2], prodotto_id = prodotto,
    lezioni_rimaste = (c ->> 'lezioni_rimaste')::smallint, prezzo = prezzo_corso, tessera = coalesce(quota_tessera, 0),
    dal = (c ->> 'dal')::date, al = (c ->> 'al')::date, sede_id = c ->> 'sede_id', nota_proposta = nullif(left(trim(coalesce(nota, '')), 400), ''),
    inviata_il = now(), promemoria_inviati = 0, messaggio = null
  where id = proposta;
end $$;
revoke execute on function invia_proposta(uuid, livello, uuid[], text, date, numeric, numeric, text) from public, anon;
grant execute on function invia_proposta(uuid, livello, uuid[], text, date, numeric, numeric, text) to authenticated;

-- Abbonamento registrato a mano: uno stagionale che inizia dopo il 31 ottobre non si registra.
create or replace function nuovo_abbonamento(iscritto uuid, prodotto text, sede text, dal_giorno date, al_giorno date, prezzo_pagato numeric, come metodo_pag) returns uuid
language plpgsql security definer set search_path = public as $$
declare nuovo uuid; lez smallint; pr prodotti%rowtype;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile registra un abbonamento'; end if;
  if come in ('sepa', 'carta') then raise exception 'Carta e addebito sul conto si pagano dall''app'; end if;
  if not exists (select 1 from iscritti where id = iscritto) then raise exception 'Iscritto non trovato'; end if;
  if not exists (select 1 from listino l where l.prodotto_id = prodotto and l.sede_id = sede) then raise exception 'Questo corso non e'' in listino per quella sede'; end if;
  if dal_giorno is null or al_giorno is null or al_giorno < dal_giorno then raise exception 'Controlla le date'; end if;
  if prezzo_pagato is null or prezzo_pagato < 0 then raise exception 'Importo non valido'; end if;
  select * into pr from prodotti where id = prodotto;
  if pr.durata = 'stagione' and dal_giorno > ultimo_giorno_stagionale(dal_giorno) then
    raise exception 'Lo stagionale si vende solo fino al %: dopo, solo quadrimestrali e altri pacchetti', to_char(ultimo_giorno_stagionale(dal_giorno), 'DD/MM/YYYY');
  end if;
  lez := pr.lezioni;
  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, dal, al, lezioni_totali, prezzo, metodo, a_rate, origine, blocco_id)
  values (iscritto, prodotto, sede, dal_giorno, al_giorno, lez, prezzo_pagato, come, false, 'registrato dal responsabile',
          (select b.id from blocchi b where dal_giorno between b.inizia_il and b.finisce_il order by b.inizia_il limit 1))
  returning id into nuovo;
  insert into rate (abbonamento_id, numero, importo, stato, pagata_il, metodo) values (nuovo, 1, prezzo_pagato, 'pagata', now(), come);
  return nuovo;
end $$;
revoke execute on function nuovo_abbonamento(uuid, text, text, date, date, numeric, metodo_pag) from public, anon;
grant execute on function nuovo_abbonamento(uuid, text, text, date, date, numeric, metodo_pag) to authenticated;

-- =============================================================== 8. PAK 11 NUOVO DALL'APP: vale fino a fine stagione
create or replace function pak_offerta_per(iscritto uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare i iscritti%rowtype; oggi date := (now() at time zone 'Europe/Rome')::date; rimasti int; prod text; sede text; costo numeric;
begin
  select * into i from iscritti where id = iscritto;
  if i.id is null then return null; end if;
  if not exists (select 1 from abbonamenti a join prodotti p on p.id = a.prodotto_id where a.iscritto_id = iscritto and p.tipo = 'pak11') then return null; end if;
  select coalesce(sum(c.rimasti), 0) into rimasti from abbonamenti a join prodotti p on p.id = a.prodotto_id cross join lateral pak_conto(a.id) c
  where a.iscritto_id = iscritto and p.tipo = 'pak11' and not a.sospeso and oggi between a.dal and a.al;
  prod := case when i.nato_il >= date '2009-01-01' then 'pak11-under' else 'pak11-standard' end;
  sede := coalesce(i.sede_id, 'modena');
  select l.prezzo into costo from listino l where l.prodotto_id = prod and l.sede_id = sede;
  if costo is null then return null; end if;
  return jsonb_build_object('puo', coalesce(rimasti, 0) <= 2, 'prodotto_id', prod, 'sede_id', sede, 'prezzo', costo, 'fino_al', fine_stagione(oggi));
end $$;
revoke execute on function pak_offerta_per(uuid) from public, anon, authenticated;

-- =============================================================== 9. RATE DI CHI INIZIA A STAGIONE INIZIATA
-- Stesso Piano Rateale (rate e scadenze del listino); le lezioni non godute si scalano dall'ultima rata.
-- Le rate con la scadenza gia' passata si pagano subito, insieme alla prima.
create or replace function piano_rate_proposta_calc(proposta uuid, come metodo_pag) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare p proposte%rowtype; pr prodotti%rowtype; soglia numeric; pct numeric; da_listino numeric; oggi date := (now() at time zone 'Europe/Rome')::date;
        n int; k int; blocco text; quote numeric[] := '{}'; date_k date[] := '{}'; sconto numeric; totale numeric; righe jsonb := '[]'::jsonb; oggi_tot numeric := 0; numero int := 1; tolto numeric;
begin
  select * into p from proposte where id = proposta;
  if p.id is null or p.prezzo is null or p.prodotto_id is null then return jsonb_build_object('possibile', false, 'motivo', 'Non c''è ancora una proposta'); end if;
  select * into pr from prodotti where id = p.prodotto_id;
  n := coalesce(pr.rate, 1);
  if n < 2 or pr.ripartizione_rate is null then return jsonb_build_object('possibile', false, 'motivo', 'Per questo corso non sono previste rate'); end if;
  select valore into soglia from impostazioni where chiave = 'soglia_solo_unica';
  if p.prezzo < coalesce(soglia, 200) then return jsonb_build_object('possibile', false, 'motivo', format('Sotto i %s euro si paga in un''unica soluzione', coalesce(soglia, 200)::int)); end if;
  select l.prezzo into da_listino from listino l where l.prodotto_id = p.prodotto_id and l.sede_id = p.sede_id;
  da_listino := greatest(coalesce(da_listino, p.prezzo), p.prezzo);
  select valore into pct from impostazioni where chiave = case when come = 'sepa' then 'maggiorazione_rate_sepa' else 'maggiorazione_rate_carta' end;
  pct := coalesce(pct, 6);
  totale := round(p.prezzo * (1 + pct / 100), 2);
  select b.id into blocco from blocchi b where b.finisce_il >= coalesce(p.dal, oggi) order by b.inizia_il limit 1;
  -- Lo stagionale segue le scadenze del primo quadrimestre della stagione.
  if pr.durata = 'stagione' then
    select b.id into blocco from blocchi b where fine_stagione(b.inizia_il) = fine_stagione(coalesce(p.dal, oggi)) order by b.inizia_il limit 1;
  end if;
  -- Le quote del listino, poi lo sconto tolto dall'ultima (e se non basta, dalla penultima).
  for k in 1..n loop
    quote := quote || round(da_listino * (1 + pct / 100) * pr.ripartizione_rate[k] / 100, 2);
    date_k := date_k || case when k = 1 then oggi else coalesce((select s.scade_il from scadenze_rate s where s.blocco_id = blocco and s.durata = pr.durata::text and s.numero = k), oggi + 30 * (k - 1)) end;
  end loop;
  sconto := (select sum(q) from unnest(quote) q) - totale;
  k := n;
  while sconto > 0 and k >= 1 loop
    tolto := least(sconto, quote[k]); quote[k] := quote[k] - tolto; sconto := sconto - tolto; k := k - 1;
  end loop;
  -- Rate gia' scadute: si pagano oggi con la prima.
  for k in 1..n loop
    if k = 1 or date_k[k] <= oggi then oggi_tot := oggi_tot + quote[k]; end if;
  end loop;
  righe := jsonb_build_array(jsonb_build_object('numero', 1, 'importo', oggi_tot, 'scade_il', null));
  for k in 2..n loop
    if date_k[k] > oggi and quote[k] > 0 then
      numero := numero + 1;
      righe := righe || jsonb_build_object('numero', numero, 'importo', quote[k], 'scade_il', date_k[k]);
    end if;
  end loop;
  if numero < 2 then return jsonb_build_object('possibile', false, 'motivo', 'Con le lezioni che restano rimarrebbe una sola rata: si paga in un''unica soluzione'); end if;
  return jsonb_build_object('possibile', true, 'corso', p.prezzo, 'maggiorazione', pct, 'totale', totale, 'tessera', coalesce(p.tessera, 0),
    'oggi', oggi_tot + coalesce(p.tessera, 0), 'rate', righe);
end $$;
revoke execute on function piano_rate_proposta_calc(uuid, metodo_pag) from public, anon, authenticated;

-- =============================================================== 10. COMPENSI: PREMIO DI LUCA E FORFAIT DI ROBERTO
-- Le voci automatiche si aggiungono a quelle inserite a mano (senza id: non si tolgono, si cambiano dalla scheda dell'allenatore).
-- Premio sugli incassi: % su tutte le rate incassate nel mese (corsi, Pak 11, rinnovi), da settembre a luglio.
create or replace function compensi_del_mese(mese date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id(); dal date := date_trunc('month', mese)::date; al date := (date_trunc('month', mese) + interval '1 month')::date;
        incassi numeric;
begin
  if r is null or r not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  select coalesce(sum(t.importo), 0) into incassi from rate t
  where t.stato = 'pagata' and (t.pagata_il at time zone 'Europe/Rome')::date >= dal and (t.pagata_il at time zone 'Europe/Rome')::date < al;
  return coalesce((select jsonb_agg(y.j || jsonb_build_object('voci', y.voci || y.auto, 'importo_voci', y.importo_voci + coalesce((select sum((a ->> 'importo')::numeric) from jsonb_array_elements(y.auto) a), 0)) order by y.nome)
  from (select x.*, coalesce((select jsonb_agg(v) from (
          select jsonb_build_object('id', null, 'automatica', true, 'giorno', al - 1, 'importo', round(incassi * x.pct / 100, 2),
                 'descrizione', format('Premio %s%% sugli incassi del mese (%s euro)', replace(rtrim(rtrim(x.pct::text, '0'), '.'), '.', ','), replace(to_char(incassi, 'FM999999990.00'), '.', ','))) as v
          where x.pct is not null and x.pct > 0 and extract(month from dal) <> 8
          union all
          select jsonb_build_object('id', null, 'automatica', true, 'giorno', al - 1, 'importo', x.forfait * x.giorni_singoli,
                 'descrizione', format('Forfait %s euro per %s %s con un solo allenamento', replace(to_char(x.forfait, 'FM9990.00'), '.', ','), x.giorni_singoli, case when x.giorni_singoli = 1 then 'giornata' else 'giornate' end))
          where x.forfait is not null and x.forfait > 0 and x.giorni_singoli > 0) z), '[]'::jsonb) as auto
    from (
    select c.nome, c.premio_incassi_pct as pct, c.forfait_giorno_singolo as forfait,
      (select count(*) from (select l.giorno from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al
                             and coalesce(l.coach_effettivo_id, g.coach_id) = c.id group by l.giorno having count(*) = 1) s) as giorni_singoli,
      coalesce((select sum(v.importo) from voci_compenso v where v.coach_id = c.id and v.giorno >= dal and v.giorno < al), 0) as importo_voci,
      coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'giorno', v.giorno, 'importo', v.importo, 'descrizione', v.descrizione) order by v.giorno)
                from voci_compenso v where v.coach_id = c.id and v.giorno >= dal and v.giorno < al), '[]'::jsonb) as voci,
      jsonb_build_object('coach_id', c.id, 'nome', c.nome,
      'compenso_ora', (select cc.a_lezione from compensi_coach cc where cc.coach_id = c.id and cc.valido_dal <= least(al - 1, (now() at time zone 'Europe/Rome')::date) order by cc.valido_dal desc limit 1),
      'lezioni', (select count(*) from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id),
      'sostituzioni', (select count(*) from lezioni l where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and l.coach_effettivo_id = c.id),
      'senza_compenso', (select count(*) from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id
                         and not exists (select 1 from compensi_coach cc where cc.coach_id = c.id and cc.valido_dal <= l.giorno)),
      'importo_lezioni', coalesce((select sum((select cc.a_lezione from compensi_coach cc where cc.coach_id = c.id and cc.valido_dal <= l.giorno order by cc.valido_dal desc limit 1))
                          from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id), 0)) as j
    from coach c where c.attivo and (r = 'admin' or c.id = me)) x) y), '[]'::jsonb);
end $$;
revoke execute on function compensi_del_mese(date) from public, anon;
grant execute on function compensi_del_mese(date) to authenticated;

-- =============================================================== CONTROLLO
select 'allenatori' as cosa, string_agg(nome || coalesce(' ' || cognome, '') || case when email is null then ' (senza email)' else '' end, ', ' order by nome) as dettaglio from coach where attivo
union all select 'compensi', string_agg(c.nome || ' ' || cc.a_lezione, ', ' order by c.nome) from compensi_coach cc join coach c on c.id = cc.coach_id where cc.valido_dal = date '2026-09-01'
union all select 'gruppo U01', (select count(*)::text || ' iscritti' from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id where g.codice = 'U01')
union all select 'senza livello', (select count(*)::text from iscritti where livello is null)
union all select 'Pak 11 con ingressi aggiornati', (select count(*)::text from abbonamenti where ingressi_contati_al = date '2026-12-02')
union all select 'ancora da verificare', (select count(*)::text from abbonamenti where da_verificare is not null);
