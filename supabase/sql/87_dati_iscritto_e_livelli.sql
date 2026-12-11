-- 87. DATI PER LA TESSERA (codice fiscale e residenza) e LIVELLI DA ASSEGNARE.
-- 1) Ogni iscritto compila i suoi dati: codice fiscale, sesso, nascita, residenza (e codice fiscale del genitore se minorenne).
--    Servono per la tessera ASI e per le ricevute. Senza, non si compra il primo abbonamento.
-- 2) Chi si allena ma non ha ancora un livello: lo vedono allenatori e responsabile, e lo assegnano.
-- Si può rieseguire senza danni.

alter table iscritti add column if not exists genitore_codice_fiscale text;

create or replace function dati_mancanti(i iscritti) returns text[]
language sql stable set search_path = public as $$
  select array_remove(array[
    case when coalesce(i.codice_fiscale, '') !~ '^[A-Z0-9]{16}$' then 'codice fiscale' end,
    case when i.sesso is null then 'sesso' end,
    case when i.nato_il is null then 'data di nascita' end,
    case when nullif(trim(coalesce(i.luogo_nascita, '')), '') is null then 'luogo di nascita' end,
    case when nullif(trim(coalesce(i.via, '')), '') is null then 'via' end,
    case when coalesce(i.cap, '') !~ '^[0-9]{5}$' then 'CAP' end,
    case when nullif(trim(coalesce(i.comune, '')), '') is null then 'comune' end,
    case when i.nato_il is not null and i.nato_il > (now() at time zone 'Europe/Rome')::date - interval '18 years'
          and coalesce(i.genitore_codice_fiscale, '') !~ '^[A-Z0-9]{16}$' then 'codice fiscale del genitore' end
  ], null)
$$;

create or replace function miei_dati() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare i iscritti%rowtype;
begin
  select * into i from iscritti where utente_id = auth.uid();
  if i.id is null then return null; end if;
  return jsonb_build_object('codice_fiscale', i.codice_fiscale, 'sesso', i.sesso, 'nato_il', i.nato_il, 'luogo_nascita', i.luogo_nascita,
    'via', i.via, 'civico', i.civico, 'cap', i.cap, 'comune', i.comune, 'provincia', i.provincia,
    'minorenne', i.nato_il is not null and i.nato_il > (now() at time zone 'Europe/Rome')::date - interval '18 years',
    'genitore_nome', i.genitore_nome, 'genitore_codice_fiscale', i.genitore_codice_fiscale,
    'mancano', to_jsonb(dati_mancanti(i)));
end $$;

create or replace function salva_miei_dati(dati jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype;
  cf text := nullif(upper(regexp_replace(coalesce(dati->>'codice_fiscale', ''), '\s', '', 'g')), '');
  gcf text := nullif(upper(regexp_replace(coalesce(dati->>'genitore_codice_fiscale', ''), '\s', '', 'g')), '');
  capd text := nullif(regexp_replace(coalesce(dati->>'cap', ''), '\s', '', 'g'), '');
  prov text := nullif(upper(trim(coalesce(dati->>'provincia', ''))), '');
begin
  select * into i from iscritti where utente_id = auth.uid();
  if i.id is null then raise exception 'Non trovo la tua scheda'; end if;
  if cf is not null and cf !~ '^[A-Z0-9]{16}$' then raise exception 'Il codice fiscale ha 16 caratteri tra lettere e numeri'; end if;
  if gcf is not null and gcf !~ '^[A-Z0-9]{16}$' then raise exception 'Il codice fiscale del genitore ha 16 caratteri tra lettere e numeri'; end if;
  if capd is not null and capd !~ '^[0-9]{5}$' then raise exception 'Il CAP ha 5 numeri'; end if;
  if prov is not null and prov !~ '^[A-Z]{2}$' then raise exception 'La provincia sono 2 lettere (es. MO)'; end if;
  if nullif(dati->>'sesso', '') is not null and dati->>'sesso' not in ('F', 'M') then raise exception 'Sesso non valido'; end if;
  update iscritti set
    codice_fiscale = coalesce(cf, codice_fiscale),
    sesso = coalesce(nullif(dati->>'sesso', ''), sesso),
    nato_il = coalesce(nullif(dati->>'nato_il', '')::date, nato_il),
    luogo_nascita = coalesce(nullif(trim(coalesce(dati->>'luogo_nascita', '')), ''), luogo_nascita),
    via = coalesce(nullif(trim(coalesce(dati->>'via', '')), ''), via),
    civico = coalesce(nullif(trim(coalesce(dati->>'civico', '')), ''), civico),
    cap = coalesce(capd, cap),
    comune = coalesce(nullif(trim(coalesce(dati->>'comune', '')), ''), comune),
    provincia = coalesce(prov, provincia),
    genitore_codice_fiscale = coalesce(gcf, genitore_codice_fiscale)
  where id = i.id;
  return miei_dati();
end $$;

-- Chi si allena (abbonamento attivo) ma non ha un livello: lo vedono allenatori e responsabile.
create or replace function senza_livello() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo allenatori e responsabile'; end if;
  return coalesce((select jsonb_agg(x order by x->>'cognome', x->>'nome') from (
    select jsonb_build_object('id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'sede_id', i.sede_id,
      'gruppi', (select string_agg((array['lun','mar','mer','gio','ven','sab','dom'])[g.giorno] || ' ' || to_char(g.inizia, 'HH24:MI') || ' ' || initcap(replace(g.livello::text, '_', ' ')), ', ')
                 from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id where gi.iscritto_id = i.id and not gi.bozza),
      'mio', exists (select 1 from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id where gi.iscritto_id = i.id and g.coach_id = mio_coach_id())) as x
    from iscritti i
    where i.attivo and i.livello is null
      and exists (select 1 from abbonamenti a where a.iscritto_id = i.id and oggi between a.dal and a.al and not a.sospeso)) t), '[]'::jsonb);
end $$;

create or replace function assegna_livello(iscritto uuid, livello_dato text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is null or ruolo_corrente() not in ('admin', 'coach') then raise exception 'Solo allenatori e responsabile'; end if;
  update iscritti set livello = livello_dato::livello where id = iscritto;
  if not found then raise exception 'Persona non trovata'; end if;
end $$;

do $$ declare f text; begin
  foreach f in array array['miei_dati()', 'salva_miei_dati(jsonb)', 'senza_livello()', 'assegna_livello(uuid, text)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke execute on function dati_mancanti(iscritti) from public, anon;
