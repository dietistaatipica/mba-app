-- 92: il buono di benvenuto si usa fino al 30 maggio 2027 (prima: fine stagione, 31 agosto). Dopo il 91. Si puo' rilanciare.
-- Chi lo riceve: chi entra nell'app entro la data in testi.benvenuto_fino_al (dal 12/12/2026: 21 dicembre 2026, cambiata dall'app).
create or replace function regalo_benvenuto(chi uuid) returns void
language plpgsql security definer set search_path = public as $$
declare fino timestamptz;
begin
  begin fino := (select valore from testi where chiave = 'benvenuto_fino_al')::timestamptz; exception when others then fino := null; end;
  if fino is null or now() > fino then return; end if;
  if exists (select 1 from crediti c where c.iscritto_id = chi and c.codice = 'BENVENUTO') then return; end if;
  insert into crediti (iscritto_id, tipo, importo, descrizione, scade_il, codice)
  values (chi, 'buono_euro', 5, 'Regalo di benvenuto nell''app: 5 euro in meno su un torneo o sul tuo corso, pagando in app (non a rate)',
          date '2027-05-30', 'BENVENUTO');
end $$;
revoke execute on function regalo_benvenuto(uuid) from public, anon, authenticated;

update crediti set scade_il = date '2027-05-30' where codice = 'BENVENUTO' and usato_il is null;
