-- 91: testi di email e notifiche senza articolo prima di Mutina Beach Academy (come chiesto da Lorena il 12/12/2026).
-- Dopo il 90. Si puo' rilanciare. Cambiano solo le parole, non cosa fanno le funzioni.

create or replace function email_prova() returns text
language plpgsql security definer set search_path = public as $$
declare posta text := nullif(lower(trim(auth.jwt() ->> 'email')), '');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if posta is null then raise exception 'Non trovo la tua email'; end if;
  perform accoda_email(posta, null, 'Prova: le email dell''app funzionano',
    E'Questa è un''email di prova mandata dall''app MBA.\nSe la leggi, il collegamento con Brevo funziona.', 'prova', true);
  return posta;
end $$;

create or replace function email_su_proposte() returns trigger
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype; r record; saluto text;
begin
  if not email_attive() then return null; end if;
  select * into i from iscritti where id = new.iscritto_id;
  saluto := 'Ciao ' || i.nome || E',\n';
  if new.prova_lezione_id is not null and new.prova_lezione_id is distinct from old.prova_lezione_id and new.stato = 'prova_fissata' then
    select l.giorno, nome_gruppo(g.id) as codice, to_char(g.inizia, 'HH24:MI') as ora, ca.nome as campo, s.nome as sede, co.nome as coach, co.email as coach_email into r
    from lezioni l join gruppi g on g.id = l.gruppo_id left join campi ca on ca.id = g.campo_id join sedi s on s.id = g.sede_id left join coach co on co.id = g.coach_id where l.id = new.prova_lezione_id;
    perform accoda_email(i.email, i.nome, 'La tua prova gratuita: ' || data_it(r.giorno) || ' alle ' || r.ora,
      saluto || format(E'la tua prova gratuita è fissata per %s alle %s, %s.%s\nPer la prova non paghi nulla. Se non puoi venire, scrivi alla segreteria.',
        data_it(r.giorno), r.ora, concat_ws(', ', r.campo, r.sede), case when r.coach is not null then E'\nTi aspetta ' || r.coach || '.' else '' end), 'prova_fissata');
    perform accoda_email(r.coach_email, r.coach, 'Una persona in prova nel ' || r.codice || ' di ' || data_it(r.giorno),
      format(E'Ciao %s,\n%s alle %s nel %s viene in prova %s %s.%s\nLa trovi nell''elenco della lezione con l''etichetta "Prova gratuita".', r.coach, data_it(r.giorno), r.ora, r.codice, i.nome, i.cognome,
        case when new.esperienza is not null then E'\nHa scritto: ' || new.esperienza || '.' else '' end), 'prova_coach');
  end if;
  if old.stato = 'prova_fissata' and new.stato = 'prova_richiesta' and new.prova_lezione_id is null then
    perform accoda_email(i.email, i.nome, 'La tua prova va spostata', saluto || E'la lezione della tua prova gratuita non si farà. Ti fissiamo un altro giorno e ti avvisiamo qui.', 'prova_da_rifissare');
  end if;
  if new.inviata_il is not null and new.inviata_il is distinct from old.inviata_il and new.stato = 'proposta_inviata' then
    perform accoda_email(i.email, i.nome, 'La tua proposta di corso è pronta',
      saluto || format(E'abbiamo scelto il corso giusto per te: %s.\nSono %s lezioni, da %s. Totale: %s €%s.\nApri l''app per vedere i dettagli e confermare il posto.',
        (select string_agg((array['lunedì','martedì','mercoledì','giovedì','venerdì','sabato','domenica'])[g.giorno] || ' alle ' || to_char(g.inizia, 'HH24:MI'), ' e ' order by g.giorno) from gruppi g where g.id in (new.gruppo_id, new.gruppo2_id)),
        new.lezioni_rimaste, data_it(new.dal), trim(to_char(new.prezzo + coalesce(new.tessera, 0), 'FM999990')), case when coalesce(new.tessera, 0) > 0 then ', tessera compresa' else '' end), 'proposta');
  end if;
  if new.stato = 'acquistata' and old.stato is distinct from 'acquistata' then
    perform accoda_email(i.email, i.nome, 'Iscrizione confermata con Mutina Beach Academy',
      saluto || format(E'abbiamo registrato il tuo pagamento: sei dei nostri.\nIl tuo corso parte %s. Nell''app trovi i tuoi allenamenti, i recuperi e il certificato medico da caricare.', data_it(new.dal)), 'iscrizione');
  end if;
  return null;
end $$;

create or replace function dai_premio(iscritto uuid, tipo_dato tipo_credito, importo_dato numeric default null, descrizione_data text default null, scadenza date default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype; nuovo uuid; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select * into i from iscritti where id = iscritto;
  if i.id is null then raise exception 'Persona non trovata'; end if;
  if tipo_dato is null or tipo_dato = 'recupero' then raise exception 'Scegli il premio'; end if;
  if tipo_dato = 'buono_euro' and coalesce(importo_dato, 0) <= 0 then raise exception 'Scrivi di quanti euro e'' il buono'; end if;
  insert into crediti (iscritto_id, tipo, importo, descrizione, scade_il)
  values (iscritto, tipo_dato, case when tipo_dato = 'buono_euro' then importo_dato end, nullif(trim(coalesce(descrizione_data, '')), ''), coalesce(scadenza, fine_stagione(oggi))) returning id into nuovo;
  begin
    if i.email is not null then
      perform accoda_email(i.email, i.nome, 'Hai un premio: ' || nome_premio(tipo_dato, importo_dato),
        format('Ciao %s, Mutina Beach Academy ti ha dato un premio: %s%s. Lo trovi nell''app, in Club alla voce "I tuoi premi".', i.nome, nome_premio(tipo_dato, importo_dato),
          case when nullif(trim(coalesce(descrizione_data, '')), '') is null then '' else ' (' || trim(descrizione_data) || ')' end), 'premio', false);
    end if;
  exception when undefined_function then null;   -- le email (file 20) non sono ancora installate
  end;
  return nuovo;
end $$;

create or replace function push_prova() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  select count(*) into n from push_iscrizioni where utente = auth.uid();
  if n = 0 then raise exception 'Su questo accesso non ci sono telefoni con le notifiche attive'; end if;
  insert into push_coda (utente, titolo, testo) values (auth.uid(), 'Prova riuscita', 'Le notifiche dell''app MBA arrivano su questo telefono.');
  return n;
end $$;

create or replace function dai_gratuita_a_nuovo(nome_dato text, cognome_dato text, email_data text, cellulare_dato text, sede text, livello_dato livello,
  descrizione_data text default null, scadenza date default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare e text := lower(trim(coalesce(email_data, ''))); i iscritti%rowtype; nuova boolean := false; cred uuid; oggi date := (now() at time zone 'Europe/Rome')::date;
        perche text := nullif(trim(coalesce(descrizione_data, '')), '');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if nullif(trim(coalesce(nome_dato, '')), '') is null or nullif(trim(coalesce(cognome_dato, '')), '') is null then raise exception 'Scrivi nome e cognome'; end if;
  if e !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Scrivi un''email valida: serve per entrare nell''app'; end if;
  if sede is null or not exists (select 1 from sedi where id = sede) then raise exception 'Scegli la sede'; end if;
  if livello_dato is null then raise exception 'Scegli il livello: serve per proporre le lezioni giuste'; end if;
  select * into i from iscritti where lower(email) = e order by utente_id is null, id limit 1;
  if i.id is null then
    insert into iscritti (nome, cognome, email, cellulare, sede_id, livello)
    values (initcap(trim(nome_dato)), initcap(trim(cognome_dato)), e, nullif(trim(coalesce(cellulare_dato, '')), ''), sede, livello_dato)
    returning * into i;
    nuova := true;
    -- se ha gia' fatto l'accesso con questa email, la scheda si collega subito
    update iscritti set utente_id = a.id from auth.users a where iscritti.id = i.id and lower(a.email) = e and not exists (select 1 from iscritti x where x.utente_id = a.id);
  else
    if i.livello is null then update iscritti set livello = livello_dato where id = i.id; end if;
  end if;
  insert into crediti (iscritto_id, tipo, descrizione, scade_il)
  values (i.id, 'lezione_gratuita', perche, coalesce(scadenza, fine_stagione(oggi))) returning id into cred;
  begin
    perform accoda_email(e, i.nome, 'Hai una lezione gratuita con Mutina Beach Academy',
      format(E'Ciao %s,\n\nMutina Beach Academy ti regala una lezione di beach volley gratuita%s.\n\n'
        || E'Come sceglierla:\n1. Apri https://app.mutinabeachacademy.it dal telefono.\n2. Scrivi questa email (%s): ti arriva un codice per entrare, senza password.\n'
        || E'3. Trovi la tua lezione gratuita: scegli il giorno che preferisci tra quelli con posto. Ti arriva subito un''email di conferma.\n\n'
        || E'Puoi usarla entro il %s. Se preferisci, rispondi a questa email o scrivi alla segreteria su WhatsApp e la prenotiamo noi.\n\nA presto in campo!\nMutina Beach Academy',
        i.nome, case when perche is null then '' else ' (' || perche || ')' end, e, to_char(coalesce(scadenza, fine_stagione(oggi)), 'DD/MM/YYYY')),
      'lezione_gratuita', true);
  exception when undefined_function then null;
  end;
  return jsonb_build_object('iscritto_id', i.id, 'credito_id', cred, 'nuova_scheda', nuova, 'nome', i.nome, 'cognome', i.cognome);
end $$;
