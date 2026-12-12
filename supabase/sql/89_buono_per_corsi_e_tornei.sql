-- 89: il buono di benvenuto si descrive in modo generale: vale su un torneo o sul corso (rinnovo, nuova iscrizione, Pak 11),
-- pagando in app e non a rate. Dopo l'88. Si puo' rilanciare. Non cambia chi lo riceve (chi entra entro il 20 dicembre 2026).
create or replace function regalo_benvenuto(chi uuid) returns void
language plpgsql security definer set search_path = public as $$
declare fino timestamptz;
begin
  begin fino := (select valore from testi where chiave = 'benvenuto_fino_al')::timestamptz; exception when others then fino := null; end;
  if fino is null or now() > fino then return; end if;
  if exists (select 1 from crediti c where c.iscritto_id = chi and c.codice = 'BENVENUTO') then return; end if;
  insert into crediti (iscritto_id, tipo, importo, descrizione, scade_il, codice)
  values (chi, 'buono_euro', 5, 'Regalo di benvenuto nell''app: 5 euro in meno su un torneo o sul tuo corso, pagando in app (non a rate)',
          fine_stagione((now() at time zone 'Europe/Rome')::date), 'BENVENUTO');
end $$;
revoke execute on function regalo_benvenuto(uuid) from public, anon, authenticated;

update crediti set descrizione = 'Regalo di benvenuto nell''app: 5 euro in meno su un torneo o sul tuo corso, pagando in app (non a rate)'
where codice = 'BENVENUTO' and usato_il is null;
