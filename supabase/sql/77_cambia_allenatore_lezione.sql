-- App MBA - Il responsabile cambia l'allenatore dalla schermata delle presenze: solo per una lezione o per il gruppo da quella lezione in poi.
-- Si puo' rieseguire.
--  * solo questa lezione: la lezione la tiene un altro (come una sostituzione); i compensi vanno a lui.
--  * da questa lezione in poi: cambia l'allenatore del gruppo. Le lezioni gia' fatte restano a chi le ha tenute
--    (prima di cambiare, il vecchio allenatore viene fissato sulle lezioni passate, cosi' i compensi non si spostano).
-- Il nuovo allenatore riceve un avviso nell'app.

create or replace function cambia_allenatore_lezione(gruppo uuid, giorno_lezione date, allenatore uuid, sempre boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare g gruppi%rowtype; lez uuid; blocco text; nuovo coach%rowtype; chi_era uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile puo'' cambiare l''allenatore'; end if;
  select * into g from gruppi where id = gruppo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if allenatore is not null then
    select * into nuovo from coach where id = allenatore and attivo;
    if nuovo.id is null then raise exception 'Allenatore non trovato'; end if;
  end if;

  if sempre then
    if allenatore is null then raise exception 'Scegli il nuovo allenatore del gruppo'; end if;
    -- le lezioni gia' fatte restano a chi le ha tenute
    update lezioni set coach_effettivo_id = g.coach_id
    where gruppo_id = gruppo and giorno < giorno_lezione and coach_effettivo_id is null and g.coach_id is not null;
    update gruppi set coach_id = allenatore where id = gruppo;
    -- da questa lezione in poi: tolte le sostituzioni che ora non servono piu'
    update lezioni set coach_effettivo_id = null where gruppo_id = gruppo and giorno >= giorno_lezione and coach_effettivo_id = allenatore;
  else
    if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
    select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
    insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
    on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id, coach_effettivo_id into lez, chi_era;
    update lezioni set coach_effettivo_id = case when allenatore is null or allenatore = g.coach_id then null else allenatore end where id = lez;
    -- eventuali richieste di sostituzione aperte su questa lezione
    if allenatore is null or allenatore = g.coach_id then
      update sostituzioni set stato = 'annullata' where lezione_id = lez and stato in ('richiesta', 'accettata');
    else
      update sostituzioni set stato = 'accettata', accettata_da = allenatore where lezione_id = lez and stato = 'richiesta';
    end if;
  end if;

  -- avviso al nuovo allenatore (se ha l'app collegata e non e' chi sta facendo il cambio)
  if nuovo.id is not null and nuovo.utente_id is not null and nuovo.utente_id is distinct from auth.uid() then
    insert into notifiche (per_utente, titolo, testo) values (nuovo.utente_id,
      case when sempre then 'Nuovo gruppo' else 'Lezione da tenere' end,
      case when sempre then format('Da %s il %s delle %s è tuo.', to_char(giorno_lezione, 'DD/MM'), g.codice, to_char(g.inizia, 'HH24:MI'))
           else format('%s alle %s tieni tu il %s.', to_char(giorno_lezione, 'DD/MM'), to_char(g.inizia, 'HH24:MI'), g.codice) end);
  end if;
end $$;
revoke execute on function cambia_allenatore_lezione(uuid, date, uuid, boolean) from public, anon;
grant execute on function cambia_allenatore_lezione(uuid, date, uuid, boolean) to authenticated;

select 'ok' as fatto;
