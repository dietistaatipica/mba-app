-- 35 - Torneo Misto 2x2 di Natale (domenica 20 dicembre 2026), con i dati del modulo Tally gia' pubblicato.
-- Le iscrizioni restano sul modulo Tally (bonifico o Satispay, con la ricevuta): l'app mostra il torneo e porta al modulo.
-- Si puo' rilanciare senza danni: se il torneo c'e' gia', aggiorna solo i testi.

insert into eventi (tipo, nome, sede_id, inizia, finisce, quota, categoria, iscrizioni_aperte, link_esterno, tally_form_id, descrizione)
select 'torneo', 'Torneo Misto 2x2 di Natale', 'modena',
  timestamp '2026-12-20 09:00' at time zone 'Europe/Rome', timestamp '2026-12-20 19:00' at time zone 'Europe/Rome',
  25, 'misto', true, 'https://tally.so/r/PR9BPV', 'PR9BPV', null
where not exists (select 1 from eventi where tally_form_id = 'PR9BPV' or (nome ilike '%natale%' and inizia::date = date '2026-12-20'));

update eventi set descrizione =
  'Mutina Beach, via Cassiani 163. Check-in 8:30, si gioca dalle 9 alle 19. 25 € a giocatore con pacco gara. Gironi a regole speciali, poi tabelloni a eliminazione. Premio Miglior Look Natalizio. Pizzata facoltativa 15 €. Non tesserati: tessera giornaliera 5 €.',
  link_esterno = 'https://tally.so/r/PR9BPV', iscrizioni_aperte = true, annullato = false
where tally_form_id = 'PR9BPV' or (nome ilike '%natale%' and inizia::date = date '2026-12-20');

select nome, to_char(inizia at time zone 'Europe/Rome', 'DD/MM/YYYY HH24:MI') as quando, quota, link_esterno from eventi where tally_form_id = 'PR9BPV';
