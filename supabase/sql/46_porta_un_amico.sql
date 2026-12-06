-- 46: PORTA UN AMICO. Dopo il 45. Si puo' rilanciare.
-- Ogni iscritto ha il suo codice amico. L'amico (nuovo) lo scrive nell'app, oppure lo segna il responsabile.
-- Quando l'amico compra il suo primo corso (abbonamento o Pak 11, in app o in sede):
--   chi l'ha portato riceve 1 lezione gratuita, e l'amico riceve 1 lezione extra in omaggio.
-- Un premio per ogni amico che compra. Le lezioni si usano come le altre lezioni gratuite (valgono fino a fine stagione).

alter table iscritti add column if not exists invitato_da uuid references iscritti(id) on delete set null;
alter table iscritti add column if not exists invitato_il timestamptz;
alter table iscritti add column if not exists premio_amico_il timestamptz;

-- Il mio codice: si crea la prima volta che serve (es. SARA-4821).
create or replace function mio_codice_amico() returns jsonb
language plpgsql security definer set search_path = public as $$
declare io iscritti%rowtype; k text; tentativi int := 0;
begin
  select * into io from iscritti where id = mio_iscritto_id();
  if io.id is null then return null; end if;
  if io.codice_amico is null then
    loop
      tentativi := tentativi + 1;
      k := upper(left(regexp_replace(translate(io.nome, 'àèéìòùÀÈÉÌÒÙ', 'aeeiouAEEIOU'), '[^A-Za-z]', '', 'g'), 8)) || '-' || lpad((floor(random() * 10000))::int::text, 4, '0');
      exit when not exists (select 1 from iscritti where codice_amico = k) and not exists (select 1 from codici where codice = k) or tentativi > 20;
    end loop;
    update iscritti set codice_amico = k where id = io.id;
    io.codice_amico := k;
  end if;
  return jsonb_build_object('codice', io.codice_amico,
    'portati', (select count(*) from iscritti a where a.invitato_da = io.id),
    'premiati', (select count(*) from iscritti a where a.invitato_da = io.id and a.premio_amico_il is not null),
    'in_attesa', coalesce((select jsonb_agg(a.nome order by a.invitato_il) from iscritti a where a.invitato_da = io.id and a.premio_amico_il is null), '[]'::jsonb));
end $$;
revoke execute on function mio_codice_amico() from public, anon;
grant execute on function mio_codice_amico() to authenticated;

-- Il lavoro comune: collega l'amico a chi l'ha portato.
create or replace function collega_amico(amico uuid, codice_dato text, da_chi text) returns text
language plpgsql security definer set search_path = public as $$
declare a iscritti%rowtype; p iscritti%rowtype; pulito text := upper(regexp_replace(coalesce(codice_dato, ''), '\s', '', 'g'));
begin
  select * into a from iscritti where id = amico;
  if a.id is null then raise exception 'Scheda non trovata'; end if;
  if pulito = '' then raise exception 'Scrivi il codice dell''amico'; end if;
  select * into p from iscritti where codice_amico = pulito;
  if p.id is null then raise exception 'Codice amico non trovato: controlla di averlo scritto giusto'; end if;
  if p.id = a.id then raise exception 'Questo e'' il tuo codice: e'' da dare a un amico'; end if;
  if a.invitato_da is not null then raise exception 'Il codice di un amico e'' gia'' stato inserito'; end if;
  if exists (select 1 from abbonamenti ab join prodotti pr on pr.id = ab.prodotto_id where ab.iscritto_id = a.id and pr.tipo in ('abbonamento', 'pak11')) then
    raise exception 'Il codice amico vale solo per chi non ha ancora fatto un corso con noi';
  end if;
  update iscritti set invitato_da = p.id, invitato_il = now() where id = a.id;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Porta un amico',
    format('%s %s e'' stato portato da %s %s (codice %s, %s). Il premio arriva quando compra il corso.', a.cognome, a.nome, p.cognome, p.nome, pulito, da_chi));
  return p.nome;
end $$;
revoke execute on function collega_amico(uuid, text, text) from public, anon, authenticated;

-- L'amico scrive il codice nell'app.
create or replace function usa_codice_amico(codice_dato text) returns text
language plpgsql security definer set search_path = public as $$
begin
  if mio_iscritto_id() is null then raise exception 'Non trovo la tua scheda'; end if;
  return collega_amico(mio_iscritto_id(), codice_dato, 'inserito dall''amico');
end $$;
revoke execute on function usa_codice_amico(text) from public, anon;
grant execute on function usa_codice_amico(text) to authenticated;

-- Il responsabile lo segna per lui.
create or replace function segna_amico(amico uuid, codice_dato text) returns text
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return collega_amico(amico, codice_dato, 'segnato dal responsabile');
end $$;
revoke execute on function segna_amico(uuid, text) from public, anon;
grant execute on function segna_amico(uuid, text) to authenticated;

-- Il premio: al primo corso comprato dall'amico.
create or replace function premio_porta_un_amico() returns trigger
language plpgsql security definer set search_path = public as $$
declare a iscritti%rowtype; p iscritti%rowtype; fine date := fine_stagione((now() at time zone 'Europe/Rome')::date);
begin
  select * into a from iscritti where id = new.iscritto_id;
  if a.invitato_da is null or a.premio_amico_il is not null then return new; end if;
  if not exists (select 1 from prodotti pr where pr.id = new.prodotto_id and pr.tipo in ('abbonamento', 'pak11')) then return new; end if;
  select * into p from iscritti where id = a.invitato_da;
  update iscritti set premio_amico_il = now() where id = a.id;
  insert into crediti (iscritto_id, tipo, descrizione, scade_il, codice)
  values (a.id, 'lezione_gratuita', 'Porta un amico: lezione extra in omaggio', fine, p.codice_amico);
  if p.id is not null then
    insert into crediti (iscritto_id, tipo, descrizione, scade_il, codice)
    values (p.id, 'lezione_gratuita', format('Porta un amico: %s si e'' iscritto', a.nome), fine, p.codice_amico);
    if p.utente_id is not null then
      insert into notifiche (per_utente, titolo, testo) values (p.utente_id, 'Hai una lezione in omaggio',
        format('%s si e'' iscritto con il tuo codice amico: hai 1 lezione gratuita. La trovi nella tua area, alla voce "Codici e premi".', a.nome));
    end if;
  end if;
  if a.utente_id is not null then
    insert into notifiche (per_utente, titolo, testo) values (a.utente_id, 'Benvenuto: una lezione extra in omaggio',
      'Sei arrivato con il codice di un amico: hai 1 lezione extra gratuita. La trovi nella tua area, alla voce "Codici e premi".');
  end if;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Porta un amico: premi dati',
    format('%s %s ha comprato il corso: 1 lezione gratuita a lui e 1 a %s.', a.cognome, a.nome, coalesce(p.cognome || ' ' || p.nome, 'chi l''ha portato')));
  return new;
end $$;
drop trigger if exists porta_un_amico on abbonamenti;
create trigger porta_un_amico after insert on abbonamenti for each row execute function premio_porta_un_amico();

-- Per l'elenco dei nuovi del responsabile: chi l'ha portato.
create or replace function amici_portati() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when ruolo_corrente() = 'admin' then coalesce((select jsonb_object_agg(a.id, jsonb_build_object('da', p.nome || ' ' || p.cognome, 'premiato', a.premio_amico_il is not null))
    from iscritti a join iscritti p on p.id = a.invitato_da), '{}'::jsonb) else '{}'::jsonb end
$$;
revoke execute on function amici_portati() from public, anon;
grant execute on function amici_portati() to authenticated;
