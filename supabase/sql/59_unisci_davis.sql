-- 59: Davis Krumins ha due schede. Resta quella con cui entra nell'app (davis@esempio.it);
-- quella con davis.vecchia@esempio.it viene tolta, dopo aver spostato tutto quello che aveva (certificati, tessere, gruppi, presenze...).
do $$
declare tieni uuid := '13d43881-47d2-4fcf-bb98-7e70aa107c29'; togli uuid := '75e788b8-f2d2-479e-a729-704effc8538b'; r record;
begin
  if not exists (select 1 from iscritti where id = togli) then raise notice 'Scheda hotmail gia'' tolta'; return; end if;
  -- i dati che mancano nella scheda che resta li prende da quella che si toglie
  update iscritti k set
    nato_il = coalesce(k.nato_il, o.nato_il), luogo_nascita = coalesce(k.luogo_nascita, o.luogo_nascita), codice_fiscale = coalesce(k.codice_fiscale, o.codice_fiscale),
    sesso = coalesce(k.sesso, o.sesso), cellulare = coalesce(k.cellulare, o.cellulare), via = coalesce(k.via, o.via), civico = coalesce(k.civico, o.civico),
    cap = coalesce(k.cap, o.cap), comune = coalesce(k.comune, o.comune), provincia = coalesce(k.provincia, o.provincia), sede_id = coalesce(k.sede_id, o.sede_id),
    tessera_asi_numero = coalesce(k.tessera_asi_numero, o.tessera_asi_numero), tessera_asi_stagione = coalesce(k.tessera_asi_stagione, o.tessera_asi_stagione),
    tessera_scade_il = coalesce(k.tessera_scade_il, o.tessera_scade_il), fipav_matricola = coalesce(k.fipav_matricola, o.fipav_matricola), fipav_scade_il = coalesce(k.fipav_scade_il, o.fipav_scade_il),
    prima_iscrizione_il = least(k.prima_iscrizione_il, o.prima_iscrizione_il), nome = 'Davis', cognome = 'Krumins'
  from iscritti o where k.id = tieni and o.id = togli;
  -- tutto quello che puntava alla scheda hotmail passa a quella gmail (se ci sarebbe un doppione, si tiene quello della gmail)
  for r in select cl.relname as tabella, att.attname as colonna
           from pg_constraint con join pg_class cl on cl.oid = con.conrelid join pg_namespace ns on ns.oid = cl.relnamespace
           join pg_attribute att on att.attrelid = con.conrelid and att.attnum = con.conkey[1]
           where con.contype = 'f' and con.confrelid = 'public.iscritti'::regclass and ns.nspname = 'public' and array_length(con.conkey, 1) = 1 loop
    begin
      execute format('update public.%I set %I = $1 where %I = $2', r.tabella, r.colonna, r.colonna) using tieni, togli;
    exception when unique_violation then
      execute format('delete from public.%I where %I = $1', r.tabella, r.colonna) using togli;
    end;
  end loop;
  delete from iscritti where id = togli;
  raise notice 'Schede unite';
end $$;
select id, nome, cognome, email, codice_fiscale, tessera_asi_numero, fipav_matricola from iscritti where cognome ilike 'krumins';
