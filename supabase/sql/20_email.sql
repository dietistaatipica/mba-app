-- App MBA - Avvisi via email (dopo i file 1-19). Si puo' rieseguire.
-- Come funziona: quando succede qualcosa (prova fissata, proposta pronta, lezione annullata...) il database scrive l'email in una coda.
-- La funzione "manda-email" di Supabase la spedisce con Brevo. Finche' le email non vengono ACCESE dall'app (Avvisi), non viene scritto niente.

create table if not exists email_coda (
  id bigint generated always as identity primary key,
  a text not null, nome text, oggetto text not null, testo text not null, tipo text,
  creata_il timestamptz not null default now(), presa_il timestamptz, inviata_il timestamptz, tentativi int not null default 0, errore text
);
alter table email_coda enable row level security;
drop policy if exists email_admin_legge on email_coda;
create policy email_admin_legge on email_coda for select using (ruolo_corrente() = 'admin');
create index if not exists email_da_inviare on email_coda (id) where inviata_il is null;

insert into testi (chiave, valore) values
  ('email_attive', 'no'), ('email_al_responsabile', 'si'),
  ('email_mittente', 'app@mutinabeachacademy.it'), ('email_nome', 'Mutina Beach Academy'), ('email_risposte', 'mutinabeachacademy@gmail.com'),
  ('app_url', 'https://app.mutinabeachacademy.it'),
  ('email_funzione_url', 'https://gqqgbldavgsiogstigud.supabase.co/functions/v1/manda-email')
on conflict (chiave) do nothing;

do $$ begin create extension if not exists pg_net; exception when others then raise notice 'pg_net non disponibile: le email partono con "Invia adesso" dall''app'; end $$;

create or replace function email_attive() returns boolean language sql stable security definer set search_path = public as
$$ select coalesce((select valore from testi where chiave = 'email_attive'), 'no') = 'si' $$;

-- "martedi' 22 dicembre"
create or replace function data_it(giorno date) returns text language sql immutable as $$
  select (array['lunedì','martedì','mercoledì','giovedì','venerdì','sabato','domenica'])[extract(isodow from giorno)::int] || ' ' || extract(day from giorno)::int || ' ' ||
         (array['gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'])[extract(month from giorno)::int]
$$;

-- Scrive un'email in coda (solo se le email sono accese e l'indirizzo ha senso).
create or replace function accoda_email(a_chi text, nome_chi text, oggetto_dato text, testo_dato text, tipo_dato text, anche_se_spente boolean default false) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not (email_attive() or anche_se_spente) then return; end if;
  if a_chi is null or trim(a_chi) !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then return; end if;
  insert into email_coda (a, nome, oggetto, testo, tipo) values (lower(trim(a_chi)), nullif(trim(coalesce(nome_chi, '')), ''), left(oggetto_dato, 150), testo_dato, tipo_dato);
end $$;
revoke execute on function accoda_email(text, text, text, text, text, boolean) from public, anon, authenticated;

-- Appena c'e' posta nuova, il database sveglia la funzione che spedisce.
create or replace function sveglia_email() returns trigger
language plpgsql security definer set search_path = public as $$
declare indirizzo text := (select valore from testi where chiave = 'email_funzione_url');
begin
  if to_regnamespace('net') is null or indirizzo is null then return null; end if;
  begin
    perform net.http_post(url := indirizzo, headers := '{"Content-Type": "application/json"}'::jsonb, body := '{}'::jsonb);
  exception when others then null;   -- se non parte, resta in coda: si spedisce con "Invia adesso"
  end;
  return null;
end $$;
drop trigger if exists email_coda_sveglia on email_coda;
create trigger email_coda_sveglia after insert on email_coda for each statement execute function sveglia_email();

-- Per la funzione che spedisce: prende le email da mandare e le segna come "in lavorazione".
create or replace function email_prendi(quante int default 20) returns setof email_coda
language plpgsql security definer set search_path = public as $$
begin
  update email_coda set errore = 'Scaduta: non spedita entro 24 ore', inviata_il = now() where inviata_il is null and creata_il < now() - interval '24 hours';
  return query
    update email_coda e set tentativi = e.tentativi + 1, presa_il = now()
    where e.id in (select c.id from email_coda c where c.inviata_il is null and c.tentativi < 3 and (c.presa_il is null or c.presa_il < now() - interval '2 minutes')
                   order by c.id limit greatest(1, least(coalesce(quante, 20), 50)) for update skip locked)
    returning e.*;
end $$;
revoke execute on function email_prendi(int) from public, anon, authenticated;

create or replace function email_fatta(quale bigint, problema text) returns void
language sql security definer set search_path = public as
$$ update email_coda set inviata_il = case when problema is null then now() else inviata_il end, errore = left(problema, 300) where id = quale $$;
revoke execute on function email_fatta(bigint, text) from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function email_prendi(int) to service_role;
    grant execute on function email_fatta(bigint, text) to service_role;
  end if;
end $$;

-- ------------------------------------------------------------------ per il responsabile
create or replace function email_stato() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return jsonb_build_object('attive', email_attive(),
    'al_responsabile', coalesce((select valore from testi where chiave = 'email_al_responsabile'), 'si') = 'si',
    'in_coda', (select count(*) from email_coda where inviata_il is null and tentativi < 3),
    'fallite', (select count(*) from email_coda where errore is not null and creata_il > now() - interval '7 days'),
    'inviate_7_giorni', (select count(*) from email_coda where inviata_il is not null and errore is null and creata_il > now() - interval '7 days'),
    'ultime', coalesce((select jsonb_agg(x.j order by x.id desc) from (select e.id, jsonb_build_object('a', e.a, 'oggetto', e.oggetto, 'creata_il', e.creata_il, 'inviata', e.inviata_il is not null and e.errore is null, 'errore', e.errore) as j
                         from email_coda e order by e.id desc limit 8) x), '[]'::jsonb));
end $$;
revoke execute on function email_stato() from public, anon;
grant execute on function email_stato() to authenticated;

create or replace function email_imposta(accese boolean, anche_al_responsabile boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  insert into testi (chiave, valore) values ('email_attive', case when accese then 'si' else 'no' end) on conflict (chiave) do update set valore = excluded.valore;
  insert into testi (chiave, valore) values ('email_al_responsabile', case when anche_al_responsabile then 'si' else 'no' end) on conflict (chiave) do update set valore = excluded.valore;
end $$;
revoke execute on function email_imposta(boolean, boolean) from public, anon;
grant execute on function email_imposta(boolean, boolean) to authenticated;

-- Un'email di prova a chi la chiede (funziona anche con le email spente).
create or replace function email_prova() returns text
language plpgsql security definer set search_path = public as $$
declare posta text := nullif(lower(trim(auth.jwt() ->> 'email')), '');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if posta is null then raise exception 'Non trovo la tua email'; end if;
  perform accoda_email(posta, null, 'Prova: le email dell''app funzionano',
    E'Questa è un''email di prova mandata dall''app della Mutina Beach Academy.\nSe la leggi, il collegamento con Brevo funziona.', 'prova', true);
  return posta;
end $$;
revoke execute on function email_prova() from public, anon;
grant execute on function email_prova() to authenticated;

-- ------------------------------------------------------------------ QUANDO PARTONO LE EMAIL
-- 1) Prova fissata, proposta pronta, iscrizione confermata.
create or replace function email_su_proposte() returns trigger
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype; r record; saluto text;
begin
  if not email_attive() then return null; end if;
  select * into i from iscritti where id = new.iscritto_id;
  saluto := 'Ciao ' || i.nome || E',\n';
  if new.prova_lezione_id is not null and new.prova_lezione_id is distinct from old.prova_lezione_id and new.stato = 'prova_fissata' then
    select l.giorno, g.codice, to_char(g.inizia, 'HH24:MI') as ora, ca.nome as campo, s.nome as sede, co.nome as coach, co.email as coach_email into r
    from lezioni l join gruppi g on g.id = l.gruppo_id left join campi ca on ca.id = g.campo_id join sedi s on s.id = g.sede_id left join coach co on co.id = g.coach_id where l.id = new.prova_lezione_id;
    perform accoda_email(i.email, i.nome, 'La tua prova gratuita: ' || data_it(r.giorno) || ' alle ' || r.ora,
      saluto || format(E'la tua prova gratuita è fissata per %s alle %s, %s.%s\nPer la prova non paghi nulla. Se non puoi venire, scrivi alla segreteria.',
        data_it(r.giorno), r.ora, concat_ws(', ', r.campo, r.sede), case when r.coach is not null then E'\nTi aspetta ' || r.coach || '.' else '' end), 'prova_fissata');
    perform accoda_email(r.coach_email, r.coach, 'Una persona in prova nel ' || r.codice || ' di ' || data_it(r.giorno),
      format(E'Ciao %s,\n%s alle %s nel gruppo %s viene in prova %s %s.%s\nLa trovi nell''elenco della lezione con l''etichetta "Prova gratuita".', r.coach, data_it(r.giorno), r.ora, r.codice, i.nome, i.cognome,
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
    perform accoda_email(i.email, i.nome, 'Iscrizione confermata alla Mutina Beach Academy',
      saluto || format(E'abbiamo registrato il tuo pagamento: sei dei nostri.\nIl tuo corso parte %s. Nell''app trovi i tuoi allenamenti, i recuperi e il certificato medico da caricare.', data_it(new.dal)), 'iscrizione');
  end if;
  return null;
end $$;
drop trigger if exists email_proposte on proposte;
create trigger email_proposte after update on proposte for each row execute function email_su_proposte();

-- 2) Lezione annullata (o rimessa in calendario): a tutto il gruppo e a chi aveva prenotato li'.
create or replace function email_su_lezioni() returns trigger
language plpgsql security definer set search_path = public as $$
declare g record; r record; oggi date := (now() at time zone 'Europe/Rome')::date; quando text;
begin
  if not email_attive() or new.giorno < oggi or new.stato is not distinct from old.stato then return null; end if;
  if not (new.stato = 'annullata' or (old.stato = 'annullata' and new.stato = 'prevista')) then return null; end if;
  select gr.id, gr.codice, to_char(gr.inizia, 'HH24:MI') as ora, co.nome as coach, co.email as coach_email into g from gruppi gr left join coach co on co.id = gr.coach_id where gr.id = new.gruppo_id;
  quando := data_it(new.giorno) || ' alle ' || g.ora;
  for r in select i.nome, i.email, false as recupero, false as pak, false as prova from gruppi_iscritti gi join iscritti i on i.id = gi.iscritto_id where gi.gruppo_id = new.gruppo_id and nel_gruppo_il(gi, new.giorno)
           union all
           select i.nome, i.email, p.recupero, p.ingresso, p.prova from presenze p join iscritti i on i.id = p.iscritto_id where p.lezione_id = new.id and p.stato = 'prenotato' and (p.recupero or p.ingresso or p.prova) loop
    if new.stato = 'annullata' then
      perform accoda_email(r.email, r.nome, 'Lezione annullata: ' || quando,
        format(E'Ciao %s,\nla lezione di %s è annullata%s.\n%s', r.nome, quando, case when nullif(trim(coalesce(new.motivo_annullamento, '')), '') is not null then ' (' || trim(new.motivo_annullamento) || ')' else '' end,
          case when r.prova then 'Ti fissiamo un altro giorno per la prova e ti avvisiamo.' when r.pak then 'Il tuo ingresso resta tuo: prenota un''altra lezione dall''app.'
               when r.recupero then 'Il tuo recupero torna da usare: prenotane un altro dall''app.' else 'Hai un recupero in più: lo prenoti dall''app, dove c''è posto.' end), 'lezione_annullata');
    elsif not (r.recupero or r.pak or r.prova) then
      perform accoda_email(r.email, r.nome, 'La lezione si fa: ' || quando, format(E'Ciao %s,\ncontrordine: la lezione di %s si fa regolarmente. Ci vediamo in campo.', r.nome, quando), 'lezione_ripristinata');
    end if;
  end loop;
  if new.stato = 'annullata' and ruolo_corrente() = 'admin' then
    perform accoda_email(g.coach_email, g.coach, 'Lezione annullata: ' || g.codice || ' di ' || quando, format(E'Ciao %s,\nil responsabile ha annullato la lezione del %s di %s. Gli iscritti sono stati avvisati.', g.coach, g.codice, quando), 'lezione_annullata_coach');
  end if;
  return null;
end $$;
drop trigger if exists email_lezioni on lezioni;
create trigger email_lezioni after update on lezioni for each row execute function email_su_lezioni();

-- 3) Sostituzioni: la richiesta va a tutti gli allenatori, l'accettazione a chi l'aveva chiesta.
create or replace function email_su_sostituzioni() returns trigger
language plpgsql security definer set search_path = public as $$
declare d record; r record;
begin
  if not email_attive() then return null; end if;
  select l.giorno, g.codice, to_char(g.inizia, 'HH24:MI') as ora, s.nome as sede, c1.nome as chi, c1.email as chi_email, c2.nome as sostituto into d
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
drop trigger if exists email_sostituzioni on sostituzioni;
create trigger email_sostituzioni after insert or update on sostituzioni for each row execute function email_su_sostituzioni();

-- 4) Certificato medico verificato o da rifare.
create or replace function email_su_certificati() returns trigger
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype;
begin
  if not email_attive() then return null; end if;
  select * into i from iscritti where id = new.iscritto_id;
  if new.verificato_il is not null and old.verificato_il is null then
    perform accoda_email(i.email, i.nome, 'Certificato medico verificato', format(E'Ciao %s,\nabbiamo verificato il tuo certificato medico%s. Grazie.', i.nome, case when new.scade_il is not null then ': è valido fino al ' || to_char(new.scade_il, 'DD/MM/YYYY') else '' end), 'certificato_ok');
  elsif new.rifiutato_il is not null and old.rifiutato_il is null then
    perform accoda_email(i.email, i.nome, 'Certificato medico da ricaricare', format(E'Ciao %s,\nil certificato che hai caricato non va bene%s.\nApri l''app e caricane uno nuovo.', i.nome, case when nullif(trim(coalesce(new.nota_responsabile, '')), '') is not null then ': ' || trim(new.nota_responsabile) else '' end), 'certificato_no');
  end if;
  return null;
end $$;
drop trigger if exists email_certificati on certificati;
create trigger email_certificati after update on certificati for each row execute function email_su_certificati();

-- 5) Tessera FIPAV confermata o da integrare.
create or replace function email_su_fipav() returns trigger
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype;
begin
  if not email_attive() or new.stato is not distinct from old.stato then return null; end if;
  select * into i from iscritti where id = new.iscritto_id;
  if new.stato = 'confermata' then
    perform accoda_email(i.email, i.nome, 'Tessera FIPAV confermata', format(E'Ciao %s,\nla tua tessera FIPAV %s è stata fatta. Buoni tornei.', i.nome, new.stagione), 'fipav_ok');
  elsif new.stato = 'da_integrare' then
    perform accoda_email(i.email, i.nome, 'Tessera FIPAV: manca qualcosa', format(E'Ciao %s,\nper la tua tessera FIPAV manca qualcosa%s.\nApri l''app per sistemare.', i.nome, case when nullif(trim(coalesce(new.nota_responsabile, '')), '') is not null then ': ' || trim(new.nota_responsabile) else '' end), 'fipav_no');
  end if;
  return null;
end $$;
drop trigger if exists email_fipav on richieste_fipav;
create trigger email_fipav after update on richieste_fipav for each row execute function email_su_fipav();

-- 6) Ogni avviso per il responsabile arriva anche via email ai responsabili (si puo' spegnere).
create or replace function email_su_notifiche() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if not email_attive() or new.per_ruolo is distinct from 'admin' or to_regclass('auth.users') is null then return null; end if;
  if coalesce((select valore from testi where chiave = 'email_al_responsabile'), 'si') <> 'si' then return null; end if;
  for r in execute 'select au.email::text as email from auth.users au join public.utenti u on u.id = au.id where u.ruolo = ''admin'' and au.email is not null' loop
    perform accoda_email(r.email, null, '[App MBA] ' || new.titolo, coalesce(new.testo, new.titolo) || E'\nLo trovi nell''app, sezione Avvisi.', 'responsabile');
  end loop;
  return null;
end $$;
drop trigger if exists email_notifiche on notifiche;
create trigger email_notifiche after insert on notifiche for each row execute function email_su_notifiche();

-- 7) Prenotazioni tolte perche' la lezione non si fara' piu' (cambio giorno, gruppo chiuso, nuova chiusura): ora l'app avvisa da sola.
create or replace function sgombera_lezioni(quali uuid[]) returns text[]
language plpgsql security definer set search_path = public as $$
declare nomi text[]; r record;
begin
  if quali is null or cardinality(quali) = 0 then return '{}'; end if;
  select coalesce(array_agg(i.cognome || ' ' || i.nome || ' (' || case when p.prova then 'prova' when p.ingresso then 'Pak 11' else 'recupero' end || ')' order by i.cognome, i.nome), '{}')
    into nomi
  from presenze p join lezioni l on l.id = p.lezione_id join iscritti i on i.id = p.iscritto_id
  where l.id = any (quali) and l.stato = 'prevista' and p.stato = 'prenotato' and (p.recupero or p.prova or p.ingresso);
  for r in select i.nome, i.email, p.ingresso, l.giorno, to_char(g.inizia, 'HH24:MI') as ora
           from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id join iscritti i on i.id = p.iscritto_id
           where l.id = any (quali) and l.stato = 'prevista' and p.stato = 'prenotato' and (p.recupero or p.ingresso) and not p.prova loop
    perform accoda_email(r.email, r.nome, 'La lezione che avevi prenotato non si fa: ' || data_it(r.giorno),
      format(E'Ciao %s,\nla lezione di %s alle %s che avevi prenotato non si farà.\n%s', r.nome, data_it(r.giorno), r.ora,
        case when r.ingresso then 'Il tuo ingresso resta tuo: prenota un''altra lezione dall''app.' else 'Il tuo recupero torna da usare: prenotane un altro dall''app.' end), 'prenotazione_tolta');
  end loop;
  update proposte pr set stato = case when pr.stato = 'prova_fissata' and pr.chiusa_il is null then 'prova_richiesta'::stato_proposta else pr.stato end, prova_lezione_id = null
  from lezioni l where l.id = pr.prova_lezione_id and l.id = any (quali) and l.stato = 'prevista';
  delete from lezioni l where l.id = any (quali) and l.stato = 'prevista';
  return nomi;
end $$;
revoke execute on function sgombera_lezioni(uuid[]) from public, anon, authenticated;

revoke execute on function email_attive() from public, anon;
grant execute on function email_attive() to authenticated;
