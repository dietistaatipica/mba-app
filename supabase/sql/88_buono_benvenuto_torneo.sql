-- 88: il buono di benvenuto da 5 euro vale anche sul Torneo di Natale, pagando dall'app. Dopo l'87. Si puo' rilanciare.
-- Un buono solo a testa: si usa una volta, sul torneo oppure sul rinnovo (early bird compreso), quello che si paga prima.
-- Chi lo riceve: chi entra nell'app entro il 20 dicembre 2026 (come prima, non cambia).

-- 1. Il testo del buono dice dove si usa
create or replace function regalo_benvenuto(chi uuid) returns void
language plpgsql security definer set search_path = public as $$
declare fino timestamptz;
begin
  begin fino := (select valore from testi where chiave = 'benvenuto_fino_al')::timestamptz; exception when others then fino := null; end;
  if fino is null or now() > fino then return; end if;
  if exists (select 1 from crediti c where c.iscritto_id = chi and c.codice = 'BENVENUTO') then return; end if;
  insert into crediti (iscritto_id, tipo, importo, descrizione, scade_il, codice)
  values (chi, 'buono_euro', 5, 'Regalo di benvenuto nell''app: 5 euro in meno sul Torneo di Natale o sul rinnovo early bird, pagando dall''app (uno dei due)',
          fine_stagione((now() at time zone 'Europe/Rome')::date), 'BENVENUTO');
end $$;
revoke execute on function regalo_benvenuto(uuid) from public, anon, authenticated;

update crediti set descrizione = 'Regalo di benvenuto nell''app: 5 euro in meno sul Torneo di Natale o sul rinnovo early bird, pagando dall''app (uno dei due)'
where codice = 'BENVENUTO' and usato_il is null;

-- 2. Quanto si scala da una quota torneo: solo il buono di benvenuto (gli altri buoni restano per il rinnovo)
create or replace function buoni_scalabili_evento(prezzo numeric) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); oggi date := (now() at time zone 'Europe/Rome')::date; r record; somma numeric := 0; presi uuid[] := '{}';
begin
  if io is null or prezzo is null then return jsonb_build_object('sconto', 0, 'ids', '[]'::jsonb); end if;
  for r in select c.id, c.importo from crediti c where c.iscritto_id = io and c.tipo = 'buono_euro' and c.codice = 'BENVENUTO'
             and c.usato_il is null and coalesce(c.importo, 0) > 0 and (c.scade_il is null or c.scade_il >= oggi) order by c.creato_il loop
    if somma + r.importo <= prezzo - 1 then somma := somma + r.importo; presi := presi || r.id; end if;
  end loop;
  return jsonb_build_object('sconto', somma, 'ids', to_jsonb(presi));
end $$;
revoke execute on function buoni_scalabili_evento(numeric) from public, anon;
grant execute on function buoni_scalabili_evento(numeric) to authenticated;

-- 3. Torneo di Natale: il modulo Tally resta aperto per chi non usa l'app; dentro l'app ci si iscrive e si paga in app (cosi' scatta il buono). Chi e' gia' iscritto resta iscritto.
update eventi set link_esterno = null where id = '9b707c4a-b5c9-4649-a72e-43059bce86f3';
