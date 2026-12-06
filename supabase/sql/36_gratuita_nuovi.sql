-- 36 - Lezione gratuita anche a chi non e' ancora nell'app, con email che lo avvisa.
-- 1) Il responsabile scrive nome, email, sede e livello: l'app crea la scheda (senza abbonamento), le da' la lezione gratuita
--    e le manda un'email con le istruzioni per entrare e scegliere la lezione.
-- 2) Quando la lezione gratuita viene prenotata (dal responsabile o dalla persona) parte un'email con giorno, ora e posto.
-- Queste due email partono anche se le email automatiche sono spente: la persona deve saperlo.
-- Si puo' rilanciare senza danni.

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
    perform accoda_email(e, i.nome, 'Hai una lezione gratuita alla Mutina Beach Academy',
      format(E'Ciao %s,\n\nla Mutina Beach Academy ti regala una lezione di beach volley gratuita%s.\n\n'
        || E'Come sceglierla:\n1. Apri https://app.mutinabeachacademy.it dal telefono.\n2. Scrivi questa email (%s): ti arriva un codice per entrare, senza password.\n'
        || E'3. Trovi la tua lezione gratuita: scegli il giorno che preferisci tra quelli con posto. Ti arriva subito un''email di conferma.\n\n'
        || E'Puoi usarla entro il %s. Se preferisci, rispondi a questa email o scrivi alla segreteria su WhatsApp e la prenotiamo noi.\n\nA presto in campo!\nMutina Beach Academy',
        i.nome, case when perche is null then '' else ' (' || perche || ')' end, e, to_char(coalesce(scadenza, fine_stagione(oggi)), 'DD/MM/YYYY')),
      'lezione_gratuita', true);
  exception when undefined_function then null;
  end;
  return jsonb_build_object('iscritto_id', i.id, 'credito_id', cred, 'nuova_scheda', nuova, 'nome', i.nome, 'cognome', i.cognome);
end $$;
revoke execute on function dai_gratuita_a_nuovo(text, text, text, text, text, livello, text, date) from public, anon;
grant execute on function dai_gratuita_a_nuovo(text, text, text, text, text, livello, text, date) to authenticated;

-- Prenotazione della lezione gratuita: come prima, piu' l'email di conferma con giorno, ora e posto.
create or replace function gratuita_metti(credito uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare c crediti%rowtype; g gruppi%rowtype; lez uuid; blocco text; oggi date := (now() at time zone 'Europe/Rome')::date; i iscritti%rowtype;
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
  select * into i from iscritti where id = c.iscritto_id;
  begin
    perform accoda_email(i.email, i.nome, 'La tua lezione gratuita: ' || to_char(giorno_lezione, 'DD/MM') || ' alle ' || to_char(g.inizia, 'HH24:MI'),
      format(E'Ciao %s,\n\nla tua lezione gratuita è prenotata:\n%s, dalle %s alle %s\n%s%s%s\n\n'
        || E'Se non puoi più venire, avvisa la segreteria su WhatsApp così liberiamo il posto.\n\n'
        || E'La trovi anche nell''app: https://app.mutinabeachacademy.it\n\nA presto in campo!\nMutina Beach Academy',
        i.nome,
        (array['Lunedì','Martedì','Mercoledì','Giovedì','Venerdì','Sabato','Domenica'])[extract(isodow from giorno_lezione)::int] || ' ' || to_char(giorno_lezione, 'DD/MM/YYYY'),
        to_char(g.inizia, 'HH24:MI'), to_char(g.finisce, 'HH24:MI'),
        case g.sede_id when 'modena' then 'Mutina Beach, via Cassiani 163, Modena' when 'mantova' then 'Sede di Mantova' else g.sede_id end,
        coalesce(' · ' || (select ca.nome from campi ca where ca.id = g.campo_id), ''),
        coalesce(E'\nAllenatore: ' || (select co.nome from coach co where co.id = g.coach_id), '')),
      'lezione_gratuita', true);
  exception when undefined_function then null;
  end;
exception when unique_violation then raise exception 'C''e'' gia'' una prenotazione in questa lezione';
end $$;
revoke execute on function gratuita_metti(uuid, uuid, date) from public, anon, authenticated;

-- La persona vede le sue lezioni gratuite gia' prenotate (anche se e' nuova e non ha abbonamento).
create or replace function mie_gratuite_prenotate() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('giorno', l.giorno, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
      'codice', g.codice, 'sede_id', g.sede_id, 'campo', (select ca.nome from campi ca where ca.id = g.campo_id), 'coach', (select co.nome from coach co where co.id = g.coach_id))
      order by l.giorno), '[]'::jsonb)
  from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id join crediti c on c.id = p.credito_id
  where p.iscritto_id = mio_iscritto_id() and c.tipo = 'lezione_gratuita' and l.giorno >= (now() at time zone 'Europe/Rome')::date and l.stato <> 'annullata'
$$;
revoke execute on function mie_gratuite_prenotate() from public, anon;
grant execute on function mie_gratuite_prenotate() to authenticated;
