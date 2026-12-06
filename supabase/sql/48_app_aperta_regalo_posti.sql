-- 48: app aperta anche a chi non e' iscritto, regalo di benvenuto, avviso "posto libero". Dopo il 47. Si puo' rilanciare.

-- =========== 1. CALENDARIO FIPAV E AIBVC: anche i tornei appena giocati (risultati e tabelloni sul sito dell'ente)
create or replace function calendario_tornei() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if auth.uid() is null then raise exception 'Devi entrare nell''app'; end if;
  return jsonb_build_object(
    'tornei', coalesce((select jsonb_agg(to_jsonb(t) - 'visto_il' order by t.dal, t.regione, t.citta, t.nome, t.genere) from tornei_esterni t where coalesce(t.al, t.dal) >= oggi), '[]'::jsonb),
    'passati', coalesce((select jsonb_agg(to_jsonb(t) - 'visto_il' order by t.dal desc, t.regione, t.citta, t.nome, t.genere) from tornei_esterni t
                         where coalesce(t.al, t.dal) < oggi and t.dal >= oggi - 60), '[]'::jsonb),
    'letture', coalesce((select jsonb_object_agg(l.ente, jsonb_build_object('letto_il', l.letto_il, 'quanti', l.quanti, 'errore', l.errore)) from letture_calendario l), '{}'::jsonb));
end $$;

-- =========== 2. TORNEI E CAMP MBA visibili a tutti quelli che entrano (anche senza scheda)
create or replace function eventi_pubblici() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object(
      'id', e.id, 'tipo', e.tipo, 'nome', e.nome, 'inizia', e.inizia, 'finisce', e.finisce, 'sede_id', e.sede_id, 'quota', e.quota,
      'descrizione', e.descrizione, 'categoria', e.categoria, 'link', e.link_esterno, 'aperte', e.iscrizioni_aperte) order by e.inizia)
    from eventi e where not e.annullato and e.inizia >= now() - interval '12 hours'), '[]'::jsonb) end
$$;
revoke execute on function eventi_pubblici() from public, anon;
grant execute on function eventi_pubblici() to authenticated;

-- =========== 3. REGALO DI BENVENUTO: 5 euro a chi entra nell'app entro il 20 dicembre 2026
-- E' un buono nel portafoglio: si scala da solo quando rinnova dall'app (anche con l'early bird). Uno a testa.
insert into testi (chiave, valore) values ('benvenuto_fino_al', '2026-12-20 23:59 Europe/Rome') on conflict (chiave) do nothing;

create or replace function regalo_benvenuto(chi uuid) returns void
language plpgsql security definer set search_path = public as $$
declare fino timestamptz;
begin
  begin fino := (select valore from testi where chiave = 'benvenuto_fino_al')::timestamptz; exception when others then fino := null; end;
  if fino is null or now() > fino then return; end if;
  if exists (select 1 from crediti c where c.iscritto_id = chi and c.codice = 'BENVENUTO') then return; end if;
  insert into crediti (iscritto_id, tipo, importo, descrizione, scade_il, codice)
  values (chi, 'buono_euro', 5, 'Regalo di benvenuto nell''app: si scala da solo quando rinnovi dall''app',
          fine_stagione((now() at time zone 'Europe/Rome')::date), 'BENVENUTO');
end $$;
revoke execute on function regalo_benvenuto(uuid) from public, anon, authenticated;

create or replace function benvenuto_al_primo_accesso() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.utente_id is not null and (tg_op = 'INSERT' or old.utente_id is null) then perform regalo_benvenuto(new.id); end if;
  return new;
end $$;
drop trigger if exists benvenuto on iscritti;
create trigger benvenuto after insert or update of utente_id on iscritti for each row execute function benvenuto_al_primo_accesso();

-- chi e' gia' entrato prima di oggi riceve il regalo lo stesso
select regalo_benvenuto(i.id) from iscritti i where i.utente_id is not null;

-- =========== 4. POSTO LIBERO: quando un iscritto avvisa che non viene, avvisiamo chi puo' usare quel posto
-- (chi ha chiesto la prova gratuita nella stessa sede, se il corso e' per principianti; chi ha una lezione gratuita
-- da usare ed e' dello stesso livello). Solo per le lezioni dei prossimi 3 giorni, al massimo un avviso al giorno a persona.
create table if not exists avvisi_posto (
  iscritto_id uuid references iscritti(id) on delete cascade,
  giorno date not null,
  lezione_id uuid,
  mandato_il timestamptz not null default now(),
  primary key (iscritto_id, giorno)
);
alter table avvisi_posto enable row level security;

create or replace function avvisa_posto_libero() returns trigger
language plpgsql security definer set search_path = public as $$
declare l lezioni%rowtype; g gruppi%rowtype; oggi date := (now() at time zone 'Europe/Rome')::date; r record; quando text; corso text;
begin
  if new.stato <> 'annullato_da_iscritto' or (tg_op = 'UPDATE' and old.stato = 'annullato_da_iscritto') then return new; end if;
  select * into l from lezioni where id = new.lezione_id;
  if l.id is null or l.giorno < oggi or l.giorno > oggi + 3 then return new; end if;
  select * into g from gruppi where id = l.gruppo_id and attivo;
  if g.id is null then return new; end if;
  quando := data_it(l.giorno) || ' alle ' || to_char(g.inizia, 'HH24:MI');
  corso := nome_gruppo(g.id);
  for r in
    select i.id, i.nome, i.email, 'prova' as perche from iscritti i join proposte p on p.iscritto_id = i.id
    where p.stato = 'prova_richiesta' and p.creata_il > now() - interval '30 days' and coalesce(p.sede_id, i.sede_id) = g.sede_id
      and g.livello in ('easy_beach', 'first') and i.email is not null
    union
    select i.id, i.nome, i.email, 'gratuita' from iscritti i
    where i.sede_id = g.sede_id and i.livello = g.livello and i.email is not null and i.id <> new.iscritto_id
      and exists (select 1 from crediti c where c.iscritto_id = i.id and c.tipo = 'lezione_gratuita' and c.usato_il is null and (c.scade_il is null or c.scade_il >= oggi))
  loop
    if exists (select 1 from avvisi_posto a where a.iscritto_id = r.id and a.giorno = oggi) then continue; end if;
    insert into avvisi_posto (iscritto_id, giorno, lezione_id) values (r.id, oggi, l.id);
    perform accoda_email(r.email, r.nome, 'Si è liberato un posto ' || quando,
      case when r.perche = 'prova'
        then format(E'Ciao %s,\nsi è liberato un posto %s nel %s.\nSe vuoi fare lì la tua prova gratuita, scrivici su WhatsApp o rispondi a questa email: te lo teniamo noi.', r.nome, quando, corso)
        else format(E'Ciao %s,\nsi è liberato un posto %s nel %s.\nPuoi usarlo con la tua lezione gratuita: la prenoti dall''app, alla voce "Codici e premi".', r.nome, quando, corso) end,
      'posto_libero');
  end loop;
  return new;
end $$;
drop trigger if exists posto_libero on presenze;
create trigger posto_libero after insert or update of stato on presenze for each row execute function avvisa_posto_libero();

-- =========== 5. GLI AVVISI PERSONALI ARRIVANO DAVVERO (email e notifica sul telefono)
-- Prima gli avvisi per una persona (FIPAV confermato, lezione omaggio "Porta un amico"...) restavano solo nel database.
create or replace function email_su_notifiche() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if not email_attive() or to_regclass('auth.users') is null then return null; end if;
  if new.per_utente is not null then
    for r in execute 'select coalesce(i.email, au.email::text) as email, i.nome from auth.users au left join public.iscritti i on i.utente_id = au.id where au.id = $1 limit 1' using new.per_utente loop
      perform accoda_email(r.email, r.nome, new.titolo, coalesce(new.testo, new.titolo), 'avviso');
    end loop;
    return null;
  end if;
  if new.per_ruolo is distinct from 'admin' then return null; end if;
  if coalesce((select valore from testi where chiave = 'email_al_responsabile'), 'si') <> 'si' then return null; end if;
  for r in execute 'select au.email::text as email from auth.users au join public.utenti u on u.id = au.id where u.ruolo = ''admin'' and au.email is not null' loop
    perform accoda_email(r.email, null, '[App MBA] ' || new.titolo, coalesce(new.testo, new.titolo) || E'\nLo trovi nell''app, sezione Avvisi.', 'responsabile');
  end loop;
  return null;
end $$;

-- =========== 6. EMAIL DEGLI ALLENATORI CHE MANCAVANO
update coach c set email = v.email, utente_id = null
from (values ('Simone', 'simone@esempio.it'), ('Max', 'max@esempio.it'), ('Bedo', 'bedo@esempio.it')) v(nome, email)
where c.nome = v.nome and (c.email is null or lower(c.email) <> v.email);

-- controllo
select (select count(*) from crediti where codice = 'BENVENUTO') as regali_benvenuto_dati,
       (select string_agg(nome || case when email is null then ' (SENZA EMAIL)' else '' end, ', ' order by nome) from coach where attivo) as allenatori;
