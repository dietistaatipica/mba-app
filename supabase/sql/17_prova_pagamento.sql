-- App MBA - Profilo di prova per collaudare i pagamenti. DA RIMUOVERE dopo le prove (in fondo c'e' il comando).
-- Cambia l'email qui sotto se usi un altro indirizzo per entrare nell'app.

do $$
declare posta text := 'lorena@esempio.it'; persona uuid; abb uuid;
begin
  delete from iscritti where nota = 'PROFILO DI PROVA';           -- se ne era rimasto uno da prima

  insert into iscritti (nome, cognome, email, cellulare, sede_id, livello, nota, prima_iscrizione_il)
  values ('Lorena', 'Prova', posta, '3000000000', 'modena', 'skill', 'PROFILO DI PROVA', date '2026-09-21')
  returning id into persona;

  -- Un quadrimestrale del primo blocco: cosi' nell'app compare "Rinnova il tuo corso".
  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, blocco_id, dal, al, lezioni_totali, prezzo, metodo, a_rate, origine)
  values (persona, 'standard-1-quadrimestre', 'modena', '2026-27-1', date '2026-09-21', date '2027-01-22', 15, 275, 'bonifico', false, 'profilo di prova')
  returning id into abb;
  insert into rate (abbonamento_id, numero, importo, stato, pagata_il, metodo) values (abb, 1, 275, 'pagata', now(), 'bonifico');

  raise notice 'Profilo di prova creato per %', posta;
end $$;

-- Controllo: deve uscire una riga con il prezzo del rinnovo.
select cognome, nome, prodotto_id, prezzo_listino, prezzo_early_bird, gia_rinnovato from rinnovi where cognome = 'Prova';

-- ---------------------------------------------------------------------------
-- DOPO LE PROVE, esegui solo questa riga per cancellare tutto (abbonamenti, rate e rinnovi compresi):
-- delete from iscritti where nota = 'PROFILO DI PROVA';
