-- App MBA - Rate per chi si iscrive a stagione iniziata e lezione gratuita prenotabile dall'iscritto (dopo i file 1-25). Si puo' rieseguire.

-- ====================================================================================================
-- RATE PER I NUOVI ISCRITTI. Si rateizza solo il corso (la tessera si paga subito con la prima rata).
-- Scadenze: una rata ogni 30 giorni da oggi; se il corso finisce prima, le rate si avvicinano, e l'ultima cade almeno 14 giorni prima della fine.
create or replace function piano_rate_proposta_calc(proposta uuid, come metodo_pag) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare p proposte%rowtype; pr prodotti%rowtype; soglia numeric; pct numeric; totale numeric; oggi date := (now() at time zone 'Europe/Rome')::date; n int; passo int; righe jsonb;
begin
  select * into p from proposte where id = proposta;
  if p.id is null or p.prezzo is null or p.prodotto_id is null then return jsonb_build_object('possibile', false, 'motivo', 'Non c''è ancora una proposta'); end if;
  select * into pr from prodotti where id = p.prodotto_id;
  n := coalesce(pr.rate, 1);
  if n < 2 or pr.ripartizione_rate is null then return jsonb_build_object('possibile', false, 'motivo', 'Per questo corso non sono previste rate'); end if;
  select valore into soglia from impostazioni where chiave = 'soglia_solo_unica';
  if p.prezzo < coalesce(soglia, 200) then return jsonb_build_object('possibile', false, 'motivo', format('Sotto i %s euro si paga in un''unica soluzione', coalesce(soglia, 200)::int)); end if;
  if p.al is null then return jsonb_build_object('possibile', false, 'motivo', 'Manca la data di fine del corso'); end if;
  passo := least(30, ((p.al - 14) - oggi) / (n - 1));
  if passo < 14 then return jsonb_build_object('possibile', false, 'motivo', 'Il corso finisce troppo presto per dividerlo in rate'); end if;
  select valore into pct from impostazioni where chiave = case when come = 'sepa' then 'maggiorazione_rate_sepa' else 'maggiorazione_rate_carta' end;
  pct := coalesce(pct, 6);
  totale := round(p.prezzo * (1 + pct / 100), 2);
  select jsonb_agg(jsonb_build_object('numero', k, 'importo', round(totale * pr.ripartizione_rate[k] / 100, 2), 'scade_il', case when k = 1 then null else oggi + passo * (k - 1) end) order by k) into righe from generate_series(1, n) k;
  return jsonb_build_object('possibile', true, 'corso', p.prezzo, 'maggiorazione', pct, 'totale', totale, 'tessera', coalesce(p.tessera, 0),
    'oggi', (righe -> 0 ->> 'importo')::numeric + coalesce(p.tessera, 0), 'rate', righe);
end $$;
revoke execute on function piano_rate_proposta_calc(uuid, metodo_pag) from public, anon, authenticated;

create or replace function piano_rate_proposta(proposta uuid, come metodo_pag default 'carta') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not (ruolo_corrente() = 'admin' or exists (select 1 from proposte p where p.id = proposta and p.iscritto_id = mio_iscritto_id())) then raise exception 'Proposta non trovata'; end if;
  return piano_rate_proposta_calc(proposta, come);
end $$;
revoke execute on function piano_rate_proposta(uuid, metodo_pag) from public, anon;
grant execute on function piano_rate_proposta(uuid, metodo_pag) to authenticated;

-- Dopo l'acquisto: trasforma l'abbonamento in "a rate" (prima rata gia' pagata, le altre con le scadenze). Funzione interna.
create or replace function proposta_metti_a_rate(proposta uuid, piano jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare abb uuid; x jsonb;
begin
  select abbonamento_id into abb from proposte where id = proposta;
  if abb is null or not coalesce((piano ->> 'possibile')::boolean, false) then return; end if;
  update abbonamenti set a_rate = true, prezzo = (piano ->> 'totale')::numeric where id = abb;
  update rate set importo = (piano -> 'rate' -> 0 ->> 'importo')::numeric where abbonamento_id = abb and numero = 1;
  for x in select * from jsonb_array_elements(piano -> 'rate') loop
    if (x ->> 'numero')::int > 1 then
      insert into rate (abbonamento_id, numero, importo, scade_il, stato) values (abb, (x ->> 'numero')::smallint, (x ->> 'importo')::numeric, (x ->> 'scade_il')::date, 'da_pagare') on conflict (abbonamento_id, numero) do nothing;
    end if;
  end loop;
end $$;
revoke execute on function proposta_metti_a_rate(uuid, jsonb) from public, anon, authenticated;

-- Il responsabile registra un'iscrizione pagata in sede a rate: incassa prima rata e tessera.
create or replace function conferma_acquisto_rate(proposta uuid, come metodo_pag) returns uuid
language plpgsql security definer set search_path = public as $$
declare piano jsonb; nuovo uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if come is null or come in ('sepa', 'carta') then raise exception 'Carta e addebito sul conto si pagano dall''app, non in sede'; end if;
  if exists (select 1 from proposte where id = proposta and stato = 'acquistata') then raise exception 'Questa iscrizione e'' gia'' registrata'; end if;
  piano := piano_rate_proposta_calc(proposta, come);
  if not coalesce((piano ->> 'possibile')::boolean, false) then raise exception '%', coalesce(piano ->> 'motivo', 'Rate non previste'); end if;
  nuovo := registra_acquisto(proposta, come, null);
  perform proposta_metti_a_rate(proposta, piano);
  return nuovo;
end $$;
revoke execute on function conferma_acquisto_rate(uuid, metodo_pag) from public, anon;
grant execute on function conferma_acquisto_rate(uuid, metodo_pag) to authenticated;

-- L'iscrizione a rate pagata dall'app (prima rata + tessera). La chiama solo il server.
create or replace function acquisto_online_rate(proposta uuid, come metodo_pag, riferimento text, pagato numeric) returns text
language plpgsql security definer set search_path = public as $$
declare p proposte%rowtype; i iscritti%rowtype; piano jsonb;
begin
  select * into p from proposte where id = proposta;
  if p.id is null then return 'proposta non trovata'; end if;
  if p.stato = 'acquistata' then return 'gia'' registrata'; end if;
  select * into i from iscritti where id = p.iscritto_id;
  piano := piano_rate_proposta_calc(proposta, come);
  perform registra_acquisto(proposta, come, riferimento);
  if coalesce((piano ->> 'possibile')::boolean, false) then perform proposta_metti_a_rate(proposta, piano); end if;
  if not coalesce((piano ->> 'possibile')::boolean, false) or pagato is distinct from (piano ->> 'oggi')::numeric then
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Pagamento da controllare',
      format('%s %s ha pagato %s euro dall''app come prima rata, ma il conto ora darebbe %s: la proposta e'' cambiata mentre pagava.', i.cognome, i.nome, pagato, coalesce(piano ->> 'oggi', 'niente rate')));
  end if;
  return 'registrata';
end $$;
revoke execute on function acquisto_online_rate(uuid, metodo_pag, text, numeric) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then grant execute on function acquisto_online_rate(uuid, metodo_pag, text, numeric) to service_role; end if; end $$;

-- ====================================================================================================
-- LEZIONE GRATUITA PRENOTABILE DALL'ISCRITTO. Se la prenotazione viene tolta (dall'iscritto o perche' la lezione salta), il premio torna disponibile.
alter table presenze add column if not exists credito_id uuid references crediti(id) on delete set null;

create or replace function premio_torna() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.credito_id is not null and old.stato = 'prenotato' then update crediti set usato_il = null, riferimento = null where id = old.credito_id; end if;
  return old;
end $$;
revoke execute on function premio_torna() from public, anon, authenticated;
drop trigger if exists presenza_gratuita_tolta on presenze;
create trigger presenza_gratuita_tolta after delete on presenze for each row execute function premio_torna();

-- Mette la persona in lezione e segna usato il premio. Funzione interna: la usano il responsabile e l'iscritto.
create or replace function gratuita_metti(credito uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare c crediti%rowtype; g gruppi%rowtype; lez uuid; blocco text; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  select * into c from crediti where id = credito for update;
  if c.id is null or c.tipo <> 'lezione_gratuita' then raise exception 'Lezione gratuita non trovata'; end if;
  if c.usato_il is not null then raise exception 'Questa lezione gratuita e'' gia'' stata usata'; end if;
  if c.scade_il is not null and c.scade_il < oggi then raise exception 'Questa lezione gratuita e'' scaduta'; end if;
  perform pg_advisory_xact_lock(hashtext(gruppo::text || giorno_lezione::text));
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = c.iscritto_id and nel_gruppo_il(gi, giorno_lezione)) then raise exception 'In questo gruppo c''e'' gia'''; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  if posti_formula(g.formula, g.posti) - occupati(gruppo, giorno_lezione) <= 0 then raise exception 'Non c''e'' piu'' posto in questa lezione'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'annullata') then raise exception 'Questa lezione e'' stata annullata'; end if;
  insert into presenze (lezione_id, iscritto_id, stato, recupero, credito_id) values (lez, c.iscritto_id, 'prenotato', true, credito);
  update crediti set usato_il = now(), riferimento = format('Lezione %s del %s', g.codice, to_char(giorno_lezione, 'DD/MM/YYYY')) where id = credito;
exception when unique_violation then raise exception 'C''e'' gia'' una prenotazione in questa lezione';
end $$;
revoke execute on function gratuita_metti(uuid, uuid, date) from public, anon, authenticated;

create or replace function prenota_gratuita_per(credito uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  perform gratuita_metti(credito, gruppo, giorno_lezione);
end $$;
revoke execute on function prenota_gratuita_per(uuid, uuid, date) from public, anon;
grant execute on function prenota_gratuita_per(uuid, uuid, date) to authenticated;

-- Le lezioni dei prossimi 14 giorni dove l'iscritto puo' usare la lezione gratuita: gruppi del suo livello, con posto.
create or replace function dove_gratuita() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io iscritti%rowtype; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  select * into io from iscritti where id = mio_iscritto_id();
  if io.id is null then return jsonb_build_object('lezioni', '[]'::jsonb, 'motivo', 'Non trovo la tua scheda iscritto'); end if;
  if io.livello is null then return jsonb_build_object('lezioni', '[]'::jsonb, 'motivo', 'Non hai ancora un livello: per scegliere la lezione scrivi alla segreteria'); end if;
  return jsonb_build_object('lezioni', coalesce((select jsonb_agg(x.j order by x.giorno, x.inizia) from (
    select d::date as giorno, g.inizia, jsonb_build_object('gruppo_id', g.id, 'codice', g.codice, 'giorno', d::date, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'), 'sede_id', g.sede_id,
        'campo', (select ca.nome from campi ca where ca.id = g.campo_id), 'coach', (select co.nome from coach co where co.id = g.coach_id), 'liberi', posti_formula(g.formula, g.posti) - occupati(g.id, d::date)) as j
    from gruppi g cross join generate_series(oggi, oggi + 14, interval '1 day') d
    where g.attivo and g.livello = io.livello and extract(isodow from d)::int = g.giorno and inizio_lezione(d::date, g.inizia) > now()
      and not exists (select 1 from chiusure c where c.giorno = d::date) and exists (select 1 from blocchi b where d::date between b.inizia_il and b.finisce_il)
      and not exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = g.id and gi.iscritto_id = io.id)
      and not exists (select 1 from lezioni l where l.gruppo_id = g.id and l.giorno = d::date and l.stato = 'annullata')
      and not exists (select 1 from presenze p join lezioni l on l.id = p.lezione_id where l.gruppo_id = g.id and l.giorno = d::date and p.iscritto_id = io.id)
      and posti_formula(g.formula, g.posti) - occupati(g.id, d::date) > 0) x), '[]'::jsonb), 'motivo', null);
end $$;
revoke execute on function dove_gratuita() from public, anon;
grant execute on function dove_gratuita() to authenticated;

create or replace function prenota_gratuita(credito uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype;
begin
  select * into io from iscritti where id = mio_iscritto_id();
  if io.id is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  if not exists (select 1 from crediti c where c.id = credito and c.iscritto_id = io.id) then raise exception 'Lezione gratuita non trovata'; end if;
  if not exists (select 1 from gruppi g where g.id = gruppo and g.livello = io.livello) then raise exception 'Puoi usarla solo nei gruppi del tuo livello: per un altro gruppo scrivi alla segreteria'; end if;
  if giorno_lezione > (now() at time zone 'Europe/Rome')::date + 14 then raise exception 'Puoi prenotare fino a 14 giorni prima'; end if;
  perform gratuita_metti(credito, gruppo, giorno_lezione);
end $$;
revoke execute on function prenota_gratuita(uuid, uuid, date) from public, anon;
grant execute on function prenota_gratuita(uuid, uuid, date) to authenticated;
