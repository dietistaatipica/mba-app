-- App MBA - Gruppi e orari modificabili, giorni di chiusura, taglia e Club Series nel profilo (dopo i file 1-18). Si puo' rieseguire.

-- Quando una lezione futura non si fara' piu' (il gruppo cambia giorno o chiude, o si aggiunge una chiusura), si toglie cio' che era
-- prenotato li': recuperi, ingressi Pak 11 e prove. I recuperi e gli ingressi tornano alle persone; le prove tornano "da fissare".
-- Restituisce i nomi di chi va avvisato. Le lezioni gia' annullate dalla scuola restano, con i loro recuperi.
create or replace function sgombera_lezioni(quali uuid[]) returns text[]
language plpgsql security definer set search_path = public as $$
declare nomi text[];
begin
  if quali is null or cardinality(quali) = 0 then return '{}'; end if;
  select coalesce(array_agg(i.cognome || ' ' || i.nome || ' (' || case when p.prova then 'prova' when p.ingresso then 'Pak 11' else 'recupero' end || ')' order by i.cognome, i.nome), '{}')
    into nomi
  from presenze p join lezioni l on l.id = p.lezione_id join iscritti i on i.id = p.iscritto_id
  where l.id = any (quali) and l.stato = 'prevista' and p.stato = 'prenotato' and (p.recupero or p.prova or p.ingresso);
  update proposte pr set stato = case when pr.stato = 'prova_fissata' and pr.chiusa_il is null then 'prova_richiesta'::stato_proposta else pr.stato end, prova_lezione_id = null
  from lezioni l where l.id = pr.prova_lezione_id and l.id = any (quali) and l.stato = 'prevista';
  delete from lezioni l where l.id = any (quali) and l.stato = 'prevista';
  return nomi;
end $$;
revoke execute on function sgombera_lezioni(uuid[]) from public, anon, authenticated;

-- Crea un gruppo o ne cambia i dati. Non blocca sugli incroci (campo o allenatore gia' occupati): li segnala in "avvisi".
create or replace function salva_gruppo(gruppo uuid, codice_nuovo text, sede text, campo_nome text, giorno_nuovo int, inizia_nuova time, finisce_nuova time,
  formula_nuova formula, livello_nuovo livello, posti_nuovi int, allenatore uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare prima gruppi%rowtype; campo uuid; chi uuid := gruppo; sigla text := upper(nullif(trim(codice_nuovo), '')); avvisi text[] := '{}'; tolte text[] := '{}'; x record; dentro int;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile modifica i gruppi'; end if;
  if sigla is null then raise exception 'Scrivi il codice del gruppo (es. G51)'; end if;
  if not exists (select 1 from sedi where id = sede) then raise exception 'Scegli la sede'; end if;
  if giorno_nuovo is null or giorno_nuovo not between 1 and 7 then raise exception 'Scegli il giorno'; end if;
  if inizia_nuova is null or finisce_nuova is null or finisce_nuova <= inizia_nuova then raise exception 'L''orario di fine deve essere dopo quello di inizio'; end if;
  if formula_nuova is null or livello_nuovo is null then raise exception 'Scegli formula e livello'; end if;
  if posti_nuovi is null or posti_nuovi not between 1 and 30 then raise exception 'I posti vanno da 1 a 30'; end if;
  if exists (select 1 from gruppi g where upper(g.codice) = sigla and g.id is distinct from gruppo) then raise exception 'Il codice % e'' gia'' di un altro gruppo (anche chiuso)', sigla; end if;
  if nullif(trim(campo_nome), '') is not null then
    select c.id into campo from campi c where c.sede_id = sede and c.nome = trim(campo_nome);
    if campo is null then raise exception 'Quel campo non esiste in questa sede'; end if;
  end if;
  if allenatore is not null and not exists (select 1 from coach c where c.id = allenatore and c.attivo) then raise exception 'Allenatore non trovato'; end if;
  if gruppo is null then
    insert into gruppi (codice, sede_id, campo_id, coach_id, giorno, inizia, finisce, formula, livello, posti)
    values (sigla, sede, campo, allenatore, giorno_nuovo, inizia_nuova, finisce_nuova, formula_nuova, livello_nuovo, posti_nuovi) returning id into chi;
  else
    select * into prima from gruppi where id = gruppo;
    if prima.id is null then raise exception 'Gruppo non trovato'; end if;
    if prima.giorno <> giorno_nuovo then
      tolte := sgombera_lezioni(array(select l.id from lezioni l where l.gruppo_id = gruppo and inizio_lezione(l.giorno, prima.inizia) > now()));
    end if;
    update gruppi set codice = sigla, sede_id = sede, campo_id = campo, coach_id = allenatore, giorno = giorno_nuovo, inizia = inizia_nuova, finisce = finisce_nuova,
      formula = formula_nuova, livello = livello_nuovo, posti = posti_nuovi where id = gruppo;
  end if;
  for x in select g.codice from gruppi g where g.attivo and g.id <> chi and campo is not null and g.campo_id = campo and g.giorno = giorno_nuovo and g.inizia < finisce_nuova and g.finisce > inizia_nuova loop
    avvisi := avvisi || format('Alla stessa ora sullo stesso campo c''e'' gia'' il %s.', x.codice);
  end loop;
  for x in select g.codice from gruppi g where g.attivo and g.id <> chi and allenatore is not null and g.coach_id = allenatore and g.giorno = giorno_nuovo and g.inizia < finisce_nuova and g.finisce > inizia_nuova loop
    avvisi := avvisi || format('Alla stessa ora l''allenatore ha gia'' il %s.', x.codice);
  end loop;
  select count(*) into dentro from gruppi_iscritti gi where gi.gruppo_id = chi and not gi.bozza;
  if dentro > posti_formula(formula_nuova, posti_nuovi::smallint) then avvisi := avvisi || format('Gli iscritti sono %s, piu'' dei posti (%s).', dentro, posti_formula(formula_nuova, posti_nuovi::smallint)); end if;
  if posti_nuovi > posti_formula(formula_nuova, posti_nuovi::smallint) then avvisi := avvisi || format('Per la formula %s i posti contano fino a %s.', formula_nuova, posti_formula(formula_nuova, posti_nuovi::smallint)); end if;
  if prima.id is not null and prima.giorno <> giorno_nuovo and dentro > 0 then avvisi := avvisi || format('Hai cambiato giorno: avvisa i %s iscritti del gruppo.', dentro); end if;
  return jsonb_build_object('id', chi, 'avvisi', to_jsonb(avvisi), 'tolte', to_jsonb(tolte));
end $$;
revoke execute on function salva_gruppo(uuid, text, text, text, int, time, time, formula, livello, int, uuid) from public, anon;
grant execute on function salva_gruppo(uuid, text, text, text, int, time, time, formula, livello, int, uuid) to authenticated;

-- Chiude un gruppo (non lo cancella: resta lo storico). Si puo' chiudere solo quando non ha piu' iscritti.
create or replace function chiudi_gruppo(gruppo uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g gruppi%rowtype; tolte text[];
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile chiude i gruppi'; end if;
  select * into g from gruppi where id = gruppo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo) then raise exception 'Il gruppo ha ancora iscritti: spostali in un altro gruppo dalla loro scheda, poi chiudilo'; end if;
  tolte := sgombera_lezioni(array(select l.id from lezioni l where l.gruppo_id = gruppo and inizio_lezione(l.giorno, g.inizia) > now()));
  update gruppi set attivo = false where id = gruppo;
  return jsonb_build_object('tolte', to_jsonb(tolte));
end $$;
revoke execute on function chiudi_gruppo(uuid) from public, anon;
grant execute on function chiudi_gruppo(uuid) to authenticated;

create or replace function riapri_gruppo(gruppo uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile riapre i gruppi'; end if;
  update gruppi set attivo = true where id = gruppo;
  if not found then raise exception 'Gruppo non trovato'; end if;
end $$;
revoke execute on function riapri_gruppo(uuid) from public, anon;
grant execute on function riapri_gruppo(uuid) to authenticated;

-- Giorni di chiusura (uno o un periodo). Le lezioni di quei giorni spariscono dal calendario di tutti.
create or replace function aggiungi_chiusura(dal_giorno date, al_giorno date, motivo_dato text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; fine date := coalesce(al_giorno, dal_giorno); tolte text[];
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile cambia il calendario'; end if;
  if dal_giorno is null or dal_giorno < oggi then raise exception 'Scegli un giorno da oggi in poi'; end if;
  if fine < dal_giorno or fine - dal_giorno > 60 then raise exception 'Controlla le date: al massimo 60 giorni per volta'; end if;
  insert into chiusure (giorno, motivo) select d::date, coalesce(nullif(trim(motivo_dato), ''), 'Chiusura') from generate_series(dal_giorno, fine, interval '1 day') d
  on conflict (giorno) do update set motivo = excluded.motivo;
  tolte := sgombera_lezioni(array(select l.id from lezioni l where l.giorno between dal_giorno and fine));
  return jsonb_build_object('giorni', fine - dal_giorno + 1, 'tolte', to_jsonb(tolte));
end $$;
revoke execute on function aggiungi_chiusura(date, date, text) from public, anon;
grant execute on function aggiungi_chiusura(date, date, text) to authenticated;

create or replace function togli_chiusura(giorno_dato date) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile cambia il calendario'; end if;
  if giorno_dato < (now() at time zone 'Europe/Rome')::date then raise exception 'I giorni passati non si toccano'; end if;
  delete from chiusure where giorno = giorno_dato;
end $$;
revoke execute on function togli_chiusura(date) from public, anon;
grant execute on function togli_chiusura(date) to authenticated;

-- Il riepilogo dei gruppi ora dice anche il link WhatsApp (se c'e').
create or replace view gruppi_riepilogo with (security_invoker = true) as
select g.id, g.codice, g.sede_id, g.giorno, g.inizia, g.finisce, g.formula, g.livello, g.posti, g.coach_id, ca.nome as campo,
       (select count(*) from gruppi_iscritti gi where gi.gruppo_id = g.id and not gi.bozza) as iscritti
from gruppi g left join campi ca on ca.id = g.campo_id where g.attivo;
grant select on gruppi_riepilogo to authenticated;

-- ------------------------------------------------------------------ PROFILO: taglia e Club Series
create or replace function salva_profilo(taglia_nuova text, club boolean) returns void
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); t text := nullif(upper(trim(coalesce(taglia_nuova, ''))), '');
begin
  if io is null then raise exception 'Nessuna scheda collegata a questo accesso'; end if;
  if t is not null and t not in ('XS', 'S', 'M', 'L', 'XL', 'XXL') then raise exception 'Taglia non valida'; end if;
  update iscritti set taglia = t, club_series = club where id = io;
end $$;
revoke execute on function salva_profilo(text, boolean) from public, anon;
grant execute on function salva_profilo(text, boolean) to authenticated;

-- Per il responsabile: taglie e adesioni alle Club Series di tutti gli iscritti attivi.
create or replace function taglie_e_club() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('nome', i.nome, 'cognome', i.cognome, 'sede_id', i.sede_id, 'livello', i.livello, 'taglia', i.taglia, 'club_series', i.club_series) order by i.cognome, i.nome)
    from iscritti i where i.attivo), '[]'::jsonb);
end $$;
revoke execute on function taglie_e_club() from public, anon;
grant execute on function taglie_e_club() to authenticated;

-- La scheda di una persona ora mostra anche taglia, Club Series, tessera e data di nascita.
create or replace function scheda_iscritto(iscritto uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile apre le schede'; end if;
  return (select jsonb_build_object('id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'email', i.email, 'cellulare', i.cellulare, 'sede_id', i.sede_id,
    'livello', i.livello, 'taglia', i.taglia, 'club_series', i.club_series, 'tessera_scade_il', i.tessera_scade_il, 'nato_il', i.nato_il, 'attivo', i.attivo, 'nota', i.nota, 'entrato_in_app', i.utente_id is not null,
    'gruppi', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'codice', g.codice, 'giorno', g.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'formula', g.formula, 'livello', g.livello, 'sede_id', g.sede_id) order by g.giorno, g.inizia)
                        from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id where gi.iscritto_id = i.id), '[]'::jsonb),
    'abbonamenti', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'prodotto_id', a.prodotto_id, 'sede_id', a.sede_id, 'dal', a.dal, 'al', a.al, 'prezzo', a.prezzo, 'metodo', a.metodo,
                             'sospeso', a.sospeso, 'da_verificare', a.da_verificare) order by a.dal desc) from abbonamenti a where a.iscritto_id = i.id), '[]'::jsonb),
    'certificati', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'tipo', c.tipo, 'scade_il', c.scade_il, 'scade_dichiarata', c.scade_dichiarata, 'ha_file', c.file_path is not null,
                             'verificato', c.verificato_il is not null, 'rifiutato', c.rifiutato_il is not null, 'nota', c.nota_responsabile, 'caricato_il', c.caricato_il) order by c.caricato_il desc)
                             from certificati c where c.iscritto_id = i.id), '[]'::jsonb))
    from iscritti i where i.id = iscritto);
end $$;
revoke execute on function scheda_iscritto(uuid) from public, anon;
grant execute on function scheda_iscritto(uuid) to authenticated;
