-- App MBA - Anche gli allenatori possono cambiare chi tiene una loro lezione (solo quella lezione).
-- Il cambio "da questa lezione in poi" (allenatore del gruppo) resta solo al responsabile.
-- Avvisi (nell'app e per email): a chi entra, a chi viene sostituito, all'allenatore del gruppo se e' un altro,
-- e al responsabile quando il cambio lo fa un allenatore. Chi fa il cambio non riceve avvisi.
-- Sostituisce la funzione della 77. Si puo' rieseguire.

create or replace function cambia_allenatore_lezione(gruppo uuid, giorno_lezione date, allenatore uuid, sempre boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare
  r text := ruolo_corrente(); me uuid := mio_coach_id(); oggi date := (now() at time zone 'Europe/Rome')::date;
  g gruppi%rowtype; lez uuid; blocco text; nuovo coach%rowtype; chi_era uuid; svolta boolean; prima uuid; dopo uuid;
  quando text; chi text; a uuid;
begin
  if r is distinct from 'admin' and r is distinct from 'coach' then raise exception 'Solo allenatori e responsabile'; end if;
  select * into g from gruppi where id = gruppo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if allenatore is not null then
    select * into nuovo from coach where id = allenatore and attivo;
    if nuovo.id is null then raise exception 'Allenatore non trovato'; end if;
  end if;
  if r = 'coach' then
    if sempre then raise exception 'Solo il responsabile puo'' cambiare l''allenatore del gruppo: tu puoi cambiarlo per una lezione'; end if;
    if not coalesce(puo_gestire_lezione(gruppo, giorno_lezione), false) then raise exception 'Puoi cambiare l''allenatore solo nelle tue lezioni'; end if;
    if giorno_lezione < oggi - 7 then raise exception 'Sono passati piu'' di 7 giorni: chiedi al responsabile'; end if;
  end if;
  quando := format('%s alle %s', to_char(giorno_lezione, 'DD/MM'), to_char(g.inizia, 'HH24:MI'));
  chi := coalesce((select nome from coach where id = me), 'Il responsabile');

  if sempre then
    if allenatore is null then raise exception 'Scegli il nuovo allenatore del gruppo'; end if;
    prima := g.coach_id; dopo := allenatore;
    -- le lezioni gia' fatte restano a chi le ha tenute
    update lezioni set coach_effettivo_id = g.coach_id
    where gruppo_id = gruppo and giorno < giorno_lezione and coach_effettivo_id is null and g.coach_id is not null;
    update gruppi set coach_id = allenatore where id = gruppo;
    update lezioni set coach_effettivo_id = null where gruppo_id = gruppo and giorno >= giorno_lezione and coach_effettivo_id = allenatore;
  else
    if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
    select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
    insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
    on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id)
    returning id, coach_effettivo_id, stato = 'svolta' into lez, chi_era, svolta;
    if r = 'coach' and svolta then raise exception 'Le presenze di questa lezione sono gia'' salvate: chiedi al responsabile'; end if;
    prima := coalesce(chi_era, g.coach_id);
    dopo := case when allenatore is null then g.coach_id else allenatore end;
    if prima is not distinct from dopo then return; end if;      -- non cambia niente
    update lezioni set coach_effettivo_id = case when dopo is not distinct from g.coach_id then null else dopo end where id = lez;
    if dopo is not distinct from g.coach_id then
      update sostituzioni set stato = 'annullata' where lezione_id = lez and stato in ('richiesta', 'accettata');
    else
      update sostituzioni set stato = 'accettata', accettata_da = dopo where lezione_id = lez and stato = 'richiesta';
    end if;
  end if;

  -- avvisi: chi entra, chi esce, l'allenatore del gruppo (mai a chi fa il cambio)
  for a in select distinct x from unnest(array[dopo, prima, g.coach_id]) x where x is not null loop
    if a is not distinct from me then continue; end if;
    insert into notifiche (per_utente, titolo, testo)
    select c.utente_id,
      case when a = dopo then (case when sempre then 'Nuovo gruppo' else 'Lezione da tenere' end)
           else (case when sempre then 'Gruppo affidato a un altro allenatore' else 'Cambio allenatore' end) end,
      case when a = dopo and sempre then format('Da %s il %s delle %s è tuo. Lo ha deciso %s.', to_char(giorno_lezione, 'DD/MM'), g.codice, to_char(g.inizia, 'HH24:MI'), chi)
           when a = dopo then format('%s tieni tu il %s. Lo ha deciso %s.', quando, g.codice, chi)
           when sempre then format('Da %s il %s lo allena %s. Lo ha deciso %s.', to_char(giorno_lezione, 'DD/MM'), g.codice, (select nome from coach where id = dopo), chi)
           else format('%s il %s lo tiene %s al posto di %s. Lo ha deciso %s.', quando, g.codice, coalesce((select nome from coach where id = dopo), 'nessuno'),
                       coalesce((select nome from coach where id = prima), 'nessuno'), chi) end
    from coach c where c.id = a and c.utente_id is not null and c.utente_id is distinct from auth.uid();
  end loop;
  if r = 'coach' then
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Cambio allenatore',
      format('%s: il %s del %s lo tiene %s al posto di %s.', chi, g.codice, quando,
             coalesce((select nome from coach where id = dopo), 'nessuno'), coalesce((select nome from coach where id = prima), 'nessuno')));
  end if;
end $$;
revoke execute on function cambia_allenatore_lezione(uuid, date, uuid, boolean) from public, anon;
grant execute on function cambia_allenatore_lezione(uuid, date, uuid, boolean) to authenticated;

-- elenco degli allenatori attivi (solo il nome) per scegliere chi tiene la lezione
create or replace function allenatori_per_lezione() returns table (id uuid, nome text)
language sql stable security definer set search_path = public as $$
  select c.id, c.nome from coach c where c.attivo and ruolo_corrente() in ('admin', 'coach') order by c.nome
$$;
revoke execute on function allenatori_per_lezione() from public, anon;
grant execute on function allenatori_per_lezione() to authenticated;

select 'ok' as fatto;
