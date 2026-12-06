-- App MBA - 61. Aiuto a Davis: "Cose da fare" con scadenze, "Oggi tocca a te" e riepilogo del mattino,
-- solleciti automatici delle rate, ruolo segreteria, assenze degli allenatori con sostituti, domande frequenti,
-- storico lezioni da APPpalestre per la stima dei compensi. Dopo i file 1-60. Si puo' rieseguire.

-- =========== 1. CHI SONO: segreteria e collaboratori
alter table utenti add column if not exists segreteria boolean not null default false;   -- responsabile "limitato": niente compensi

create or replace function e_segreteria() returns boolean
language sql stable security definer set search_path = public as $$ select coalesce((select segreteria from utenti where id = auth.uid()), false) $$;

create or replace function mia_email() returns text
language sql stable security definer set search_path = public, auth as $$ select lower(email) from auth.users where id = auth.uid() $$;

create table if not exists collaboratori (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  email text,
  cosa_fa text,                                  -- "Allenatore", "Social", "Tornei, eventi e community"...
  coach_id uuid unique references coach(id) on delete set null,
  attivo boolean not null default true,
  creato_il timestamptz not null default now()
);
alter table collaboratori enable row level security;   -- solo dalle funzioni qui sotto

-- gli allenatori ci sono gia'; in piu' Lorena (social) e Virginia (tornei, eventi, community: l'email la mette Davis)
insert into collaboratori (nome, email, cosa_fa, coach_id)
select case when c.cognome is null or lower(c.cognome) = lower(c.nome) then c.nome else c.nome || ' ' || c.cognome end, lower(c.email), 'Allenatore', c.id from coach c where c.attivo
on conflict (coach_id) do update set email = coalesce(collaboratori.email, excluded.email);
insert into collaboratori (nome, email, cosa_fa)
select 'Lorena Nania', null, 'Social' where not exists (select 1 from collaboratori where lower(nome) like 'lorena%');  -- l'email si inserisce dalla sezione Squadra
insert into collaboratori (nome, email, cosa_fa)
select 'Virginia', null, 'Tornei, eventi e community' where not exists (select 1 from collaboratori where nome ilike 'virginia%');

create or replace function mio_collaboratore_id() returns uuid
language sql stable security definer set search_path = public as $$
  select id from collaboratori where attivo and ((coach_id is not null and coach_id = mio_coach_id()) or (email is not null and lower(email) = mia_email()))
  order by (coach_id = mio_coach_id()) desc nulls last limit 1
$$;

-- elenco della squadra (per assegnare i compiti): responsabile e allenatori
create or replace function squadra() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Area riservata alla squadra'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'nome', c.nome, 'email', case when ruolo_corrente() = 'admin' then c.email end, 'cosa_fa', c.cosa_fa,
      'allenatore', c.coach_id is not null, 'attivo', c.attivo, 'io', c.id = mio_collaboratore_id(),
      'in_app', exists (select 1 from auth.users u where lower(u.email) = lower(c.email)) or (c.coach_id is not null and exists (select 1 from coach k where k.id = c.coach_id and k.utente_id is not null)),
      'segreteria', exists (select 1 from auth.users u join utenti t on t.id = u.id where lower(u.email) = lower(c.email) and t.segreteria))
      order by c.attivo desc, (c.coach_id is null), c.nome) from collaboratori c where c.attivo or ruolo_corrente() = 'admin'), '[]'::jsonb);
end $$;

create or replace function collaboratore_salva(id_dato uuid, nome_dato text, email_data text, cosa_fa_dato text, attivo_dato boolean default true) returns uuid
language plpgsql security definer set search_path = public as $$
declare pulita text := nullif(lower(trim(coalesce(email_data, ''))), ''); nuovo uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if nullif(trim(coalesce(nome_dato, '')), '') is null then raise exception 'Scrivi il nome'; end if;
  if pulita is not null and pulita !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Email non valida'; end if;
  if id_dato is null then
    insert into collaboratori (nome, email, cosa_fa, attivo) values (trim(nome_dato), pulita, nullif(trim(coalesce(cosa_fa_dato, '')), ''), coalesce(attivo_dato, true)) returning id into nuovo;
    return nuovo;
  end if;
  update collaboratori set nome = trim(nome_dato), email = pulita, cosa_fa = nullif(trim(coalesce(cosa_fa_dato, '')), ''), attivo = coalesce(attivo_dato, true) where id = id_dato;
  if not found then raise exception 'Collaboratore non trovato'; end if;
  return id_dato;
end $$;

-- Ruolo segreteria: vede e fa tutto come il responsabile, tranne i compensi e la gestione della squadra.
create or replace function imposta_segreteria(email_data text, attiva boolean) returns void
language plpgsql security definer set search_path = public, auth as $$
declare u uuid; c uuid;
begin
  if ruolo_corrente() is distinct from 'admin' or e_segreteria() then raise exception 'Solo il responsabile'; end if;
  select id into u from auth.users where lower(email) = lower(trim(email_data));
  if u is null then raise exception 'Questa persona deve prima entrare una volta nell''app con questa email'; end if;
  if u = auth.uid() then raise exception 'Non puoi cambiare il tuo ruolo'; end if;
  insert into utenti (id) values (u) on conflict (id) do nothing;
  if attiva then
    if (select ruolo from utenti where id = u) = 'admin' and not (select segreteria from utenti where id = u) then raise exception 'È già responsabile: non serve'; end if;
    update utenti set ruolo = 'admin', segreteria = true where id = u;
  else
    select id into c from coach where utente_id = u;
    update utenti set segreteria = false, ruolo = case when c is not null then 'coach'::ruolo else 'iscritto'::ruolo end where id = u and segreteria;
  end if;
end $$;

-- chi riceve ogni mattina il riepilogo "Oggi tocca a te" (Davis ce l'ha di partenza)
create table if not exists riepilogo_mattino (utente_id uuid primary key references utenti(id) on delete cascade);
alter table riepilogo_mattino enable row level security;
insert into riepilogo_mattino (utente_id) select t.id from utenti t join auth.users u on u.id = t.id
where t.ruolo = 'admin' and lower(u.email) = 'mutinabeachacademy@gmail.com' on conflict do nothing;

create or replace function mia_squadra() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('segreteria', e_segreteria(), 'collaboratore_id', mio_collaboratore_id(), 'coach_id', mio_coach_id(),
    'riepilogo', exists (select 1 from riepilogo_mattino r where r.utente_id = auth.uid()))
$$;

-- =========== 2. COSE DA FARE
create table if not exists compiti (
  id uuid primary key default gen_random_uuid(),
  titolo text not null,
  nota text,
  scade_il date,
  assegnato_a uuid references collaboratori(id) on delete set null,   -- vuoto = di tutta la squadra
  privato boolean not null default false,                             -- lo vede solo chi lo ha scritto
  ripeti text not null default 'no' check (ripeti in ('no', 'giornaliero', 'settimanale', 'mensile')),
  origine_id uuid references compiti(id) on delete set null,          -- il compito "di prima" se si ripete
  chiave text unique,                                                 -- per i compiti creati dall'app (es. rata da chiamare)
  creato_da uuid references utenti(id) on delete set null,
  creato_il timestamptz not null default now(),
  fatto_il timestamptz,
  fatto_da uuid references utenti(id) on delete set null
);
alter table compiti add column if not exists coinvolti uuid[] not null default '{}';   -- altre persone sullo stesso compito
alter table compiti add column if not exists etichetta text;                          -- Tornei, Club Series, Social...
create index if not exists compiti_aperti on compiti (scade_il) where fatto_il is null;
alter table compiti enable row level security;   -- solo dalle funzioni qui sotto

create or replace function compito_visibile(c compiti) returns boolean
language sql stable security definer set search_path = public as $$
  select case when c.privato then c.creato_da = auth.uid()
              when ruolo_corrente() = 'admin' then true
              else c.creato_da = auth.uid() or (c.assegnato_a is not null and c.assegnato_a = mio_collaboratore_id()) or mio_collaboratore_id() = any(c.coinvolti) end
$$;

create or replace function compiti_lista() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; me uuid := mio_collaboratore_id();
begin
  if auth.uid() is null or (ruolo_corrente() is distinct from 'admin' and ruolo_corrente() is distinct from 'coach' and me is null) then raise exception 'Area riservata alla squadra'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'titolo', c.titolo, 'nota', c.nota, 'scade_il', c.scade_il, 'assegnato_a', c.assegnato_a,
      'assegnato_nome', k.nome, 'privato', c.privato, 'ripeti', c.ripeti, 'fatto_il', c.fatto_il, 'creato_il', c.creato_il,
      'mio', c.assegnato_a = me or me = any(c.coinvolti) or (c.assegnato_a is null and c.creato_da = auth.uid()), 'scritto_da_me', c.creato_da = auth.uid(),
      'coinvolti', c.coinvolti, 'coinvolti_nomi', (select coalesce(jsonb_agg(x.nome order by x.nome), '[]'::jsonb) from collaboratori x where x.id = any(c.coinvolti)),
      'etichetta', c.etichetta, 'in_ritardo', c.fatto_il is null and c.scade_il < oggi, 'automatico', c.chiave is not null and c.chiave not like 'trello:%', 'da_trello', c.chiave like 'trello:%')
      order by (c.fatto_il is not null), c.scade_il nulls last, c.creato_il)
    from compiti c left join collaboratori k on k.id = c.assegnato_a
    where compito_visibile(c) and (c.fatto_il is null or c.fatto_il > now() - interval '14 days')), '[]'::jsonb);
end $$;

create or replace function compito_salva(dati jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare me uuid := mio_collaboratore_id(); adm boolean := ruolo_corrente() = 'admin'; c compiti%rowtype; nuovo uuid;
  tit text := nullif(trim(coalesce(dati->>'titolo', '')), ''); a uuid := nullif(dati->>'assegnato_a', '')::uuid;
  priv boolean := coalesce((dati->>'privato')::boolean, false); rip text := coalesce(nullif(dati->>'ripeti', ''), 'no');
  scad date := nullif(dati->>'scade_il', '')::date; k collaboratori%rowtype; chi text;
  coin uuid[] := coalesce((select array_agg(distinct x::uuid) from jsonb_array_elements_text(coalesce(dati->'coinvolti', '[]'::jsonb)) x where x <> ''), '{}');
  et text := nullif(trim(coalesce(dati->>'etichetta', '')), ''); prima uuid[] := '{}';
begin
  if auth.uid() is null or (not adm and ruolo_corrente() is distinct from 'coach' and me is null) then raise exception 'Area riservata alla squadra'; end if;
  if tit is null then raise exception 'Scrivi cosa c''è da fare'; end if;
  if rip <> 'no' and scad is null then raise exception 'Per ripetere un compito serve una scadenza'; end if;
  if priv then a := me; coin := '{}'; end if;                 -- le cose personali restano a chi le scrive
  if a is null and array_length(coin, 1) > 0 then a := coin[1]; end if;
  coin := array_remove(coin, a);
  if not adm and (a is distinct from me or array_length(coin, 1) > 0) then raise exception 'Puoi segnare solo cose da fare per te'; end if;
  if exists (select 1 from unnest(coin) x where not exists (select 1 from collaboratori where id = x)) then raise exception 'Persona non trovata'; end if;
  if a is not null and not exists (select 1 from collaboratori where id = a) then raise exception 'Persona non trovata'; end if;
  if nullif(dati->>'id', '') is not null then
    select * into c from compiti where id = (dati->>'id')::uuid;
    if c.id is null or not compito_visibile(c) or not (adm or c.creato_da = auth.uid()) then raise exception 'Compito non trovato'; end if;
    prima := c.coinvolti || coalesce(c.assegnato_a, '00000000-0000-0000-0000-000000000000'::uuid);
    update compiti set titolo = left(tit, 200), nota = nullif(trim(coalesce(dati->>'nota', '')), ''), scade_il = scad, assegnato_a = a, coinvolti = coin, etichetta = et, privato = priv, ripeti = rip where id = c.id;
    nuovo := c.id;
  else
    insert into compiti (titolo, nota, scade_il, assegnato_a, coinvolti, etichetta, privato, ripeti, creato_da)
    values (left(tit, 200), nullif(trim(coalesce(dati->>'nota', '')), ''), scad, a, coin, et, priv, rip, auth.uid()) returning id into nuovo;
  end if;
  -- chi riceve un compito nuovo (non suo) lo sa subito
  chi := coalesce((select nome from collaboratori where id = me), 'Il responsabile');
  for k in select * from collaboratori where (id = a or id = any(coin)) and id is distinct from me and not (id = any(prima)) loop
    perform accoda_email(k.email, split_part(k.nome, ' ', 1), 'Nuova cosa da fare: ' || left(tit, 80),
      format(E'Ciao %s,\n%s ti ha affidato una cosa da fare:\n\n%s%s%s\n\nLa trovi nell''app, alla voce "Cose da fare": quando l''hai fatta, toccala per spuntarla.',
        split_part(k.nome, ' ', 1), chi, tit, case when scad is not null then E'\nEntro ' || data_it(scad) else '' end,
        case when nullif(trim(coalesce(dati->>'nota', '')), '') is not null then E'\n' || trim(dati->>'nota') else '' end), 'compito_nuovo');
  end loop;
  return nuovo;
end $$;

create or replace function compito_fatto(compito uuid, fatto boolean default true) returns void
language plpgsql security definer set search_path = public as $$
declare c compiti%rowtype; me uuid := mio_collaboratore_id(); oggi date := (now() at time zone 'Europe/Rome')::date; prossima date;
begin
  select * into c from compiti where id = compito for update;
  if c.id is null or not compito_visibile(c) then raise exception 'Compito non trovato'; end if;
  if not (ruolo_corrente() = 'admin' or c.creato_da = auth.uid() or c.assegnato_a = me or me = any(c.coinvolti)) then raise exception 'Lo può spuntare solo chi lo deve fare'; end if;
  if fatto then
    if c.fatto_il is not null then return; end if;
    update compiti set fatto_il = now(), fatto_da = auth.uid() where id = c.id;
    if c.ripeti <> 'no' and not exists (select 1 from compiti where origine_id = c.id) then
      prossima := c.scade_il;
      loop
        prossima := (prossima + case c.ripeti when 'giornaliero' then interval '1 day' when 'settimanale' then interval '7 days' else interval '1 month' end)::date;
        exit when prossima > oggi;
      end loop;
      insert into compiti (titolo, nota, scade_il, assegnato_a, coinvolti, etichetta, privato, ripeti, origine_id, creato_da)
      values (c.titolo, c.nota, prossima, c.assegnato_a, c.coinvolti, c.etichetta, c.privato, c.ripeti, c.id, c.creato_da);
    end if;
  else
    update compiti set fatto_il = null, fatto_da = null where id = c.id;
    delete from compiti where origine_id = c.id and fatto_il is null;
  end if;
end $$;

create or replace function compito_elimina(compito uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c compiti%rowtype;
begin
  select * into c from compiti where id = compito;
  if c.id is null or not compito_visibile(c) or not (ruolo_corrente() = 'admin' or c.creato_da = auth.uid()) then raise exception 'Compito non trovato'; end if;
  update compiti set origine_id = null where origine_id = c.id;
  delete from compiti where id = c.id;
end $$;

-- =========== 3. OGGI TOCCA A TE: tutto quello che aspetta il responsabile, in un posto solo
create or replace function oggi_dati(per_utente uuid) returns jsonb
language plpgsql stable security definer set search_path = public, auth as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; voci jsonb := '[]'::jsonb; n int; x numeric; elenco text;
  me uuid; em text := (select lower(email) from auth.users where id = per_utente);
  segr boolean := coalesce((select segreteria from utenti where id = per_utente), false);
  aggiungi_voce text;
begin
  select k.id into me from collaboratori k where k.attivo and ((k.coach_id is not null and k.coach_id = (select id from coach where utente_id = per_utente)) or lower(k.email) = em) limit 1;

  -- compiti miei: scaduti o in scadenza oggi
  select count(*), string_agg(c.titolo || case when c.scade_il < oggi then ' (dal ' || to_char(c.scade_il, 'DD/MM') || ')' else '' end, ' · ' order by c.scade_il) into n, elenco
  from compiti c where c.fatto_il is null and c.scade_il <= oggi and (c.assegnato_a = me or me = any(c.coinvolti) or (c.assegnato_a is null and c.creato_da = per_utente)) and (not c.privato or c.creato_da = per_utente);
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'compiti_miei', 'titolo', case when n = 1 then '1 cosa da fare oggi' else n || ' cose da fare oggi' end, 'testo', elenco, 'quanti', n, 'sezione', 'oggi', 'urgente', true); end if;
  -- compiti della squadra in ritardo
  select count(*), string_agg(coalesce(k.nome, 'squadra') || ': ' || c.titolo, ' · ' order by c.scade_il) into n, elenco
  from compiti c left join collaboratori k on k.id = c.assegnato_a where c.fatto_il is null and c.scade_il < oggi and not c.privato and c.assegnato_a is distinct from me and not (me = any(c.coinvolti)) and c.assegnato_a is not null;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'compiti_squadra', 'titolo', case when n = 1 then '1 compito della squadra in ritardo' else n || ' compiti della squadra in ritardo' end, 'testo', elenco, 'quanti', n, 'sezione', 'oggi', 'urgente', false); end if;

  -- prove da valutare, proposte "ne parliamo", richieste di prova da fissare
  select count(*) into n from proposte p where stato_proposta_ora(p) = 'in_valutazione';
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'prove', 'titolo', case when n = 1 then '1 prova da valutare' else n || ' prove da valutare' end, 'testo', 'Livello, gruppo e proposta da mandare.', 'quanti', n, 'sezione', 'nuovi', 'urgente', true); end if;
  select count(*) into n from proposte p where p.stato = 'ne_parliamo';
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'ne_parliamo', 'titolo', case when n = 1 then '1 persona vuole parlarne' else n || ' persone vogliono parlarne' end, 'testo', 'Hanno toccato "Ne parliamo" sulla proposta: aspettano una chiamata o un messaggio.', 'quanti', n, 'sezione', 'nuovi', 'urgente', true); end if;
  select count(*) into n from proposte p where p.stato = 'prova_richiesta';
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'prove_richieste', 'titolo', case when n = 1 then '1 prova da fissare' else n || ' prove da fissare' end, 'testo', 'Hanno chiesto la lezione di prova.', 'quanti', n, 'sezione', 'nuovi', 'urgente', true); end if;

  -- tessere FIPAV e certificati da controllare
  select count(*) into n from richieste_fipav where stato = 'in_attesa';
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'fipav', 'titolo', case when n = 1 then '1 richiesta FIPAV' else n || ' richieste FIPAV' end, 'testo', 'Pagamento o ricevuta da controllare.', 'quanti', n, 'sezione', 'fipav', 'urgente', false); end if;
  select count(*) into n from certificati c where c.file_path is not null and c.verificato_il is null and c.rifiutato_il is null;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'certificati_da_vedere', 'titolo', case when n = 1 then '1 certificato da controllare' else n || ' certificati da controllare' end, 'testo', 'Caricati dagli iscritti: leggi la scadenza e conferma.', 'quanti', n, 'sezione', 'iscritti', 'urgente', false); end if;

  -- sostituzioni ancora senza nessuno nei prossimi 3 giorni
  select count(*), string_agg(nome_gruppo(l.gruppo_id) || ' ' || to_char(l.giorno, 'DD/MM'), ' · ') into n, elenco
  from sostituzioni s join lezioni l on l.id = s.lezione_id where s.stato = 'richiesta' and l.giorno between oggi and oggi + 3;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'sostituzioni', 'titolo', case when n = 1 then '1 lezione senza allenatore' else n || ' lezioni senza allenatore' end, 'testo', elenco, 'quanti', n, 'sezione', 'avvisi', 'urgente', true); end if;

  -- presenze non segnate negli ultimi 3 giorni
  select count(*), string_agg(case when q.rn <= 5 then q.nome end, ' · ') || case when count(*) > 5 then ' e altre ' || (count(*) - 5) else '' end into n, elenco
  from (select nome_gruppo(g.id) || ' ' || to_char(d.giorno, 'DD/MM') as nome, row_number() over (order by d.giorno desc, g.inizia) as rn
  from gruppi g cross join lateral (select generate_series(oggi - 3, oggi - 1, interval '1 day')::date as giorno) d
  where g.attivo and extract(isodow from d.giorno)::int = g.giorno
    and exists (select 1 from blocchi b where d.giorno between b.inizia_il and b.finisce_il) and not exists (select 1 from chiusure z where z.giorno = d.giorno)
    and exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = g.id and not gi.bozza)
    and not exists (select 1 from lezioni l where l.gruppo_id = g.id and l.giorno = d.giorno and (l.stato in ('svolta', 'annullata')
                    or exists (select 1 from presenze p where p.lezione_id = l.id and p.stato in ('presente', 'assente'))))) q;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'presenze', 'titolo', case when n = 1 then '1 lezione senza presenze' else n || ' lezioni senza presenze' end, 'testo', elenco, 'quanti', n, 'sezione', 'lezioni', 'urgente', false); end if;

  -- soldi: rate scadute da piu' di 15 giorni (non per la segreteria? si': gestisce i pagamenti)
  select count(*), coalesce(sum(r.importo), 0) into n, x from rate r join abbonamenti a on a.id = r.abbonamento_id
  where r.stato <> 'pagata' and r.scade_il < oggi - 15 and r.scade_il >= oggi - 120;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'rate', 'titolo', case when n = 1 then '1 rata scaduta da più di 15 giorni' else n || ' rate scadute da più di 15 giorni' end, 'testo', replace(to_char(x, 'FM999990.00'), '.', ',') || ' euro da incassare. Le email di sollecito partono da sole.', 'quanti', n, 'sezione', 'pagamenti', 'urgente', false); end if;

  -- rinnovi che finiscono entro 14 giorni
  select count(*) into n from rinnovi v join abbonamenti a on a.id = v.abbonamento_attuale where not v.gia_rinnovato and a.al between oggi and oggi + 14;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'rinnovi', 'titolo', case when n = 1 then '1 abbonamento finisce entro 2 settimane' else n || ' abbonamenti finiscono entro 2 settimane' end, 'testo', 'Non ancora rinnovati.', 'quanti', n, 'sezione', 'rinnovi', 'urgente', false); end if;

  -- certificati scaduti di chi si allena
  select count(*) into n from iscritti i
  where exists (select 1 from abbonamenti a where a.iscritto_id = i.id and oggi between a.dal and a.al and not a.sospeso)
    and coalesce((select max(c.scade_il) from certificati c where c.iscritto_id = i.id), oggi - 1) < oggi;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'certificati_scaduti', 'titolo', case when n = 1 then '1 iscritto con certificato scaduto o mancante' else n || ' iscritti con certificato scaduto o mancante' end, 'testo', 'L''app li avvisa da sola; in campo vanno ricordati.', 'quanti', n, 'sezione', 'iscritti', 'urgente', false); end if;

  -- gruppi pieni e quasi vuoti
  select count(*) filter (where q.n >= g.posti), count(*) filter (where q.n <= 3), string_agg(case when q.n <= 3 then nome_gruppo(g.id, true) end, ' · ')
  into n, x, elenco from gruppi g cross join lateral (select count(*)::int as n from gruppi_iscritti gi where gi.gruppo_id = g.id and not gi.bozza) q where g.attivo;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'gruppi_pieni', 'titolo', case when n = 1 then '1 gruppo pieno' else n || ' gruppi pieni' end, 'testo', 'Chi chiede di entrare va messo in un altro gruppo o in lista.', 'quanti', n, 'sezione', 'gruppi', 'urgente', false); end if;
  if x > 0 then voci := voci || jsonb_build_object('tipo', 'gruppi_vuoti', 'titolo', case when x = 1 then '1 gruppo con 3 persone o meno' else x::int || ' gruppi con 3 persone o meno' end, 'testo', elenco, 'quanti', x::int, 'sezione', 'gruppi', 'urgente', false); end if;

  -- avvisi non letti
  select count(*) into n from notifiche where per_ruolo = 'admin' and letta_il is null;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'avvisi', 'titolo', case when n = 1 then '1 avviso da leggere' else n || ' avvisi da leggere' end, 'testo', null, 'quanti', n, 'sezione', 'avvisi', 'urgente', false); end if;

  return jsonb_build_object('oggi', oggi, 'voci', (select coalesce(jsonb_agg(v order by (v->>'urgente')::boolean desc), '[]'::jsonb) from jsonb_array_elements(voci) v));
end $$;
revoke execute on function oggi_dati(uuid) from public, anon, authenticated;

create or replace function oggi_tocca_a_te() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return oggi_dati(auth.uid());
end $$;

create or replace function imposta_riepilogo(attivo boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if attivo then insert into riepilogo_mattino values (auth.uid()) on conflict do nothing; else delete from riepilogo_mattino where utente_id = auth.uid(); end if;
end $$;

-- =========== 4. IL GIRO DEL MATTINO (alle 7:30): cose da fare a ognuno, riepilogo al responsabile, solleciti delle rate
create or replace function giro_del_mattino() returns jsonb
language plpgsql security definer set search_path = public, auth as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; r record; d jsonb; v jsonb; testo text; n_compiti int := 0; n_riep int := 0; n_sol int := 0; n_chiama int := 0;
  davis uuid := (select id from collaboratori where lower(email) = 'mutinabeachacademy@gmail.com' limit 1);
begin
  -- a) a ogni persona della squadra: le sue cose da fare scadute, di oggi e di domani
  for r in select k.id, k.nome, k.email,
             string_agg('• ' || c.titolo || ' – ' || case when c.scade_il < oggi then 'in ritardo, era per ' || data_it(c.scade_il) when c.scade_il = oggi then 'oggi' else 'domani' end
                        || coalesce(E'\n  ' || c.nota, ''), E'\n' order by c.scade_il) as elenco
           from compiti c join collaboratori k on (k.id = c.assegnato_a or k.id = any(c.coinvolti))
           where k.attivo and k.email is not null and c.fatto_il is null and c.scade_il <= oggi + 1 and (not c.privato or c.creato_da = (select u.id from auth.users u where lower(u.email) = lower(k.email)))
           group by k.id, k.nome, k.email loop
    if promemoria_uno('compiti', r.id || ':' || oggi, r.email, split_part(r.nome, ' ', 1), 'Le tue cose da fare',
        format(E'Ciao %s,\necco cosa ti aspetta:\n\n%s\n\nQuando hai fatto, spuntalo nell''app alla voce "Cose da fare".', split_part(r.nome, ' ', 1), r.elenco)) then n_compiti := n_compiti + 1; end if;
  end loop;

  -- b) solleciti delle rate: secondo avviso dopo 7 giorni; dopo 14 giorni diventa una cosa da fare per Davis (telefonata)
  for r in select ra.id, ra.numero, ra.importo, ra.scade_il, (oggi - ra.scade_il) as passati, i.email, i.nome, i.cognome, i.cellulare, (select count(*) from rate t where t.abbonamento_id = a.id) as di
      from rate ra join abbonamenti a on a.id = ra.abbonamento_id join iscritti i on i.id = a.iscritto_id
      where a.a_rate and ra.stato <> 'pagata' and ra.riferimento_pagamento is null and ra.scade_il is not null and (oggi - ra.scade_il) in (7, 14) loop
    if r.passati = 7 then
      if promemoria_uno('rata', r.id || ':-7', r.email, r.nome, format('Secondo avviso: rata %s di %s non pagata', r.numero, r.di),
          format(E'Ciao %s,\nla rata %s di %s del tuo corso (%s euro), scaduta %s, risulta ancora da pagare.\nPuoi pagarla dall''app, alla voce "Le tue rate", oppure in sede. Se hai già pagato, scrivici: sistemiamo noi.',
            r.nome, r.numero, r.di, replace(to_char(r.importo, 'FM999990.00'), '.', ','), data_it(r.scade_il))) then n_sol := n_sol + 1; end if;
    else
      insert into compiti (titolo, nota, scade_il, assegnato_a, chiave)
      values (format('Chiamare %s %s: rata non pagata', r.nome, r.cognome),
              format('Rata %s di %s, %s euro, scaduta %s. Due email di sollecito già partite.%s', r.numero, r.di, replace(to_char(r.importo, 'FM999990.00'), '.', ','), data_it(r.scade_il), coalesce(' Cellulare ' || r.cellulare || '.', '')),
              oggi, davis, 'rata:' || r.id) on conflict (chiave) do nothing;
      if found then n_chiama := n_chiama + 1; end if;
    end if;
  end loop;

  -- c) "Oggi tocca a te" a chi lo vuole (dopo aver creato i compiti automatici)
  for r in select u.id, lower(u.email) as email, coalesce(i.nome, k.nome, 'Davis') as nome
           from riepilogo_mattino m join utenti t on t.id = m.utente_id and t.ruolo = 'admin' join auth.users u on u.id = m.utente_id
           left join iscritti i on i.utente_id = u.id left join coach k on k.utente_id = u.id loop
    d := oggi_dati(r.id); testo := '';
    for v in select * from jsonb_array_elements(d->'voci') loop
      testo := testo || case when (v->>'urgente')::boolean then '❗ ' else '• ' end || (v->>'titolo') || coalesce(E'\n   ' || (v->>'testo'), '') || E'\n';
    end loop;
    if testo <> '' and promemoria_uno('riepilogo', r.id || ':' || oggi, r.email, split_part(r.nome, ' ', 1), 'Oggi tocca a te: ' || jsonb_array_length(d->'voci') || case when jsonb_array_length(d->'voci') = 1 then ' cosa' else ' cose' end,
        format(E'Buongiorno %s,\necco cosa aspetta te oggi:\n\n%s\nApri l''app, sezione "Oggi": da lì arrivi a ogni cosa con un tocco.\nTutto il resto lo sta facendo l''app.', split_part(r.nome, ' ', 1), testo)) then n_riep := n_riep + 1; end if;
  end loop;
  return jsonb_build_object('compiti', n_compiti, 'riepiloghi', n_riep, 'solleciti', n_sol, 'da_chiamare', n_chiama);
end $$;
revoke execute on function giro_del_mattino() from public, anon, authenticated;

do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'mba-mattino';
  perform cron.schedule('mba-mattino', '30 6 * * *', 'select public.giro_del_mattino()');   -- 6:30 UTC = 7:30 d'inverno in Italia
exception when others then raise notice 'Orologio del mattino non attivato (%).', sqlerrm;
end $$;

-- =========== 5. "SARÒ ASSENTE": l'allenatore segna i giorni, l'app chiede ai colleghi chi copre le sue lezioni
create table if not exists assenze_coach (
  id uuid primary key default gen_random_uuid(),
  coach_id uuid not null references coach(id) on delete cascade,
  dal date not null, al date not null check (al >= dal),
  motivo text,
  creata_da uuid references utenti(id) on delete set null,
  creata_il timestamptz not null default now()
);
alter table assenze_coach enable row level security;

-- le richieste di un'assenza partono tutte insieme: una sola email per collega invece di una per lezione
create or replace function email_su_sostituzioni() returns trigger
language plpgsql security definer set search_path = public as $$
declare d record; r record;
begin
  if not email_attive() or current_setting('mba.zitto', true) = '1' then return null; end if;
  select l.giorno, nome_gruppo(g.id) as codice, to_char(g.inizia, 'HH24:MI') as ora, s.nome as sede, c1.nome as chi, c1.email as chi_email, c2.nome as sostituto into d
  from lezioni l join gruppi g on g.id = l.gruppo_id join sedi s on s.id = g.sede_id join coach c1 on c1.id = new.chiesta_da left join coach c2 on c2.id = new.accettata_da where l.id = new.lezione_id;
  if tg_op = 'INSERT' and new.stato = 'richiesta' then
    for r in select c.nome, c.email from coach c where c.attivo and c.email is not null and c.id <> new.chiesta_da loop
      perform accoda_email(r.email, r.nome, d.chi || ' cerca una sostituzione: ' || data_it(d.giorno) || ' alle ' || d.ora,
        format(E'Ciao %s,\n%s non può tenere il %s di %s alle %s (%s).\nSe puoi, apri l''app e tocca "Accetto, la tengo io": il compenso della lezione è tuo.', r.nome, d.chi, d.codice, data_it(d.giorno), d.ora, d.sede), 'sostituzione_chiesta');
    end loop;
  elsif tg_op = 'UPDATE' and new.stato = 'accettata' and old.stato is distinct from 'accettata' then
    perform accoda_email(d.chi_email, d.chi, d.sostituto || ' ti sostituisce ' || data_it(d.giorno),
      format(E'Ciao %s,\n%s tiene al posto tuo il %s di %s alle %s. Sei a posto.', d.chi, d.sostituto, d.codice, data_it(d.giorno), d.ora), 'sostituzione_accettata');
  end if;
  return null;
end $$;

create or replace function segna_assenza(dal_dato date, al_dato date, motivo_dato text default null, allenatore uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c uuid := coalesce(allenatore, mio_coach_id()); g record; d date; lez uuid; blocco text; n int := 0; elenco text := ''; r record; chi text; ass uuid;
begin
  if c is null then raise exception 'Solo un allenatore può segnare un''assenza'; end if;
  if allenatore is not null and allenatore is distinct from mio_coach_id() and ruolo_corrente() is distinct from 'admin' then raise exception 'Puoi segnare solo le tue assenze'; end if;
  if dal_dato is null or al_dato is null or al_dato < dal_dato then raise exception 'Controlla le date'; end if;
  if al_dato - dal_dato > 120 then raise exception 'Al massimo 4 mesi alla volta'; end if;
  if al_dato < (now() at time zone 'Europe/Rome')::date then raise exception 'Le date sono già passate'; end if;
  insert into assenze_coach (coach_id, dal, al, motivo, creata_da) values (c, dal_dato, al_dato, nullif(trim(coalesce(motivo_dato, '')), ''), auth.uid()) returning id into ass;
  select nome into chi from coach where id = c;
  perform set_config('mba.zitto', '1', true);
  for g in select * from gruppi where coach_id = c and attivo loop
    for d in select generate_series(greatest(dal_dato, (now() at time zone 'Europe/Rome')::date), al_dato, interval '1 day')::date loop
      continue when extract(isodow from d)::int <> g.giorno;
      continue when exists (select 1 from chiusure where giorno = d);
      select id into blocco from blocchi b where d between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
      continue when blocco is null;
      continue when inizio_lezione(d, g.inizia) <= now();
      insert into lezioni (gruppo_id, giorno, blocco_id) values (g.id, d, blocco)
      on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
      continue when exists (select 1 from lezioni where id = lez and stato = 'annullata');
      continue when exists (select 1 from sostituzioni where lezione_id = lez and stato in ('richiesta', 'accettata'));
      insert into sostituzioni (lezione_id, chiesta_da) values (lez, c);
      n := n + 1;
      elenco := elenco || E'\n• ' || data_it(d) || ' alle ' || to_char(g.inizia, 'HH24:MI') || ' – ' || nome_gruppo(g.id) || ' (' || (select nome from sedi where id = g.sede_id) || ')';
    end loop;
  end loop;
  perform set_config('mba.zitto', '0', true);
  if n > 0 then
    for r in select k.nome, k.email from coach k where k.attivo and k.email is not null and k.id <> c loop
      perform accoda_email(r.email, r.nome, chi || ' cerca chi lo sostituisce: ' || n || case when n = 1 then ' lezione' else ' lezioni' end,
        format(E'Ciao %s,\n%s non ci sarà dal %s al %s%s. Queste lezioni cercano un allenatore:\n%s\n\nSe puoi tenerne una, apri l''app e tocca "Accetto, la tengo io": il compenso della lezione è tuo.',
          r.nome, chi, data_it(dal_dato), data_it(al_dato), coalesce(' (' || nullif(trim(coalesce(motivo_dato, '')), '') || ')', ''), elenco), 'sostituzione_chiesta');
    end loop;
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Sostituzione: ' || chi || ' assente',
      format('Dal %s al %s: %s %s da coprire. Le richieste sono partite a tutti gli allenatori.', data_it(dal_dato), data_it(al_dato), n, case when n = 1 then 'lezione' else 'lezioni' end));
  end if;
  return jsonb_build_object('id', ass, 'lezioni', n);
end $$;

create or replace function assenze_elenco() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Area riservata alla squadra'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'coach', k.nome, 'mia', a.coach_id = mio_coach_id(), 'dal', a.dal, 'al', a.al, 'motivo', a.motivo,
      'da_coprire', (select count(*) from sostituzioni s join lezioni l on l.id = s.lezione_id where s.chiesta_da = a.coach_id and s.stato = 'richiesta' and l.giorno between a.dal and a.al),
      'coperte', (select count(*) from sostituzioni s join lezioni l on l.id = s.lezione_id where s.chiesta_da = a.coach_id and s.stato = 'accettata' and l.giorno between a.dal and a.al))
      order by a.dal) from assenze_coach a join coach k on k.id = a.coach_id
    where a.al >= (now() at time zone 'Europe/Rome')::date and (ruolo_corrente() = 'admin' or a.coach_id = mio_coach_id())), '[]'::jsonb);
end $$;

create or replace function annulla_assenza(assenza uuid) returns void
language plpgsql security definer set search_path = public as $$
declare a assenze_coach%rowtype;
begin
  select * into a from assenze_coach where id = assenza;
  if a.id is null or not (a.coach_id = mio_coach_id() or ruolo_corrente() = 'admin') then raise exception 'Assenza non trovata'; end if;
  update sostituzioni s set stato = 'annullata' from lezioni l
  where l.id = s.lezione_id and s.chiesta_da = a.coach_id and s.stato = 'richiesta' and l.giorno between a.dal and a.al;
  delete from assenze_coach where id = a.id;
end $$;

-- =========== 6. DOMANDE FREQUENTI: una pagina da mandare a chi chiede (le modifica il responsabile)
insert into testi (chiave, valore) values ('faq', $faq$[
 {"d": "Come prenoto la lezione di prova?", "r": "Dall'app: entra con la tua email e tocca \"Prova gratuita\". Scegli la sede e raccontaci la tua esperienza: ti proponiamo noi il giorno giusto per il tuo livello. La prova è gratuita per chi non è ancora iscritto."},
 {"d": "Non posso venire all'allenamento: cosa faccio?", "r": "Apri l'app e tocca \"Non ci sono\" sulla lezione, prima che inizi. Così la lezione diventa un recupero da usare."},
 {"d": "Come funzionano i recuperi?", "r": "Con l'abbonamento attivo puoi recuperare le lezioni per cui hai avvisato in tempo. Si prenotano dall'app fino a un minuto prima dell'inizio, in un gruppo del tuo livello o di un livello inferiore, anche nell'altra sede. Dipendono dai posti liberi e valgono fino alla fine del quadrimestre."},
 {"d": "Come pago l'abbonamento?", "r": "Dall'app con carta, in un'unica soluzione o a rate, oppure in sede. Le rate e le scadenze le trovi alla voce \"Le tue rate\"."},
 {"d": "Il certificato medico", "r": "Senza certificato valido non puoi allenarti. Caricalo dall'app alla voce \"Certificato medico\" (foto o PDF): lo controlliamo noi e ti avvisiamo prima che scada."},
 {"d": "Chi rientra nei corsi Under?", "r": "I nati dal 1° gennaio 2009 in poi, sia a Modena sia a Mantova."},
 {"d": "Come mi iscrivo ai tornei?", "r": "Nell'app, alla voce Tornei, trovi i tornei della scuola e il calendario FIPAV e AIBVC. Per quelli della scuola l'iscrizione si fa dall'app o dal modulo indicato; per FIPAV e AIBVC sul sito dell'ente."},
 {"d": "Cerco un compagno per i tornei", "r": "Usa \"Cerco socio\" nell'app: scegli genere e livello, e ti avvisiamo quando qualcuno cerca come te."}
]$faq$) on conflict (chiave) do nothing;

create or replace function faq() returns jsonb
language sql stable security definer set search_path = public as $$ select coalesce((select valore::jsonb from testi where chiave = 'faq'), '[]'::jsonb) $$;
grant execute on function faq() to anon, authenticated;

create or replace function imposta_faq(domande jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if jsonb_typeof(domande) <> 'array' then raise exception 'Formato non valido'; end if;
  if exists (select 1 from jsonb_array_elements(domande) x where nullif(trim(coalesce(x->>'d', '')), '') is null or nullif(trim(coalesce(x->>'r', '')), '') is null) then raise exception 'Ogni domanda ha bisogno anche della risposta'; end if;
  insert into testi (chiave, valore) values ('faq', domande::text) on conflict (chiave) do update set valore = excluded.valore;
end $$;

-- =========== 7. STORICO LEZIONI DA APPPALESTRE (giugno-dicembre 2026), per stimare i compensi
create table if not exists lezioni_coach_appalestre (coach_nome text not null, mese date not null, lezioni int not null, primary key (coach_nome, mese));
alter table lezioni_coach_appalestre enable row level security;
insert into lezioni_coach_appalestre (coach_nome, mese, lezioni) values
('Luca Bigarelli','2026-06-01',6),
('Luca Bigarelli','2026-07-01',9),
('Luca Bigarelli','2026-08-01',6),
('Luca Bigarelli','2026-09-01',20),
('Luca Bigarelli','2026-10-01',48),
('Luca Bigarelli','2026-11-01',44),
('Luca Bigarelli','2026-12-01',8),
('Krumins Davis','2026-06-01',18),
('Krumins Davis','2026-07-01',15),
('Krumins Davis','2026-08-01',1),
('Krumins Davis','2026-09-01',17),
('Krumins Davis','2026-10-01',39),
('Krumins Davis','2026-11-01',44),
('Krumins Davis','2026-12-01',7),
('Claudio Rocco','2026-09-01',14),
('Claudio Rocco','2026-10-01',38),
('Claudio Rocco','2026-11-01',20),
('Claudio Rocco','2026-12-01',7),
('Simone Grandi','2026-09-01',7),
('Simone Grandi','2026-10-01',17),
('Simone Grandi','2026-11-01',28),
('Simone Grandi','2026-12-01',5),
('(senza allenatore)','2026-06-01',5),
('(senza allenatore)','2026-07-01',14),
('(senza allenatore)','2026-08-01',8),
('(senza allenatore)','2026-09-01',3),
('(senza allenatore)','2026-10-01',8),
('(senza allenatore)','2026-11-01',1),
('Massimiliano Guerra','2026-09-01',1),
('Massimiliano Guerra','2026-10-01',4),
('Massimiliano Guerra','2026-11-01',8),
('Massimiliano Guerra','2026-12-01',1),
('Babolin Marco','2026-06-01',6),
('Babolin Marco','2026-07-01',7),
('Babolin Marco','2026-08-01',3),
('Babolin Marco','2026-09-01',6),
('Babolin Marco','2026-10-01',12),
('Babolin Marco','2026-11-01',18),
('Andrea Fantuzzi','2026-06-01',15),
('Andrea Fantuzzi','2026-07-01',17),
('Andrea Fantuzzi','2026-08-01',3),
('Reggiani Riccardo','2026-06-01',12),
('Reggiani Riccardo','2026-07-01',10),
('Reggiani Riccardo','2026-08-01',2),
('Stefania Gallerani','2026-09-01',2),
('Stefania Gallerani','2026-10-01',11),
('Stefania Gallerani','2026-11-01',11),
('Stefania Gallerani','2026-12-01',1),
('Roberto Bedogna','2026-09-01',3),
('Roberto Bedogna','2026-10-01',11),
('Roberto Bedogna','2026-11-01',14),
('Roberto Bedogna','2026-12-01',2)
on conflict (coach_nome, mese) do update set lezioni = excluded.lezioni;

create or replace function storico_lezioni_appalestre() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' or e_segreteria() then raise exception 'I compensi li vede solo il responsabile'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('coach', s.coach_nome, 'mese', s.mese, 'lezioni', s.lezioni, 'compenso', s.compenso,
      'stima', case when s.compenso is not null then s.lezioni * s.compenso end) order by s.coach_nome, s.mese)
    from (select l.*, (select cc.a_lezione from coach k join compensi_coach cc on cc.coach_id = k.id
                       where k.cognome is not null and position(lower(k.cognome) in lower(l.coach_nome)) > 0 and cc.valido_dal <= l.mese + 27
                       order by cc.valido_dal desc limit 1) as compenso
          from lezioni_coach_appalestre l) s), '[]'::jsonb);
end $$;

-- =========== 8. LA SEGRETERIA NON VEDE I COMPENSI
create or replace function compensi_del_mese(mese date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id(); dal date := date_trunc('month', mese)::date; al date := (date_trunc('month', mese) + interval '1 month')::date;
        incassi numeric;
begin
  if e_segreteria() then raise exception 'I compensi li vede solo il responsabile'; end if;
  if r is null or r not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  select coalesce(sum(t.importo), 0) into incassi from rate t
  where t.abbonamento_id in (select ab.id from abbonamenti ab join prodotti pd on pd.id = ab.prodotto_id where pd.tipo in ('abbonamento', 'pak11'))   -- solo corsi
    and t.stato = 'pagata' and (t.pagata_il at time zone 'Europe/Rome')::date >= dal and (t.pagata_il at time zone 'Europe/Rome')::date < al;
  return coalesce((select jsonb_agg(y.j || jsonb_build_object('voci', y.voci || y.auto, 'importo_voci', y.importo_voci + coalesce((select sum((a ->> 'importo')::numeric) from jsonb_array_elements(y.auto) a), 0)) order by y.nome)
  from (select x.*, coalesce((select jsonb_agg(v) from (
          select jsonb_build_object('id', null, 'automatica', true, 'giorno', al - 1, 'importo', round(incassi * x.pct / 100, 2),
                 'descrizione', format('Premio %s%% sugli incassi dei corsi del mese (%s euro)', replace(rtrim(rtrim(x.pct::text, '0'), '.'), '.', ','), replace(to_char(incassi, 'FM999999990.00'), '.', ','))) as v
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

do $$ begin
  drop policy if exists no_segreteria on compensi_coach; drop policy if exists no_segreteria on voci_compenso;
  create policy no_segreteria on compensi_coach as restrictive for all using (not e_segreteria());
  create policy no_segreteria on voci_compenso as restrictive for all using (not e_segreteria());
end $$;

-- =========== permessi
do $$ declare f text; begin
  foreach f in array array['e_segreteria()', 'mia_email()', 'mio_collaboratore_id()', 'squadra()', 'collaboratore_salva(uuid, text, text, text, boolean)', 'imposta_segreteria(text, boolean)',
    'mia_squadra()', 'compito_visibile(compiti)', 'compiti_lista()', 'compito_salva(jsonb)', 'compito_fatto(uuid, boolean)', 'compito_elimina(uuid)', 'oggi_tocca_a_te()', 'imposta_riepilogo(boolean)',
    'segna_assenza(date, date, text, uuid)', 'assenze_elenco()', 'annulla_assenza(uuid)', 'imposta_faq(jsonb)', 'storico_lezioni_appalestre()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

select 'ok' as fatto, (select count(*) from collaboratori) as squadra, (select count(*) from riepilogo_mattino) as riepilogo_a, (select count(*) from lezioni_coach_appalestre) as storico;
