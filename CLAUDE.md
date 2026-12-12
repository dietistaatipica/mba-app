# App Mutina Beach Academy (MBA): istruzioni per Claude

Questa è l'app gestionale della **Mutina Beach Academy**, scuola di beach volley con due sedi, Modena e Mantova. Ha sostituito APPpalestre.
È online su **https://app.mutinabeachacademy.it** (Netlify) e usa **Supabase** (progetto `gqqgbldavgsiogstigud`) per database, accessi, file e funzioni.

Chi ti scrive di solito è **Davis Krumins**, responsabile della scuola e allenatore, oppure **Lorena Nania**. Rispondi in italiano, semplice e diretto: non sono programmatori. Spiega cosa cambia per chi usa l'app, non il codice.

## Come è fatta

```
app/                  l'app (pagina unica, niente build): index.html, app.js, styles.css, sw.js, config.js
supabase/sql/         modifiche al database, numerate in ordine (1_schema.sql … 71_certificati_valgono_subito.sql)
supabase/functions/   funzioni Supabase (Deno): email, pagamenti Stripe, calendari FIPAV/AIBVC, risultati, push, ASI…
netlify.toml          Netlify pubblica la cartella app/
```

- `app/app.js` contiene tutto: l'helper `h()` per creare gli elementi, l'oggetto `api` con due versioni (`apiVera()` su Supabase e `apiDemo()` con dati finti) e le viste (`vistaAdmin`, `vistaCoach`, `vistaCasa`, `schedaCompiti`, …).
- **Modalità demo:** se in `config.js` url e anonKey sono vuoti, l'app gira con dati finti. Ogni funzione nuova va aggiunta **sia** in `apiVera()` **sia** in `apiDemo()`, così la demo continua a funzionare.
- **Versione:** a ogni modifica dell'app aumenta `VERSIONE` in `app.js` (es. `'55 del 7 dicembre'`) e il numero `?v=` in `index.html` (tutte le occorrenze), altrimenti i telefoni tengono la versione vecchia.
- Il database si modifica **solo con un nuovo file SQL** in `supabase/sql/`, con il numero successivo (il prossimo è il 97). Il file deve potersi rieseguire senza danni (`create or replace`, `if not exists`, `on conflict`). Le funzioni chiamate dall'app sono `security definer` e controllano il ruolo con `ruolo_corrente()` (`admin`, `coach`, `iscritto`); `e_segreteria()` = responsabile senza compensi.

## Come si pubblica una modifica

Dal 7/12/2026 Lorena ha chiesto che le modifiche vadano online **senza chiederle il merge**: Claude apre la pull request e la unisce da solo.

1. Lavora su un **branch nuovo** e apri una **pull request** (Netlify crea un'anteprima). Prova tutto prima: `node --check`, demo a 390 px, e i file SQL su una copia del database.
2. Unisci tu la pull request in `main` (merge). Netlify mette online l'app da solo.
3. Se la modifica ha un **file SQL** (nuovo, in `supabase/sql/` con il numero successivo) **si esegue da solo su Supabase** al merge (GitHub Action "SQL su Supabase", segreto `SUPABASE_DB_URL`):
   - spiega nella pull request, in parole semplici, cosa cambia nel database;
   - il file deve funzionare anche se l'app nuova non è ancora online e potersi rieseguire senza danni;
   - non modificare mai un file SQL già entrato in `main` (si esegue solo quando viene aggiunto): per correggere, fai un file nuovo;
   - dopo il merge controlla che "esegui" sia verde (check del commit su `main`). Se è rosso, correggi con un nuovo file e avvisa;
   - i file con dati personali restano fuori dal repository e si incollano a mano nell'SQL Editor.
4. Le **funzioni Supabase** (`supabase/functions/…`) si pubblicano da sole al merge (GitHub Action "Funzioni Supabase", segreto `SUPABASE_ACCESS_TOKEN`, sempre con "Verify JWT" spento).
5. Restano da chiedere prima: cancellare dati o tabelle, e modifiche che cambiano soldi, pagamenti o messaggi che partono verso gli iscritti in modo nuovo. Leggere il database per capire com'è fatto si può sempre.

## Regole di sicurezza (non derogabili)

- Mai mettere nel codice la chiave `service_role` di Supabase, le chiavi Stripe, Brevo, ASI o altre password: stanno solo nei "Secrets" di Supabase. In `config.js` va solo la chiave pubblica (anon).
- Nessun dato personale di iscritti nel repository: niente elenchi di nomi, email, telefoni, codici fiscali, pagamenti. Gli import di dati si fanno con file tenuti fuori da qui.
- **Il repository è pubblico** (serve perché Netlify pubblichi le modifiche di tutti). Quindi niente email o telefoni nemmeno della squadra (allenatori, Davis, Lorena): nei file SQL si cercano le persone per nome o si usano segnaposto (`…@esempio.it`).
- Mai cancellare dati o tabelle senza che Davis lo chieda esplicitamente e confermi.
- Il tesseramento ASI dall'app è **acceso dall'11/12/2026** (Davis/Lorena): una tessera alla volta, solo dopo l'anteprima e un sì esplicito, mai in blocco. Gli allenatori si tesserano come Tecnico/Dirigente senza pagare la quota (SQL 86). Nessun messaggio WhatsApp parte senza che Davis lo mandi.
- I certificati medici sono dati sanitari: stanno nel bucket privato `certificati` e si aprono solo con link temporanei.
- Certificati (SQL 71): valgono subito con la scadenza scritta dall'iscritto; il responsabile li controlla quando vuole (conferma o rimanda indietro). Quelli portati da APPpalestre valgono con la data di APPpalestre.

## Regole della scuola (usale quando modifichi l'app)

- **Corsi:** gruppi per livello (Easy Beach, First, Skill, Game, Competition, Competition+), con posti, allenatore e orario fissi. Formule Standard, Under, My6, Super8; 1 o 2 volte a settimana; quadrimestre o stagione; Pak 11 (11 ingressi, senza gruppo fisso).
- **Calendario 2026/27:** 1° quadrimestre fino al 22 gennaio 2027, 2° dal 25 gennaio al 17 maggio 2027. Under = nati dal 1/1/2009. Tessera associativa 35 € all'anno, che comprende la tessera ASI (si crea solo a quota pagata).
- **Recuperi:** chi avvisa con "Non ci sono" prima che la lezione inizi ha un recupero. Si prenota fino al minuto prima, nello stesso livello o in uno inferiore, anche nell'altra sede. Non è garantito (dipende dai posti). Vale finché la persona ha un abbonamento attivo nella stagione in corso: chi ha lo stagionale recupera fino all'ultima settimana dei corsi (maggio), chi rinnova il quadrimestre usa nel secondo i recuperi del primo (SQL 64, `recuperi_da_usare`). My6 recupera solo in My6; Standard può andare in Super8 senza superare le 8 persone. Lezione annullata dalla scuola = recupero per tutti.
- **Prova gratuita** per chi non è iscritto; la valutazione (livello e gruppo) la fa il responsabile, poi parte la proposta. L'abbonamento si compra dall'app solo dopo la proposta.
- **Pagamenti:** carta o addebito SEPA in app, oppure "segna pagato in sede". Rate possibili sopra i 200 €. Chi inizia a quadrimestre in corso paga in proporzione (arrotondato all'euro).
- **Allenatori:** Davis, Biga, Bedo, Stefania, Simone, Guado, Claudio, Max (più Babolin). Segnano le presenze la sera stessa; possono chiedere un sostituto o segnare "Sarò assente". Compenso a lezione diverso per ognuno; lezione annullata non pagata.
- **Squadra non allenatori:** Lorena (social), Virginia (tornei, eventi, community).
- **Tornei:** formule scelte dall'allenatore (gironi + tabellone Gold/Silver/Bronze, doppia eliminazione…), finale 3°/4° posto; risultati inseriti dallo staff.
  Programma (SQL 93, v81): partite numerate P1, P2…; nel tabellone chi non è ancora noto è "Vincente P12"/"Perdente P14"; con `eventi.campi` e `minuti_partita` l'app calcola orari e campi indicativi (si spostano se si va in ritardo); con `eventi.schema_tabelloni` mostra il tabellone previsto "se i gironi finissero ora". Chi guarda può seguire una coppia (prossima partita, se vince / se perde).
  Le partite dei nostri tornei gli iscritti le vedono solo dopo "Pubblica le partite" del responsabile o di un allenatore (`eventi.partite_visibili`, SQL 94).
- **Stile:** colori #343755, #88b9f1, #f9db8f, #fef18c; titoli Lilita One. Testi in italiano semplice, frasi corte, niente gergo tecnico. Pulsanti grandi, l'app si usa dal telefono.

## Cose da fare e "Oggi"

- `compiti` (SQL 61, 62): cose da fare con scadenza, persona principale (`assegnato_a`) e `coinvolti`, argomento (`etichetta`), ripetizione, compiti privati. Le schede Trello sono state importate con chiave `trello:…`.
- `oggi_tocca_a_te()` raccoglie tutto quello che aspetta il responsabile; `giro_del_mattino()` parte alle 6:30 UTC (pg_cron `mba-mattino`) e manda le email.
- `ingressi_app()` (SQL 93): quanti iscritti con abbonamento attivo sono entrati nell'app, giorno per giorno; riquadro in "Oggi" e in "Solleciti".
- Mutiners in gara (SQL 95, funzione `cerca-mutiners`, pg_cron `mba-mutiners` ogni 15 minuti): legge le liste d'ingresso FIPAV/AIBVC dei prossimi 14 giorni in `tornei_liste`; `mutiners_in_gara()` usa `nostri_giocatori()` per dire chi è di MBA. Riquadro in cima a Tornei, nell'area allenatori e in Eventi. I nostri tornei nell'app si chiamano "tornei interni".
- Notifiche personali (SQL 96, `avvisi_mandati` evita i doppioni): tornei interni "Preparati: tra poco giochi" e risultato (trigger su `tornei_partite`), FIPAV/AIBVC prossima gara e risultato al Mutiner (da `cerca-mutiners`); a tutti solo per i cognomi in `testi.mutiners_seguiti` (Krumins, Bigarelli). Early bird: `promemoria_early_bird()` ogni mattina (pg_cron `mba-early-bird`), 3 giorni prima della fine. "Punteggi dal campo" in Gestisci del torneo.
- `collaboratori` = la squadra (allenatori + altri), gestita dalla sezione "Squadra".
- Richieste tornei FIPAV (SQL 69): gli iscritti chiedono dal calendario l'iscrizione alle tappe del "Campionato Italiano per società" (solo quelle: `torneo_richiedibile()`); il responsabile le vede raggruppate per torneo nella sezione FIPAV (`richieste_tornei_elenco()`, `gestisci_richiesta_torneo()`).
- Feedback sulle prove (SQL 72): sotto chi fa la prova gratuita l'allenatore scrive un commento (`commenta_prova`) che vede solo il responsabile, nella sezione Nuovi (`commenti_prove`). La tabella `commenti_prova` non è leggibile dagli iscritti.
- Lezione (SQL 73, completata dalla 74 che la riesegue intera): "+" per aggiungere una persona solo per quel giorno (`aggiungi_per_un_giorno`, presenza con `extra`, non usa recuperi; `togli_per_un_giorno`), o una persona non ancora iscritta con il solo nome (`aggiungi_prova_per_un_giorno` o in coda con `metti_in_coda_nuovo`, solo responsabile; scheda creata da `crea_ospite`, fa la prova). Coda (`coda_lezioni`): l'iscritto con un recupero e il livello giusto (`livello_ok`: stesso livello o più basso) si mette in coda sulle lezioni piene (`mettiti_in_coda`, `coda_per_me`); il responsabile mette in coda chi vuole (`metti_in_coda_per`, entra anche senza recupero come "solo per oggi"); quando qualcuno avvisa o viene tolto, il trigger `coda_su_presenze` fa entrare il primo (priorità del responsabile, poi ordine di tempo) usando un suo recupero e gli manda un avviso. Il responsabile vede la coda nella lezione (`coda_lezione`), dà priorità (`priorita_coda`) o fa entrare subito (`fai_entrare_dalla_coda`). Accanto ai nomi della lezione il responsabile ha "Scheda ›".
- Permessi della squadra (SQL 75): `collaboratori.permessi` (`tutte_le_cose_da_fare` = project manager: vede tutte le cose da fare non private, le affida, modifica e spunta; `email_scadenze` = ogni mattina `manda_scadenze_squadra()`, pg_cron `mba-scadenze` 6:35 UTC). Li sceglie solo il responsabile in "Squadra" (`collaboratore_permessi`); `ha_permesso()` per controllarli. La segreteria resta `imposta_segreteria`. In lezione il responsabile ha anche "+ Ospite" e "Ospite in coda" (scheda "Ospite" senza cognome).
- Email del mattino (SQL 76): testi in sezioni con titolo in MAIUSCOLO (es. "❗ IN RITARDO"), voci "• " e dettagli "   – " (`righe_nota()` toglie le righe Trello). `manda-email` trasforma questo schema in titoli, voci in grassetto e dettagli rientrati: chi scrive nuove email automatiche usi lo stesso schema.
- Presenze mancanti (SQL 66): `lezioni_senza_presenze()` trova le lezioni passate (ultimi 7 giorni, dal 7/12/2026) senza presenze salvate; `manda_promemoria_presenze()` (pg_cron `mba-presenze`, 7:00 UTC) manda l'email all'allenatore; nell'app un riquadro rosso in cima all'area allenatore (e in "Oggi" del responsabile) le elenca.
- Cambia allenatore (SQL 77): nella schermata delle presenze il responsabile cambia l'allenatore solo per quella lezione (`lezioni.coach_effettivo_id`, come una sostituzione) o del gruppo da quella lezione in poi (`gruppi.coach_id`; le lezioni passate restano fissate al vecchio allenatore, così i compensi non si spostano) con `cambia_allenatore_lezione()`. Dalla 78 anche gli allenatori lo fanno, solo per una lezione loro (non salvata, ultimi 7 giorni); elenco nomi con `allenatori_per_lezione()`. Avvisi a chi entra, a chi viene sostituito e all'allenatore del gruppo (mai a chi fa il cambio), e al responsabile se cambia un allenatore.
- Storico 21 set – 6 dic 2026 portato da APPpalestre (SQL 64 + 65 fuori repo): le disdette con `recupero_chiuso` non danno recuperi.

## I tuoi dati, livelli e prove (SQL 87)

- `miei_dati()` / `salva_miei_dati()`: codice fiscale, sesso, nascita, residenza (e codice fiscale del genitore se minorenne). Nell'app: scheda "I tuoi dati" nel Profilo, avviso in Corsi se mancano, e prima del pagamento della proposta dopo la prova.
- `senza_livello()` / `assegna_livello()`: chi si allena senza livello; l'allenatore lo sceglie dalla sua area, il responsabile da Iscritti.
- In "Nuovi" la scheda "Prova fatta, non ancora iscritti" prepara il sollecito WhatsApp (lo manda il responsabile).

## Buono di benvenuto (SQL 48, 88)

- Chi entra nell'app entro la data di `testi.benvenuto_fino_al` (21/12/2026) riceve un buono da 5 € (crediti, codice `BENVENUTO`), uno a testa, valido fino al 30/5/2027 (SQL 92).
- Si usa una volta, pagando in app e non a rate: sulla quota di un torneo (carta, `buoni_scalabili_evento`, solo il buono di benvenuto) oppure sul corso: rinnovo (anche early bird), nuova iscrizione dopo la prova, Pak 11 (`buoni_scalabili`). Il webhook Stripe lo segna usato; per la nuova iscrizione somma il buono al pagato (`buono_sconto`) perché il database confronta il prezzo della proposta. Testo generico (SQL 89): niente date o nomi di eventi.
- Torneo di Natale: ci si iscrive con il modulo Tally (che resta aperto) oppure dall'app; nell'app il pulsante non porta più a Tally, così si paga in app e scatta il buono.

## Avviso in evidenza

- Il responsabile lo scrive in Promo → "Avviso in evidenza" (titolo, testo, scadenza). Sta nella tabella `testi` (`avviso_titolo`, `avviso_testo`, `avviso_fino_al`) e si vede in cima alle aree iscritto, allenatore, responsabile e nuovi fino alla scadenza.

## Solleciti (SQL 90)

- Sezione "Solleciti" del responsabile: chi si allena ma non è mai entrato nell'app (`senza_app()`), early bird non rinnovati, certificati, prove non proseguite. Ogni riga apre WhatsApp con il testo pronto; lo manda il responsabile.

## Prima di consegnare una modifica

- Controlla la sintassi: `node --check app/app.js`.
- Prova la modifica in modalità demo (config vuoto) e su un telefono stretto (390 px).
- Scrivi a Davis in 3-5 righe: cosa cambia, se c'è un SQL da incollare, il link dell'anteprima.
- Extra e contatori (SQL 79): gli allenatori segnano un extra (`segna_extra`: delegato FIPAV, evento, lezione extra, altro) in "I miei compensi"; il responsabile lo approva con l'importo in "Compensi" (`decidi_extra` crea la voce in `voci_compenso`) o lo segna non pagato. `contatori_allenatori(mese)`: lezioni, sostituzioni, deleghe, eventi, extra del mese e della stagione.
- Checklist (SQL 80): `compiti.checklist` (voci `{t, f}`), si spunta con `compito_checklist`; le note ☐/✓/"- " importate sono diventate voci e le righe di Trello sono state tolte. `crea_mia_scheda()`: il responsabile senza scheda iscritto la collega (stessa email) o la crea, per vedere l'area iscritto.
- Accesso con PIN (v66): oltre al codice via email, si entra con email + PIN di 6 cifre (password di Supabase Auth, `signInWithPassword`); il PIN si sceglie dal pulsante "PIN" in alto. "Esci" è in alto su ogni pagina (`loggato`, `esciInAlto`).
- Meno scorrimento (v66): riquadri apribili `piega()` (ricordano se aperti), gruppi del responsabile con filtri e righe corte, lezioni del giorno chiuse (si apre solo quella da segnare), cose da fare: le prime 6 poi "Mostra le altre".

## Progetti (SQL 83, v69)

- `compiti.tipo` = `progetto` (bacheca tipo Trello: `stato` idee/da_fare/in_corso/fatto, ⭐ `importante`, checklist, `compiti_aggiornamenti`) oppure `promemoria` (cose veloci). Le schede Trello sono diventate progetti con lo stato che avevano su Trello.
- RPC: `compito_stato`, `aggiornamenti_compito`, `aggiungi_aggiornamento`; `compito_salva` accetta `tipo` e `importante`. Spuntare un progetto = stato "fatto" (trigger `compiti_stato_allineato`).
- Nell'app: in "Cose da fare" si sceglie "Giorno per giorno" o "Progetti" (bacheca a colonne con filtri persona, argomento, solo importanti). I progetti senza data non compaiono nella vista del giorno.

## Foto profilo (SQL 84)

- `iscritti.foto`, `iscritti.foto_genitore_ok`, `collaboratori.foto`; cartella privata `foto-profilo` (cartella = id utente), la vedono tutti quelli entrati nell'app con link temporanei.
- RPC: `mia_foto`, `imposta_mia_foto(percorso, genitore_ok)` (sotto i 18 anni serve la spunta del genitore), `foto_iscritti(ids)`, `foto_squadra`.
- Nell'app: riquadro "La tua foto" nel Profilo dell'iscritto e in fondo all'area allenatore; foto (o iniziali) nelle liste presenze.

## Certificati da sollecitare, pallino rosso, Indietro, taglie (SQL 85)

- `certificati_da_sollecitare()` (responsabile): chi si allena con certificato scaduto/mancante e da quanti giorni; in Iscritti c'è il riquadro con il sollecito WhatsApp (chiave `certificato:<id>` in `solleciti`).
- `avvisi_iscritti(ids)` (allenatori e responsabile): certificato e rate scadute; nelle presenze pallino rosso accanto al nome.
- `iscritti.taglia` = canotta, `iscritti.taglia_pantaloncino` = pantaloncino (`salva_taglia_pantaloncino`). Domanda: "Vuoi giocare le Club Series?".
- Pulsante "‹ Indietro" in alto (anche tasto indietro del telefono): `ricorda(funzione)` salva dove tornare.
