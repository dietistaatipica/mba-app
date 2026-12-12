/* App MBA - primo pezzo: accesso e rinnovo early bird.
   Con config.js vuoto gira in DEMO (dati finti, nessun pagamento). */
(() => {
const CFG = window.MBA_CONFIG || {};
const DEMO = !CFG.url || !CFG.anonKey;
const SCONTO_IBAN_DEFAULT = 5;
const BLOCCO = '2026-27-2';

/* ---------------- dati: Supabase oppure demo ---------------- */
function apiVera() {
  const sb = supabase.createClient(CFG.url, CFG.anonKey, { auth: { persistSession: true, autoRefreshToken: true } });
  const ok = ({ data, error }) => { if (error) throw error; return data; };
  return {
    async sessione() { return (await sb.auth.getSession()).data.session; },
    async mandaCodice(email) { ok(await sb.auth.signInWithOtp({ email, options: { shouldCreateUser: true } })); },
    async verificaCodice(email, token) { ok(await sb.auth.verifyOtp({ email, token, type: 'email' })); },
    async entraConPin(email, pin) { const r = await sb.auth.signInWithPassword({ email, password: pin }); if (r.error) throw new Error(/invalid/i.test(r.error.message) ? 'Email o PIN sbagliati. Se non hai ancora scelto un PIN, entra con il codice via email.' : r.error.message); },
    async impostaPin(pin) { const r = await sb.auth.updateUser({ password: pin }); if (r.error) throw new Error(/same/i.test(r.error.message) ? 'È già il tuo PIN.' : /weak|short|length/i.test(r.error.message) ? 'PIN troppo semplice: scegline un altro di 6 cifre.' : r.error.message); },
    async compitoChecklist(id, voci) { return ok(await sb.rpc('compito_checklist', { compito: id, voci })); },
    async compitoStato(id, stato) { ok(await sb.rpc('compito_stato', { compito: id, nuovo_stato: stato })); },
    async aggiornamenti(id) { return ok(await sb.rpc('aggiornamenti_compito', { compito: id })) || []; },
    async aggiungiAggiornamento(id, testo) { ok(await sb.rpc('aggiungi_aggiornamento', { compito: id, testo_dato: testo })); },
    async creaMiaScheda() { return ok(await sb.rpc('crea_mia_scheda')); },
    async esci() { await sb.auth.signOut(); },
    async collega() { return ok(await sb.rpc('collegami')); },
    async io() {
      const sess = (await sb.auth.getSession()).data.session;
      if (!sess) return null;
      return ok(await sb.from('iscritti').select('id,nome,cognome,sede_id,livello,taglia,taglia_pantaloncino,club_series,fipav_matricola,invitato_da').eq('utente_id', sess.user.id).maybeSingle());
    },
    async rinnovi() { return ok(await sb.from('rinnovi').select('*')); },
    async annullaLezione(gruppo, giorno, motivo) { ok(await sb.rpc('annulla_lezione', { gruppo, giorno_lezione: giorno, motivo })); },
    async ripristinaLezione(gruppo, giorno) { ok(await sb.rpc('ripristina_lezione', { gruppo, giorno_lezione: giorno })); },
    async chiHaRecuperi(giorno) { return ok(await sb.rpc('chi_ha_recuperi', { giorno_lezione: giorno })); },
    async allenatoriPerLezione() { return ok(await sb.rpc('allenatori_per_lezione')); },
    async cambiaAllenatore(gruppo, giorno, allenatore, sempre) { ok(await sb.rpc('cambia_allenatore_lezione', { gruppo, giorno_lezione: giorno, allenatore: allenatore || null, sempre: !!sempre })); },
    async recuperoAMano(iscritto, gruppo, giorno) { ok(await sb.rpc('recupero_a_mano', { iscritto, gruppo, giorno_lezione: giorno })); },
    async cercaPerLezione(testo) { return ok(await sb.rpc('cerca_per_lezione', { testo })) || []; },
    async aggiungiPerUnGiorno(iscritto, gruppo, giorno) { ok(await sb.rpc('aggiungi_per_un_giorno', { iscritto, gruppo, giorno_lezione: giorno })); },
    async togliPerUnGiorno(iscritto, gruppo, giorno) { ok(await sb.rpc('togli_per_un_giorno', { iscritto, gruppo, giorno_lezione: giorno })); },
    async aggiungiProvaPerUnGiorno(nome, cognome, cellulare, gruppo, giorno) { return ok(await sb.rpc('aggiungi_prova_per_un_giorno', { nome_dato: nome, cognome_dato: cognome, cellulare_dato: cellulare, gruppo, giorno_lezione: giorno })); },
    async codaLezione(gruppo, giorno) { return ok(await sb.rpc('coda_lezione', { gruppo, giorno_lezione: giorno })) || []; },
    async prioritaCoda(riga, si) { ok(await sb.rpc('priorita_coda', { riga, si })); },
    async faiEntrareDallaCoda(riga) { ok(await sb.rpc('fai_entrare_dalla_coda', { riga })); },
    async mettiInCodaPer(iscritto, gruppo, giorno) { ok(await sb.rpc('metti_in_coda_per', { iscritto, gruppo, giorno_lezione: giorno })); },
    async mettiInCodaNuovo(nome, cognome, cellulare, gruppo, giorno) { return ok(await sb.rpc('metti_in_coda_nuovo', { nome_dato: nome, cognome_dato: cognome, cellulare_dato: cellulare, gruppo, giorno_lezione: giorno })); },
    async codaPerMe() { return ok(await sb.rpc('coda_per_me')) || { piene: [], mie: [] }; },
    async mettitiInCoda(gruppo, giorno) { return ok(await sb.rpc('mettiti_in_coda', { gruppo, giorno_lezione: giorno })); },
    async esciDallaCoda(gruppo, giorno) { ok(await sb.rpc('esci_dalla_coda', { gruppo, giorno_lezione: giorno })); },
    async chiediSostituzione(gruppo, giorno) { ok(await sb.rpc('chiedi_sostituzione', { gruppo, giorno_lezione: giorno })); },
    async accettaSostituzione(richiesta) { ok(await sb.rpc('accetta_sostituzione', { richiesta })); },
    async ritiraSostituzione(richiesta) { ok(await sb.rpc('ritira_sostituzione', { richiesta })); },
    async sostituzioni() { return ok(await sb.rpc('sostituzioni_in_corso')); },
    async squadra() { return ok(await sb.rpc('squadra')) || []; },
    async miaSquadra() { return ok(await sb.rpc('mia_squadra')) || {}; },
    async collaboratorePermessi(id, permessi) { ok(await sb.rpc('collaboratore_permessi', { collaboratore: id, permessi_dati: permessi })); },
    async compiti() { return ok(await sb.rpc('compiti_lista')) || []; },
    async compitoSalva(dati) { return ok(await sb.rpc('compito_salva', { dati })); },
    async compitoFatto(compito, fatto) { ok(await sb.rpc('compito_fatto', { compito, fatto })); },
    async compitoElimina(compito) { ok(await sb.rpc('compito_elimina', { compito })); },
    async oggi() { return ok(await sb.rpc('oggi_tocca_a_te')); },
    async impostaRiepilogo(attivo) { ok(await sb.rpc('imposta_riepilogo', { attivo })); },
    async segnaAssenza(dal, al, motivo, allenatore) { return ok(await sb.rpc('segna_assenza', { dal_dato: dal, al_dato: al, motivo_dato: motivo || null, allenatore: allenatore || null })); },
    async assenze() { return ok(await sb.rpc('assenze_elenco')) || []; },
    async annullaAssenza(assenza) { ok(await sb.rpc('annulla_assenza', { assenza })); },
    async faq() { return ok(await sb.rpc('faq')) || []; },
    async impostaFaq(domande) { ok(await sb.rpc('imposta_faq', { domande })); },
    async collaboratoreSalva(p) { return ok(await sb.rpc('collaboratore_salva', { id_dato: p.id || null, nome_dato: p.nome, email_data: p.email || null, cosa_fa_dato: p.cosa_fa || null, attivo_dato: p.attivo !== false })); },
    async impostaSegreteria(email, attiva) { ok(await sb.rpc('imposta_segreteria', { email_data: email, attiva })); },
    async storicoAppalestre() { return ok(await sb.rpc('storico_lezioni_appalestre')) || []; },
    async compensi(mese) { return ok(await sb.rpc('compensi_del_mese', { mese })); },
    async contatori(mese) { return ok(await sb.rpc('contatori_allenatori', { mese })) || []; },
    async extraElenco() { return ok(await sb.rpc('extra_elenco')) || []; },
    async segnaExtra(giorno, tipo, descrizione) { return ok(await sb.rpc('segna_extra', { giorno_dato: giorno, tipo_dato: tipo, descrizione_data: descrizione })); },
    async togliExtra(id) { ok(await sb.rpc('togli_extra', { riga: id })); },
    async decidiExtra(id, approva, importo) { ok(await sb.rpc('decidi_extra', { riga: id, approva, importo_dato: importo ?? null })); },
    async incassi(mese) { return ok(await sb.rpc('incassi_del_mese', { mese })); },
    async informativa() { return ok(await sb.rpc('informativa_da_accettare')); },
    async accettaInformativa(versione) { ok(await sb.rpc('accetta_informativa', { versione_letta: versione })); },
    async mioCertificato() { return ok(await sb.rpc('mio_certificato')); },
    async miaTessera() { return ok(await sb.rpc('mia_tessera_asi')); },
    async codiceAmico() { return ok(await sb.rpc('mio_codice_amico')); },
    async usaCodiceAmico(k) { return ok(await sb.rpc('usa_codice_amico', { codice_dato: k })); },
    async linkTessera(numero, percorso) { const p = typeof percorso === 'string' ? percorso : `${numero}.pdf`; return ok(await sb.storage.from('tessere-asi').createSignedUrl(p, 300, { download: `Tessera ASI ${numero}.pdf` })).signedUrl; },
    async caricaCertificato(file, tipo, scadenza) {
      const uid = (await sb.auth.getSession()).data.session.user.id;
      const est = (file.name.split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 5) || 'jpg';
      const percorso = `${uid}/${Date.now()}.${est}`;
      const su = await sb.storage.from('certificati').upload(percorso, file, { contentType: file.type || undefined, upsert: false });
      if (su.error) throw su.error;
      ok(await sb.rpc('carica_certificato', { percorso, tipo_certificato: tipo, scadenza, informativa: true }));
    },
    async area() { return ok(await sb.rpc('area_iscritto')); },
    async guardaCome(iscritto) { return ok(await sb.rpc('guarda_come', { iscritto })); },
    async nonCiSono(gruppo, giorno) { ok(await sb.rpc('non_ci_sono', { gruppo, giorno_lezione: giorno })); },
    async ciSono(gruppo, giorno) { ok(await sb.rpc('ci_sono', { gruppo, giorno_lezione: giorno })); },
    async prenotaRecupero(gruppo, giorno) { ok(await sb.rpc('prenota_recupero', { gruppo, giorno_lezione: giorno })); },
    async annullaRecupero(gruppo, giorno) { ok(await sb.rpc('annulla_recupero', { gruppo, giorno_lezione: giorno })); },
    async eventi() { return ok(await sb.rpc('eventi_aperti')); },
    async iscrivitiEvento(evento, d) { return ok(await sb.rpc('iscriviti_evento', { evento, compagno: d.compagno || null, cerco: !!d.cerco, esterno: !!d.esterno, esterno_cell: d.cell || null })); },
    async ritiratiEvento(evento) { return ok(await sb.rpc('ritirati_evento', { evento })); },
    async ricevutaEvento(evento, file) {
      const uid = (await sb.auth.getSession()).data.session.user.id;
      const est = (file.name.split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 5) || 'jpg';
      const percorso = `${uid}/evento-${Date.now()}.${est}`;
      const su = await sb.storage.from('ricevute').upload(percorso, file, { contentType: file.type || undefined, upsert: false });
      if (su.error) throw su.error;
      ok(await sb.rpc('ricevuta_evento', { evento, percorso }));
    },
    async salvaProfilo(taglia, club) { ok(await sb.rpc('salva_profilo', { taglia_nuova: taglia || null, club })); },
    async salvaPantaloncino(t) { ok(await sb.rpc('salva_taglia_pantaloncino', { taglia_nuova: t || null })); },
    async pak() { return ok(await sb.rpc('area_pak')); },
    async pakOfferta() { return ok(await sb.rpc('pak_offerta')); },
    async pagaProposta() { return this.chiediPagamento({ tipo: 'proposta', metodo: 'carta' }); },
    async pagaPropostaRate() { return this.chiediPagamento({ tipo: 'proposta', metodo: 'carta', a_rate: true }); },
    async pianoRateProposta(proposta, come) { return ok(await sb.rpc('piano_rate_proposta', { proposta, come: come || 'carta' })); },
    async doveGratuita() { return ok(await sb.rpc('dove_gratuita')); },
    async mieGratuite() { return ok(await sb.rpc('mie_gratuite_prenotate')); },
    async prenotaGratuita(credito, gruppo, giorno) { ok(await sb.rpc('prenota_gratuita', { credito, gruppo, giorno_lezione: giorno })); },
    async pagaEvento(evento) { return this.chiediPagamento({ tipo: 'evento', evento, metodo: 'carta' }); },
    async pagaPak() { return this.chiediPagamento({ tipo: 'pak11', metodo: 'carta' }); },
    async prenotaPak(gruppo, giorno) { ok(await sb.rpc('prenota_pak', { gruppo, giorno_lezione: giorno })); },
    async annullaPak(gruppo, giorno) { ok(await sb.rpc('annulla_pak', { gruppo, giorno_lezione: giorno })); },
    async proposta() { return ok(await sb.rpc('mia_proposta')); },
    async richiediProva(d) { ok(await sb.rpc('richiedi_prova', { nome_nuovo: d.nome, cognome_nuovo: d.cognome, cellulare_nuovo: d.cellulare, nato: d.nato, esperienza_detta: d.esperienza, sede: d.sede,
      genitore: d.genitore || null, genitore_tel: d.genitoreTel || null, consenso: !!d.consenso })); },
    async neParliamo(testo) { ok(await sb.rpc('proposta_ne_parliamo', { testo_messaggio: testo || null })); },
    async ricevutaIscrizione(file) {
      const uid = (await sb.auth.getSession()).data.session.user.id;
      const est = (file.name.split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 5) || 'jpg';
      const percorso = `${uid}/iscrizione-${Date.now()}.${est}`;
      const su = await sb.storage.from('ricevute').upload(percorso, file, { contentType: file.type || undefined, upsert: false });
      if (su.error) throw su.error;
      ok(await sb.rpc('proposta_ricevuta', { percorso }));
    },
    async avvisoEvidenza() {
      const t = Object.fromEntries((ok(await sb.from('testi').select('chiave,valore').like('chiave', 'avviso_%')) || []).map((x) => [x.chiave, x.valore]));
      return t.avviso_titolo ? { titolo: t.avviso_titolo, testo: t.avviso_testo || '', fino_al: t.avviso_fino_al || null } : null;
    },
    async salvaAvvisoEvidenza(a) {
      if (!a) { ok(await sb.from('testi').delete().in('chiave', ['avviso_titolo', 'avviso_testo', 'avviso_fino_al'])); return; }
      ok(await sb.from('testi').upsert([{ chiave: 'avviso_titolo', valore: a.titolo }, { chiave: 'avviso_testo', valore: a.testo || '' }, { chiave: 'avviso_fino_al', valore: a.fino_al || '' }], { onConflict: 'chiave' }));
    },
    async evento() {
      const t = Object.fromEntries(ok(await sb.from('testi').select('chiave,valore').like('chiave', 'evento_%')).map((x) => [x.chiave, x.valore]));
      return /^https:\/\//.test(t.evento_link || '') && t.evento_titolo ? { titolo: t.evento_titolo, testo: t.evento_testo || '', link: t.evento_link } : null;
    },
    async mioCoach() {
      const sess = (await sb.auth.getSession()).data.session;
      if (!sess) return null;
      return ok(await sb.from('coach').select('id,nome').eq('utente_id', sess.user.id).maybeSingle());
    },
    async lezioni(giorno, tutti) { return ok(await sb.rpc('lezioni_del_giorno', { giorno_richiesto: giorno, tutti: !!tutti })); },
    async lezioniDaSegnare() { return ok(await sb.rpc('mie_lezioni_senza_presenze')) || []; },
    async prossimeChiusure() { const oggi = dataISO(new Date()); return ok(await sb.from('chiusure').select('giorno,motivo').gte('giorno', oggi).lte('giorno', sposta(oggi, 60)).order('giorno')) || []; },   // 60 giorni: una pausa che inizia entro 14 giorni si vede intera
    async settimana(lunedi, sede) { return ok(await sb.rpc('settimana_lezioni', { lunedi, sede })); },
    async dettaglioLezione(gruppo, giorno) { return ok(await sb.rpc('dettaglio_lezione', { gruppo, giorno_lezione: giorno })); },
    async salvaPresenze(gruppo, giorno, presenti, assenti) { return ok(await sb.rpc('salva_presenze', { gruppo, giorno_lezione: giorno, presenti, assenti })); },
    async commentiProveLezione(gruppo, giorno) { return ok(await sb.rpc('commenti_prove_lezione', { gruppo, giorno_lezione: giorno })) || {}; },
    async commentaProva(iscritto, gruppo, giorno, testo) { ok(await sb.rpc('commenta_prova', { iscritto, gruppo, giorno_lezione: giorno, testo_dato: testo || '' })); },
    async scontoIban() {
      const r = ok(await sb.from('impostazioni').select('valore').eq('chiave', 'sconto_iban').maybeSingle());
      return r ? Number(r.valore) : SCONTO_IBAN_DEFAULT;
    },
    async chiediPagamento(corpo) {
      const { data, error } = await sb.functions.invoke('crea-pagamento', { body: corpo });
      if (error) { let m = null; try { m = (await error.context.json()).error; } catch (_e) { /* risposta non leggibile */ }
        console.error(error); throw new Error(m || 'Il pagamento non è partito. Riprova tra poco.'); }
      if (!data || !data.url) throw new Error('Il pagamento non è partito. Riprova tra poco.');
      return data.url;
    },
    async paga(abbonamento, metodo) { return this.chiediPagamento({ tipo: 'rinnovo', abbonamento, metodo }); },
    async pagaRate(abbonamento, metodo) { return this.chiediPagamento({ tipo: 'rinnovo', abbonamento, metodo, a_rate: true }); },
    async pianoRate(abbonamento, metodo) { return ok(await sb.rpc('piano_rate_rinnovo', { abbonamento, come: metodo })); },
    async mieRate() { return ok(await sb.rpc('mie_rate')) || []; },
    async pagaRata(rata, metodo) { return this.chiediPagamento({ tipo: 'rata', rata, metodo }); },
    async premi() { return ok(await sb.rpc('miei_crediti')); },
    async calendario() { return ok(await sb.rpc('calendario_tornei')); },
    async mieRichiesteTornei() { return ok(await sb.rpc('mie_richieste_tornei')) || []; },
    async richiediTorneo(codice, compagno, nota) { return ok(await sb.rpc('richiedi_torneo', { codice_dato: codice, compagno_dato: compagno || null, nota_data: nota || null })); },
    async annullaRichiestaTorneo(id) { ok(await sb.rpc('annulla_richiesta_torneo', { richiesta: id })); },
    async eventiPubblici() { return ok(await sb.rpc('eventi_pubblici')) || []; },
    async bacheca() { const r = ok(await sb.rpc('bacheca_leggi')) || { post: [] }; const post = r.post || [];
      if (post.length) { const firme = ok(await sb.storage.from('bacheca').createSignedUrls(post.map((x) => x.percorso), 3600)) || []; post.forEach((x, k) => { x.url = firme[k] && firme[k].signedUrl; }); }
      return r; },
    async pubblica(file, tipo, testo) {
      const { data: { user } } = await sb.auth.getUser(); if (!user) throw new Error('Accesso scaduto: entra di nuovo.');
      const est = tipo === 'video' ? ((file.name || '').split('.').pop() || 'mp4').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 5) || 'mp4' : (file.type === 'image/png' ? 'png' : file.type === 'image/webp' ? 'webp' : 'jpg');
      const percorso = `${user.id}/${Date.now()}.${est}`;
      const su = await sb.storage.from('bacheca').upload(percorso, file, { contentType: file.type || (tipo === 'video' ? 'video/mp4' : 'image/jpeg'), upsert: false });
      if (su.error) { console.error(su.error); throw new Error(/size|large|exceed/i.test(su.error.message) ? 'Il file è troppo grande: massimo 20 MB.' : /mime|type/i.test(su.error.message) ? 'Questo tipo di file non si può pubblicare: usa una foto o un video.' : `Caricamento non riuscito: ${su.error.message}`); }
      try { ok(await sb.rpc('bacheca_pubblica', { percorso_dato: percorso, tipo_dato: tipo, testo_dato: testo || null })); }
      catch (e) { await sb.storage.from('bacheca').remove([percorso]).catch(() => {}); throw e; }
    },
    async segnalaPost(post) { ok(await sb.rpc('bacheca_segnala', { post })); },
    async eliminaPost(post) { const percorso = ok(await sb.rpc('bacheca_elimina', { post })); if (percorso) { const r = await sb.storage.from('bacheca').remove([percorso]); if (r.error) console.error(r.error); } },
    async ripristinaPost(post) { ok(await sb.rpc('bacheca_ripristina', { post })); },
    async socioBacheca() { return ok(await sb.rpc('socio_bacheca')); },
    async socioPubblica(dati) { return ok(await sb.rpc('socio_pubblica', { dati })); },
    async fotoSocio(file) {
      const { data: { user } } = await sb.auth.getUser(); if (!user) throw new Error('Accesso scaduto: entra di nuovo.');
      const percorso = `${user.id}/${Date.now()}-${Math.random().toString(36).slice(2, 7)}.jpg`;
      const su = await sb.storage.from('foto-soci').upload(percorso, file, { contentType: file.type || 'image/jpeg', upsert: false });
      if (su.error) { console.error(su.error); throw new Error(/size|large|exceed/i.test(su.error.message) ? 'La foto è troppo grande.' : /mime|type/i.test(su.error.message) ? 'Usa una foto (JPG, PNG o WEBP).' : 'La foto non si è caricata: riprova.'); }
      return percorso; },
    async miaFoto() { return ok(await sb.rpc('mia_foto')); },
    async mieiDati() { return ok(await sb.rpc('miei_dati')); },
    async salvaMieiDati(d) { return ok(await sb.rpc('salva_miei_dati', { dati: d })); },
    async senzaLivello() { return ok(await sb.rpc('senza_livello')) || []; },
    async assegnaLivello(id, livello) { ok(await sb.rpc('assegna_livello', { iscritto: id, livello_dato: livello })); },
    async impostaMiaFoto(percorso, genitoreOk) { ok(await sb.rpc('imposta_mia_foto', { percorso: percorso || '', genitore_ok: !!genitoreOk })); },
    async caricaFotoProfilo(file) {
      const { data: { user } } = await sb.auth.getUser(); if (!user) throw new Error('Accesso scaduto: entra di nuovo.');
      const percorso = `${user.id}/${Date.now()}.jpg`;
      const su = await sb.storage.from('foto-profilo').upload(percorso, file, { contentType: 'image/jpeg', upsert: false });
      if (su.error) { console.error(su.error); throw new Error(/size|large|exceed/i.test(su.error.message) ? 'La foto è troppo grande.' : 'La foto non si è caricata: riprova.'); }
      return percorso; },
    async fotoIscritti(ids) { return ids.length ? (ok(await sb.rpc('foto_iscritti', { ids })) || {}) : {}; },
    async avvisiIscritti(ids) { return ids.length ? (ok(await sb.rpc('avvisi_iscritti', { ids })) || {}) : {}; },
    async fotoSquadra() { return ok(await sb.rpc('foto_squadra')) || {}; },
    async linkFotoProfilo(percorsi) { const p = [...new Set(percorsi.filter(Boolean))]; if (!p.length) return {};
      const firme = ok(await sb.storage.from('foto-profilo').createSignedUrls(p, 3600)) || []; const m = {}; firme.forEach((f, k) => { if (f && f.signedUrl) m[p[k]] = f.signedUrl; }); return m; },
    async linkFoto(percorsi) { const p = [...new Set(percorsi.filter(Boolean))]; if (!p.length) return {};
      const firme = ok(await sb.storage.from('foto-soci').createSignedUrls(p, 3600)) || []; const m = {}; firme.forEach((f, k) => { if (f && f.signedUrl) m[p[k]] = f.signedUrl; }); return m; },
    async risultatiTorneo(ente, codice) { return ok(await sb.rpc('risultati_torneo', { ente_dato: ente, codice_dato: codice })); },
    async storico(nome) { return ok(await sb.rpc('storico_giocatore', { nome_dato: nome })); },
    async socioTrovato() { ok(await sb.rpc('socio_trovato')); },
    async dirette() { return ok(await sb.rpc('dirette')); },
    async social() { if (!this._social) this._social = sb.rpc('social').then(ok).catch(() => ({})); return this._social; },
    async nostriGiocatori(nomi) { if (!nomi.length) return []; return ok(await sb.rpc('nostri_giocatori', { nomi })) || []; },
    async mutinersInGara() { return ok(await sb.rpc('mutiners_in_gara')); },
    async torneoLive(ente, codice) { const { data, error } = await sb.functions.invoke('torneo-live', { body: { ente, codice } });
      if (error) { let m = null; try { m = (await error.context.json()).errore; } catch (_e) { /* niente */ } throw new Error(m || 'Dati in tempo reale non disponibili adesso.'); } return data; },
    async pushChiave() { const { data, error } = await sb.functions.invoke('manda-push', { body: { azione: 'chiave' } });
      if (error || !data || !data.pubblica) { console.error(error || data); throw new Error('Le notifiche non sono ancora attive: va pubblicata la funzione "manda-push" su Supabase.'); } return data.pubblica; },
    async pushIscrivi(iscrizione, dispositivo) { const j = iscrizione.toJSON(); ok(await sb.rpc('push_iscrivi', { endpoint_dato: j.endpoint, p256dh_dato: j.keys.p256dh, auth_dato: j.keys.auth, dispositivo_dato: dispositivo || null })); },
    async pushDisiscrivi(endpoint) { ok(await sb.rpc('push_disiscrivi', { endpoint_dato: endpoint })); },
    async pushProva() { return ok(await sb.rpc('push_prova')); },
    async torneiRisultati() { return ok(await sb.rpc('tornei_con_risultati')) || []; },
    async torneo(evento) { return ok(await sb.rpc('torneo_vista', { evento })); },
    async usaCodice(codice) { return ok(await sb.rpc('usa_codice', { codice_dato: codice })); },
    async buoni(prezzo) { return ok(await sb.rpc('buoni_scalabili', { prezzo })); },
    async buonoEvento(prezzo) { return ok(await sb.rpc('buoni_scalabili_evento', { prezzo })); },
    async fipav() {
      const io = await this.io();
      const [rich, prezzo, testi] = await Promise.all([
        io ? sb.from('richieste_fipav').select('*').eq('stagione', '2026/27').eq('iscritto_id', io.id).maybeSingle() : Promise.resolve({ data: null, error: null }),
        sb.from('listino').select('prezzo,sede_id').eq('prodotto_id', 'tessera-fipav').limit(1),
        sb.from('testi').select('chiave,valore').like('chiave', 'bonifico_%')
      ]);
      const t = Object.fromEntries(ok(testi).map((x) => [x.chiave, x.valore]));
      return { richiesta: ok(rich), prezzo: Number(ok(prezzo)[0]?.prezzo ?? 22),
        bonifico: { intestatario: t.bonifico_intestatario, iban: t.bonifico_iban, causale: t.bonifico_causale_fipav } };
    },
    async fipavBonifico(file) {
      const uid = (await sb.auth.getUser()).data.user.id;
      const est = (file.name.split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '');
      const percorso = `${uid}/fipav-${Date.now()}.${est}`;
      ok(await sb.storage.from('ricevute').upload(percorso, file, { contentType: file.type || undefined }));
      return ok(await sb.rpc('richiedi_fipav', { ricevuta: percorso }));
    },
    async fipavPaga(metodo) { return this.chiediPagamento({ tipo: 'fipav', metodo }); }
    ,admin: {
      async rinnovi() {
        const [r, n, i] = await Promise.all([
          sb.from('rinnovi').select('*').order('cognome').order('nome'),
          sb.from('abbonamenti').select('id,iscritto_id,prezzo,metodo,sospeso,origine,a_rate,rate(stato,riferimento_pagamento)').eq('blocco_id', BLOCCO),
          sb.from('iscritti').select('id,livello,cellulare')
        ]);
        const liv = new Map(ok(i).map((x) => [x.id, x.livello]));
        const cel = new Map(ok(i).map((x) => [x.id, x.cellulare]));
        return { righe: ok(r).map((x) => ({ ...x, livello: liv.get(x.iscritto_id) || null, cellulare: cel.get(x.iscritto_id) || null })), nuovi: ok(n) };
      },
      async segnaPagato(abbonamento, come, importo) { return ok(await sb.rpc('rinnova_in_sede', { abbonamento, come, importo_pagato: importo })); },
      async segnaPagatoRate(abbonamento, come) { return ok(await sb.rpc('rinnova_in_sede_a_rate', { abbonamento, come })); },
      async pianoRate(abbonamento, come) { return ok(await sb.rpc('piano_rate_rinnovo', { abbonamento, come })); },
      async rateAperte() { return ok(await sb.rpc('rate_aperte')) || []; },
      async rataInSede(rata, come) { ok(await sb.rpc('rata_in_sede', { rata, come })); },
      async pagamenti(dal, al) { return ok(await sb.rpc('pagamenti_quadro', { dal_dato: dal, al_dato: al })); },
      async solleciti(chiavi) { return ok(await sb.rpc('solleciti_di', { chiavi })) || {}; },
      async senzaApp() { return ok(await sb.rpc('senza_app')) || { persone: [] }; },
      async sollecitoFatto(chiave) { return ok(await sb.rpc('sollecito_fatto', { chiave_data: chiave })); },
      async certificatiDaSollecitare() { return ok(await sb.rpc('certificati_da_sollecitare')) || []; },
      async creditoSegna(id, azione, come) { ok(await sb.rpc('credito_segna', { id_dato: id, azione, come: come || null })); },
      async exportAnagrafica() { return ok(await sb.rpc('export_anagrafica')) || []; },
      async exportAbbonamenti() { return ok(await sb.rpc('export_abbonamenti')) || []; },
      async saldiAppalestre(iscritto) { return ok(await sb.rpc('saldi_appalestre_di', { iscritto })) || []; },
      async exportSaldiAppalestre() { return ok(await sb.rpc('export_saldi_appalestre')) || []; },
      async sospendiPerRata(rata, sospendi) { ok(await sb.rpc('sospendi_abbonamento_di_rata', { rata, sospendi })); },
      async codiciEPremi() { return ok(await sb.rpc('codici_e_premi')); },
      async salvaCodice(c) { return ok(await sb.rpc('salva_codice', { codice_nuovo: c.codice, descrizione_nuova: c.descrizione, tipo_nuovo: c.tipo, importo_nuovo: c.importo, utilizzi: c.max_utilizzi, scadenza: c.scade_il, solo_nuovi: c.solo_non_iscritti, proprietario: c.proprietario || null })); },
      async chiudiCodice(codice, chiudi) { ok(await sb.rpc('chiudi_codice', { codice_dato: codice, chiudi })); },
      async gratuitaNuovo(x) { return ok(await sb.rpc('dai_gratuita_a_nuovo', { nome_dato: x.nome, cognome_dato: x.cognome, email_data: x.email, cellulare_dato: x.cellulare || null, sede: x.sede, livello_dato: x.livello || null, descrizione_data: x.perche || null, scadenza: null })); },
      async daiPremio(x) { return ok(await sb.rpc('dai_premio', { iscritto: x.iscritto, tipo_dato: x.tipo, importo_dato: x.importo, descrizione_data: x.descrizione, scadenza: x.scade_il || null })); },
      async segnaPremio(credito, usato, nota) { ok(await sb.rpc('segna_premio', { credito, usato, nota: nota || null })); },
      async togliPremio(credito) { ok(await sb.rpc('togli_premio', { credito })); },
      async prenotaGratuita(credito, gruppo, giorno) { ok(await sb.rpc('prenota_gratuita_per', { credito, gruppo, giorno_lezione: giorno })); },
      async annullaRinnovo(rinnovo) { ok(await sb.rpc('annulla_rinnovo_in_sede', { rinnovo })); },
      async promo() { return ok(await sb.from('promozioni').select('*').eq('blocco_id', BLOCCO).order('dal', { ascending: false }).limit(1).maybeSingle()); },
      async salvaPromo(p) {
        const riga = { nome: p.nome, blocco_id: BLOCCO, dal: p.dal, al: p.al, sconto_euro: p.sconto_euro, sconto_percento: p.sconto_percento, attiva: p.attiva };
        return ok(p.id ? await sb.from('promozioni').update(riga).eq('id', p.id).select().single() : await sb.from('promozioni').insert(riga).select().single());
      },
      async fipav() {
        const rich = ok(await sb.from('richieste_fipav').select('*, iscritti(nome,cognome,cellulare,livello,fipav_matricola)').order('creata_il', { ascending: false }));
        const ids = rich.map((x) => x.iscritto_id);
        const cert = ids.length ? ok(await sb.from('certificati').select('iscritto_id,tipo,scade_il').in('iscritto_id', ids)) : [];
        return rich.map((x) => ({ ...x, certificati: cert.filter((c) => c.iscritto_id === x.iscritto_id) }));
      },
      async ricevuta(percorso) { return ok(await sb.storage.from('ricevute').createSignedUrl(percorso, 120)).signedUrl; },
      async rimborsa(id, motivo) {
        const { data, error } = await sb.functions.invoke('rimborsa', { body: { tipo: 'fipav', id, motivo: motivo || null } });
        if (error) { let m = error.message; try { const j = await error.context.json(); if (j && j.error) m = j.error; } catch (_e) { /* niente dettagli */ } throw new Error(m); }
        if (data && data.error) throw new Error(data.error); return data; },
      async richiesteTornei() { return ok(await sb.rpc('richieste_tornei_elenco')) || []; },
      async gestisciRichiestaTorneo(id, stato, messaggio) { ok(await sb.rpc('gestisci_richiesta_torneo', { richiesta: id, nuovo_stato: stato, messaggio: messaggio || null })); },
      async gestisciFipav(id, modifica) { ok(await sb.from('richieste_fipav').update({ ...modifica, gestita_il: new Date().toISOString() }).eq('id', id)); },
      async iscritti() { return ok(await sb.from('iscritti').select('id,nome,cognome,sede_id,livello').eq('attivo', true).order('cognome').order('nome')); },
      async assegnaLivello(id, livello) { ok(await sb.from('iscritti').update({ livello }).eq('id', id)); },
      async certificatiDaVerificare() { return ok(await sb.rpc('certificati_da_verificare')); },
      async apriCertificato(certificato) { const p = ok(await sb.rpc('apri_certificato', { certificato })); return ok(await sb.storage.from('certificati').createSignedUrl(p, 120)).signedUrl; },
      async verificaCertificato(certificato, scadenza, tipo) { ok(await sb.rpc('verifica_certificato', { certificato, scadenza, tipo_certificato: tipo })); },
      async rifiutaCertificato(certificato, nota) { ok(await sb.rpc('rifiuta_certificato', { certificato, nota })); },
      async scheda(iscritto) { return ok(await sb.rpc('scheda_iscritto', { iscritto })); },
      async salvaIscritto(iscritto, d) { return ok(await sb.rpc('salva_iscritto', { iscritto, nome_nuovo: d.nome, cognome_nuovo: d.cognome, email_nuova: d.email, cellulare_nuovo: d.cellulare, sede: d.sede_id, livello_nuovo: d.livello || null })); },
      async aggiungiAGruppo(iscritto_id, gruppo_id) { ok(await sb.from('gruppi_iscritti').insert({ iscritto_id, gruppo_id })); },
      async togliDaGruppo(iscritto_id, gruppo_id) { ok(await sb.from('gruppi_iscritti').delete().eq('iscritto_id', iscritto_id).eq('gruppo_id', gruppo_id)); },
      async listino() { return ok(await sb.from('listino').select('prodotto_id,sede_id,prezzo')); },
      async nuovoAbbonamento(iscritto, x) { ok(await sb.rpc('nuovo_abbonamento', { iscritto, prodotto: x.prodotto, sede: x.sede, dal_giorno: x.dal, al_giorno: x.al, prezzo_pagato: x.prezzo, come: x.metodo })); },
      async impostaCompenso(coach_id, a_lezione, valido_dal) { ok(await sb.from('compensi_coach').upsert({ coach_id, a_lezione, valido_dal }, { onConflict: 'coach_id,valido_dal' })); },
      async aggiungiVoce(coach_id, giorno, importo, descrizione) { ok(await sb.from('voci_compenso').insert({ coach_id, giorno, importo, descrizione })); },
      async togliVoce(id) { ok(await sb.from('voci_compenso').delete().eq('id', id)); },
      async gruppi() { return ok(await sb.from('gruppi_riepilogo').select('*').order('sede_id', { ascending: false }).order('giorno').order('inizia').order('codice')); },
      async gruppiChiusi() { return ok(await sb.from('gruppi').select('id,codice,sede_id,giorno,inizia,formula,livello').eq('attivo', false).order('codice')); },
      async campi() { return ok(await sb.from('campi').select('sede_id,nome').order('nome')); },
      async salvaGruppo(id, d) { return ok(await sb.rpc('salva_gruppo', { gruppo: id || null, codice_nuovo: d.codice, sede: d.sede_id, campo_nome: d.campo || null, giorno_nuovo: d.giorno, inizia_nuova: d.inizia, finisce_nuova: d.finisce,
        formula_nuova: d.formula, livello_nuovo: d.livello, posti_nuovi: d.posti, allenatore: d.coach_id || null })); },
      async chiudiGruppo(gruppo) { return ok(await sb.rpc('chiudi_gruppo', { gruppo })); },
      async riapriGruppo(gruppo) { ok(await sb.rpc('riapri_gruppo', { gruppo })); },
      async chiusure() { return ok(await sb.from('chiusure').select('giorno,motivo').gte('giorno', dataISO(new Date())).order('giorno')); },
      async aggiungiChiusura(dal, al, motivo) { return ok(await sb.rpc('aggiungi_chiusura', { dal_giorno: dal, al_giorno: al || null, motivo_dato: motivo || null })); },
      async togliChiusura(giorno) { ok(await sb.rpc('togli_chiusura', { giorno_dato: giorno })); },
      async taglieEClub() { return ok(await sb.rpc('taglie_e_club')); },
      async allenatori() { return ok(await sb.rpc('allenatori')); },
      async assegnaCoach(gruppo, coach) { ok(await sb.from('gruppi').update({ coach_id: coach }).eq('id', gruppo)); },
      async emailCoach(allenatore, email) { ok(await sb.rpc('imposta_email_coach', { allenatore, nuova_email: email })); },
      async nuovoCoach(nome) { ok(await sb.from('coach').insert({ nome })); },
      async membri(gruppo) { return ok(await sb.from('gruppi_iscritti').select('iscritto_id, iscritti(nome,cognome,livello)').eq('gruppo_id', gruppo)).filter((x) => x.iscritti).map((x) => ({ ...x.iscritti, id: x.iscritto_id })); },
      async eventi() {
        const [e, r] = await Promise.all([sb.from('eventi').select('*').order('inizia', { ascending: false }).limit(40), sb.from('iscrizioni_evento').select('evento_id,pagata,ritirata,in_lista_attesa')]);
        const righe = ok(r);
        return ok(e).map((x) => { const sue = righe.filter((y) => y.evento_id === x.id && !y.ritirata);
          return { ...x, iscritti: sue.filter((y) => !y.in_lista_attesa).length, pagati: sue.filter((y) => y.pagata).length, attesa: sue.filter((y) => y.in_lista_attesa).length }; });
      },
      async canaleYoutube(url) { ok(await sb.rpc('imposta_canale_youtube', { url })); },
      async atletiMba() { return ok(await sb.rpc('atleti_mba_elenco')) || []; },
      async atletiMbaAggiungi(nome) { ok(await sb.rpc('atleti_mba_aggiungi', { nome_dato: nome })); },
      async atletiMbaTogli(id) { ok(await sb.rpc('atleti_mba_togli', { id_dato: id })); },
      async impostaSocial(instagram, youtube) { ok(await sb.rpc('imposta_social', { instagram_url: instagram, youtube_url: youtube })); },
      async salvaEvento(id, riga) { return ok(id ? await sb.from('eventi').update(riga).eq('id', id).select().single() : await sb.from('eventi').insert(riga).select().single()); },
      async iscrittiEvento(evento) { return ok(await sb.from('iscrizioni_evento').select('*, iscritti(nome,cognome,cellulare,livello)').eq('evento_id', evento).order('creata_il')); },
      async eventoPagato(id, come) { ok(await sb.from('iscrizioni_evento').update({ pagata: true, metodo: come, pagata_il: new Date().toISOString() }).eq('id', id)); },
      async eventoAmmetti(id) { ok(await sb.from('iscrizioni_evento').update({ in_lista_attesa: false }).eq('id', id)); },
      async eventoRitira(id, conIngresso) { ok(await sb.rpc('evento_ritira', { iscrizione: id, con_ingresso: !!conIngresso })); },
      async eventoAggiungi(evento, d) { ok(await sb.from('iscrizioni_evento').insert({ evento_id: evento, nome_esterno: d.nome, cellulare_esterno: d.cell || null, compagno_nome: d.compagno || null, cerca_compagno: !!d.cerca })); },
      async pakDi(iscritto) { return ok(await sb.rpc('pak_di', { iscritto })); },
      async pakRiepilogo() { return ok(await sb.rpc('pak_riepilogo')); },
      async pakUsati(abbonamento, usati, al) { ok(await sb.rpc('imposta_pak_usati', { abbonamento, usati, contati_al: al || null })); },
      async prenotaPakPer(iscritto, gruppo, giorno) { ok(await sb.rpc('prenota_pak_per', { iscritto, gruppo, giorno_lezione: giorno })); },
      async togliPakPer(iscritto, gruppo, giorno) { ok(await sb.rpc('togli_pak_per', { iscritto, gruppo, giorno_lezione: giorno })); },
      async nuovi() { return ok(await sb.rpc('nuovi_iscritti')); },
      async amiciPortati() { return ok(await sb.rpc('amici_portati')) || {}; },
      async commentiProve() { return ok(await sb.rpc('commenti_prove')) || {}; },
      async segnaAmico(iscritto, k) { return ok(await sb.rpc('segna_amico', { amico: iscritto, codice_dato: k })); },
      async prossimeLezioni(gruppo) { return ok(await sb.rpc('prossime_lezioni', { gruppo, quante: 6 })); },
      async fissaProva(proposta, gruppo, giorno) { ok(await sb.rpc('fissa_prova', { proposta, gruppo, giorno_lezione: giorno })); },
      async calcolaProposta(gruppi, prodotto, dal) { return ok(await sb.rpc('calcola_proposta', { gruppi_scelti: gruppi, prodotto, dal_giorno: dal || null })); },
      async inviaProposta(proposta, x) { ok(await sb.rpc('invia_proposta', { proposta, livello_dato: x.livello, gruppi_scelti: x.gruppi, prodotto: x.prodotto, dal_giorno: x.dal || null,
        prezzo_corso: x.prezzo, quota_tessera: x.tessera, nota: x.nota || null })); },
      async confermaAcquisto(proposta, come) { ok(await sb.rpc('conferma_acquisto', { proposta, come })); },
      async confermaAcquistoRate(proposta, come) { ok(await sb.rpc('conferma_acquisto_rate', { proposta, come })); },
      async chiudiProposta(proposta, motivo) { ok(await sb.rpc('chiudi_proposta', { proposta, motivo: motivo || null })); },
      async apriProposta(iscritto) { return ok(await sb.rpc('apri_proposta', { iscritto })); },
      async testi() { return Object.fromEntries(ok(await sb.from('testi').select('chiave,valore')).map((x) => [x.chiave, x.valore])); },
      async mutinersSeguiti(v) { ok(await sb.from('testi').upsert([{ chiave: 'mutiners_seguiti', valore: String(v || '').slice(0, 300) }], { onConflict: 'chiave' })); },
      async salvaTesti(t) { ok(await sb.from('testi').upsert(Object.entries(t).map(([chiave, valore]) => ({ chiave, valore })))); },
      async avvisi() { return ok(await sb.from('notifiche').select('*').eq('per_ruolo', 'admin').order('creata_il', { ascending: false }).limit(60)); },
      async emailStato() { return ok(await sb.rpc('email_stato')); },
      async emailImposta(accese, alResponsabile) { ok(await sb.rpc('email_imposta', { accese, anche_al_responsabile: alResponsabile })); },
      async emailProva() { return ok(await sb.rpc('email_prova')); },
      async promemoriaStato() { return ok(await sb.rpc('promemoria_stato')); },
      async promemoriaAdesso() { return ok(await sb.rpc('promemoria_adesso')); },
      async asiStato() { return ok(await sb.rpc('asi_stato')); },
      async asiPersona(id) { return ok(await sb.rpc('asi_persona', { iscritto: id })); },
      async asiPersonaImposta(id, cf, qualifica) { ok(await sb.rpc('asi_persona_imposta', { iscritto: id, cf: cf || null, qualifica })); },
      async asiImposta(x) { ok(await sb.rpc('asi_imposta', { attivo: x.attivo, codice: x.codice_affiliazione, disciplina: x.disciplina_id, tipo: x.tipo_tessera, qualifica: x.qualifica, stagione: x.stagione })); },
      async asi(azione, iscritto) {
        const { data, error } = await sb.functions.invoke('tessera-asi', { body: { azione, iscritto: iscritto || null } });
        if (error) { let m = null; try { m = (await error.context.json()).error; } catch (_e) { /* risposta non leggibile */ }
          throw new Error(m || 'La funzione "tessera-asi" non risponde: controlla che sia pubblicata su Supabase con la verifica JWT spenta.'); }
        return data;
      },
      async torneoImporta(evento) { return ok(await sb.rpc('torneo_importa_coppie', { evento })); },
      async torneoCoppia(evento, nome, squadra) { return ok(await sb.rpc('torneo_coppia', { evento, nome_dato: nome, squadra: squadra || null })); },
      async torneoTogliCoppia(squadra) { ok(await sb.rpc('torneo_togli_coppia', { squadra })); },
      async torneoGironi(evento, quanti) { return ok(await sb.rpc('torneo_crea_gironi', { evento, quanti })); },
      async torneoFinali(evento, passano) { return ok(await sb.rpc('torneo_crea_finali', { evento, passano: passano || null })); },
      async torneoTabellone(evento, nome, da, a) { return ok(await sb.rpc('torneo_crea_tabellone', { evento, nome_dato: nome, da, a })); },
      async torneoRisultato(partita, a, b) { ok(await sb.rpc('torneo_risultato', { partita, a, b })); },
      async torneoRisultatoSet(partita, a, b) { ok(await sb.rpc('torneo_risultato_set', { partita, a, b })); },
      async torneoFormato(evento, gironi, finali) { ok(await sb.rpc('torneo_formato', { evento, gironi, finali })); },
      async torneoMostraPartite(evento, si) { ok(await sb.rpc('torneo_mostra_partite', { evento, si })); },
      async torneoProgramma(evento, campi, minuti, schema) { ok(await sb.rpc('torneo_programma', { evento, campi_dati: campi, minuti, schema })); },
      async ingressiApp() { return ok(await sb.rpc('ingressi_app')); },
      async torneoGironiScelti(evento, scelte) { return ok(await sb.rpc('torneo_crea_gironi_scelti', { evento, scelte })); },
      async torneoAzzera(evento, cosa) { ok(await sb.rpc('torneo_azzera', { evento, cosa })); },
      async socioTogli(utente) { ok(await sb.rpc('socio_togli', { utente })); },
      async aggiornaRisultati() {
        const { data, error } = await sb.functions.invoke('leggi-risultati', { body: {} });
        if (error) { let m = null; try { m = (await error.context.json()).error; } catch (_e) { /* risposta non leggibile */ }
          throw new Error(m || 'La funzione "leggi-risultati" non risponde: controlla che sia pubblicata su Supabase con la verifica JWT spenta.'); }
        return data; },
      async aggiornaCalendario() {
        const { data, error } = await sb.functions.invoke('leggi-calendari', { body: {} });
        if (error) { let m = null; try { m = (await error.context.json()).error; } catch (_e) { /* risposta non leggibile */ }
          throw new Error(m || 'La funzione "leggi-calendari" non risponde: controlla che sia pubblicata su Supabase con la verifica JWT spenta.'); }
        return data;
      },
      async emailInvia() {
        const { data, error } = await sb.functions.invoke('manda-email', { body: {} });
        if (error) { let m = null; try { m = (await error.context.json()).error; } catch (_e) { /* risposta non leggibile */ } console.error(error);
          throw new Error(m || 'La funzione "manda-email" non risponde: controlla che sia pubblicata su Supabase con la verifica JWT spenta.'); }
        return data || { inviate: 0, fallite: 0 };
      },
      async avvisiLetti() { ok(await sb.from('notifiche').update({ letta_il: new Date().toISOString() }).eq('per_ruolo', 'admin').is('letta_il', null)); }
    }
  };
}

function apiDemo() {
  const gDemo = (n) => dataISO(new Date(Date.now() + n * 864e5));
  let demoRichTornei = [
    { id: 'rt1', codice: 'f18F', torneo: 'Campionato Italiano per società Bronze', genere: 'F', dal: gDemo(18), citta: 'Modena', compagno: 'Chiara Riva', nota: null, stato: 'nuova', nome: 'Giulia', cognome: 'Bassi', matricola: '204511', fipav_scade_il: '2027-06-30', cert_agonistico: '2027-05-02', creata_il: new Date(Date.now() - 864e5).toISOString() },
    { id: 'rt2', codice: 'f18F', torneo: 'Campionato Italiano per società Bronze', genere: 'F', dal: gDemo(18), citta: 'Modena', compagno: 'Giulia Bassi', nota: 'Se possibile nello stesso girone', stato: 'nuova', nome: 'Chiara', cognome: 'Riva', matricola: null, fipav_scade_il: null, cert_agonistico: '2026-11-30', creata_il: new Date(Date.now() - 5 * 36e5).toISOString() },
    { id: 'rt3', codice: 'f45M', torneo: 'Campionato Italiano per società Silver', genere: 'M', dal: gDemo(45), citta: 'Mantova', compagno: null, nota: 'Cerco compagno', stato: 'iscritta', nome: 'Luca', cognome: 'Neri', matricola: '198877', fipav_scade_il: '2027-06-30', cert_agonistico: '2027-01-20', creata_il: new Date(Date.now() - 3 * 864e5).toISOString() }];
  const demoCommenti = {};
  let dentro = false, pagato = false, fipav = null, ruolo = 'iscritto', demoNuovo = null; const demoPak = new Set(); const demoProfilo = { taglia: null, club: null };
  const demoFoto = (colore, scritta) => 'data:image/svg+xml,' + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 300"><rect width="400" height="300" fill="${colore}"/><circle cx="310" cy="70" r="34" fill="#fff" opacity=".7"/><text x="200" y="165" font-family="Arial" font-size="24" font-weight="bold" text-anchor="middle" fill="#343755">${scritta}</text></svg>`);
  const dp = (id, a, b, pa, pb, turno = 1) => ({ id, turno, a, b, punti_a: pa, punti_b: pb });
  const demoTorneo = { evento: { id: 'e1', nome: 'Torneo Misto della Befana', formato_gironi: 'set21', formato_finali: 'set21', campi: 2, minuti_partita: 20, schema_tabelloni: 'u2', partite_visibili: true, inizia: new Date(Date.now() + 12 * 864e5).toISOString() },
    squadre: ['Rossi G. / Conti L.', 'Bianchi S. / Serra M.', 'Ferri M. / Galli P.', 'Greco E. / Marini D.', 'Riva C. / Villa A.', 'Neri F. / Costa T.'].map((nome, k) => ({ id: 's' + k, nome, girone: k < 3 ? 'A' : 'B' })),
    gironi: [{ nome: 'A', classifica: [{ posizione: 1, nome: 'Rossi G. / Conti L.', giocate: 2, vinte: 2, perse: 0, fatti: 42, subiti: 31 }, { posizione: 2, nome: 'Ferri M. / Galli P.', giocate: 1, vinte: 0, perse: 1, fatti: 15, subiti: 21 }, { posizione: 3, nome: 'Bianchi S. / Serra M.', giocate: 1, vinte: 0, perse: 1, fatti: 16, subiti: 21 }],
        partite: [dp('m1', 'Rossi G. / Conti L.', 'Bianchi S. / Serra M.', 21, 16), dp('m2', 'Rossi G. / Conti L.', 'Ferri M. / Galli P.', 21, 15), dp('m3', 'Bianchi S. / Serra M.', 'Ferri M. / Galli P.', null, null)] },
      { nome: 'B', classifica: [{ posizione: 1, nome: 'Greco E. / Marini D.', giocate: 1, vinte: 1, perse: 0, fatti: 21, subiti: 18 }, { posizione: 2, nome: 'Neri F. / Costa T.', giocate: 0, vinte: 0, perse: 0, fatti: 0, subiti: 0 }, { posizione: 3, nome: 'Riva C. / Villa A.', giocate: 1, vinte: 0, perse: 1, fatti: 18, subiti: 21 }],
        partite: [dp('m4', 'Greco E. / Marini D.', 'Riva C. / Villa A.', 21, 18), dp('m5', 'Greco E. / Marini D.', 'Neri F. / Costa T.', null, null), dp('m6', 'Riva C. / Villa A.', 'Neri F. / Costa T.', null, null)] }], finali: [], podio: [] };
  const COPPIE_DEMO = demoTorneo.squadre.map((s) => s.nome);
  const demoClassifica = () => { for (const g of demoTorneo.gironi) { const righe = demoTorneo.squadre.filter((s) => s.girone === g.nome).map((s) => ({ nome: s.nome, giocate: 0, vinte: 0, perse: 0, fatti: 0, subiti: 0 }));
    const somma = (v, uno) => Array.isArray(v) ? v.reduce((s, n) => s + n, 0) : uno;
    for (const x of g.partite) { if (x.punti_a == null) continue; const ra = righe.find((r) => r.nome === x.a), rb = righe.find((r) => r.nome === x.b); if (!ra || !rb) continue;
      const fa = somma(x.set_a, x.punti_a), fb = somma(x.set_b, x.punti_b); ra.giocate++; rb.giocate++; ra.fatti += fa; ra.subiti += fb; rb.fatti += fb; rb.subiti += fa; if (x.punti_a > x.punti_b) { ra.vinte++; rb.perse++; } else { rb.vinte++; ra.perse++; } }
    righe.sort((p, q) => q.vinte - p.vinte || (q.fatti - q.subiti) - (p.fatti - p.subiti) || p.nome.localeCompare(q.nome)); g.classifica = righe.map((r, k) => ({ posizione: k + 1, ...r })); } };
  const demoGironi = (mappa) => { demoTorneo.squadre.forEach((s) => { s.girone = mappa[s.id] || null; }); let n = 0;
    demoTorneo.gironi = [...new Set(Object.values(mappa))].sort().map((l) => { const sq = demoTorneo.squadre.filter((s) => s.girone === l), partite = [];
      for (let i = 0; i < sq.length; i++) for (let j = i + 1; j < sq.length; j++) partite.push(dp('m' + (++n), sq[i].nome, sq[j].nome, null, null)); return { nome: l, classifica: [], partite }; });
    demoTorneo.finali = []; demoTorneo.podio = []; demoTorneo.terzo_posto = null; demoClassifica(); return n; };
  let demoSocio = null; const demoFotoSoci = {}; const demoBacheca = [{ id: 'b1', tipo: 'foto', testo: 'Finale del torneo di novembre!', url: demoFoto('#fef18c', 'Foto di esempio'), creato_il: new Date(Date.now() - 2 * 36e5).toISOString(), autore: 'Luca C.', mio: false, segnalato_da_me: false, segnalazioni: 0, nascosto: false },
    { id: 'b2', tipo: 'foto', testo: 'Gruppo del martedì sera', url: demoFoto('#9ad1d4', 'Foto di esempio'), creato_il: new Date(Date.now() - 26 * 36e5).toISOString(), autore: 'Sara B.', mio: false, segnalato_da_me: false, segnalazioni: 3, nascosto: true }];
  let demoRate = []; const demoPremi = [{ id: 'p0', tipo: 'buono_euro', importo: 5, nome: 'Buono da 5 euro', descrizione: 'Regalo di benvenuto nell\'app: 5 euro in meno su un torneo o sul tuo corso, pagando in app (non a rate)', scade_il: '2027-08-31' }, { id: 'p1', tipo: 'buono_euro', importo: 10, nome: 'Buono da 10 euro', descrizione: 'Secondo posto al torneo di novembre', scade_il: '2027-08-31' }];
  const pianoDemo = (listino, metodo) => { if (listino < 200) return { possibile: false, motivo: 'Sotto i 200 euro si paga in un\'unica soluzione' };
    const pct = metodo === 'sepa' ? 3 : 6, tot = Math.round(listino * (100 + pct)) / 100, parti = listino > 400 ? [40, 35, 25] : [60, 40], date = [null, '2027-03-03', '2027-04-13'];
    return { possibile: true, listino, maggiorazione: pct, totale: tot, rate: parti.map((q, k) => ({ numero: k + 1, importo: Math.round(tot * q) / 100, scade_il: date[k] })) }; };
  const traGiorni = (n, ora) => { const d = new Date(Date.now() + n * 864e5); d.setHours(ora, 0, 0, 0); return d.toISOString(); };
  const demoEv = { ingressi: 0, mie: {}, lista: [
    { id: 'e1', tipo: 'torneo', nome: 'Torneo Misto della Befana', sede_id: 'modena', inizia: traGiorni(12, 9), finisce: null, quota: 25, max_coppie: 24, categoria: 'misto', descrizione: 'Set unico a 21, pacco gara per tutti.', link_esterno: null, iscrizioni_aperte: true, annullato: false, iscritti: 30 },
    { id: 'e2', tipo: 'camp', nome: 'Carnival Camp', sede_id: 'modena', inizia: traGiorni(40, 9), finisce: traGiorni(44, 18), quota: 180, max_coppie: 20, categoria: null, descrizione: 'Cinque mattine di allenamento intensivo.', link_esterno: null, iscrizioni_aperte: true, annullato: false, iscritti: 20 }],
    righe: { e1: [{ id: 'r1', iscritto_id: 'i1', nome_esterno: null, cellulare_esterno: null, compagno_nome: 'Marta Ferri', cerca_compagno: false, pagata: true, metodo: 'bonifico', ritirata: false, in_lista_attesa: false, ricevuta_path: null, creata_il: new Date().toISOString(), iscritti: { nome: 'Luca', cognome: 'Conti', cellulare: '333 0000001', livello: 'game' } },
      { id: 'r2', iscritto_id: 'i2', nome_esterno: null, cellulare_esterno: null, compagno_nome: 'Luca Conti', cerca_compagno: false, pagata: false, metodo: null, ritirata: false, in_lista_attesa: false, ricevuta_path: 'demo/r.jpg', creata_il: new Date().toISOString(), iscritti: { nome: 'Marta', cognome: 'Ferri', cellulare: '333 0000002', livello: null } },
      { id: 'r3', iscritto_id: null, nome_esterno: 'Giorgio Sala', cellulare_esterno: '333 0000003', compagno_nome: null, cerca_compagno: true, pagata: false, metodo: null, ritirata: false, in_lista_attesa: true, ricevuta_path: null, creata_il: new Date().toISOString(), iscritti: null }], e2: [] } };
  const giornoFeriale = (() => { const d = new Date(); while (d.getDay() === 0 || d.getDay() === 6) d.setDate(d.getDate() + 1); return dataISO(d); })();
  const demoMieCode = [], demoCoda = [{ id: 'q1', gruppo: 'g2', giorno: giornoFeriale, iscritto_id: 'r-1', nome: 'Martina', cognome: 'Bassi', livello: 'game', priorita: false, t: 1 },
    { id: 'q2', gruppo: 'g2', giorno: giornoFeriale, iscritto_id: 'r-2', nome: 'Stefano', cognome: 'Orlandi', livello: 'game', priorita: false, t: 2 }];
  const demoOspiti = {}, demoChiRecupera = [{ id: 'r-1', nome: 'Martina', cognome: 'Bassi', livello: 'game', quanti: 1 }, { id: 'r-2', nome: 'Stefano', cognome: 'Orlandi', livello: 'game', quanti: 2 }];
  const demoCercati = demoChiRecupera.concat([{ id: 'x1', nome: 'Sara', cognome: 'Bianchi', livello: 'game' }, { id: 'x2', nome: 'Luca', cognome: 'Conti', livello: 'skill' }]);
  const demoPresenze = {}, demoSalvate = {}, demoAvvisi = new Set(), demoRecuperi = [], demoAnnulli = {}, demoAllenatore = {}, demoTitolare = {}, demoCompensi = {}, demoCert = { valido: '2026-11-10', attesa: false };
  let demoVoci = [{ id: 'v1', coach_id: 'c1', giorno: dataISO(new Date()), importo: 60, descrizione: 'Torneo di Halloween' }];
  let demoExtra = [{ id: 'e1', coach_id: 'c2', coach: 'Biga', giorno: dataISO(new Date()), tipo: 'delegato', descrizione: 'Delegato FIPAV al torneo di Carpi', stato: 'in_attesa', importo: null }];
  const demoSquadra = [{ id: 'k1', nome: 'Davis', email: 'mutinabeachacademy@gmail.com', cosa_fa: 'Allenatore', allenatore: true, attivo: true, io: true, in_app: true, segreteria: false },
    { id: 'k2', nome: 'Biga', email: 'biga@esempio.it', cosa_fa: 'Allenatore', allenatore: true, attivo: true, in_app: true, segreteria: false },
    { id: 'k3', nome: 'Lorena Nania', email: 'lorena@esempio.it', cosa_fa: 'Social', allenatore: false, attivo: true, in_app: true, segreteria: false },
    { id: 'k4', nome: 'Virginia', email: null, cosa_fa: 'Tornei, eventi e community', allenatore: false, attivo: true, in_app: false, segreteria: false },
    { id: 'k5', nome: 'Max', email: 'max@esempio.it', cosa_fa: 'Allenatore', allenatore: true, attivo: true, in_app: true, segreteria: false, permessi: [] }];
  const gg = (n) => dataISO(new Date(Date.now() + n * 864e5));
  let demoAvviso = { titolo: 'Domani a Mutina c\'è la Serie A', testo: 'Dalle 9:30 a Mutina Beach. Vieni a fare il tifo!', fino_al: new Date(Date.now() + 864e5).toISOString() };
  const demoDati = { codice_fiscale: '', sesso: null, nato_il: '1995-01-01', luogo_nascita: '', via: '', civico: '', cap: '', comune: '', provincia: '', minorenne: false };
  const demoMiaFoto = { percorso: null, iscritto: true, squadra: false, minorenne: false, genitore_ok: false, nome: 'Giulia', cognome: 'Bertolani' };
  const demoAggiornamenti = [{ id: 'u1', compito_id: 't1', testo: 'Chiesto il preventivo a due fornitori', autore: 'Davis', creato_il: new Date(Date.now() - 864e5).toISOString(), mio: true }];
  const demoCompiti = [{ id: 't1', titolo: 'Ordinare i palloni nuovi', scade_il: gg(0), assegnato_a: 'k1', ripeti: 'no', privato: false, scritto_da_me: true, fatto_il: null, nota: '20 Mikasa per Modena', tipo: 'progetto', stato: 'in_corso', importante: true, checklist: [{ t: 'Chiedere il preventivo', f: true }, { t: 'Scegliere il modello', f: false }, { t: 'Ordinare', f: false }] },
    { id: 't2', titolo: 'Locandina torneo di Natale', etichetta: 'Tornei', coinvolti: ['k3'], coinvolti_nomi: ['Lorena Nania'], scade_il: gg(-1), assegnato_a: 'k4', ripeti: 'no', privato: false, scritto_da_me: true, fatto_il: null, nota: null },
    { id: 't3', etichetta: 'Social', titolo: 'Post Instagram risultati Club Series', scade_il: gg(2), assegnato_a: 'k3', ripeti: 'settimanale', privato: false, scritto_da_me: true, fatto_il: null, nota: null },
    { id: 't4', titolo: 'Controllare le presenze della settimana', scade_il: gg(1), assegnato_a: 'k1', ripeti: 'settimanale', privato: false, scritto_da_me: true, fatto_il: null, nota: null },
    { id: 't5', titolo: 'Fisioterapista', scade_il: gg(3), assegnato_a: 'k1', ripeti: 'no', privato: true, scritto_da_me: true, fatto_il: null, nota: null }];
  const demoAssenze = []; let demoRiepilogo = true;
  let demoFaq = [{ d: 'Come prenoto la lezione di prova?', r: 'Dall\'app: entra con la tua email e tocca "Prova gratuita".' }, { d: 'Come funzionano i recuperi?', r: 'Avvisa prima della lezione con "Non ci sono": poi prenoti il recupero dall\'app, in un gruppo del tuo livello o inferiore.' }];
  const demoSost = [{ id: 's0', stato: 'richiesta', gruppo_id: 'g3', codice: 'G39', giorno: dataISO(new Date(Date.now() + 2 * 864e5)), inizia: '18:30', finisce: '20:00', sede_id: 'modena', campo: 'Campo 3', formula: 'standard', livello: 'skill', chiesta_da: 'Claudio', accettata_da: null, mia: false, accettata_da_me: false, urgente: false }];
  const fine = new Date(Date.now() + 14 * 864e5 + 5 * 36e5);
  return {
    async sessione() { return dentro ? { user: { email: 'giulia@esempio.it' } } : null; },
    async mandaCodice() {},
    async verificaCodice(_e, token) { if (!/^\d{6}$/.test(token)) throw new Error('Il codice ha 6 cifre'); dentro = true; },
    async entraConPin(_e, pin) { if (!/^\d{6}$/.test(pin)) throw new Error('Il PIN ha 6 cifre'); dentro = true; },
    async impostaPin(pin) { if (!/^\d{6}$/.test(pin)) throw new Error('Il PIN ha 6 cifre'); },
    async compitoStato(id, stato) { const c = demoCompiti.find((x) => x.id === id); if (c) { c.stato = stato; c.tipo = 'progetto'; c.fatto_il = stato === 'fatto' ? new Date().toISOString() : null; } },
    async aggiornamenti(id) { return demoAggiornamenti.filter((u) => u.compito_id === id).slice().reverse(); },
    async aggiungiAggiornamento(id, testo) { if (!testo) throw new Error('Scrivi l\'aggiornamento'); demoAggiornamenti.push({ id: 'u' + Date.now(), compito_id: id, testo, autore: 'Davis', creato_il: new Date().toISOString(), mio: true }); },
    async compitoChecklist(id, voci) { const c = demoCompiti.find((x) => x.id === id); if (c) c.checklist = voci.filter((v) => String(v.t || '').trim()); return c ? c.checklist : []; },
    async creaMiaScheda() { return 'i1'; },
    async esci() { dentro = false; ruolo = 'iscritto'; },
    async entraDaResponsabile() { dentro = true; ruolo = 'admin'; },
    async entraDaCoach() { dentro = true; ruolo = 'coach'; },
    async entraDaNuovo() { dentro = true; ruolo = 'nuovo'; demoNuovo = null; },
    async entraDaPak() { dentro = true; ruolo = 'pak'; },
    async salvaProfilo(taglia, club) { demoProfilo.taglia = taglia || null; demoProfilo.club = club; },
    async salvaPantaloncino(t) { demoProfilo.pantaloncino = t || null; },
    async pakOfferta() { return ruolo === 'pak' ? { puo: !demoPak.comprato, prodotto_id: 'pak11-standard', sede_id: 'modena', prezzo: 215, fino_al: '2027-08-01' } : null; },
    async pagaProposta() { demoNuovo.stato = 'acquistata'; return null; },
    async pagaPropostaRate() { demoNuovo.stato = 'acquistata'; return null; },
    async pianoRateProposta(_p, come) { const corso = 350, pct = come === 'sepa' ? 3 : 6, tot = Math.round(corso * (100 + pct)) / 100, g = (n) => dataISO(new Date(Date.now() + n * 864e5));
      const rate = [40, 35, 25].map((q, k) => ({ numero: k + 1, importo: Math.round(tot * q) / 100, scade_il: k ? g(30 * k) : null })); return { possibile: true, corso, maggiorazione: pct, totale: tot, tessera: 35, oggi: rate[0].importo + 35, rate }; },
    async mieGratuite() { return []; },
    async doveGratuita() { const g = (n) => dataISO(new Date(Date.now() + n * 864e5)); return { motivo: null, lezioni: [{ gruppo_id: 'g1', codice: 'G12', giorno: g(2), inizia: '18:30', finisce: '20:00', sede_id: 'modena', campo: 'Campo 2', coach: 'Simone', liberi: 1 }, { gruppo_id: 'g2', codice: 'G27', giorno: g(5), inizia: '20:00', finisce: '21:30', sede_id: 'modena', campo: 'Campo 1', coach: 'Claudio', liberi: 2 }] }; },
    async prenotaGratuita(credito) { const k = demoPremi.findIndex((x) => x.id === credito); if (k >= 0) demoPremi.splice(k, 1); },
    async pagaEvento(id) { demoEv.mie[id].pagata = true; return null; },
    async pagaPak() { demoPak.comprato = true; return null; },
    async eventi() {
      if (ruolo === 'nuovo') return null;
      return { ingressi: demoEv.ingressi, bonifico: { intestatario: 'Mutina Beach Academy SSDaRL', iban: 'IT00 X000 0000 0000 0000 0000 000' },
        eventi: demoEv.lista.filter((e) => e.iscrizioni_aperte && !e.annullato).map((e) => { const m = demoEv.mie[e.id]; const occ = e.iscritti + (m && !m.lista_attesa ? (m.ospite ? 2 : 1) : 0);
          return { id: e.id, tipo: e.tipo, nome: e.nome, sede_id: e.sede_id, inizia: e.inizia, finisce: e.finisce, quota: e.quota, categoria: e.categoria, descrizione: e.descrizione, link: e.link_esterno, aperte: true,
            posti: e.max_coppie == null ? null : e.tipo === 'torneo' ? e.max_coppie * 2 : e.max_coppie, occupati: occ, mia: m ? { ...m, da_pagare: m.pagata ? 0 : e.quota * (m.ospite ? 2 : 1) } : null }; }) };
    },
    async iscrivitiEvento(id, d) { const e = demoEv.lista.find((x) => x.id === id); const pieno = e.max_coppie != null && e.iscritti >= (e.tipo === 'torneo' ? e.max_coppie * 2 : e.max_coppie);
      const conIngresso = !pieno && e.tipo === 'torneo' && demoEv.ingressi > 0; if (conIngresso) demoEv.ingressi--;
      demoEv.mie[id] = { id: 'm' + id, pagata: conIngresso, lista_attesa: pieno, cerca: !d.compagno, ricevuta_inviata: false, compagno: d.compagno || null, ospite: !!d.esterno };
      return { lista_attesa: pieno, con_ingresso: conIngresso }; },
    async ritiratiEvento(id) { const m = demoEv.mie[id]; delete demoEv.mie[id]; const n = m && m.pagata ? (m.ospite ? 2 : 1) : 0; demoEv.ingressi += n; return n; },
    async ricevutaEvento(id) { demoEv.mie[id].ricevuta_inviata = true; },
    async pak() {
      if (ruolo !== 'pak') return null;
      const tra = (n) => dataISO(new Date(Date.now() + n * 864e5)); const base = { sede_id: 'modena', formula: 'standard', livello: 'skill', iniziata: false, annullata: false };
      const slot = [{ ...base, gruppo_id: 's1', codice: 'G34', giorno: tra(1), inizia: '18:30', finisce: '20:00', campo: 'Campo 3', coach: 'Simone', liberi: 2 },
        { ...base, gruppo_id: 's2', codice: 'G33', giorno: tra(3), inizia: '18:30', finisce: '20:00', campo: 'Campo 3', coach: 'Simone', liberi: 1 },
        { ...base, gruppo_id: 's3', codice: 'G17', giorno: tra(6), inizia: '19:00', finisce: '20:30', campo: 'Campo 1', coach: 'Stefania', sede_id: 'mantova', livello: 'first', liberi: 4 }];
      const mie = slot.filter((s) => demoPak.has(s.gruppo_id));
      const piu = demoPak.comprato ? 11 : 0;
      return { attivo: true, totali: 11 + piu, usati: 9, prenotati: mie.length, rimasti: 2 + piu - mie.length, scade_il: '2027-05-20', da_caricare: false, senza_livello: false, prenotazioni: mie, dove: slot.filter((s) => !demoPak.has(s.gruppo_id)) };
    },
    async prenotaPak(gruppo) { demoPak.add(gruppo); },
    async annullaPak(gruppo) { demoPak.delete(gruppo); },
    async proposta() {
      if (ruolo !== 'nuovo' || !demoNuovo || demoNuovo.stato === 'acquistata') return null;
      const s = demoNuovo.stato; const tra = (n) => dataISO(new Date(Date.now() + n * 864e5));
      return { id: 'pn', stato: s, esperienza: demoNuovo.esperienza, sede_id: demoNuovo.sede, segreteria: null,
        prova: s === 'prova_richiesta' ? null : { giorno: tra(s === 'prova_fissata' ? 2 : -1), inizia: '18:30', finisce: '20:00', campo: 'Campo 3', sede_id: 'modena', coach: 'Claudio', annullata: false },
        proposta: s === 'proposta_inviata' || s === 'ne_parliamo' ? { prodotto_id: 'standard-1-quadrimestre', lezioni: 4, dal: tra(6), al: '2027-01-22', prezzo: 73, tessera: 35, totale: 108, nota: 'Ti aspettiamo in campo!',
          gruppi: [{ giorno: 2, inizia: '20:00', finisce: '21:30', campo: 'Campo 1', sede_id: 'modena', coach: 'Simone', formula: 'standard' }] } : null,
        messaggio: demoNuovo.messaggio || null, ricevuta_inviata: !!demoNuovo.ricevuta, bonifico: { intestatario: 'Mutina Beach Academy SSDaRL', iban: 'IT00 X000 0000 0000 0000 0000 000' } };
    },
    async richiediProva(d) { demoNuovo = { ...d, stato: 'prova_richiesta' }; },
    async demoAvanti() { const passi = ['prova_richiesta', 'prova_fissata', 'in_valutazione', 'proposta_inviata']; const k = passi.indexOf(demoNuovo.stato); if (k >= 0 && k < passi.length - 1) demoNuovo.stato = passi[k + 1]; },
    async neParliamo(testo) { demoNuovo.stato = 'ne_parliamo'; demoNuovo.messaggio = testo; },
    async ricevutaIscrizione() { demoNuovo.ricevuta = true; },
    async informativa() { return ruolo !== 'iscritto' || demoCert.informativa ? null : { versione: 'demo', testo: 'Chi tratta i tuoi dati\nMutina Beach Academy SSDaRL.\n\nQuali dati\nNome, contatti, abbonamenti, presenze e certificato medico.\n\nI tuoi diritti\nPuoi chiedere di vedere, correggere o cancellare i tuoi dati.' }; },
    async accettaInformativa() { demoCert.informativa = true; },
    async codiceAmico() { return { codice: 'SARA-4821', portati: 2, premiati: 1, in_attesa: ['Marco'] }; },
    async usaCodiceAmico() { return 'Sara'; },
    async miaTessera() { return ruolo === 'nuovo' ? null : { nome: 'Sara', cognome: 'Bianchi', codice_fiscale: 'BNCSRA95A41F257X', nato_il: '1995-01-01', luogo_nascita: 'Modena', numero: '1234567', stagione: '2026/27', emessa_il: '2026-09-21', valida_fino: '2027-08-31', tipo: 'B', qualifica: 'Atleta', disciplina: 'Beach volley', settore: 'Settore Beach Volley', societa: 'Mutina Beach Academy SSDaRL', codice_affiliato: 'EMI-MO0283' }; },
    async mioCertificato() { return { valido_fino_al: ruolo === 'nuovo' ? null : demoCert.valido, in_verifica: demoCert.attesa, da_rifare: null }; },
    async caricaCertificato(_f, _t, scadenza) { demoCert.attesa = true; if (scadenza) demoCert.valido = scadenza; },
    async annullaLezione(gruppo, giorno, motivo) { demoAnnulli[giorno + gruppo] = motivo; },
    async ripristinaLezione(gruppo, giorno) { delete demoAnnulli[giorno + gruppo]; },
    async allenatoriPerLezione() { return [{ id: 'c2', nome: 'Biga' }, { id: 'c3', nome: 'Claudio' }, { id: 'c1', nome: 'Davis' }]; },
    async cambiaAllenatore(gruppo, giorno, allenatore, sempre) {
      if (sempre && ruolo !== 'admin') throw new Error('Solo il responsabile può cambiare l\'allenatore del gruppo');
      const nomi = { c1: 'Davis', c2: 'Biga', c3: 'Claudio' }; const nome = nomi[allenatore] || allenatore || null;
      if (sempre) { demoTitolare[gruppo] = nome; Object.keys(demoAllenatore).filter((k) => k.endsWith(gruppo) && k >= giorno && demoAllenatore[k] === nome).forEach((k) => delete demoAllenatore[k]); }
      else demoAllenatore[giorno + gruppo] = nome; },
    async chiHaRecuperi() { return demoChiRecupera.filter((x) => x.quanti > 0); },
    async cercaPerLezione(testo) { const t = String(testo || '').toLowerCase(); return t.length < 2 ? [] : demoCercati.filter((x) => `${x.cognome} ${x.nome}`.toLowerCase().includes(t)).slice(0, 12); },
    async aggiungiPerUnGiorno(iscritto, gruppo, giorno) { const x = demoCercati.find((y) => y.id === iscritto) || { id: iscritto, nome: 'Ospite', cognome: '' };
      const k = giorno + gruppo; demoOspiti[k] = (demoOspiti[k] || []).filter((y) => y.id !== iscritto).concat([{ id: x.id, nome: x.nome, cognome: x.cognome, livello: x.livello || null, cellulare: null, certificato: 'valido', presenza: 'prenotato', recupero: false, extra: true }]); },
    async togliPerUnGiorno(iscritto, gruppo, giorno) { const k = giorno + gruppo; demoOspiti[k] = (demoOspiti[k] || []).filter((y) => y.id !== iscritto); },
    async mettiInCodaNuovo(nome, cognome, cellulare, gruppo, giorno) { if (!String(nome).trim()) throw new Error('Scrivi almeno il nome');
      demoCoda.push({ id: 'q' + Date.now(), gruppo, giorno, iscritto_id: 'n' + Date.now(), nome, cognome, livello: null, priorita: false, da_responsabile: true, t: Date.now() }); },
    async aggiungiProvaPerUnGiorno(nome, cognome, cellulare, gruppo, giorno) { if (!String(nome).trim()) throw new Error('Scrivi almeno il nome'); const k = giorno + gruppo;
      demoOspiti[k] = (demoOspiti[k] || []).concat([{ id: 'n' + Date.now(), nome, cognome, livello: null, cellulare: cellulare || null, certificato: 'mancante', presenza: 'prenotato', recupero: false, prova: true, extra: true }]); },
    async codaLezione(gruppo, giorno) { return demoCoda.filter((x) => x.gruppo === gruppo && x.giorno === giorno).sort((a, b) => (b.priorita - a.priorita) || (a.t - b.t)); },
    async prioritaCoda(riga, si) { const x = demoCoda.find((y) => y.id === riga); if (x) { x.priorita = si; x.t = Date.now(); } },
    async faiEntrareDallaCoda(riga) { const x = demoCoda.find((y) => y.id === riga); if (!x) return; demoCoda.splice(demoCoda.indexOf(x), 1); const k = x.giorno + x.gruppo;
      demoOspiti[k] = (demoOspiti[k] || []).concat([{ id: x.iscritto_id, nome: x.nome, cognome: x.cognome, livello: x.livello, cellulare: null, certificato: 'valido', presenza: 'prenotato', recupero: true }]); },
    async mettiInCodaPer(iscritto, gruppo, giorno) { const x = demoCercati.find((y) => y.id === iscritto) || { nome: 'Ospite', cognome: '' };
      demoCoda.push({ id: 'q' + Date.now(), gruppo, giorno, iscritto_id: iscritto, nome: x.nome, cognome: x.cognome, livello: x.livello || null, priorita: false, da_responsabile: true, t: Date.now() }); },
    async codaPerMe() { const g = sposta(dataISO(new Date()), 3); return { mie: demoMieCode.map((x) => ({ ...x, posizione: 1 })), piene: demoMieCode.some((x) => x.giorno === g) ? [] : [{ gruppo_id: 'g2', giorno: g, inizia: '20:00', finisce: '21:30', sede_id: 'modena', campo: 'Campo 2', coach: 'Biga', formula: 'standard', livello: 'game', in_coda: 1 }] }; },
    async mettitiInCoda(gruppo, giorno) { demoMieCode.push({ gruppo_id: gruppo, giorno, inizia: '20:00', finisce: '21:30', sede_id: 'modena', formula: 'standard', livello: 'game' }); return 1; },
    async esciDallaCoda(gruppo, giorno) { const k = demoMieCode.findIndex((x) => x.gruppo_id === gruppo && x.giorno === giorno); if (k >= 0) demoMieCode.splice(k, 1); },
    async recuperoAMano(iscritto, gruppo, giorno) { const x = demoChiRecupera.find((y) => y.id === iscritto); if (!x || !x.quanti) throw new Error('Questa persona non ha recuperi da usare'); x.quanti -= 1; (demoOspiti[giorno + gruppo] = demoOspiti[giorno + gruppo] || []).push({ id: x.id, nome: x.nome, cognome: x.cognome, livello: x.livello, presenza: 'prenotato', recupero: true, certificato: 'valido' }); },
    async chiediSostituzione(gruppo, giorno) { demoSost.push({ id: 's' + Date.now(), stato: 'richiesta', gruppo_id: gruppo, codice: gruppo === 'g1' ? 'G29' : 'G22', giorno, inizia: gruppo === 'g1' ? '18:30' : '20:00', finisce: gruppo === 'g1' ? '20:00' : '21:30', sede_id: 'modena', campo: 'Campo 2', formula: 'my6', livello: 'game', chiesta_da: 'Davis', accettata_da: null, mia: true, accettata_da_me: false, urgente: false }); },
    async accettaSostituzione(id) { const s = demoSost.find((x) => x.id === id); if (s) { s.stato = 'accettata'; s.accettata_da = 'Davis'; s.accettata_da_me = true; } },
    async ritiraSostituzione(id) { const k = demoSost.findIndex((x) => x.id === id); if (k >= 0) demoSost.splice(k, 1); },
    async sostituzioni() { return demoSost.filter((s) => ruolo !== 'iscritto'); },
    async squadra() { return demoSquadra; },
    async miaSquadra() { return { segreteria: false, collaboratore_id: 'k1', coach_id: 'c1', riepilogo: demoRiepilogo, permessi: [] }; },
    async collaboratorePermessi(id, permessi) { const k = demoSquadra.find((x) => x.id === id); if (k) k.permessi = [...permessi]; },
    async compiti() { const o = oggiIso(); return demoCompiti.map((c) => ({ ...c, assegnato_nome: (demoSquadra.find((k) => k.id === c.assegnato_a) || {}).nome || null, mio: c.assegnato_a === 'k1' || (!c.assegnato_a && c.scritto_da_me),
      in_ritardo: !c.fatto_il && !!c.scade_il && c.scade_il < o })).sort((a, b) => (!!a.fatto_il - !!b.fatto_il) || String(a.scade_il || '9').localeCompare(String(b.scade_il || '9'))); },
    async compitoSalva(d) { if (!d.titolo) throw new Error('Scrivi cosa c\'è da fare'); const c = d.id ? demoCompiti.find((x) => x.id === d.id) : null;
      d.coinvolti_nomi = (d.coinvolti || []).map((k) => (demoSquadra.find((x) => x.id === k) || {}).nome).filter(Boolean);
      if (c) Object.assign(c, d); else demoCompiti.push({ stato: 'da_fare', ...d, id: 't' + Date.now(), scritto_da_me: true, fatto_il: null, automatico: false, aggiornamenti: 0 }); },
    async compitoFatto(id, fatto) { const c = demoCompiti.find((x) => x.id === id); if (!c) return; c.fatto_il = fatto ? new Date().toISOString() : null; if (c.tipo === 'progetto') c.stato = fatto ? 'fatto' : (c.stato === 'fatto' ? 'da_fare' : c.stato);
      if (fatto && c.ripeti !== 'no' && c.scade_il) { const d = new Date(c.scade_il + 'T12:00:00'); d.setDate(d.getDate() + (c.ripeti === 'giornaliero' ? 1 : c.ripeti === 'settimanale' ? 7 : 30)); demoCompiti.push({ ...c, id: 't' + Date.now(), fatto_il: null, scade_il: d.toISOString().slice(0, 10) }); } },
    async compitoElimina(id) { const k = demoCompiti.findIndex((x) => x.id === id); if (k >= 0) demoCompiti.splice(k, 1); },
    async oggi() { const aperti = demoCompiti.filter((c) => !c.fatto_il && c.assegnato_a === 'k1' && c.scade_il <= oggiIso());
      return { oggi: oggiIso(), voci: [...(aperti.length ? [{ tipo: 'compiti_miei', titolo: `${aperti.length} ${aperti.length === 1 ? 'cosa da fare oggi' : 'cose da fare oggi'}`, testo: aperti.map((c) => c.titolo).join(' · '), sezione: 'oggi', urgente: true }] : []),
        { tipo: 'prove', titolo: '2 prove da valutare', testo: 'Livello, gruppo e proposta da mandare.', sezione: 'nuovi', urgente: true },
        { tipo: 'ne_parliamo', titolo: '1 persona vuole parlarne', testo: 'Ha toccato "Ne parliamo" sulla proposta: aspetta una chiamata o un messaggio.', sezione: 'nuovi', urgente: true },
        { tipo: 'sostituzioni', titolo: '1 lezione senza allenatore', testo: 'corso Standard Skill 11/12', sezione: 'avvisi', urgente: true },
        { tipo: 'fipav', titolo: '2 richieste FIPAV', testo: 'Pagamento o ricevuta da controllare.', sezione: 'fipav', urgente: false },
        { tipo: 'rate', titolo: '4 rate scadute da più di 15 giorni', testo: '520,00 euro da incassare. Le email di sollecito partono da sole.', sezione: 'pagamenti', urgente: false },
        { tipo: 'gruppi_pieni', titolo: '3 gruppi pieni', testo: 'Chi chiede di entrare va messo in un altro gruppo o in lista.', sezione: 'gruppi', urgente: false }] }; },
    async impostaRiepilogo(a) { demoRiepilogo = a; },
    async segnaAssenza(dal, al, motivo) { demoAssenze.push({ id: 'a' + Date.now(), coach: 'Davis', mia: true, dal, al, motivo, da_coprire: 3, coperte: 0 }); return { lezioni: 3 }; },
    async assenze() { return demoAssenze; },
    async annullaAssenza(id) { const k = demoAssenze.findIndex((x) => x.id === id); if (k >= 0) demoAssenze.splice(k, 1); },
    async faq() { return demoFaq; },
    async impostaFaq(d) { demoFaq = d; },
    async collaboratoreSalva(p) { const k = p.id ? demoSquadra.find((x) => x.id === p.id) : null; if (k) Object.assign(k, p); else demoSquadra.push({ ...p, id: 'k' + Date.now(), attivo: true, in_app: false }); },
    async impostaSegreteria(email, attiva) { const k = demoSquadra.find((x) => x.email === email); if (k) k.segreteria = attiva; },
    async storicoAppalestre() { return ['Luca Bigarelli', 'Krumins Davis', 'Claudio Rocco'].flatMap((c, j) => ['2026-09', '2026-10', '2026-11'].map((m, i) => ({ coach: c, mese: m + '-01', lezioni: [20, 17, 14][j] + i * 9, compenso: j === 1 ? 25 : null, stima: j === 1 ? ([20, 17, 14][j] + i * 9) * 25 : null }))); },
    async incassi(mese) { return mese.startsWith('2026-11') || mese.startsWith('2026-12') ? [
      { quando: mese.slice(0, 8) + '02T10:00:00Z', tipo: 'Corso', descrizione: 'Standard · 1 volta a settimana · quadrimestre · rata 1 di 2', sede: 'modena', importo: 169.95, metodo: 'carta', cognome: 'Rossi', nome: 'Giulia', codice_fiscale: 'RSSGLI90A41F257X' },
      { quando: mese.slice(0, 8) + '05T18:00:00Z', tipo: 'Quota associativa', descrizione: 'Tessera associativa stagione 2026/2027', sede: 'modena', importo: 35, metodo: 'contanti', cognome: 'Bianchi', nome: 'Sara' },
      { quando: mese.slice(0, 8) + '09T12:00:00Z', tipo: 'Torneo', descrizione: 'Torneo Misto della Befana', sede: 'modena', importo: 25, metodo: 'carta', cognome: 'Conti', nome: 'Luca' },
      { quando: mese.slice(0, 8) + '12T09:00:00Z', tipo: 'Tesseramento FIPAV', descrizione: 'Tesseramento FIPAV 2026/27', sede: 'modena', importo: 22, metodo: 'bonifico', cognome: 'Ferri', nome: 'Marta' }] : []; },
    async contatori() { const n = (k) => ({ lezioni: k, sostituzioni: k > 10 ? 2 : 0, deleghe: demoExtra.filter((e) => e.tipo === 'delegato' && e.stato !== 'non_pagato').length, eventi: 1, extra: 0 });
      return [{ coach_id: 'c1', nome: 'Davis', mese: n(18), stagione: n(64), in_attesa: demoExtra.filter((e) => e.stato === 'in_attesa').length }, { coach_id: 'c2', nome: 'Biga', mese: n(14), stagione: n(51), in_attesa: 0 }, { coach_id: 'c3', nome: 'Claudio', mese: n(11), stagione: n(40), in_attesa: 0 }]; },
    async extraElenco() { return demoExtra.map((e) => ({ ...e, tipo_nome: TIPI_EXTRA[e.tipo], mio: e.coach_id === 'c1' })); },
    async segnaExtra(giorno, tipo, descrizione) { if (!descrizione) throw new Error('Scrivi cosa hai fatto'); demoExtra.unshift({ id: 'e' + Date.now(), coach_id: 'c1', coach: 'Davis', giorno, tipo, descrizione, stato: 'in_attesa', importo: null }); },
    async togliExtra(id) { demoExtra = demoExtra.filter((e) => e.id !== id); },
    async decidiExtra(id, approva, importo) { const e = demoExtra.find((x) => x.id === id); if (!e) return; e.stato = approva ? 'approvato' : 'non_pagato'; e.importo = approva ? importo : null;
      if (approva) demoVoci.push({ id: 'v' + Date.now(), coach_id: e.coach_id, giorno: e.giorno, importo, descrizione: `${TIPI_EXTRA[e.tipo]}: ${e.descrizione}` }); },
    async compensi() {
      const autoBiga = [{ id: null, automatica: true, giorno: '2026-11-30', importo: 186.6, descrizione: 'Premio 3% sugli incassi del mese (6220,00 euro)' }];
      const tutti = [{ coach_id: 'c1', nome: 'Davis', compenso_ora: demoCompensi.c1 ?? 25, lezioni: 18, sostituzioni: 2, senza_compenso: 0, voci: demoVoci.filter((v) => v.coach_id === 'c1'), },
        { coach_id: 'c2', nome: 'Biga', compenso_ora: demoCompensi.c2 ?? null, lezioni: 14, sostituzioni: 0, senza_compenso: demoCompensi.c2 ? 0 : 14, voci: demoVoci.filter((v) => v.coach_id === 'c2').concat(autoBiga) },
        { coach_id: 'c3', nome: 'Claudio', compenso_ora: demoCompensi.c3 ?? 22, lezioni: 11, sostituzioni: 1, senza_compenso: 0, voci: demoVoci.filter((v) => v.coach_id === 'c3') }]
        .map((c) => ({ ...c, importo_lezioni: (c.compenso_ora || 0) * c.lezioni, importo_voci: c.voci.reduce((t, v) => t + Number(v.importo), 0) }));
      return ruolo === 'admin' ? tutti : tutti.slice(0, 1);
    },
    async area() {
      if (ruolo === 'pak') return { oggi: dataISO(new Date()), abbonamento_attivo: true, recuperi: 0, scade_il: null, gruppi: 0, allenamenti: [], dove_recuperare: [] };
      const oggi = new Date(); const tra = (n) => { const d = new Date(oggi); d.setDate(d.getDate() + n); return dataISO(d); };
      const base = { sede_id: 'modena', formula: 'standard', livello: 'skill' };
      const mie = [2, 9].map((n) => ({ ...base, gruppo_id: 'g3', codice: 'G39', giorno: tra(n), inizia: '18:30', finisce: '20:00', campo: 'Campo 3', coach: 'Claudio', recupero: false, iniziata: false, annullata: false,
        avvisato: demoAvvisi.has(tra(n)), recuperata: demoRecuperi.some((r) => r.di === tra(n)) }));
      const slot = [{ ...base, gruppo_id: 's1', codice: 'G34', giorno: tra(1), inizia: '18:30', finisce: '20:00', campo: 'Campo 3', coach: 'Simone', liberi: 2 },
        { ...base, gruppo_id: 's2', codice: 'G33', giorno: tra(3), inizia: '18:30', finisce: '20:00', campo: 'Campo 3', coach: 'Simone', liberi: 1 },
        { ...base, gruppo_id: 's3', codice: 'G17', giorno: tra(6), inizia: '19:00', finisce: '20:30', campo: 'Campo 1', coach: 'Stefania', sede_id: 'mantova', livello: 'first', liberi: 1 }];
      const prenotati = demoRecuperi.map((r) => ({ ...slot.find((s) => s.gruppo_id === r.gruppo), recupero: true, iniziata: false, annullata: false, avvisato: false, recuperata: false }));
      const liberi = [...demoAvvisi].filter((g) => !demoRecuperi.some((r) => r.di === g));
      return { oggi: dataISO(oggi), abbonamento_attivo: true, recuperi: liberi.length, scade_il: liberi.length ? '2027-01-22' : null, gruppi: 1,
        allenamenti: [...mie, ...prenotati].sort((x, y) => (x.giorno + x.inizia).localeCompare(y.giorno + y.inizia)),
        dove_recuperare: liberi.length ? slot.filter((s) => !demoRecuperi.some((r) => r.gruppo === s.gruppo_id)) : [] };
    },
    async nonCiSono(gruppo, giorno) { demoAvvisi.add(giorno); },
    async ciSono(gruppo, giorno) { if (demoRecuperi.some((r) => r.di === giorno)) throw new Error('Hai già prenotato il recupero di questa lezione: annulla prima quello'); demoAvvisi.delete(giorno); },
    async prenotaRecupero(gruppo) { const di = [...demoAvvisi].find((g) => !demoRecuperi.some((r) => r.di === g)); if (!di) throw new Error('Non hai recuperi da usare'); demoRecuperi.push({ gruppo, di }); },
    async annullaRecupero(gruppo) { const k = demoRecuperi.findIndex((r) => r.gruppo === gruppo); if (k >= 0) demoRecuperi.splice(k, 1); },
    async avvisoEvidenza() { return demoAvviso; },
    async salvaAvvisoEvidenza(a) { demoAvviso = a ? { ...a } : null; },
    async evento() { return { titolo: 'Torneo Misto 2x2 di Natale', testo: 'Domenica 20 dicembre, dalle 9:00 alle 19:00, a Mutina Beach. 25 € a giocatore, pacco gara incluso.', link: 'https://example.com/' }; },
    async mioCoach() { return ruolo === 'iscritto' ? null : { id: 'c1', nome: 'Davis' }; },
    async lezioni(giorno, tutti) {
      const d = new Date(giorno + 'T12:00:00'); const dow = d.getDay();
      const persone = (k, n) => ['Bianchi Sara', 'Conti Luca', 'Ferri Marta', 'Galli Paolo', 'Greco Elena', 'Marini Davide', 'Riva Chiara', 'Rossi Giulia', 'Serra Matteo', 'Villa Anna'].slice(0, n).map((x, j) => {
        const [cognome, nome] = x.split(' '); const id = `${k}-${j}`;
        return { id, nome, cognome, livello: 'skill', cellulare: '333 000000' + j, certificato: j === 2 ? 'scaduto' : j === 5 ? 'mancante' : 'valido', presenza: (demoPresenze[giorno + k] || {})[id] || null }; });
      const base = [{ gruppo_id: 'g1', codice: 'G29', campo: 'Campo 2', inizia: '18:30', finisce: '20:00', formula: 'my6', livello: 'game', posti: 6, coach: 'Davis', n: 6 },
        { gruppo_id: 'g2', codice: 'G22', campo: 'Campo 1', inizia: '20:00', finisce: '21:30', formula: 'standard', livello: 'competition', posti: 10, coach: 'Davis', n: 10 },
        { gruppo_id: 'g3', codice: 'G39', campo: 'Campo 3', inizia: '18:30', finisce: '20:00', formula: 'standard', livello: 'skill', posti: 10, coach: 'Claudio', n: 9 }];
      base.forEach((g) => { if (demoTitolare[g.gruppo_id]) g.coach = demoTitolare[g.gruppo_id]; });
      const mio = (g) => ruolo === 'admin' || g.coach === 'Davis';
      const gruppi = dow === 0 || dow === 6 ? [] : base.filter((g) => tutti || ruolo === 'admin' || mio(g)).map((g) => ({ ...g, sede_id: 'modena', mio: mio(g), mio_gruppo: g.coach === 'Davis', titolare: g.coach === 'Davis', iniziata: giorno < dataISO(new Date()), motivo: demoAnnulli[giorno + g.gruppo_id] || null, sostituto: demoAllenatore[giorno + g.gruppo_id] && demoAllenatore[giorno + g.gruppo_id] !== g.coach ? demoAllenatore[giorno + g.gruppo_id] : null,
        sostituzione: (() => { const s = demoSost.find((x) => x.gruppo_id === g.gruppo_id && x.giorno === giorno); return s ? { id: s.id, stato: s.stato, chiesta_da: s.chiesta_da, mia: s.mia } : null; })(),
        in_coda: demoCoda.filter((x) => x.gruppo === g.gruppo_id && x.giorno === giorno).length,
        stato: demoAnnulli[giorno + g.gruppo_id] ? 'annullata' : demoPresenze[giorno + g.gruppo_id] ? 'svolta' : 'prevista', salvate_il: demoSalvate[giorno + g.gruppo_id] || null,
        iscritti: [...persone(g.gruppo_id, g.n), ...(demoOspiti[giorno + g.gruppo_id] || []), ...(g.gruppo_id === 'g1' ? [{ id: 'g1-prova', nome: 'Elisa', cognome: 'Fontana', livello: null, cellulare: '333 0000001', certificato: 'mancante', presenza: (demoPresenze[giorno + 'g1'] || {})['g1-prova'] || 'prenotato', recupero: false, prova: true, esperienza: 'Mai giocato' }] : [])]
          .map((p) => mio(g) ? p : { ...p, cellulare: null }) }));
      return { giorno, oggi: dataISO(new Date()), chiusura: null, in_calendario: true, gruppi };
    },
    async prossimeChiusure() {   // demo: lunedi' e martedi' della prossima settimana
      const lun = sposta(dataISO(new Date()), ((8 - new Date().getDay()) % 7) || 7);
      return [{ giorno: lun, motivo: 'Chiusura' }, { giorno: sposta(lun, 1), motivo: 'Immacolata' }];
    },
    async lezioniDaSegnare() {   // demo: le mie lezioni dell'ultimo giorno feriale prima di oggi, se non salvate
      if (ruolo === 'iscritto') return [];
      let giorno = sposta(dataISO(new Date()), -1);
      while ([0, 6].includes(new Date(giorno + 'T12:00:00').getDay())) giorno = sposta(giorno, -1);
      const r = await this.lezioni(giorno, false);
      return r.gruppi.filter((g) => g.coach === 'Davis' && !g.salvate_il && g.stato !== 'annullata')
        .map((g) => ({ gruppo_id: g.gruppo_id, codice: g.codice, giorno, inizia: g.inizia, finisce: g.finisce, formula: g.formula, livello: g.livello, sede_id: g.sede_id }));
    },
    async settimana(lunedi, sede) {
      const out = [];
      for (let k = 0; k < 7; k++) {
        const giorno = sposta(lunedi, k); if (sede === 'mantova') continue;
        const r = await this.lezioni(giorno, true);
        for (const g of r.gruppi) {
          const ospiti = g.iscritti.filter((p) => p.recupero || p.prova || p.pak);
          out.push({ ...g, giorno, iscritti: undefined, fissi: g.iscritti.length - ospiti.length, recuperi: ospiti.filter((p) => p.recupero).length, prove: ospiti.filter((p) => p.prova).length, pak: ospiti.filter((p) => p.pak).length,
            avvisati: g.iscritti.filter((p) => p.presenza === 'annullato_da_iscritto').length + (g.gruppo_id === 'g2' ? 1 : 0), presenti: g.iscritti.filter((p) => p.presenza === 'presente').length,
            rate_scadute: g.gruppo_id === 'g2' ? 1 : 0, certificati: g.iscritti.filter((p) => p.certificato !== 'valido').length });
        }
      }
      return out;
    },
    async dettaglioLezione(gruppo, giorno) {
      const g = (await this.lezioni(giorno, true)).gruppi.find((x) => x.gruppo_id === gruppo);
      const altri = { 1: 'G12', 4: 'G16' };
      return { ...g, giorno, blocco_dal: '2026-09-21', blocco_al: '2027-01-22', persone: g.iscritti.map((p, j) => ({ ...p, email: `${p.nome.toLowerCase()}.${p.cognome.toLowerCase()}@email.it`,
        tipo: p.prova ? 'prova' : p.pak ? 'pak' : p.recupero ? 'recupero' : 'fisso', nel_gruppo_dal: p.prova || p.recupero ? null : '2026-09-21', altri_gruppi: altri[j] || null,
        presenza: g.gruppo_id === 'g2' && j === 3 ? 'annullato_da_iscritto' : p.presenza, aggiornato_il: g.gruppo_id === 'g2' && j === 3 ? giorno + 'T09:12:00' : p.recupero ? giorno + 'T08:40:00' : null,
        abbonamento: p.prova ? null : { prodotto_id: p.pak ? 'pak11' : g.formula + '-' + (j % 3 ? 1 : 2) + '-quadrimestre', dal: '2026-09-21', al: '2027-01-22', a_rate: j === 1, da_pagare: j === 1 ? 137.5 : 0, scadute: j === 1 && g.gruppo_id === 'g2' ? 1 : 0, prossima: j === 1 ? '2026-12-15' : null },
        certificato_al: p.certificato === 'mancante' ? null : p.certificato === 'scaduto' ? '2026-11-20' : '2027-06-30', tessera_al: p.prova ? null : '2027-08-31', tessera_asi: p.prova ? null : '25MO' + (1040 + j),
        presenti_blocco: p.prova ? 0 : 9 - (j % 4), assenti_blocco: j % 4, recuperi_da_usare: j % 3 === 0 ? 1 : 0 })) };
    },
    async commentiProveLezione(gruppo, giorno) { const k = giorno + '|' + gruppo + '|'; return Object.fromEntries(Object.entries(demoCommenti).filter(([x]) => x.startsWith(k)).map(([x, v]) => [x.slice(k.length), v])); },
    async commentaProva(iscritto, gruppo, giorno, testo) { const k = giorno + '|' + gruppo + '|' + iscritto; if (testo && testo.trim()) demoCommenti[k] = { testo: testo.trim(), da: ruolo === 'coach' ? 'Claudio' : 'Responsabile', il: new Date().toISOString() }; else delete demoCommenti[k]; },
    async salvaPresenze(gruppo, giorno, presenti, assenti) {
      demoPresenze[giorno + gruppo] = Object.fromEntries([...presenti.map((x) => [x, 'presente']), ...assenti.map((x) => [x, 'assente'])]);
      demoSalvate[giorno + gruppo] = new Date().toISOString(); return demoSalvate[giorno + gruppo];
    },
    async collega() { return ruolo; },
    async guardaCome(id) {
      const io = (await this.io()) || {};
      const prendi = async (f, base) => { try { return await f(); } catch (_e) { return base; } };
      return { io: { ...io, id, nome: io.nome || 'Giulia', cognome: io.cognome || 'Rossi', sede_id: io.sede_id || 'modena' }, proposta: null, area: await prendi(() => this.area(), null),
        gratuite: [], certificato: await prendi(() => this.mioCertificato(), null), pak: await prendi(() => this.pak(), null), pak_offerta: null, eventi: await prendi(() => this.eventi(), null),
        rate: await prendi(() => this.mieRate(), []), premi: await prendi(() => this.premi(), null), tessera: await prendi(() => this.miaTessera(), null), amico: await prendi(() => this.codiceAmico(), null),
        coda: await prendi(() => this.codaPerMe(), null), richieste_tornei: [], fipav: null };
    },
    async io() { if (ruolo === 'nuovo') return demoNuovo ? { id: 'nuovo', nome: demoNuovo.nome, cognome: demoNuovo.cognome, sede_id: demoNuovo.sede, livello: null } : null;
      if (ruolo === 'pak') return { id: 'pak', nome: 'Paolo', cognome: 'Galli', sede_id: 'modena', livello: 'skill' };
      return { id: 'demo', nome: 'Giulia', cognome: 'Rossi', sede_id: 'modena', livello: 'skill', taglia: demoProfilo.taglia, taglia_pantaloncino: demoProfilo.pantaloncino, club_series: demoProfilo.club }; },
    async rinnovi() {
      if (ruolo === 'pak') return [];
      return [{ abbonamento_attuale: 'demo-1', prodotto_id: 'standard-1-quadrimestre', sede_id: 'modena', prezzo_listino: 275,
        promozione_id: 'demo', promozione: 'Early bird', offerta_fino_al: fine.toISOString(), prezzo_early_bird: 255, gia_rinnovato: pagato }];
    },
    async scontoIban() { return SCONTO_IBAN_DEFAULT; },
    async paga() { pagato = true; for (let k = demoPremi.length - 1; k >= 0; k--) if (demoPremi[k].tipo === 'buono_euro') demoPremi.splice(k, 1); return null; },
    async pagaRate(_a, metodo) { pagato = true; demoRate = pianoDemo(275, metodo).rate.slice(1).map((x) => ({ id: 'dr' + x.numero, numero: x.numero, di: 2, importo: x.importo, scade_il: x.scade_il, prodotto_id: 'standard-1-quadrimestre', in_corso: false, respinta: false, in_ritardo: false, sospensione_il: '2027-03-10' })); return null; },
    async pianoRate(_a, metodo) { return pianoDemo(275, metodo); },
    async mieRate() { return ruolo === 'pak' ? [] : demoRate; },
    async pagaRata(id) { demoRate = demoRate.filter((r) => r.id !== id); return null; },
    async mieRichiesteTornei() { return demoRichTornei.filter((r) => r.mia); },
    async richiediTorneo(codice, compagno, nota) { const t = (await this.calendario()).tornei.find((x) => x.codice === codice);
      if (demoRichTornei.some((r) => r.mia && r.codice === codice && r.stato !== 'annullata' && r.stato !== 'rifiutata')) throw new Error('Hai già chiesto l\'iscrizione a questo torneo');
      demoRichTornei = demoRichTornei.filter((r) => !(r.mia && r.codice === codice));
      demoRichTornei.push({ id: 'rt' + Date.now(), mia: true, codice, torneo: t.tipologia, genere: t.genere, dal: t.dal, citta: t.citta, compagno: compagno || null, nota: nota || null, stato: 'nuova', nome: 'Marta', cognome: 'Ferri', matricola: '123456', fipav_scade_il: '2027-06-30', cert_agonistico: '2027-03-10', creata_il: new Date().toISOString() }); return 'ok'; },
    async annullaRichiestaTorneo(id) { demoRichTornei = demoRichTornei.map((r) => r.id === id ? { ...r, stato: 'annullata' } : r); },
    async calendario() { const g = (n) => dataISO(new Date(Date.now() + n * 864e5)); const f = (n, tip, gen, reg, prov, cit, club) => ({ ente: 'fipav', codice: 'f' + n + gen, nome: tip, tipologia: tip, genere: gen, regione: reg, provincia: prov, citta: cit, sede: club, dal: g(n), al: g(n), montepremi: 0, al_coperto: true, link: 'https://www.federvolley.it/campionati/beach-volley/eventi' });
      const a = (n, nome, liv, gen, reg, cit, isc, max, premio) => ({ ente: 'aibvc', codice: 'a' + n + gen, nome, tipologia: 'AIBVC Tour ' + liv, genere: gen, regione: reg, citta: cit, sede: nome, dal: g(n), al: g(n), scadenza_iscrizioni: new Date(Date.now() + (n - 2) * 864e5).toISOString(), quota: liv === 'L1' ? 50 : 40, montepremi: premio || 0, coppie_iscritte: isc, coppie_max: max, stato: 'registration_open', link: 'https://aibvc.app/tournaments' });
      return { tornei: [a(4, 'Palabvu', 'L2', 'M', 'Emilia Romagna', 'Cesenatico', 11, 16), a(6, 'BHC Arena - Interporto', 'L2', 'F', 'Emilia Romagna', 'Bentivoglio', 6, 12), a(6, 'BHC Arena - Interporto', 'L2', 'M', 'Emilia Romagna', 'Bentivoglio', 4, 20), a(11, 'Beach Paradise', 'L1', 'F', 'Toscana', 'Viareggio', 1, 16, 300),
        f(18, 'Campionato Italiano per società Bronze', 'F', 'Emilia Romagna', 'Modena', 'Modena', 'MUTINA BEACH ACADEMY'), f(18, 'Campionato Italiano per società Bronze', 'M', 'Emilia Romagna', 'Modena', 'Modena', 'MUTINA BEACH ACADEMY'), f(38, 'Campionato Italiano per società Silver', 'F', 'Lombardia', 'Milano', 'Milano', 'MIBEACH'), f(45, 'Campionato Italiano per società Silver', 'M', 'Lombardia', 'Mantova', 'Mantova', 'SPORT CITY'), f(66, 'Campionato Italiano per società Beginners', 'F', 'Piemonte', 'Torino', 'Settimo Torinese', 'BEACH VOLLEY TRAINING')],
        passati: [a(-3, 'Beach Arena', 'L2', 'M', 'Emilia Romagna', 'Bologna', 16, 16), f(-9, 'Campionato Italiano per società Bronze', 'F', 'Emilia Romagna', 'Reggio Emilia', 'Reggio Emilia', 'BEACH REGGIO')].map((x) => ({ ...x, ha_risultati: true })),
        letture: { fipav: { letto_il: new Date(Date.now() - 5 * 36e5).toISOString(), quanti: 156 }, aibvc: { letto_il: new Date(Date.now() - 5 * 36e5).toISOString(), quanti: 18 } } }; },
    async eventiPubblici() { return [{ id: 'e1', tipo: 'torneo', nome: 'Torneo Misto 2x2 di Natale', inizia: new Date(Date.now() + 16 * 864e5).toISOString(), sede_id: 'modena', quota: 25, descrizione: 'Gironi a regole speciali, pizzata e premio al miglior look natalizio.', link: 'https://tally.so/r/PR9BPV', aperte: true }]; },
    async bacheca() { return { posso_pubblicare: true, post: demoBacheca.filter((x) => ruolo === 'admin' || !x.nascosto || x.mio).map((x) => ({ ...x, segnalazioni: ruolo === 'admin' ? x.segnalazioni : null, nascosto: ruolo === 'admin' ? x.nascosto : null })) }; },
    async pubblica(file, tipo, testo) { let url = demoFoto('#fef18c', 'La tua foto'); try { url = URL.createObjectURL(file); } catch (_e) { /* anteprima non disponibile */ }
      demoBacheca.unshift({ id: 'b' + Date.now(), tipo, testo, url, creato_il: new Date().toISOString(), autore: ruolo === 'admin' ? 'Mutina Beach Academy' : 'Giulia R.', mio: true, segnalato_da_me: false, segnalazioni: 0, nascosto: false }); },
    async segnalaPost(id) { const x = demoBacheca.find((y) => y.id === id); if (x) { x.segnalato_da_me = true; x.segnalazioni++; } },
    async eliminaPost(id) { const k = demoBacheca.findIndex((y) => y.id === id); if (k >= 0) demoBacheca.splice(k, 1); },
    async ripristinaPost(id) { const x = demoBacheca.find((y) => y.id === id); if (x) { x.nascosto = false; x.segnalazioni = 0; } },
    async socioBacheca() {
      const g = (n) => dataISO(new Date(Date.now() + n * 864e5));
      const st = (p) => ({ podi: p.filter((x) => x.posizione <= 3).length, vittorie: p.filter((x) => x.posizione === 1).length, top5: p.length, tornei: p.length + 3, piazzamenti: p });
      const altri = [
        { id: 'd1', nome: 'Marta', cognome: 'Ferri', genere: 'F', livello: 'podi_l1', torneo: { ente: 'aibvc', codice: 'a1', nome: 'AIBVC Tour L1 Riccione', dal: g(16), dove: 'Riccione · Emilia Romagna' }, nota: 'difendo, cerco una che stia a muro', foto_profilo: 'demo-1', foto: ['demo-2'], dal: new Date(Date.now() - 864e5).toISOString(), cellulare: '+393331112233',
          storico: st([{ ente: 'aibvc', codice: 'r1', torneo: 'AIBVC Tour L1 Cervia', tipologia: 'AIBVC Tour L1', dal: g(-40), posizione: 2, coppia: 'Ferri/Neri', citta: 'Cervia', link: 'https://aibvc.app' }, { ente: 'fipav', codice: 'r2', torneo: 'Serie Beach 2', tipologia: 'Serie Beach 2', dal: g(-120), posizione: 5, coppia: 'Ferri - Bassi', citta: 'Bologna', link: 'https://www.federvolley.it' }]) },
        { id: 'd2', nome: 'Luca', cognome: 'Conti', genere: 'X', livello: 'amatoriali', torneo: { ente: 'mba', codice: 'e1', nome: 'Torneo della Befana', dal: g(30), dove: 'Modena' }, nota: null, foto_profilo: 'demo-3', foto: [], dal: new Date(Date.now() - 3 * 864e5).toISOString(), cellulare: null, storico: st([]) }];
      return { io: { ospite: ruolo === 'nuovo', nome: ruolo === 'nuovo' ? null : 'Giulia', cognome: ruolo === 'nuovo' ? null : 'Rossi', cellulare: '+393330000000', minorenne: false, utente: 'demo' },
        mia: demoSocio, annunci: altri, tornei: [{ ente: 'aibvc', codice: 'a1', nome: 'AIBVC Tour L1 Riccione', dal: g(16), dove: 'Riccione · Emilia Romagna', genere: 'F' }, { ente: 'fipav', codice: 'f1', nome: 'Serie Beach 1', dal: g(23), dove: 'Bologna · Emilia Romagna', genere: 'M' }, { ente: 'mba', codice: 'e1', nome: 'Torneo della Befana', dal: g(30), dove: 'Modena' }] }; },
    async socioPubblica(d) { const b = await this.socioBacheca(); const t = d.torneo_codice ? b.tornei.find((x) => x.codice === d.torneo_codice) : null;
      if (!d.foto_profilo) throw new Error('Carica la tua foto profilo: è obbligatoria');
      demoSocio = { id: 'demo', nome: d.nome || b.io.nome, cognome: d.cognome || b.io.cognome, genere: d.genere, livello: d.livello, torneo: t, nota: d.nota || null, foto_profilo: d.foto_profilo, foto: d.foto || [], dal: new Date().toISOString(), scade_il: dataISO(new Date(Date.now() + 21 * 864e5)),
        cellulare: d.cellulare || b.io.cellulare, mostra_numero: d.mostra_numero, mostra_storico: d.mostra_storico, nome_classifiche: d.nome_classifiche || null, storico: { podi: 0, vittorie: 0, top5: 0, tornei: 0, piazzamenti: [] } };
      return d.genere === 'F' && d.livello === 'podi_l1' ? 1 : 0; },
    async fotoSocio(file) { const u = URL.createObjectURL(file); demoFotoSoci[u] = u; return u; },
    async miaFoto() { return { ...demoMiaFoto }; },
    async mieiDati() { const d = demoDati; const m = []; if (!/^[A-Z0-9]{16}$/.test(d.codice_fiscale || '')) m.push('codice fiscale'); if (!d.via) m.push('via'); if (!/^[0-9]{5}$/.test(d.cap || '')) m.push('CAP'); if (!d.comune) m.push('comune'); if (!d.luogo_nascita) m.push('luogo di nascita'); if (!d.sesso) m.push('sesso'); return { ...d, mancano: m }; },
    async salvaMieiDati(x) { if (x.codice_fiscale && !/^[A-Z0-9]{16}$/i.test(x.codice_fiscale.replace(/\s/g, ''))) throw new Error('Il codice fiscale ha 16 caratteri tra lettere e numeri'); Object.entries(x).forEach(([k, v]) => { if (v) demoDati[k] = k === 'codice_fiscale' ? v.toUpperCase() : v; }); return api.mieiDati(); },
    async senzaLivello() { return [{ id: 'i4', nome: 'Anna', cognome: 'Neri', sede_id: 'modena', gruppi: 'mar 19:00 Skill', mio: true }, { id: 'i7', nome: 'Pietro', cognome: 'Galli', sede_id: 'mantova', gruppi: null, mio: false }]; },
    async assegnaLivello() {},
    async impostaMiaFoto(percorso, genitoreOk) { if (percorso && demoMiaFoto.minorenne && !genitoreOk) throw new Error('Hai meno di 18 anni: serve la spunta "il genitore è d\'accordo"'); demoMiaFoto.percorso = percorso || null; demoMiaFoto.genitore_ok = !!genitoreOk; },
    async caricaFotoProfilo(file) { return URL.createObjectURL(file); },
    async fotoIscritti(ids) { const m = {}; ids.forEach((id, k) => { if (k % 3 === 0) m[id] = demoFoto(['#fef18c', '#bfe3f4', '#f7c9a9'][k % 3], ''); }); return m; },
    async fotoSquadra() { return {}; },
    async avvisiIscritti(ids) { const m = {}; ids.forEach((id, k) => { if (k % 4 === 1) m[id] = { certificato: null, da_pagare: 120 }; if (k % 4 === 2) m[id] = { certificato: 'scaduto', da_pagare: null }; }); return m; },
    async linkFotoProfilo(p) { const m = {}; p.forEach((x) => { if (x) m[x] = x; }); return m; },
    async linkFoto(p) { const m = {}; p.forEach((x, k) => { if (!x) return; m[x] = demoFotoSoci[x] || demoFoto(['#fef18c', '#bfe3f4', '#f7c9a9'][k % 3], 'Foto di esempio'); }); return m; },
    async risultatiTorneo(ente, codice) { return { torneo: { ente, codice, nome: 'Torneo di esempio', tipologia: 'Serie Beach 1', dal: dataISO(new Date(Date.now() - 6 * 864e5)), citta: 'Bologna', link: 'https://www.federvolley.it' },
      classifica: [{ posizione: 1, coppia: 'Drago - Lucca', giocatori: ['Guglielmo Drago', 'Davide Lucca'] }, { posizione: 2, coppia: 'Paglia - Andreello', giocatori: [] }, { posizione: 3, coppia: 'Travaglia - Isenburg', giocatori: [] }, { posizione: 5, coppia: 'Rossi - Bianchi', giocatori: [] }],
      partite: [{ n: 1, fase: 'Semifinali', coppia_a: 'Drago - Lucca', coppia_b: 'Travaglia - Isenburg', set_a: [21, 21], set_b: [17, 19], vince: 1 }, { n: 2, fase: 'Finale 1°-2°', coppia_a: 'Paglia - Andreello', coppia_b: 'Drago - Lucca', set_a: [13, 13], set_b: [15, 15], vince: 2, campo: '1' }] }; },
    async storico(nome) { return { podi: 1, vittorie: 0, top5: 2, tornei: 4, piazzamenti: [{ ente: 'aibvc', codice: 'r1', torneo: 'AIBVC Tour L1 Cervia', tipologia: 'AIBVC Tour L1', dal: dataISO(new Date(Date.now() - 40 * 864e5)), posizione: 2, coppia: nome.split(' ').pop() + '/Neri', citta: 'Cervia', link: 'https://aibvc.app' }] }; },
    async socioTrovato() { demoSocio = null; },
    async social() { return { instagram: 'https://www.instagram.com/mutinabeachacademy/', youtube: 'https://www.youtube.com/@mutinabeachacademy' }; },
    async dirette() { return { canale: 'https://www.youtube.com/@mutinabeachacademy', dirette: [{ id: 'e1', nome: 'Torneo Misto 2x2 di Natale', inizia: new Date(Date.now() - 3600e3).toISOString(), url: 'https://www.youtube.com/live/abcdefghijk' }] }; },
    async nostriGiocatori(nomi) { return nomi.filter((n) => /Rossi|Conti/.test(n)); },
    async mutinersInGara() { const g = (n) => new Date(Date.now() + n * 864e5).toLocaleDateString('sv-SE'); return { controllati: 41, da_controllare: 44, letto_il: new Date().toISOString(),
      tornei: [{ ente: 'aibvc', codice: 'x', nome: 'Winter Tour tappa 3', tipologia: 'Silver', genere: 'M', dal: g(0), citta: 'Bologna', provincia: 'BO', coppie: [{ coppia: 'Rossi/Conti', giocatori: ['Marco Rossi', 'Luca Conti'], nostri: ['Marco Rossi', 'Luca Conti'] }], dalla_scuola: [] },
        { ente: 'fipav', codice: '2026/BVLM12345', nome: 'Campionato Italiano per società Silver', genere: 'F', dal: g(8), citta: 'Modena', sede: 'Mutina Beach', coppie: [], dalla_scuola: [{ nome: 'Sara Bianchi', compagno: 'Giulia Neri' }] }] }; },
    async torneoLive() { return { fase: 'IN_PROGRESS', letto_il: new Date().toISOString(),
      squadre: [['Marco Rossi', 'Luca Conti'], ['Paolo Ferri', 'Dario Galli'], ['Ivan Greco', 'Ugo Marini'], ['Teo Neri', 'Elia Villa'], ['Sara Bianchi', 'Leo Serra']].map((g, i) => ({ n: i, giocatori: g, coppia: g.map((x) => x.split(' ')[1]).join('/'), punti: 900 - i * 120, ingresso: i < 4 ? 'MAIN_DRAW' : 'RESERVE' })),
      turni: [{ n: 0, nome: 'Girone', girone: 'A', classifica: [0, 3] }, { n: 1, nome: 'Girone', girone: 'B', classifica: [2, 1] }, { n: 2, nome: 'Semifinali' }, { n: 3, nome: 'Finali' }],
      partite: [{ turno: 0, numero: 1, a: 0, b: 3, set: [[21, 17]], vince: 0, ora: '09:00', campo: '1' }, { turno: 1, numero: 2, a: 1, b: 2, set: [[19, 21]], vince: 1, ora: '09:00', campo: '2' },
        { turno: 2, numero: 3, a: 0, b: 1, set: [], vince: null, ora: '10:30', campo: '1', in_campo: true }, { turno: 2, numero: 4, a: 2, b: 3, set: [], vince: null, ora: '10:30', campo: '2' },
        { turno: 3, numero: 5, a: 'Perdente gara 3', b: 'Perdente gara 4', set: [], vince: null, ora: '12:00', campo: '2' }, { turno: 3, numero: 6, a: 'Vincente gara 3', b: 'Vincente gara 4', set: [], vince: null, ora: '12:00', campo: '1' }] }; },
    async pushChiave() { return 'demo'; },
    async torneiRisultati() { return [{ id: 'e1', nome: demoTorneo.evento.nome, inizia: demoTorneo.evento.inizia, vincitori: null }, { id: 'vecchio', nome: 'Torneo di Halloween', inizia: new Date(Date.now() - 30 * 864e5).toISOString(), vincitori: 'Conti L. / Riva C.' }]; },
    async torneo() { return JSON.parse(JSON.stringify(demoTorneo)); },
    async premi() { return { premi: ruolo === 'pak' ? [] : demoPremi, codici_amico: ruolo === 'pak' ? [] : [{ codice: 'AMICO-GIULIA', premio: 'Lezione gratuita', usato: 1 }] }; },
    async usaCodice(c) { const k = String(c).toUpperCase().replace(/\s/g, ''); if (k !== 'TORNEO1') throw new Error('Codice non valido: controlla di averlo scritto giusto'); if (demoPremi.some((x) => x.codice === k)) throw new Error('Hai già usato questo codice');
      demoPremi.push({ id: 'p' + Date.now(), tipo: 'lezione_gratuita', nome: 'Lezione gratuita', descrizione: 'Premio torneo di Natale', scade_il: '2027-08-31', codice: k }); return { premio: 'Lezione gratuita' }; },
    async buonoEvento(prezzo) { return ruolo === 'pak' || !(prezzo > 6) ? { sconto: 0, ids: [] } : { sconto: 5, ids: ['demo-benvenuto'] }; },
    async buoni(prezzo) { const b = ruolo === 'pak' ? [] : demoPremi.filter((x) => x.tipo === 'buono_euro'); const s = b.reduce((n, x) => n + x.importo, 0); return s && s <= prezzo - 1 ? { sconto: s, ids: b.map((x) => x.id) } : { sconto: 0, ids: [] }; },
    async fipav() {
      return { richiesta: fipav, prezzo: 22, bonifico: { intestatario: 'Mutina Beach Academy SSDaRL', iban: 'IT00 X000 0000 0000 0000 0000 000', causale: 'Tesseramento FIPAV 2026/27' } };
    },
    async fipavBonifico() { fipav = { stato: 'in_attesa', metodo: 'bonifico', pagata: false }; return 'in_attesa'; },
    async fipavPaga(metodo) { fipav = { stato: 'in_attesa', metodo, pagata: true }; return null; }
    ,admin: (() => {
      const nomi = [['Bianchi', 'Sara'], ['Conti', 'Luca'], ['Ferri', 'Marta'], ['Galli', 'Paolo'], ['Greco', 'Elena'], ['Marini', 'Davide'], ['Riva', 'Chiara'], ['Rossi', 'Giulia'], ['Serra', 'Matteo'], ['Villa', 'Anna']];
      const prod = [['standard-1-quadrimestre', 'modena', 275], ['standard-2-quadrimestre', 'modena', 525], ['my6-1-quadrimestre', 'mantova', 315], ['super8-1-quadrimestre', 'modena', 300]];
      let promo = { id: 'demo', nome: 'Early bird', dal: new Date(Date.now() - 864e5).toISOString(), al: fine.toISOString(), sconto_euro: 20, sconto_percento: 0, attiva: true };
      const demoAsi = { attivo: false, impostazioni: { codice_affiliazione: 'EMR-MO0000', disciplina_id: '77', tipo_tessera: 'B', qualifica: 'A', stagione: '2027' }, fatte: 61,
        da_fare: [{ iscritto_id: 'i1', nome: 'Luca', cognome: 'Conti', ha_cf: true, tessera_scade_il: '2027-08-31', certificato_scade_il: '2027-06-30' }, { iscritto_id: 'i2', nome: 'Marta', cognome: 'Ferri', ha_cf: true, tessera_scade_il: '2027-08-31', certificato_scade_il: null },
          { iscritto_id: 'i5', nome: 'Davide', cognome: 'Marini', ha_cf: false, tessera_scade_il: '2027-08-31', certificato_scade_il: '2027-03-10' }], registro: [] };
      const nomePremioDemo = (tipo, importo) => tipo === 'buono_euro' ? `Buono da ${importo} euro` : tipo === 'ingresso_torneo' ? 'Ingresso torneo' : 'Lezione gratuita';
      let rateDemo = [{ id: 'r0', iscritto_id: 'i8', nome: 'Matteo', cognome: 'Serra', cellulare: '+393331112233', prodotto_id: 'standard-2-quadrimestre', sede_id: 'modena', numero: 2, di: 3, importo: 194.78, scade_il: dataISO(new Date(Date.now() - 10 * 864e5)), respinta: false, in_corso: false, giorni_ritardo: 10, da_sospendere: true, sospeso: false }];
      let codiciDemo = [{ codice: 'TORNEO1', descrizione: 'Premio torneo di Natale', tipo: 'lezione_gratuita', importo: null, premio: 'Lezione gratuita', max_utilizzi: 2, scade_il: null, solo_non_iscritti: false, chiuso: false, proprietario: null, usato_da: ['Sara Bianchi'] },
        { codice: 'AMICO-GIULIA', descrizione: 'Porta un amico', tipo: 'lezione_gratuita', importo: null, premio: 'Lezione gratuita', max_utilizzi: null, scade_il: null, solo_non_iscritti: true, chiuso: false, proprietario: 'Giulia Rossi', usato_da: [] }];
      let premiDemo = [{ id: 'pm1', iscritto_id: 'i0', nome: 'Sara', cognome: 'Bianchi', cellulare: '+393331112233', tipo: 'lezione_gratuita', importo: null, premio: 'Lezione gratuita', descrizione: 'Premio torneo di Natale', scade_il: '2027-08-31', codice: 'TORNEO1' },
        { id: 'pm2', iscritto_id: 'i7', nome: 'Giulia', cognome: 'Rossi', cellulare: '+393331112233', tipo: 'buono_euro', importo: 10, premio: 'Buono da 10 euro', descrizione: 'Secondo posto al torneo di novembre', scade_il: '2027-08-31', codice: null }];
      let nuovi = [{ id: 'n1', iscritto_id: 'i1', prezzo: 505, metodo: 'carta', sospeso: false, origine: null, rate: [{ stato: 'pagata', riferimento_pagamento: 'cs_demo' }] },
        { id: 'n2', iscritto_id: 'i4', prezzo: 280, metodo: 'contanti', sospeso: false, origine: 'rinnovo in sede', rate: [{ stato: 'pagata', riferimento_pagamento: null }] }];
      let rich = [{ id: 'f1', iscritto_id: 'i2', stagione: '2026/27', metodo: 'bonifico', importo: 22, pagata: false, ricevuta_path: 'demo/ricevuta.jpg', stato: 'in_attesa', creata_il: new Date(Date.now() - 36e5).toISOString(),
          iscritti: { nome: 'Marta', cognome: 'Ferri', cellulare: '333 0000000', livello: 'competition' }, certificati: [{ tipo: 'agonistico', scade_il: '2027-06-30' }] },
        { id: 'f2', iscritto_id: 'i6', stagione: '2026/27', metodo: 'carta', importo: 22, pagata: true, riferimento_pagamento: 'cs_demo', ricevuta_path: null, stato: 'in_attesa', creata_il: new Date(Date.now() - 2 * 864e5).toISOString(),
          iscritti: { nome: 'Chiara', cognome: 'Riva', cellulare: null, livello: null }, certificati: [{ tipo: 'non_agonistico', scade_il: '2027-03-10' }] }];
      let testi = { bonifico_intestatario: 'Mutina Beach Academy SSDaRL', bonifico_iban: 'IT00 X000 0000 0000 0000 0000 000', bonifico_causale_fipav: 'Tesseramento FIPAV 2026/27' };
      let avvisi = [{ id: 1, titolo: 'Nuova richiesta FIPAV', testo: 'Ferri Marta ha chiesto il tesseramento FIPAV (bonifico da verificare).', creata_il: new Date(Date.now() - 36e5).toISOString(), letta_il: null },
        { id: 2, titolo: 'Nuova richiesta FIPAV', testo: 'Riva Chiara ha chiesto il tesseramento FIPAV (pagato in app).', creata_il: new Date(Date.now() - 2 * 864e5).toISOString(), letta_il: new Date().toISOString() }];
      const livDemo = ['skill', 'game', null, 'first', 'competition', 'skill', null, 'skill', 'competition_plus', 'easy_beach'];
      let persone = nomi.map(([cognome, nome], k) => ({ id: 'i' + k, cognome, nome, sede_id: prod[k % prod.length][1], livello: livDemo[k] }));
      let coachDemo = [{ id: 'c1', nome: 'Davis', email: 'davis@esempio.it', attivo: true, collegato: true }, { id: 'c2', nome: 'Biga', email: null, attivo: true, collegato: false }, { id: 'c3', nome: 'Claudio', email: null, attivo: true, collegato: false }];
      let gruppiDemo = [{ id: 'g1', codice: 'G29', sede_id: 'modena', giorno: 1, inizia: '18:30:00', finisce: '20:00:00', formula: 'my6', livello: 'game', posti: 6, coach_id: 'c1', campo: 'Campo 2', iscritti: 6 },
        { id: 'g2', codice: 'G22', sede_id: 'modena', giorno: 1, inizia: '20:00:00', finisce: '21:30:00', formula: 'standard', livello: 'competition', posti: 10, coach_id: 'c1', campo: 'Campo 1', iscritti: 10 },
        { id: 'g3', codice: 'G39', sede_id: 'modena', giorno: 1, inizia: '18:30:00', finisce: '20:00:00', formula: 'standard', livello: 'skill', posti: 10, coach_id: 'c3', campo: 'Campo 3', iscritti: 9 },
        { id: 'g4', codice: 'G17', sede_id: 'mantova', giorno: 1, inizia: '19:00:00', finisce: '20:30:00', formula: 'standard', livello: 'first', posti: 10, coach_id: null, campo: 'Campo 1', iscritti: 9 }];
      const demoGruppiDi = {}, demoAbbDi = {};
      let demoDaVerificare = [{ id: 'k1', iscritto_id: 'i3', nome: 'Paolo', cognome: 'Galli', tipo: 'non_agonistico', scade_dichiarata: '2027-09-30', caricato_il: new Date(Date.now() - 5 * 36e5).toISOString() }];
      const tra = (n) => dataISO(new Date(Date.now() + n * 864e5)); const provaDemo = (n, presenza) => ({ gruppo_id: 'g3', codice: 'G39', giorno: tra(n), inizia: '18:30', finisce: '20:00', campo: 'Campo 3', sede_id: 'modena', coach: 'Claudio', annullata: false, presenza });
      const nuovoDemo = (id, stato, nome, cognome, altro) => ({ id, stato, iscritto_id: 'n' + id, nome, cognome, email: `${nome.toLowerCase()}@esempio.it`, cellulare: '333 000000' + id.slice(1), nato_il: '1996-04-12', minorenne: false, genitore_nome: null, genitore_cellulare: null,
        livello: null, tessera_scade_il: null, esperienza: 'Qualche partita in spiaggia', sede_id: 'modena', creata_il: new Date(Date.now() - 2 * 864e5).toISOString(), prova: null, proposta: null, messaggio: null, ricevuta_path: null, ricevuta_il: null, acquistata_il: null, metodo: null, ...altro });
      let demoNuovi = [nuovoDemo('p1', 'prova_richiesta', 'Elisa', 'Fontana', { esperienza: 'Mai giocato' }),
        nuovoDemo('p2', 'prova_fissata', 'Tommaso', 'Gatti', { nato_il: '2011-06-02', minorenne: true, genitore_nome: 'Laura Gatti', genitore_cellulare: '333 0000009', prova: provaDemo(2, 'prenotato') }),
        nuovoDemo('p3', 'in_valutazione', 'Irene', 'Costa', { esperienza: 'Gioco a pallavolo indoor', prova: provaDemo(-1, 'presente') }),
        nuovoDemo('p4', 'proposta_inviata', 'Andrea', 'Pini', { livello: 'first', prova: provaDemo(-6, 'presente'), ricevuta_path: 'demo/ricevuta.jpg', ricevuta_il: new Date().toISOString(),
          proposta: { gruppi: ['g3'], codici: 'G39', prodotto_id: 'standard-1-quadrimestre', lezioni: 4, dal: tra(3), al: '2027-01-22', prezzo: 73, tessera: 35, nota: null, inviata_il: new Date(Date.now() - 4 * 864e5).toISOString(), giorni: 4 } })];
      const demoPakAdmin = { prima: null, usati: 0, pren: [] };
      const demoEmail = { attive: false, al_responsabile: true, fallite: 0, inviate_7_giorni: 0, coda: [], ultime: [] };
      let demoChiusure = ['2026-12-07', '2026-12-08', '2026-12-23', '2026-12-24', '2026-12-25', '2026-12-26'].map((giorno, k) => ({ giorno, motivo: k === 0 ? 'Chiusura' : k === 1 ? 'Immacolata' : 'Pausa natalizia' })).concat([{ giorno: '2027-02-15', motivo: 'Carnival camp' }, { giorno: '2027-02-16', motivo: 'Carnival camp' }]);
      const contoDemo = (gruppi, prodotto, dal) => { const [, freq, durata] = prodotto.split('-'); const tot = (durata === 'stagione' ? 30 : 15) * Number(freq); const pieno = !!dal && dal >= '2027-01-25';
        const rimaste = pieno ? tot : Math.min(tot, (durata === 'stagione' ? 19 : 4) * Number(freq)); const l = { 'standard-1-quadrimestre': 275, 'standard-2-quadrimestre': 525, 'my6-1-quadrimestre': 330 }[prodotto] || 275;
        return { dal: dal || tra(3), al: pieno || durata === 'stagione' ? '2027-05-17' : '2027-01-22', sede_id: 'modena', lezioni_rimaste: rimaste, lezioni_totali: tot, listino: l, prezzo: Math.round(l * rimaste / tot), tessera: 35,
          solo_unica: Math.round(l * rimaste / tot) < 200, non_vendibile: durata === 'stagione' ? 'Lo stagionale si vende solo fino al 31/10/2026: dopo, solo quadrimestrali e altri pacchetti.' : rimaste < 4 ? `Restano solo ${rimaste} lezioni: un quadrimestrale con meno di 4 lezioni non si vende. Fallo partire dal prossimo quadrimestre.` : null,
          avvisi: durata === 'stagione' ? ['Lo stagionale si vende solo fino al 31/10/2026: dopo, solo quadrimestrali e altri pacchetti.'] : rimaste < 4 ? [`Restano solo ${rimaste} lezioni: un quadrimestrale con meno di 4 lezioni non si vende. Fallo partire dal prossimo quadrimestre.`] : [] }; };
      const scontato = (l) => Math.max(0, Math.round(l - Number(promo.sconto_euro || 0) - l * Number(promo.sconto_percento || 0) / 100));
      const inCorso = () => promo.attiva && new Date(promo.dal) <= new Date() && new Date() <= new Date(promo.al);
      return {
        async rinnovi() {
          const righe = nomi.map(([cognome, nome], k) => { const [prodotto_id, sede_id, listino] = prod[k % prod.length]; const id = 'i' + k;
            return { iscritto_id: id, cognome, nome, livello: persone[k].livello, abbonamento_attuale: 'a' + k, prodotto_id, sede_id, prezzo_listino: listino,
              promozione_id: inCorso() ? promo.id : null, promozione: inCorso() ? promo.nome : null, offerta_fino_al: inCorso() ? promo.al : null,
              prezzo_early_bird: inCorso() ? scontato(listino) : listino, gia_rinnovato: nuovi.some((n) => n.iscritto_id === id), cellulare: '+393331112233' }; });
          return { righe, nuovi };
        },
        async segnaPagato(abbonamento, come, importo) { nuovi.push({ id: 'n' + Date.now(), iscritto_id: 'i' + abbonamento.slice(1), prezzo: importo, metodo: come, sospeso: false, origine: 'rinnovo in sede', rate: [{ stato: 'pagata', riferimento_pagamento: null }] }); },
        async annullaRinnovo(id) { const n = nuovi.find((x) => x.id === id); nuovi = nuovi.filter((x) => x.id !== id); if (n) rateDemo = rateDemo.filter((r) => r.iscritto_id !== n.iscritto_id); },
        async pianoRate(abbonamento, come) { return pianoDemo(prod[Number(abbonamento.slice(1)) % prod.length][2], come); },
        async segnaPagatoRate(abbonamento, come) { const k = Number(abbonamento.slice(1)); const [prodotto_id, sede_id, listino] = prod[k % prod.length]; const pn = pianoDemo(listino, come);
          nuovi.push({ id: 'n' + Date.now(), iscritto_id: 'i' + k, prezzo: pn.totale, metodo: come, sospeso: false, a_rate: true, origine: 'rinnovo in sede', rate: pn.rate.map((x, j) => ({ stato: j ? 'da_pagare' : 'pagata', riferimento_pagamento: null })) });
          for (const x of pn.rate.slice(1)) rateDemo.push({ id: 'r' + k + x.numero, iscritto_id: 'i' + k, nome: nomi[k][1], cognome: nomi[k][0], cellulare: '+393331112233', prodotto_id, sede_id, numero: x.numero, di: pn.rate.length, importo: x.importo, scade_il: x.scade_il, respinta: false, in_corso: false, giorni_ritardo: 0, da_sospendere: false, sospeso: false }); },
        async rateAperte() { return rateDemo; },
        async rataInSede(id) { rateDemo = rateDemo.filter((r) => r.id !== id); },
        async creditoSegna() {},
        async solleciti() { return {}; },
        async senzaApp() { return { buono_fino_al: '2026-12-20 23:59 Europe/Rome', persone: [{ id: 'i21', nome: 'Marta', cognome: 'Bassi', sede_id: 'modena', cellulare: '3331112233' }, { id: 'i22', nome: 'Leo', cognome: 'Conti', sede_id: 'mantova', cellulare: '3334445566', del_genitore: true }, { id: 'i23', nome: 'Ivo', cognome: 'Zanni', sede_id: 'modena', cellulare: null, senza_email: true }] }; },
        async sollecitoFatto() { return { quante: 1, ultimo_il: new Date().toISOString() }; },
        async certificatiDaSollecitare() { const g = (n) => new Date(Date.now() - n * 864e5).toISOString().slice(0, 10);
          return [{ id: 'i1', nome: 'Paolo', cognome: 'Galli', cellulare: '+39 333 0000003', sede_id: 'modena', stato: 'scaduto', scaduto_il: g(64), giorni: 64, gruppi: 'gio 18:30 Game' },
            { id: 'i5', nome: 'Davide', cognome: 'Marini', cellulare: '+39 333 0000005', sede_id: 'modena', stato: 'mancante', manca_dal: g(21), giorni: 21, gruppi: 'gio 18:30 Game' },
            { id: 'i9', nome: 'Elisa', cognome: 'Fontana', cellulare: '+39 333 0000001', sede_id: 'mantova', stato: 'mancante', manca_dal: g(3), giorni: 3, gruppi: 'lun 19:00 First' }]; },
        async pagamenti() { const oggi = new Date(); const g = (n) => new Date(oggi.getTime() + n * 864e5).toISOString().slice(0, 10);
          return { abbonamenti_senza_pagamenti: 0,
            ricevuti: [{ quando: g(-2) + 'T10:00:00Z', tipo: 'Corso', descrizione: 'Standard · 2 volte a settimana · quadrimestre · rata 1 di 3', sede: 'modena', importo: 105, metodo: 'carta', cognome: 'Rossi', nome: 'Giulia' },
              { quando: g(-5) + 'T18:00:00Z', tipo: 'Torneo', descrizione: 'Torneo Misto 2x2 di Natale · 20/12/2026', sede: 'modena', importo: 25, metodo: 'bonifico', cognome: 'Ferri', nome: 'Marta' }],
            da_incassare: [...rateDemo.map((r) => ({ scadenza: r.scade_il, tipo: 'Corso', descrizione: `${nomeProdotto(r.prodotto_id)} · rata ${r.numero} di ${r.di}`, importo: r.importo,
              stato: r.giorni_ritardo > 0 ? 'scaduta' : r.in_corso ? 'in_riscossione' : 'prevista', giorni_ritardo: r.giorni_ritardo, sospeso: r.sospeso, cognome: r.cognome, nome: r.nome, cellulare: r.cellulare, rata_id: r.id })),
              { scadenza: g(15), tipo: 'Torneo', descrizione: 'Torneo Misto 2x2 di Natale · 20/12/2026', importo: 25, stato: 'in_riscossione', giorni_ritardo: 0, cognome: 'Bianchi', nome: 'Luca' }] }; },
        async exportAnagrafica() { return persone.map((p) => ({ ...p, sede: 'Mutina Beach', attivo: true })); },
        async exportAbbonamenti() { return persone.map((p) => ({ cognome: p.cognome, nome: p.nome, abbonamento: 'Standard · 2 volte a settimana · quadrimestre', dal: '2026-09-21', al: '2027-01-24', stato: 'attivo', pagato: 290, da_pagare: 0 })); },
        async saldiAppalestre() { return [{ abbonamento: 'STANDARD 1 VOLTA QUADRI', dal: '2026-09-21', al: '2027-01-22', totali: 15, usate: 8, prenotate: 4, restanti: 3, illimitate: false, esaurito: false, al_giorno: '2026-12-05' }]; },
        async exportSaldiAppalestre() { return persone.map((p, j) => ({ cognome: p.cognome, nome: p.nome, abbonamento: 'STANDARD 1 VOLTA QUADRI', dal: '2026-09-21', al: '2027-01-22', totali: 15, usate: 8, prenotate: 4, restanti: j % 4, nell_app: 'sì', al_giorno: '2026-12-05' })); },
        async sospendiPerRata(id, s) { const r = rateDemo.find((x) => x.id === id); if (r) for (const x of rateDemo) if (x.iscritto_id === r.iscritto_id) x.sospeso = s; },
        async codiciEPremi() { return { codici: codiciDemo, premi: premiDemo }; },
        async salvaCodice(c) { const k = String(c.codice).toUpperCase().replace(/\s/g, ''); if (!/^[A-Z0-9_-]{3,24}$/.test(k)) throw new Error('Il codice deve avere da 3 a 24 lettere o numeri, senza spazi');
          codiciDemo = codiciDemo.filter((x) => x.codice !== k); const pr = persone.find((x) => x.id === c.proprietario);
          codiciDemo.unshift({ codice: k, descrizione: c.descrizione, tipo: c.tipo, importo: c.importo, premio: nomePremioDemo(c.tipo, c.importo), max_utilizzi: c.max_utilizzi, scade_il: c.scade_il, solo_non_iscritti: c.solo_non_iscritti, chiuso: false, proprietario: pr ? `${pr.nome} ${pr.cognome}` : null, usato_da: [] }); return k; },
        async chiudiCodice(codice, chiudi) { const c = codiciDemo.find((x) => x.codice === codice); if (c) c.chiuso = chiudi; },
        async gratuitaNuovo(x) { if (!x.nome || !x.cognome) throw new Error('Scrivi nome e cognome'); if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(x.email || '')) throw new Error('Scrivi un\'email valida: serve per entrare nell\'app'); if (!x.livello) throw new Error('Scegli il livello: serve per proporre le lezioni giuste');
          const id = 'n' + Date.now(); persone.push({ id, nome: x.nome, cognome: x.cognome }); return this.daiPremio({ iscritto: id, tipo: 'lezione_gratuita', descrizione: x.perche }).then(() => ({ nuova_scheda: true, nome: x.nome, cognome: x.cognome })); },
        async daiPremio(x) { const pr = persone.find((y) => y.id === x.iscritto); premiDemo.push({ id: 'pm' + Date.now(), iscritto_id: x.iscritto, nome: pr.nome, cognome: pr.cognome, cellulare: '+393331112233', tipo: x.tipo, importo: x.importo, premio: nomePremioDemo(x.tipo, x.importo), descrizione: x.descrizione, scade_il: x.scade_il || '2027-08-31', codice: null }); },
        async segnaPremio(id) { premiDemo = premiDemo.filter((x) => x.id !== id); },
        async togliPremio(id) { premiDemo = premiDemo.filter((x) => x.id !== id); },
        async prenotaGratuita(id) { premiDemo = premiDemo.filter((x) => x.id !== id); },
        async promo() { return promo; },
        async salvaPromo(p) { promo = { ...promo, ...p, id: 'demo' }; return promo; },
        async fipav() { return rich; },
        async ricevuta() { return null; },
        async gestisciFipav(id, m) { rich = rich.map((x) => x.id === id ? { ...x, ...m } : x); },
        async richiesteTornei() { return demoRichTornei.filter((r) => r.stato !== 'annullata').sort((x, y) => String(x.dal).localeCompare(String(y.dal))); },
        async gestisciRichiestaTorneo(id, stato, messaggio) { demoRichTornei = demoRichTornei.map((r) => r.id === id ? { ...r, stato, risposta: messaggio || null } : r); },
        async rimborsa(id) { rich = rich.filter((x) => x.id !== id); return { ok: true }; },
        async iscritti() { return persone; },
        async assegnaLivello(id, livello) { persone = persone.map((p) => p.id === id ? { ...p, livello } : p); },
        async certificatiDaVerificare() { return demoDaVerificare; },
        async apriCertificato() { return null; },
        async verificaCertificato(id) { demoDaVerificare = demoDaVerificare.filter((c) => c.id !== id); },
        async rifiutaCertificato(id) { demoDaVerificare = demoDaVerificare.filter((c) => c.id !== id); },
        async scheda(id) { const p = persone.find((x) => x.id === id) || {}; return { ...p, fipav_matricola: '1234567', fipav_scade_il: '2027-08-31',email: `${(p.nome || 'nome').toLowerCase()}@esempio.it`, cellulare: '333 0000000', attivo: true, entrato_in_app: id === 'i0',
          gruppi: demoGruppiDi[id] || (demoGruppiDi[id] = id === 'i2' ? [] : [{ id: 'g3', codice: 'G39', giorno: 1, inizia: '18:30', formula: 'standard', livello: 'skill', sede_id: 'modena' }]),
          abbonamenti: demoAbbDi[id] || (demoAbbDi[id] = [{ id: 'a' + id, prodotto_id: 'standard-1-quadrimestre', sede_id: 'modena', dal: '2026-09-21', al: '2027-01-22', prezzo: 275, metodo: 'bonifico', sospeso: false }]),
          certificati: [{ id: 'k' + id, tipo: 'non_agonistico', scade_il: '2027-03-10', ha_file: false, verificato: false, rifiutato: false, caricato_il: '2026-09-20T10:00:00Z' }] }; },
        async salvaIscritto(id, d) { if (id) { persone = persone.map((p) => p.id === id ? { ...p, ...d } : p); return id; } const n = 'i' + Date.now(); persone.push({ id: n, ...d }); return n; },
        async aggiungiAGruppo(id, gruppo) { const g = gruppiDemo.find((x) => x.id === gruppo); (demoGruppiDi[id] = demoGruppiDi[id] || []).push({ id: g.id, codice: g.codice, giorno: g.giorno, inizia: String(g.inizia).slice(0, 5), formula: g.formula, livello: g.livello, sede_id: g.sede_id }); },
        async togliDaGruppo(id, gruppo) { demoGruppiDi[id] = (demoGruppiDi[id] || []).filter((g) => g.id !== gruppo); },
        async listino() { return [{ prodotto_id: 'standard-1-quadrimestre', sede_id: 'modena', prezzo: 275 }, { prodotto_id: 'standard-2-quadrimestre', sede_id: 'modena', prezzo: 525 }, { prodotto_id: 'my6-1-quadrimestre', sede_id: 'modena', prezzo: 330 }, { prodotto_id: 'standard-1-quadrimestre', sede_id: 'mantova', prezzo: 260 }]; },
        async nuovoAbbonamento(id, x) { (demoAbbDi[id] = demoAbbDi[id] || []).unshift({ id: 'a' + Date.now(), prodotto_id: x.prodotto, sede_id: x.sede, dal: x.dal, al: x.al, prezzo: x.prezzo, metodo: x.metodo, sospeso: false }); },
        async impostaCompenso(id, importo) { demoCompensi[id] = importo; },
        async aggiungiVoce(coach_id, giorno, importo, descrizione) { demoVoci.push({ id: 'v' + Date.now(), coach_id, giorno, importo, descrizione }); },
        async togliVoce(id) { demoVoci = demoVoci.filter((v) => v.id !== id); },
        async gruppi() { return gruppiDemo.filter((g) => !g.chiuso); },
        async gruppiChiusi() { return gruppiDemo.filter((g) => g.chiuso); },
        async campi() { return [['modena', 'Campo 1'], ['modena', 'Campo 2'], ['modena', 'Campo 3'], ['modena', 'Campo 4'], ['mantova', 'Campo 1'], ['mantova', 'Campo 2']].map(([sede_id, nome]) => ({ sede_id, nome })); },
        async salvaGruppo(id, d) { const sigla = String(d.codice).toUpperCase(); if (gruppiDemo.some((g) => g.codice === sigla && g.id !== id)) throw new Error(`Il codice ${sigla} è già di un altro gruppo (anche chiuso)`);
          const riga = { codice: sigla, sede_id: d.sede_id, campo: d.campo, giorno: d.giorno, inizia: d.inizia + ':00', finisce: d.finisce + ':00', formula: d.formula, livello: d.livello, posti: d.posti, coach_id: d.coach_id || null };
          const avvisi = gruppiDemo.filter((g) => !g.chiuso && g.id !== id && g.sede_id === d.sede_id && g.campo === d.campo && g.giorno === d.giorno && String(g.inizia).slice(0, 5) < d.finisce && String(g.finisce).slice(0, 5) > d.inizia).map((g) => `Alla stessa ora sullo stesso campo c'è già il ${g.codice}.`);
          const prima = gruppiDemo.find((g) => g.id === id); const tolte = prima && prima.giorno !== d.giorno ? ['Bianchi Sara (recupero)'] : [];
          if (prima) Object.assign(prima, riga); else gruppiDemo.push({ id: 'g' + Date.now(), iscritti: 0, ...riga });
          return { id: prima ? id : gruppiDemo[gruppiDemo.length - 1].id, avvisi, tolte }; },
        async chiudiGruppo(id) { const g = gruppiDemo.find((x) => x.id === id); if (Number(g.iscritti) > 0) throw new Error('Il gruppo ha ancora iscritti: spostali in un altro gruppo dalla loro scheda, poi chiudilo'); g.chiuso = true; return { tolte: [] }; },
        async riapriGruppo(id) { gruppiDemo.find((x) => x.id === id).chiuso = false; },
        async chiusure() { return demoChiusure.filter((c) => c.giorno >= dataISO(new Date())).sort((a, b) => a.giorno.localeCompare(b.giorno)); },
        async aggiungiChiusura(dal, al, motivo) { let n = 0; for (let d = new Date(dal + 'T12:00:00'); dataISO(d) <= (al || dal); d.setDate(d.getDate() + 1)) { n++; demoChiusure = demoChiusure.filter((c) => c.giorno !== dataISO(d)); demoChiusure.push({ giorno: dataISO(d), motivo: motivo || 'Chiusura' }); } return { giorni: n, tolte: [] }; },
        async togliChiusura(giorno) { demoChiusure = demoChiusure.filter((c) => c.giorno !== giorno); },
        async taglieEClub() { return persone.map((p, k) => ({ nome: p.nome, cognome: p.cognome, sede_id: p.sede_id, livello: p.livello, taglia: [null, 'M', 'S', null, 'L', 'M', null, demoProfilo.taglia, 'XL', 'S'][k % 10], club_series: [true, null, false, true, null, null, true, demoProfilo.club, false, null][k % 10] })); },
        async allenatori() { return coachDemo.map((c) => ({ ...c, gruppi: gruppiDemo.filter((g) => g.coach_id === c.id).length })); },
        async assegnaCoach(gruppo, coach) { gruppiDemo = gruppiDemo.map((g) => g.id === gruppo ? { ...g, coach_id: coach } : g); },
        async emailCoach(id, email) { coachDemo = coachDemo.map((c) => c.id === id ? { ...c, email: email || null, collegato: false } : c); },
        async nuovoCoach(nome) { coachDemo.push({ id: 'c' + Date.now(), nome, email: null, attivo: true, collegato: false }); },
        async membri() { return persone.slice(0, 6); },
        async eventi() { return demoEv.lista.map((e) => { const r = (demoEv.righe[e.id] || []).filter((x) => !x.ritirata); return { ...e, iscritti: e.id === 'e1' ? r.filter((x) => !x.in_lista_attesa).length : e.iscritti, pagati: r.filter((x) => x.pagata).length, attesa: r.filter((x) => x.in_lista_attesa).length }; }); },
        async canaleYoutube() {}, async impostaSocial() {}, async atletiMba() { return [{ id: 1, nome: 'Krumins D.', fonte: 'club_series', stagioni: ['2026'] }]; }, async atletiMbaAggiungi() {}, async atletiMbaTogli() {},
        async salvaEvento(id, riga) { if (id) { Object.assign(demoEv.lista.find((x) => x.id === id), riga); return riga; } const n = { id: 'e' + Date.now(), annullato: false, iscritti: 0, finisce: null, ...riga }; demoEv.lista.unshift(n); demoEv.righe[n.id] = []; return n; },
        async iscrittiEvento(id) { return demoEv.righe[id] || []; },
        async eventoPagato(id, come) { for (const l of Object.values(demoEv.righe)) for (const x of l) if (x.id === id) { x.pagata = true; x.metodo = come; } },
        async eventoAmmetti(id) { for (const l of Object.values(demoEv.righe)) for (const x of l) if (x.id === id) x.in_lista_attesa = false; },
        async eventoRitira(id) { for (const l of Object.values(demoEv.righe)) for (const x of l) if (x.id === id) x.ritirata = true; },
        async eventoAggiungi(evento, d) { (demoEv.righe[evento] = demoEv.righe[evento] || []).push({ id: 'r' + Date.now(), iscritto_id: null, nome_esterno: d.nome, cellulare_esterno: d.cell || null, compagno_nome: d.compagno || null, cerca_compagno: !!d.cerca, pagata: false, metodo: null, ritirata: false, in_lista_attesa: false, ricevuta_path: null, creata_il: new Date().toISOString(), iscritti: null }); },
        async pakDi(id) { if (id !== 'i3') return []; return [{ abbonamento_id: 'pk1', dal: '2026-10-03', al: '2027-05-20', scaduto: false, totali: 11, usati: demoPakAdmin.usati + 0, prenotati: demoPakAdmin.pren.length,
          rimasti: 11 - demoPakAdmin.usati - demoPakAdmin.pren.length, usati_prima: demoPakAdmin.prima, contati_al: demoPakAdmin.prima == null ? null : dataISO(new Date()), prenotazioni: demoPakAdmin.pren }]; },
        async pakRiepilogo() { return [{ abbonamento_id: 'pk1', iscritto_id: 'i3', nome: 'Paolo', cognome: 'Galli', livello: 'first', sede_id: 'modena', al: '2027-05-20', totali: 11, usati: demoPakAdmin.usati, prenotati: demoPakAdmin.pren.length,
            rimasti: 11 - demoPakAdmin.usati - demoPakAdmin.pren.length, da_caricare: demoPakAdmin.prima == null, in_gruppo: true },
          { abbonamento_id: 'pk2', iscritto_id: 'i6', nome: 'Chiara', cognome: 'Riva', livello: null, sede_id: 'mantova', al: '2027-06-18', totali: 11, usati: 0, prenotati: 0, rimasti: 11, da_caricare: true, in_gruppo: false }]; },
        async pakUsati(_a, usati) { demoPakAdmin.prima = usati; demoPakAdmin.usati = usati; },
        async prenotaPakPer(_i, gruppo, giorno) { const g = gruppiDemo.find((x) => x.id === gruppo) || {}; demoPakAdmin.pren.push({ gruppo_id: gruppo, codice: g.codice, giorno, inizia: String(g.inizia || '').slice(0, 5), stato: 'prenotato' }); },
        async togliPakPer(_i, gruppo, giorno) { demoPakAdmin.pren = demoPakAdmin.pren.filter((x) => !(x.gruppo_id === gruppo && x.giorno === giorno)); },
        async nuovi() { return demoNuovi; },
        async amiciPortati() { return { [demoNuovi[0] && demoNuovi[0].iscritto_id]: { da: 'Sara Bianchi', premiato: false } }; },
        async commentiProve() { const v = demoNuovi.find((x) => x.stato === 'in_valutazione'); const out = v ? { [v.iscritto_id]: { testo: 'Buona coordinazione, palleggio da migliorare. Direi First.', da: 'Claudio', il: new Date().toISOString(), giorno: v.prova && v.prova.giorno } } : {};
          for (const [k, c] of Object.entries(demoCommenti)) out[k.split('|')[2]] = { ...c, giorno: k.split('|')[0] }; return out; },
        async segnaAmico() { return 'Sara'; },
        async prossimeLezioni() { return [2, 9, 16, 23].map((n, k) => ({ giorno: tra(n), liberi: k === 1 ? 0 : 1 })); },
        async fissaProva(id, gruppo, giorno) { demoNuovi = demoNuovi.map((x) => x.id === id ? { ...x, stato: 'prova_fissata', prova: { ...provaDemo(0, 'prenotato'), giorno } } : x); },
        async calcolaProposta(gruppi, prodotto, dal) { if (prodotto.split('-')[1] === '2' && gruppi[0] === gruppi[1]) throw new Error('Scegli due gruppi diversi'); return contoDemo(gruppi, prodotto, dal); },
        async inviaProposta(id, x) { const c = contoDemo(x.gruppi, x.prodotto, x.dal); if (c.non_vendibile) throw new Error(c.non_vendibile); demoNuovi = demoNuovi.map((y) => y.id === id ? { ...y, stato: 'proposta_inviata', livello: x.livello, messaggio: null,
          proposta: { gruppi: x.gruppi, codici: x.gruppi.map((g) => (gruppiDemo.find((z) => z.id === g) || {}).codice).join(' + '), prodotto_id: x.prodotto, lezioni: c.lezioni_rimaste, dal: c.dal, al: c.al, prezzo: x.prezzo, tessera: x.tessera, nota: x.nota || null, inviata_il: new Date().toISOString(), giorni: 0 } } : y); },
        async confermaAcquistoRate(id, come) { demoNuovi = demoNuovi.map((x) => x.id === id ? { ...x, stato: 'acquistata', acquistata_il: new Date().toISOString(), metodo: come } : x); },
        async confermaAcquisto(id, come) { demoNuovi = demoNuovi.map((x) => x.id === id ? { ...x, stato: 'acquistata', acquistata_il: new Date().toISOString(), metodo: come } : x); },
        async chiudiProposta(id) { demoNuovi = demoNuovi.filter((x) => x.id !== id); },
        async apriProposta(id) { const p = persone.find((x) => x.id === id) || {}; const gia = demoNuovi.find((x) => x.iscritto_id === id); if (gia) return gia.id;
          demoNuovi.push(nuovoDemo('p' + Date.now(), 'in_valutazione', p.nome || 'Nome', p.cognome || 'Cognome', { iscritto_id: id, livello: p.livello || null, tessera_scade_il: '2027-08-31', esperienza: 'Inserita dal responsabile', cellulare: '333 0000000', nato_il: null })); return demoNuovi[demoNuovi.length - 1].id; },
        async testi() { return testi; },
        async salvaTesti(t) { testi = { ...testi, ...t }; },
        async avvisi() { return avvisi; },
        async emailStato() { return { ...demoEmail, in_coda: demoEmail.coda.length, ultime: demoEmail.ultime.slice(0, 8) }; },
        async emailImposta(accese, alResponsabile) { demoEmail.attive = accese; demoEmail.al_responsabile = alResponsabile; },
        async promemoriaStato() { return { programmato: true, ultimi_7_giorni: 9, per_tipo: { rata: 3, certificato: 4, pak_pochi: 2 } }; },
        async promemoriaAdesso() { return 2; },
        async asiStato() { return JSON.parse(JSON.stringify(demoAsi)); },
        async asiPersona() { return { codice_fiscale: null, qualifica: 'A' }; },
        async asiPersonaImposta() {},
        async asiImposta(x) { demoAsi.attivo = x.attivo; demoAsi.impostazioni = { codice_affiliazione: x.codice_affiliazione, disciplina_id: x.disciplina_id, tipo_tessera: x.tipo_tessera, qualifica: x.qualifica, stagione: x.stagione }; },
        async asi(azione, iscritto) { const q = demoAsi.da_fare.find((x) => x.iscritto_id === iscritto);
          if (azione === 'prova') return { ok: true, discipline: [{ id: 77, disciplina: 'BEACH VOLLEY' }] };
          if (azione === 'importa') { const n = demoAsi.da_fare.length; demoAsi.fatte += Math.max(0, n - 1); demoAsi.da_fare = demoAsi.da_fare.slice(-1); return { lette: 212, nuove: Math.max(0, n - 1), cambiate: 0, gia_presenti: 0, senza_tessera: demoAsi.da_fare.length, non_trovate: [{ nome: 'Neri Franco', cod_fisc: 'NRIFNC88B12F257K', cod_tessera: '25MO2210' }] }; }
          if (azione === 'anteprima') return { attivo: demoAsi.attivo, stagione: demoAsi.impostazioni.stagione, mancano: q.ha_cf ? [] : ['il codice fiscale'], persona: `${q.cognome} ${q.nome}`, corpo: { disciplina: 77, qualifica: 'A', tipo_tessera: 'B', codice_affiliazione: demoAsi.impostazioni.codice_affiliazione, nome: q.nome, cognome: q.cognome, codice_fiscale: q.ha_cf ? 'XXXXXX00X00X000X' : undefined, email: 'esempio@esempio.it' } };
          if (!q.ha_cf) throw new Error('Manca il codice fiscale: senza non si può cercare né creare la tessera.');
          const fatto = (numero, come) => { demoAsi.da_fare = demoAsi.da_fare.filter((x) => x !== q); demoAsi.fatte++; demoAsi.registro.unshift({ quando: new Date().toISOString(), azione: come, esito: 'ok', codice_tessera: numero, persona: `${q.cognome} ${q.nome}` }); };
          if (q.cognome === 'Conti') { fatto('99887766', 'trovata su ASI'); return { esito: 'gia_tesserato', codice_tessera: '99887766' }; }
          if (azione === 'controlla') return { esito: 'non_trovato' };
          if (!demoAsi.attivo) throw new Error('La creazione delle tessere è spenta: accendila nelle impostazioni ASI solo quando avete deciso di tesserare dall\'app.');
          fatto('12345678', 'creata dall\'app'); return { esito: 'creata', codice_tessera: '12345678' }; },
        async torneoImporta() { if (demoTorneo.squadre.length) throw new Error('Le coppie degli iscritti ci sono già tutte'); demoTorneo.squadre = COPPIE_DEMO.map((nome, k) => ({ id: 's' + k, nome, girone: null })); return demoTorneo.squadre.length; },
        async torneoCoppia(_e, nome, squadra) { const s = demoTorneo.squadre.find((x) => x.id === squadra);
          if (s) { const vecchio = s.nome; s.nome = nome; for (const g of demoTorneo.gironi) { for (const x of g.partite) { if (x.a === vecchio) x.a = nome; if (x.b === vecchio) x.b = nome; } } demoClassifica(); return; }
          if (demoTorneo.gironi.length || demoTorneo.finali.length) throw new Error('Gironi o tabellone sono già fatti: per aggiungere una coppia azzera e rifai');
          demoTorneo.squadre.push({ id: 's' + Date.now(), nome: String(nome).trim(), girone: null }); },
        async torneoTogliCoppia(id) { if (demoTorneo.gironi.length || demoTorneo.finali.length) throw new Error('Questa coppia è già nei gironi o nel tabellone: per toglierla azzera e rifai'); demoTorneo.squadre = demoTorneo.squadre.filter((s) => s.id !== id); },
        async torneoGironi(_e, quanti) { if (demoTorneo.gironi.length || demoTorneo.finali.length) throw new Error('Gironi o tabellone ci sono già: prima azzera');
          const q = Number(quanti) || 2; if (demoTorneo.squadre.length < q * 2) throw new Error('Servono almeno due coppie per girone');
          const mischiate = demoTorneo.squadre.map((s) => [Math.random(), s]).sort((x, y) => x[0] - y[0]).map((x) => x[1]); return demoGironi(Object.fromEntries(mischiate.map((s, k) => [s.id, 'ABCDEFGH'[k % q]]))); },
        async torneoTabellone(ev, nome, da, a) { if (nome) throw new Error('Nella demo si prova solo "Un tabellone solo": Gold, Silver e Bronze funzionano nell\'app vera.'); return this.torneoFinali(ev, a); },
        async torneoFinali() { if (demoTorneo.gironi.length !== 2) throw new Error('Nella demo il tabellone finale si fa con due gironi'); const aperte = demoTorneo.gironi.some((g) => g.partite.some((x) => x.punti_a == null)); if (aperte) throw new Error('Mancano ancora dei risultati dei gironi'); demoClassifica();
          const t1 = (g) => demoTorneo.gironi[g].classifica; demoTorneo.finali = [{ turno: 2, nome: 'Semifinali', partite: [{ id: 'f1', posto: 1, a: t1(0)[0].nome, b: t1(1)[1].nome, punti_a: null, punti_b: null }, { id: 'f2', posto: 2, a: t1(1)[0].nome, b: t1(0)[1].nome, punti_a: null, punti_b: null }] }, { turno: 1, nome: 'Finale', partite: [{ id: 'f3', posto: 1, a: null, b: null, punti_a: null, punti_b: null }] }]; demoTorneo.terzo_posto = { id: 'f4', a: null, b: null, punti_a: null, punti_b: null, passa_da_sola: false }; return 4; },
        async torneoRisultato(id, a, b) { if (a != null && a === b) throw new Error('Nel beach volley non c\'è il pareggio: controlla il punteggio');
          for (const g of demoTorneo.gironi) for (const x of g.partite) if (x.id === id) { x.punti_a = a; x.punti_b = b; }
          demoClassifica();
          for (const f of demoTorneo.finali) for (const x of f.partite) if (x.id === id) { x.punti_a = a; x.punti_b = b; const fin = demoTorneo.finali[1].partite[0]; const v = a > b ? x.a : x.b;
            if (f.turno === 2) { if (x.posto === 1) fin.a = v; else fin.b = v; } else demoTorneo.podio = [{ posto: 1, nome: v }, { posto: 2, nome: a > b ? x.b : x.a }].concat(demoTorneo.podio.filter((y) => y.posto >= 3)); } },
        async torneoFormato(_e, g, f) { demoTorneo.evento.formato_gironi = g; demoTorneo.evento.formato_finali = f; },
        async mutinersSeguiti() {},
        async torneoMostraPartite(_e, si) { demoTorneo.evento.partite_visibili = !!si; },
        async torneoProgramma(_e, campi, minuti, schema) { Object.assign(demoTorneo.evento, { campi, minuti_partita: minuti, schema_tabelloni: schema }); },
        async ingressiApp() { const giorni = Array.from({ length: 14 }, (_, k) => ({ giorno: dataISO(new Date(Date.now() - (13 - k) * 864e5)), entrati: k < 12 ? (k % 3) : [21, 9][k - 12] }));
          return { attivi: 292, dentro: 48, oggi: 9, ieri: 21, settimana: 37, aperta_7_giorni: 41, sedi: { modena: { attivi: 249, dentro: 40 }, mantova: { attivi: 43, dentro: 8 } }, giorni, buoni_dati: 48, buoni_usati: 6 }; },
        async torneoGironiScelti(_e, scelte) { if (demoTorneo.gironi.length || demoTorneo.finali.length) throw new Error('Gironi o tabellone ci sono già: prima azzera');
          const conta = {}; for (const l of Object.values(scelte || {})) conta[l] = (conta[l] || 0) + 1; if (Object.values(conta).some((n) => n < 2)) throw new Error('Ogni girone deve avere almeno due coppie'); return demoGironi(scelte); },
        async torneoRisultatoSet(id, a, b) { const piu = a.length > 1; const pa = !a.length ? null : piu ? a.filter((x, k) => x > b[k]).length : a[0], pb = !a.length ? null : piu ? b.filter((x, k) => x > a[k]).length : b[0];
          if (!piu && pa != null && pa === pb) throw new Error('Nel set 1 c\'è un pareggio: controlla il punteggio');
          const tutte = [...demoTorneo.gironi.flatMap((g) => g.partite), ...demoTorneo.finali.flatMap((f) => f.partite), ...(demoTorneo.terzo_posto ? [demoTorneo.terzo_posto] : [])]; const x = tutte.find((y) => y.id === id); if (!x) return;
          if (id === 'f4') { x.punti_a = pa; x.punti_b = pb; demoTorneo.podio = demoTorneo.podio.filter((y) => y.posto < 3).concat(pa == null ? [] : [{ posto: 3, nome: pa > pb ? x.a : x.b }, { posto: 4, nome: pa > pb ? x.b : x.a }]); }
          else await this.torneoRisultato(id, pa, pb);
          x.set_a = a.length ? a : null; x.set_b = b.length ? b : null; demoClassifica();
          const semi = (demoTorneo.finali.find((f) => f.turno === 2) || { partite: [] }).partite; if (demoTorneo.terzo_posto && semi.length === 2) { const perde = (s) => s.punti_a == null ? null : s.punti_a > s.punti_b ? s.b : s.a; demoTorneo.terzo_posto.a = perde(semi[0]); demoTorneo.terzo_posto.b = perde(semi[1]); } },
        async torneoAzzera(_e, cosa) { demoTorneo.finali = []; demoTorneo.podio = []; demoTorneo.terzo_posto = null; if (cosa !== 'finali') { demoTorneo.gironi = []; demoTorneo.squadre.forEach((s) => { s.girone = null; }); } if (cosa === 'coppie') demoTorneo.squadre = []; },
        async aggiornaCalendario() { return { fipav: { letti: 156 }, aibvc: { letti: 18 } }; },
        async aggiornaRisultati() { return { fipav: { letti: 30 }, aibvc: { letti: 12 } }; },
        async socioTogli() {},
        async emailProva() { demoEmail.coda.push({ a: 'tu@esempio.it', oggetto: 'Prova: le email dell\'app funzionano', creata_il: new Date().toISOString() }); return 'tu@esempio.it'; },
        async emailInvia() { const n = demoEmail.coda.length; demoEmail.ultime.unshift(...demoEmail.coda.map((x) => ({ ...x, inviata: true, errore: null }))); demoEmail.inviate_7_giorni += n; demoEmail.coda = []; return { inviate: n, fallite: 0 }; },
        async avvisiLetti() { avvisi = avvisi.map((a) => ({ ...a, letta_il: a.letta_il || new Date().toISOString() })); }
      };
    })()
  };
}

let api = DEMO ? apiDemo() : apiVera();
const apiBase = api;

/* ---------------- "Vedi come lo vede lui": l'area di un iscritto, solo da guardare ---------------- */
// Il responsabile apre la scheda di un iscritto e tocca "Guarda la sua app": l'app mostra la sua area con i suoi dati
// (presi tutti insieme da guarda_come), ma ogni azione (prenotare, pagare, salvare...) viene bloccata.
let ANTEPRIMA = null, schedaDaRiaprire = null;
const LETTURE_LIBERE = new Set(['sessione', 'evento', 'scontoIban', 'prossimeChiusure', 'dirette', 'calendario', 'bacheca', 'torneiRisultati', 'torneo', 'storico',
  'eventiPubblici', 'faq', 'linkFoto', 'fotoSocio', 'socioBacheca', 'pushChiave', 'linkTessera', 'social', 'admin']);
function apiAnteprima(base, b) {
  const finte = {
    collega: async () => 'iscritto', informativa: async () => null, miaSquadra: async () => ({}), io: async () => b.io, proposta: async () => b.proposta || null,
    area: async () => b.area || null, mieGratuite: async () => b.gratuite || [], mioCertificato: async () => b.certificato || null, pak: async () => b.pak || null,
    pakOfferta: async () => b.pak_offerta || null, eventi: async () => b.eventi || null, mieRate: async () => b.rate || [], premi: async () => b.premi || null,
    miaTessera: async () => b.tessera || null, codiceAmico: async () => b.amico || null, codaPerMe: async () => b.coda || { piene: [], mie: [] },
    mieRichiesteTornei: async () => b.richieste_tornei || [],
    rinnovi: async () => (await base.rinnovi()).filter((r) => r.iscritto_id === b.io.id),
    fipav: async () => ({ ...(await base.fipav()), richiesta: b.fipav || null }),
    esci: async () => { throw new Error('Sei nell\'anteprima: per uscire tocca "Torna alla scheda" in alto.'); } };
  return new Proxy(base, { get(t, k) {
    if (k in finte) return finte[k];
    const v = t[k];
    if (typeof v !== 'function' || LETTURE_LIBERE.has(k)) return typeof v === 'function' ? v.bind(t) : v;
    return async () => { throw new Error('Sei nell\'anteprima: qui puoi solo guardare, non cambiare nulla.'); };
  } });
}
async function apriAnteprima(id) {
  const b = await apiBase.guardaCome(id);
  ANTEPRIMA = { id, nome: `${b.io.nome || ''} ${b.io.cognome || ''}`.trim() };
  api = apiAnteprima(apiBase, b);
  parteCasa = 'corsi';
  document.body.classList.remove('largo');
  await vistaCasa(true);
  window.scrollTo(0, 0);
}
function chiudiAnteprima() {
  if (!ANTEPRIMA) return;
  schedaDaRiaprire = ANTEPRIMA.id;
  ANTEPRIMA = null; api = apiBase; parteCasa = 'corsi';
  vistaAdmin('iscritti', adminHaScheda).catch(errore);
}
const bandaAnteprima = () => ANTEPRIMA ? h('div', { class: 'banda-anteprima' },
  h('p', {}, h('b', {}, `Stai guardando l'app di ${ANTEPRIMA.nome}`), h('br'), 'Solo da guardare: i pulsanti non cambiano nulla.'),
  h('button', { class: 'btn', type: 'button', onclick: chiudiAnteprima }, 'Torna alla scheda')) : null;

/* ---------------- piccoli attrezzi ---------------- */
const app = document.getElementById('app');
// Un pezzo vuoto (null o false) non deve mai comparire come testo "null" nella pagina.
for (const nome of ['replaceChildren', 'append']) {
  const prima = Element.prototype[nome];
  Element.prototype[nome] = function (...pezzi) { return prima.apply(this, pezzi.filter((x) => x != null && x !== false)); };
}
const h = (tag, attrs = {}, ...figli) => {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v == null || v === false) continue;
    if (k === 'class') el.className = v;
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else el.setAttribute(k, v === true ? '' : v);
  }
  for (const f of figli.flat()) if (f != null && f !== false) el.append(f.nodeType ? f : document.createTextNode(String(f)));
  return el;
};
const VERSIONE = '83 del 12 dicembre';
// Chi è dentro vede "Esci" in alto a destra, su ogni pagina.
let loggato = false;
// Pulsante "Indietro": l'app si ricorda dove eri (sezioni, schede, aree) e ci torna. Funziona anche il tasto indietro del telefono.
const storia = []; let inRitorno = false;
function ricorda(torna) { if (inRitorno || typeof torna !== 'function') return; storia.push(torna); if (storia.length > 30) storia.shift(); try { history.pushState({ mba: storia.length }, ''); } catch (e) { /* niente */ } document.querySelectorAll('.indietro-alto').forEach((b) => { b.hidden = false; }); }
async function tornaIndietro() { const fn = storia.pop(); if (!fn) return; inRitorno = true; try { await fn(); } catch (e) { errore(e); } finally { inRitorno = false; } window.scrollTo({ top: 0 }); }
window.addEventListener('popstate', () => { if (storia.length) tornaIndietro(); });
const esciInAlto = () => h('div', { class: 'barra-alto' }, h('button', { class: 'esci-alto indietro-alto', type: 'button', hidden: !storia.length, onclick: () => { if (storia.length) history.back(); } }, '‹ Indietro'),
  h('button', { class: 'esci-alto', type: 'button', onclick: () => vistaPin() }, 'PIN'),
  h('button', { class: 'esci-alto', type: 'button', onclick: async () => { await api.esci(); vistaAccesso(); } }, 'Esci'));
const mostra = (...nodi) => { document.body.classList.remove('con-menu-basso', 'area-admin', 'area-largo'); app.replaceChildren(...(loggato && !ANTEPRIMA ? [esciInAlto()] : []), ...[bandaAnteprima(), ...nodi.flat()].filter(Boolean), h('p', { class: 'versione' }, `Versione ${VERSIONE}`)); };
// Scegli il PIN: la prossima volta si entra con email + PIN, senza aspettare il codice
function vistaPin() {
  const uno = h('input', { type: 'password', inputmode: 'numeric', autocomplete: 'new-password', maxlength: 6, placeholder: '••••••' });
  const due = h('input', { type: 'password', inputmode: 'numeric', autocomplete: 'new-password', maxlength: 6, placeholder: '••••••' });
  const salva = h('button', { class: 'btn', type: 'button' }, 'Salva il PIN');
  salva.addEventListener('click', async () => {
    if (!/^\d{6}$/.test(uno.value)) { toast('Il PIN ha 6 cifre, solo numeri.'); return; }
    if (/^(\d)\1{5}$/.test(uno.value) || '0123456789'.includes(uno.value) || '9876543210'.includes(uno.value)) { toast('Troppo facile: evita 111111 o 123456.'); return; }
    if (uno.value !== due.value) { toast('I due PIN non sono uguali.'); return; }
    salva.disabled = true;
    try { await api.impostaPin(uno.value); toast('PIN salvato: la prossima volta entri con email e PIN.'); await vistaCasa(); } catch (e) { errore(e); salva.disabled = false; } });
  mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, 'Il tuo PIN'), h('p', { class: 'sub' }, 'Per entrare più in fretta')),
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'SCEGLI UN PIN DI 6 CIFRE'),
      h('p', { class: 'muted' }, 'La prossima volta scrivi la tua email e il PIN, senza aspettare il codice via email. Il codice via email continua a funzionare.'),
      campo('PIN', uno), campo('Ripeti il PIN', due), salva,
      h('button', { class: 'link', type: 'button', onclick: () => vistaCasa().catch(errore) }, 'Indietro')));
  uno.focus();
}
const euro = (n) => Number(n).toLocaleString('it-IT', { style: 'currency', currency: 'EUR', minimumFractionDigits: Number.isInteger(Number(n)) ? 0 : 2 });
let timerToast;
const toast = (msg) => {
  const t = document.getElementById('toast'); t.textContent = msg; t.classList.add('on');
  clearTimeout(timerToast); timerToast = setTimeout(() => t.classList.remove('on'), 4200);
};
const errore = (e) => { console.error(e); toast(e && e.message ? e.message : 'Qualcosa non ha funzionato. Riprova.'); };
const FORMULE = { standard: 'Standard', under: 'Under', my6: 'My6', super8: 'Super8' };
const LIVELLI = { easy_beach: 'Easy Beach', first: 'First', skill: 'Skill', game: 'Game', competition: 'Competition', competition_plus: 'Competition+' };
const GIORNI = ['', 'Lunedì', 'Martedì', 'Mercoledì', 'Giovedì', 'Venerdì', 'Sabato', 'Domenica'];
function dataISO(d) { return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; }
const SEDI = { modena: 'Modena', mantova: 'Mantova' };
const nomeProdotto = (id) => {
  const [f, n] = String(id).split('-');
  return `${FORMULE[f] || f} · ${n === '2' ? '2 volte' : '1 volta'} a settimana`;
};
const marchio = () => h('div', { class: 'marchio' }, h('img', { src: 'icons/icona_MBA_192.png', alt: '', width: 56, height: 56 }), h('p', { class: 'brand' }, 'MUTINA BEACH ACADEMY'));
const avviso = () => DEMO ? h('p', { class: 'demo' }, 'Versione dimostrativa: dati finti, nessun pagamento reale.') : null;

/* ---------------- accesso ---------------- */
function vistaAccesso() {
  loggato = false;
  const email = h('input', { type: 'email', id: 'email', autocomplete: 'email', inputmode: 'email', required: true, placeholder: 'nome@esempio.it' });
  const invia = h('button', { class: 'btn', type: 'submit' }, 'Mandami il codice');
  const form = h('form', { class: 'card', onsubmit: async (ev) => {
    ev.preventDefault(); invia.disabled = true;
    try { await api.mandaCodice(email.value.trim()); vistaCodice(email.value.trim()); }
    catch (e) { errore(e); invia.disabled = false; }
  } },
    h('p', { class: 'hand' }, 'ENTRA NELLA TUA AREA'),
    h('label', { for: 'email' }, 'La tua email', email),
    h('p', { class: 'muted' }, 'Se sei già iscritto usa l\'email che hai dato alla scuola. Se sei nuovo, entra con la tua: puoi chiedere la prova gratuita. Ti arriva un codice di 6 cifre, senza password.'),
    invia);
  const pin = h('input', { type: 'password', id: 'pin', inputmode: 'numeric', autocomplete: 'current-password', maxlength: 6, pattern: '[0-9]{6}', placeholder: '••••••' });
  const entraPin = h('button', { class: 'btn vuoto', type: 'button' }, 'Entra con il PIN');
  const zonaPin = h('div', { hidden: true }, h('label', { for: 'pin' }, 'Il tuo PIN (6 cifre)', pin), entraPin);
  entraPin.addEventListener('click', async () => {
    if (!email.value.trim()) { toast('Scrivi prima la tua email.'); email.focus(); return; }
    if (!/^\d{6}$/.test(pin.value)) { toast('Il PIN ha 6 cifre.'); return; }
    entraPin.disabled = true;
    try { await api.entraConPin(email.value.trim(), pin.value); await vistaCasa(); } catch (e) { errore(e); entraPin.disabled = false; } });
  pin.addEventListener('keydown', (ev) => { if (ev.key === 'Enter') { ev.preventDefault(); entraPin.click(); } });
  const apriPin = h('button', { class: 'link', type: 'button', onclick: () => { zonaPin.hidden = false; apriPin.hidden = true; pin.focus(); } }, 'Hai già scelto un PIN? Entra con il PIN');
  form.append(apriPin, zonaPin);
  mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, 'Ciao Mutiner'), h('p', { class: 'sub' }, 'Corsi, rinnovi e tornei in un posto solo')), avviso(), form,
    h('button', { class: 'link', type: 'button', onclick: () => { history.replaceState(null, '', '#faq'); vistaFaq(); } }, 'Domande frequenti'),
    DEMO ? h('button', { class: 'link', type: 'button', onclick: async () => { await api.entraDaResponsabile(); await vistaCasa(); } }, 'Guarda l\'area del responsabile (demo)') : null,
    DEMO ? h('button', { class: 'link', type: 'button', onclick: async () => { await api.entraDaCoach(); await vistaCasa(); } }, 'Guarda l\'area dell\'allenatore (demo)') : null,
    DEMO ? h('button', { class: 'link', type: 'button', onclick: async () => { await api.entraDaNuovo(); await vistaCasa(); } }, 'Guarda il percorso di chi è nuovo (demo)') : null,
    DEMO ? h('button', { class: 'link', type: 'button', onclick: async () => { await api.entraDaPak(); await vistaCasa(); } }, 'Guarda l\'area di chi ha il Pak 11 (demo)') : null);
}

function vistaCodice(email) {
  const codice = h('input', { id: 'codice', inputmode: 'numeric', autocomplete: 'one-time-code', maxlength: 6, required: true, placeholder: '000000' });
  const entra = h('button', { class: 'btn', type: 'submit' }, 'Entra');
  mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, 'Controlla la mail')), avviso(),
    h('form', { class: 'card', onsubmit: async (ev) => {
      ev.preventDefault(); entra.disabled = true;
      try { await api.verificaCodice(email, codice.value.trim()); await vistaCasa(); }
      catch (e) { errore(e); entra.disabled = false; }
    } },
      h('p', { class: 'muted' }, `Abbiamo mandato un codice a ${email}.`, DEMO ? ' In demo va bene qualsiasi codice di 6 cifre.' : ''),
      h('p', { class: 'muted' }, 'Se nell\'email trovi un link al posto del codice, toccalo: entri direttamente.'),
      h('label', { for: 'codice' }, 'Codice di 6 cifre', codice), entra,
      h('button', { class: 'link', type: 'button', onclick: vistaAccesso }, 'Cambia email')));
  codice.focus();
}

/* ---------------- casa: il tuo rinnovo ---------------- */
function contoAllaRovescia(fine) {
  const box = h('div', { class: 'count', role: 'timer', 'aria-label': 'Tempo rimasto per l\'offerta' });
  const aggiorna = () => {
    const ms = Math.max(0, new Date(fine) - Date.now());
    const g = Math.floor(ms / 864e5), o = Math.floor(ms % 864e5 / 36e5), m = Math.floor(ms % 36e5 / 6e4);
    box.replaceChildren(...[[g, 'giorni'], [o, 'ore'], [m, 'minuti']].map(([n, l]) => h('div', {}, h('b', {}, n), h('span', {}, l))));
  };
  aggiorna(); const t = setInterval(() => { if (!box.isConnected) clearInterval(t); else aggiorna(); }, 30000);
  return box;
}

function schedaRinnovo(r, scontoIban, premi) {
  let metodo = 'sepa', modo = 'unica', piano = null, buono = { sconto: 0 };
  const haBuoni = !!(premi && (premi.premi || []).some((x) => x.tipo === 'buono_euro'));
  const inPromo = r.promozione_id != null && r.prezzo_early_bird != null;
  const base = () => inPromo ? Number(r.prezzo_early_bird) : Number(r.prezzo_listino) - (metodo === 'sepa' ? scontoIban : 0);
  const prezzo = () => Math.round((base() - Number(buono.sconto || 0)) * 100) / 100;
  const cifra = h('div', { class: 'price' });
  const barrato = h('span', { class: 'strike' }, euro(r.prezzo_listino));
  const nota = h('p', { class: 'muted' }), notaBuono = h('p', { class: 'muted' }), elenco = h('div', { class: 'lista' });
  const conto = inPromo && !r.gia_rinnovato ? contoAllaRovescia(r.offerta_fino_al) : null;
  const paga = h('button', { class: inPromo ? 'btn notte' : 'btn', type: 'button' });
  const bottoni = {};
  const dipingi = () => {
    for (const [k, b] of Object.entries(bottoni)) b.setAttribute('aria-pressed', String(k === metodo));
    barrato.hidden = !(inPromo && modo === 'unica'); if (conto) conto.hidden = modo !== 'unica'; notaBuono.hidden = true; elenco.replaceChildren();
    if (modo === 'rate') {
      if (!piano) { cifra.textContent = '…'; paga.disabled = true; paga.textContent = 'Calcolo le rate…'; nota.textContent = ''; return; }
      if (!piano.possibile) { cifra.textContent = euro(base()); paga.disabled = true; paga.textContent = 'Rate non disponibili'; nota.textContent = `${piano.motivo || 'Per questo corso non sono previste rate'}.`; return; }
      cifra.textContent = euro(piano.totale); paga.disabled = false; paga.textContent = `Paga la prima rata · ${euro(piano.rate[0].importo)}`;
      nota.textContent = `A rate il corso costa il ${piano.maggiorazione}% in più del listino (${euro(piano.listino)})${inPromo ? ' e non vale l\'early bird' : ''}. ${metodo === 'sepa' ? 'Con la carta la maggiorazione sarebbe più alta.' : 'Con addebito sul conto la maggiorazione è più bassa.'}`;
      elenco.replaceChildren(...piano.rate.map((x) => h('div', { class: 'row' }, h('span', {}, x.numero === 1 ? 'Rata 1 · oggi' : `Rata ${x.numero} · entro il ${giornoBreve(x.scade_il)}`), h('b', {}, euro(x.importo)))),
        h('p', { class: 'muted' }, 'Le rate dopo la prima le paghi da qui, oppure in sede. Due settimane dopo una scadenza non pagata l\'abbonamento viene sospeso.'));
      return;
    }
    cifra.textContent = euro(prezzo()); paga.disabled = false;
    paga.textContent = `Rinnova ora · ${euro(prezzo())}`;
    nota.textContent = inPromo ? 'Prezzo early bird: non si somma allo sconto per l\'addebito sul conto.'
      : metodo === 'sepa' ? `Con addebito sul conto risparmi ${euro(scontoIban)}.` : `Con addebito sul conto pagheresti ${euro(scontoIban)} in meno.`;
    if (Number(buono.sconto) > 0) { notaBuono.hidden = false; notaBuono.textContent = `Hai un buono di ${euro(buono.sconto)}: è già scalato dal prezzo.`; }
  };
  const caricaPiano = async () => { piano = null; dipingi(); const m = metodo;
    try { const x = await api.pianoRate(r.abbonamento_attuale, m); if (m === metodo) { piano = x || { possibile: false }; dipingi(); } }
    catch (e) { console.error(e); if (m === metodo) { piano = { possibile: false, motivo: 'Le rate non sono ancora attive: scrivi alla segreteria' }; dipingi(); } } };
  const caricaBuono = async () => { if (!haBuoni) return; const m = metodo;
    try { const x = await api.buoni(base()); if (m === metodo) { buono = x || { sconto: 0 }; dipingi(); } } catch (e) { console.error(e); } };
  for (const [k, l] of [['sepa', 'Addebito sul conto'], ['carta', 'Carta']])
    bottoni[k] = h('button', { type: 'button', onclick: () => { metodo = k; buono = { sconto: 0 }; if (modo === 'rate') caricaPiano(); else { dipingi(); caricaBuono(); } } }, l);
  paga.addEventListener('click', async () => {
    paga.disabled = true;
    try {
      const url = modo === 'rate' ? await api.pagaRate(r.abbonamento_attuale, metodo) : await api.paga(r.abbonamento_attuale, metodo);
      if (url) location.href = url; else { toast(modo === 'rate' ? 'Demo: qui si apre il pagamento sicuro. Prima rata segnata come pagata.' : 'Demo: qui si apre il pagamento sicuro. Rinnovo segnato come fatto.'); await vistaCasa(); }
    } catch (e) { errore(e); paga.disabled = false; }
  });

  if (r.gia_rinnovato) {
    return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'SECONDO QUADRIMESTRE'), h('h2', {}, 'Rinnovo fatto'),
      h('p', {}, `${nomeProdotto(r.prodotto_id)} · ${SEDI[r.sede_id] || r.sede_id}`),
      h('p', { class: 'muted' }, 'Il tuo posto è confermato dal 25 gennaio al 17 maggio 2027.'));
  }
  dipingi(); caricaBuono();
  return h('section', { class: inPromo ? 'card oro' : 'card' },
    h('h2', {}, inPromo ? (r.promozione || 'Early bird') : 'Rinnova il tuo corso'),
    h('p', {}, h('b', {}, nomeProdotto(r.prodotto_id)), ` · ${SEDI[r.sede_id] || r.sede_id} · 2° quadrimestre, 15 lezioni`),
    h('div', { class: 'row' }, cifra, barrato),
    conto,
    scelta({ unica: 'Unica soluzione', rate: 'A rate' }, modo, (k) => { modo = k; if (k === 'rate') caricaPiano(); else { dipingi(); caricaBuono(); } }, 'Unica soluzione o a rate'),
    h('div', { class: 'seg', role: 'group', 'aria-label': 'Metodo di pagamento' }, bottoni.sepa, bottoni.carta),
    nota, notaBuono, elenco, paga);
}

// Le rate ancora da pagare di chi ha scelto il pagamento a rate.
function schedaRate(rate, ricarica) {
  if (!rate || !rate.length) return null;
  const riga = (x) => {
    const zona = h('div', { class: 'azione' });
    const vai = async (metodo, bottone) => { bottone.disabled = true;
      try { const url = await api.pagaRata(x.id, metodo); if (url) location.href = url; else { toast('Demo: qui si apre il pagamento sicuro. Rata segnata come pagata.'); await ricarica(); } }
      catch (e) { errore(e); bottone.disabled = false; } };
    if (!x.in_corso) { const carta = h('button', { class: 'btn piccolo', type: 'button', onclick: () => vai('carta', carta) }, `Paga con carta · ${euro(x.importo)}`);
      const conto = h('button', { class: 'link', type: 'button', onclick: () => vai('sepa', conto) }, 'Paga con addebito sul conto'); zona.append(carta, conto); }
    return h('div', { class: 'riga' },
      h('div', { class: 'row' }, h('b', {}, `Rata ${x.numero} di ${x.di}`), h('b', {}, euro(x.importo))),
      h('p', { class: 'muted' }, `${nomeProdotto(x.prodotto_id)}${x.scade_il ? ` · entro il ${giornoBreve(x.scade_il)}` : ''}`),
      x.in_corso ? h('p', { class: 'muted' }, 'Addebito sul conto in corso: la banca ci mette qualche giorno.')
        : x.respinta ? h('p', { class: 'allerta' }, 'L\'addebito sul conto è stato respinto: paga di nuovo da qui, oppure in sede.')
        : x.in_ritardo ? h('p', { class: 'allerta' }, `È scaduta. Se non viene pagata, dal ${giornoBreve(x.sospensione_il)} l'abbonamento viene sospeso.`) : null, zona);
  };
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LE TUE RATE'), h('div', { class: 'lista' }, ...rate.map(riga)),
    h('p', { class: 'muted' }, 'Puoi pagarle anche in sede: contanti, POS, Satispay o bonifico.'));
}

// Codici e premi: quello che la persona ha nel portafoglio, e dove scrivere un codice.
function sceltaLezione(premio, ricarica) {
  const zona = h('div', { class: 'azione' });
  const apri = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { apri.disabled = true;
    try { const d = await api.doveGratuita(); const lezioni = (d && d.lezioni) || [];
      if (!lezioni.length) { zona.replaceChildren(h('p', { class: 'muted' }, `${(d && d.motivo) || 'Nei prossimi 14 giorni non ci sono lezioni del tuo livello con un posto libero: riprova tra qualche giorno o scrivi alla segreteria'}.`)); return; }
      zona.replaceChildren(h('p', { class: 'muted' }, 'Lezioni del tuo livello con un posto libero, nei prossimi 14 giorni:'), ...lezioni.map((l) => { const b = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Prenota');
        b.addEventListener('click', async () => { b.disabled = true; try { await api.prenotaGratuita(premio.id, l.gruppo_id, l.giorno); toast(`Prenotata: ${giornoLungo(l.giorno)} alle ${l.inizia}. La trovi tra i tuoi allenamenti.`); await ricarica(); } catch (e) { errore(e); b.disabled = false; } });
        return h('div', { class: 'riga' }, h('b', {}, `${giornoLungo(l.giorno)} · ${l.inizia} – ${l.finisce}`), h('p', { class: 'muted' }, [l.campo, SEDI[l.sede_id] || l.sede_id, l.coach ? `con ${l.coach}` : null].filter(Boolean).join(' · ')), b); }));
    } catch (e) { errore(e); apri.disabled = false; } } }, 'Scegli la lezione');
  zona.append(apri);
  return zona;
}
function formGratuitaNuovo(ricarica) {
  const zona = h('div', { class: 'azione' });
  const apri = h('button', { class: 'link', type: 'button', onclick: () => {
    const nome = h('input', { type: 'text', maxlength: 40, autocomplete: 'off' }), cognome = h('input', { type: 'text', maxlength: 40, autocomplete: 'off' });
    const email = h('input', { type: 'email', maxlength: 80, autocomplete: 'off', placeholder: 'la usa per entrare nell’app' }), cell = h('input', { type: 'tel', maxlength: 20, autocomplete: 'off' });
    const sede = h('select', {}, h('option', { value: 'modena' }, 'Modena'), h('option', { value: 'mantova' }, 'Mantova'));
    const liv = h('select', {}, h('option', { value: '' }, 'Scegli'), ...['easy_beach', 'first', 'skill', 'game', 'competition', 'competition_plus'].map((k) => h('option', { value: k }, LIVELLI[k])));
    const perche = h('input', { type: 'text', maxlength: 80, placeholder: 'es. Premio del torneo di Natale' });
    const si = h('button', { class: 'btn', type: 'button', onclick: async () => { si.disabled = true;
      try { const r = await api.admin.gratuitaNuovo({ nome: nome.value.trim(), cognome: cognome.value.trim(), email: email.value.trim(), cellulare: cell.value.trim(), sede: sede.value, livello: liv.value, perche: perche.value.trim() });
        toast(`${r.nome} ${r.cognome}: lezione gratuita data${r.nuova_scheda ? ', scheda creata' : ''} ed email partita.`); await ricarica(); }
      catch (e) { errore(e); si.disabled = false; } } }, 'Dai la lezione gratuita e avvisa');
    zona.replaceChildren(h('h2', {}, 'Lezione gratuita a chi non è ancora nell’app'),
      h('p', { class: 'muted' }, 'L’app crea la scheda della persona (senza abbonamento), le dà la lezione gratuita e le manda un’email: come entrare con la sua email e scegliere il giorno. Quando la lezione è prenotata, da te o da lei, parte un’altra email con giorno, ora e posto. Se l’email è già nell’app, usa la scheda che c’è.'),
      campo('Nome', nome), campo('Cognome', cognome), campo('Email', email), campo('Cellulare (facoltativo)', cell), campo('Sede', sede), campo('Livello', liv), campo('Perché (lo legge la persona)', perche), si,
      h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(apri) }, 'Chiudi'));
  } }, 'Lezione gratuita a una persona nuova (non è nell’app)');
  zona.append(apri);
  return zona;
}
const COME_SI_USA = { lezione_gratuita: 'La scegli tu, tra le lezioni del tuo livello con un posto libero.', buono_euro: 'Si scala da solo dal prossimo pagamento del corso fatto in app (non a rate).', ingresso_torneo: 'Si usa da solo alla prossima iscrizione a un torneo.' };
const testoAmico = (k) => `Vieni a giocare a beach volley con me a Mutina Beach Academy! 🏐 Iscriviti dall'app app.mutinabeachacademy.it e scrivi il mio codice amico ${k}: quando compri il corso hai una lezione in più in omaggio.`;
function schedaEventiPubblici(lista, haScheda) {
  if (!lista || !lista.length) return null;
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'TORNEI INTERNI E CAMP'), h('div', { class: 'lista' }, ...lista.map((e) => h('div', { class: 'riga' },
    h('div', { class: 'row' }, h('b', {}, e.nome), e.quota != null ? h('span', { class: 'muted' }, `${euro(e.quota)}${e.tipo === 'torneo' ? ' a testa' : ''}`) : null),
    h('p', { class: 'muted' }, [giornoLungo(String(e.inizia).slice(0, 10)), new Date(e.inizia).toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit' }), SEDI[e.sede_id]].filter(Boolean).join(' · ')),
    e.descrizione ? h('p', {}, e.descrizione) : null,
    e.aperte && /^https:\/\//.test(e.link || '') ? h('a', { class: 'btn vuoto piccolo', href: e.link, target: '_blank', rel: 'noopener' }, 'Iscriviti')
      : e.aperte ? h('p', { class: 'muted' }, haScheda ? 'Ti iscrivi dalla scheda del torneo qui sopra.' : 'Per iscriverti dall\'app compila il modulo qui sopra: bastano nome e cellulare.') : h('p', { class: 'muted' }, 'Iscrizioni non ancora aperte.')))));
}
function schedaPortaAmico(k) {
  if (!k || !k.codice) return null;
  const condividi = h('a', { class: 'btn', href: `https://wa.me/?text=${encodeURIComponent(testoAmico(k.codice))}`, target: '_blank', rel: 'noopener' }, 'Mandalo su WhatsApp');
  const copia = h('button', { class: 'link', type: 'button', onclick: async () => { try { await navigator.clipboard.writeText(testoAmico(k.codice)); toast('Messaggio copiato.'); } catch (_e) { toast(`Il tuo codice è ${k.codice}`); } } }, 'Copia il messaggio');
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PORTA UN AMICO'), h('h2', {}, k.codice),
    h('p', {}, 'Per ogni amico che si iscrive con il tuo codice ricevi 1 lezione in omaggio. E anche lui ne riceve una in più.'),
    h('p', { class: 'muted' }, 'Vale quando l\'amico compra il suo primo corso (quadrimestrale, stagionale o Pak 11).'),
    Number(k.portati) ? h('p', { class: 'muted' }, `Amici portati: ${k.portati}${Number(k.premiati) ? ` · lezioni guadagnate: ${k.premiati}` : ''}${(k.in_attesa || []).length ? ` · in attesa che compri: ${k.in_attesa.join(', ')}` : ''}`) : null,
    condividi, copia);
}
function schedaCodiceAmicoNuovo(io, ricarica) {
  if (!io || io.invitato_da) return io && io.invitato_da ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PORTA UN AMICO'), h('p', { class: 'ok' }, 'Codice amico inserito: quando compri il corso hai 1 lezione in più in omaggio.')) : null;
  const k = h('input', { type: 'text', autocapitalize: 'characters', autocomplete: 'off', maxlength: 20, placeholder: 'Es. SARA-4821' });
  const b = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
    if (!k.value.trim()) { toast('Scrivi il codice.'); return; }
    b.disabled = true;
    try { const chi = await api.usaCodiceAmico(k.value.trim()); toast(`Codice di ${chi} inserito: quando compri il corso avete una lezione in omaggio a testa.`); await ricarica(); } catch (e) { errore(e); b.disabled = false; }
  } }, 'Inserisci il codice');
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'TI HA INVITATO UN AMICO?'),
    h('p', { class: 'muted' }, 'Scrivi il suo codice: quando compri il corso ricevi 1 lezione in più in omaggio, e anche lui ne riceve una.'), campo('Codice amico', k), b);
}

function schedaPremi(dati, ricarica) {
  if (!dati) return null;
  const codice = h('input', { type: 'text', autocapitalize: 'characters', autocomplete: 'off', maxlength: 30, placeholder: 'Scrivi il codice' });
  const usa = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
    if (!codice.value.trim()) { toast('Scrivi il codice.'); return; }
    usa.disabled = true;
    try { const x = await api.usaCodice(codice.value); toast(`Codice valido: ${String((x && x.premio) || 'premio').toLowerCase()} aggiunto ai tuoi premi.`); await ricarica(); } catch (e) { errore(e); usa.disabled = false; }
  } }, 'Usa il codice');
  const premi = dati.premi || [], amici = dati.codici_amico || [];
  const benv = (x) => x.tipo === 'buono_euro' && /benvenuto/i.test(x.descrizione || '');
  return [h('section', { class: 'card' }, h('p', { class: 'hand' }, 'I TUOI PREMI'),
    premi.length ? h('div', { class: 'lista' }, ...premi.map((x) => h('div', { class: 'riga' },
      h('div', { class: 'row' }, h('b', {}, x.nome), x.scade_il ? h('span', { class: 'muted' }, `fino al ${giornoBreve(x.scade_il)}`) : null),
      benv(x) ? h('p', { class: 'muted' }, 'Regalo di benvenuto. Non serve nessun codice: si scala da solo quando paghi nell\'app un torneo o il tuo corso (non a rate). Vale una volta.') : x.descrizione ? h('p', { class: 'muted' }, x.descrizione) : null, benv(x) ? null : h('p', { class: 'muted' }, COME_SI_USA[x.tipo] || ''), x.tipo === 'lezione_gratuita' ? sceltaLezione(x, ricarica) : null)))
      : h('p', { class: 'muted' }, 'Qui trovi i premi dei tornei e quello che ricevi con un codice.'),
    ...amici.map((a) => h('p', {}, 'Il tuo codice da dare agli amici: ', h('b', {}, a.codice), ` (${a.premio.toLowerCase()} per loro${Number(a.usato) ? `, usato ${a.usato} ${Number(a.usato) === 1 ? 'volta' : 'volte'}` : ''}).`))),
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'HAI UN CODICE PROMO?'),
      h('p', { class: 'muted' }, 'Solo se la scuola o un evento ti ha dato un codice (per esempio un premio di un torneo). Per il buono da 5 € non serve.'),
      campo('Codice promo', codice), usa)];
}

/* ---------------- tesseramento FIPAV ---------------- */
function schedaTesseraAsi(t) {
  if (!t) return null;
  const gg = (d) => d ? new Date(d).toLocaleDateString('it-IT') : '';
  const righe = [['Numero tessera', t.numero], ['Stagione', t.stagione], ['Valida fino al', gg(t.valida_fino)], ['Codice fiscale', t.codice_fiscale],
    ['Nato/a il', [gg(t.nato_il), t.luogo_nascita].filter(Boolean).join(' a ')], ['Qualifica', `${t.qualifica} · tessera ${t.tipo}`], ['Disciplina', t.disciplina],
    ['Società', `${t.societa} (${t.codice_affiliato})`], ['Emessa il', gg(t.emessa_il)]].filter((r) => r[1]);
  const scarica = h('button', { class: t.pdf ? 'btn' : 'btn vuoto', type: 'button' }, t.pdf ? 'Scarica la tessera ufficiale (PDF)' : 'Scarica la tessera');
  scarica.addEventListener('click', async () => {
    if (t.pdf) { scarica.disabled = true; try { const u = await api.linkTessera(t.numero, t.pdf); window.location.href = u; } catch (e) { errore(e); } scarica.disabled = false; return; }
    const W = 1012, H = 638, c = document.createElement('canvas'); c.width = W; c.height = H; const x = c.getContext('2d');
    const g = x.createLinearGradient(0, 0, W, H); g.addColorStop(0, '#003d80'); g.addColorStop(1, '#0070d7'); x.fillStyle = g;
    x.beginPath(); x.roundRect ? x.roundRect(0, 0, W, H, 36) : x.rect(0, 0, W, H); x.fill();
    x.fillStyle = '#fff0a4'; x.fillRect(0, 150, W, 6);
    x.fillStyle = '#fff'; x.font = 'bold 34px sans-serif'; x.fillText('TESSERA ASI · ' + t.settore.toUpperCase(), 48, 70);
    x.font = '24px sans-serif'; x.fillText(`${t.societa} · ${t.codice_affiliato}`, 48, 112);
    x.font = 'bold 46px sans-serif'; x.fillText(`${t.cognome} ${t.nome}`.toUpperCase(), 48, 222);
    x.font = '26px sans-serif'; let y = 280;
    for (const [k, v] of righe.filter((r) => r[0] !== 'Società')) { x.fillStyle = '#fff0a4'; x.fillText(k, 48, y); x.fillStyle = '#fff'; x.fillText(String(v), 330, y); y += 42; }
    x.font = '18px sans-serif'; x.fillStyle = 'rgba(255,255,255,.75)'; x.fillText('Copia digitale dei dati registrati su ASI. Mostrala insieme a un documento se richiesto.', 48, H - 30);
    const a = document.createElement('a'); a.href = c.toDataURL('image/png'); a.download = `Tessera ASI ${t.cognome} ${t.nome}.png`; document.body.append(a); a.click(); a.remove();
  });
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LA TUA TESSERA ASI'), h('h2', {}, `N. ${t.numero}`),
    h('p', { class: 'muted' }, `Stagione ${t.stagione}${t.valida_fino ? ` · valida fino al ${gg(t.valida_fino)}` : ''}`),
    h('details', { class: 'persona' }, h('summary', {}, 'Vedi tutti i dati'), h('ul', { class: 'dati' }, ...righe.map(([k, v]) => h('li', {}, h('span', { class: 'muted' }, k + ': '), String(v))))),
    scarica);
}

function schedaFipav(dati, nomeCompleto, matricola) {
  const { richiesta: r, prezzo, bonifico } = dati;
  const titolo = h('p', { class: 'hand' }, 'TESSERAMENTO FIPAV');
  if (r && r.stato === 'confermata') {
    const fino = r.tessera_scade_il ? ` fino al ${new Date(r.tessera_scade_il).toLocaleDateString('it-IT')}` : '';
    return h('section', { class: 'card' }, titolo, h('h2', {}, 'Sei tesserato'), h('p', { class: 'muted' }, `Tessera FIPAV attiva${fino}. Puoi iscriverti ai tornei federali.`), matricola ? h('p', {}, 'Matricola FIPAV: ', h('b', {}, matricola)) : null);
  }
  if (r && r.stato === 'in_attesa') {
    return h('section', { class: 'card' }, titolo, h('h2', {}, 'Richiesta inviata'),
      h('p', {}, r.pagata ? 'Pagamento ricevuto.' : 'Ricevuta del bonifico caricata.'),
      h('p', { class: 'muted' }, 'Il responsabile la verifica e ti avvisa qui. Ricorda: serve il certificato medico agonistico in corso di validità.'));
  }
  const corpo = h('div', { style: 'display:flex;flex-direction:column;gap:10px' });
  const apri = h('button', { class: 'btn', type: 'button' }, `Richiedi tessera FIPAV · ${euro(prezzo)}`);
  let metodo = 'bonifico';
  const modulo = () => {
    const seg = {};
    const zona = h('div', { style: 'display:flex;flex-direction:column;gap:10px' });
    const dipingi = () => {
      for (const [k, b] of Object.entries(seg)) b.setAttribute('aria-pressed', String(k === metodo));
      if (metodo === 'bonifico') {
        const causale = `${bonifico.causale} - ${nomeCompleto}`;
        const riga = (etichetta, valore) => h('div', { class: 'row' }, h('span', { class: 'muted' }, etichetta),
          h('button', { class: 'link', type: 'button', 'aria-label': `Copia ${etichetta}`, onclick: async () => {
            try { await navigator.clipboard.writeText(valore); toast(`${etichetta} copiato`); } catch (_e) { toast('Copia non riuscita: tieni premuto sul testo.'); }
          } }, valore));
        const file = h('input', { type: 'file', id: 'ricevuta', accept: 'image/*,application/pdf' });
        const invia = h('button', { class: 'btn', type: 'button', onclick: async () => {
          if (!file.files || !file.files[0]) { toast('Scegli prima la foto della ricevuta.'); return; }
          if (file.files[0].size > 8 * 1024 * 1024) { toast('File troppo grande: massimo 8 MB.'); return; }
          invia.disabled = true;
          try { await api.fipavBonifico(file.files[0]); toast('Richiesta inviata al responsabile.'); await vistaCasa(); }
          catch (e) { errore(e); invia.disabled = false; }
        } }, 'Invia richiesta');
        zona.replaceChildren(h('p', { class: 'muted' }, `Fai un bonifico di ${euro(prezzo)} con questi dati (tocca per copiare):`),
          riga('Intestatario', bonifico.intestatario), riga('IBAN', bonifico.iban), riga('Causale', causale),
          h('label', { for: 'ricevuta' }, 'Foto o screenshot della ricevuta', file), invia);
      } else {
        const paga = h('button', { class: 'btn', type: 'button', onclick: async () => {
          paga.disabled = true;
          try {
            const url = await api.fipavPaga(metodo);
            if (url) location.href = url; else { toast('Demo: qui si apre il pagamento sicuro.'); await vistaCasa(); }
          } catch (e) { errore(e); paga.disabled = false; }
        } }, `Paga ora · ${euro(prezzo)}`);
        zona.replaceChildren(h('p', { class: 'muted' }, 'Paghi subito in app: non devi caricare nessuna ricevuta.'), paga);
      }
    };
    for (const [k, l] of [['bonifico', 'Bonifico'], ['carta', 'Carta']])
      seg[k] = h('button', { type: 'button', onclick: () => { metodo = k; dipingi(); } }, l);
    dipingi();
    return [h('div', { class: 'seg', role: 'group', 'aria-label': 'Come vuoi pagare' }, seg.bonifico, seg.carta), zona];
  };
  apri.addEventListener('click', () => corpo.replaceChildren(...modulo()));
  corpo.append(apri);
  return h('section', { class: 'card' }, titolo,
    r && r.stato === 'da_integrare'
      ? h('p', {}, h('b', {}, 'Manca qualcosa: '), r.nota_responsabile || 'ricarica la ricevuta.')
      : h('p', {}, 'Serve per giocare i tornei federali.'),
    h('p', { class: 'muted' }, 'Requisito: certificato medico agonistico in corso di validità.'), corpo);
}

function vistaInformativa(inf, daIscritto) {
  const letta = h('input', { type: 'checkbox' });
  const vai = h('button', { class: 'btn', type: 'button', onclick: async () => {
    if (!letta.checked) { toast('Per continuare serve confermare di aver letto.'); return; }
    vai.disabled = true;
    try { await api.accettaInformativa(inf.versione); await vistaCasa(daIscritto); } catch (e) { errore(e); vai.disabled = false; }
  } }, 'Accetto e continuo');
  const blocchi = String(inf.testo || '').split(/\n\s*\n/).map((b) => { const [titolo, ...resto] = b.split('\n'); return h('div', {}, h('b', {}, titolo), h('p', { class: 'muted' }, resto.join(' '))); });
  mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, 'Prima di iniziare'), h('p', { class: 'sub' }, 'Come usiamo i tuoi dati')),
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'INFORMATIVA SULLA PRIVACY'), ...blocchi,
      h('label', { class: 'spunta' }, letta, h('span', {}, 'Ho letto l\'informativa sul trattamento dei miei dati.')), vai));
}

let pagatoAlle = 0, ricontrolli = 0;
const inRegistrazione = () => Date.now() - pagatoAlle < 25000;
const vaiAPagare = (b, chiedi, ricarica) => async () => {
  b.disabled = true;
  try { const url = await chiedi(); if (url) location.href = url; else { toast('Demo: qui si apre il pagamento sicuro. Segnato come pagato.'); await ricarica(); } }
  catch (e) { errore(e); b.disabled = false; }
};
async function vistaCasa(daIscritto = false) {
  loggato = true;
  if (location.hash === '#pagato') { pagatoAlle = Date.now(); ricontrolli = 2; history.replaceState(null, '', location.pathname); setTimeout(() => toast('Pagamento ricevuto, grazie. Lo registriamo in pochi secondi.'), 500); }
  if (location.hash === '#annullato') { history.replaceState(null, '', location.pathname); setTimeout(() => toast('Pagamento annullato: non ti è stato addebitato nulla.'), 500); }
  mostra(h('p', { class: 'muted' }, 'Carico…'));
  try {
    const ruolo = await api.collega();
    const inf = await api.informativa().catch((e) => { console.error(e); return null; });
    if (inf) { vistaInformativa(inf, daIscritto); return; }
    const io = await api.io();
    if (ruolo === 'admin' && !daIscritto) { await vistaAdmin('oggi', !!io); return; }
    if (ruolo === 'coach' && !daIscritto) { const c = await api.mioCoach(); await vistaCoach(c && c.nome, !!io); return; }
    // chi fa parte della squadra (social, tornei ed eventi...) senza essere allenatore: le sue cose da fare vengono prima di tutto
    const squadraMia = ruolo === 'iscritto' || !ruolo ? await api.miaSquadra().catch(() => ({})) : {};
    if (squadraMia.collaboratore_id && !daIscritto) { await vistaCollaboratore(!!io); return; }
    const prop = io ? await api.proposta().catch((e) => { console.error(e); return null; }) : null;
    if (!io || prop) { await vistaNuovo(io, prop, daIscritto); if (ricontrolli > 0 && inRegistrazione()) { ricontrolli--; setTimeout(() => { if (inRegistrazione()) vistaCasa(daIscritto); }, 5000); } return; }
    const evento = await api.evento().catch((e) => { console.error(e); return null; });
    const area = io ? await api.area().catch((e) => { console.error(e); return null; }) : null;
    if (area) area.gratuite = new Set((await api.mieGratuite().catch(() => [])).map((g) => `${g.codice}|${g.giorno}`));
    const cert = io ? await api.mioCertificato().catch((e) => { console.error(e); return null; }) : null;
    const pak = io ? await api.pak().catch((e) => { console.error(e); return null; }) : null;
    const offerta = pak ? await api.pakOfferta().catch((e) => { console.error(e); return null; }) : null;
    const eventi = io ? await api.eventi().catch((e) => { console.error(e); return null; }) : null;
    const rate = io ? await api.mieRate().catch((e) => { console.error(e); return []; }) : [];
    const premi = io ? await api.premi().catch((e) => { console.error(e); return null; }) : null;
    const tesseraAsi = io ? await api.miaTessera().catch((e) => { console.error(e); return null; }) : null;
    const amicoK = io ? await api.codiceAmico().catch((e) => { console.error(e); return null; }) : null;
    let allenamenti = schedeAllenamenti(area, () => vistaCasa(daIscritto));
    if (pak && pak.attivo && area) { if (!area.recuperi) allenamenti = allenamenti.slice(0, 1); if (!area.gruppi && !area.allenamenti.length) allenamenti = []; }
    const [rinnovi, scontoIban, fipav] = await Promise.all([ruolo === 'admin' ? api.rinnovi().then((x) => x.filter((r) => r.iscritto_id === io.id)) : api.rinnovi(), api.scontoIban(), api.fipav().catch((e) => { console.error(e); return null; })]);
    const esci = null;
    const schede = rinnovi.length ? rinnovi.map((r) => schedaRinnovo(r, scontoIban, premi))
      : [h('section', { class: 'card' }, h('p', { class: 'hand' }, 'IL TUO ABBONAMENTO'),
          h('p', {}, 'Non hai un quadrimestrale da rinnovare in questo momento.'),
          h('p', { class: 'muted' }, pak && pak.attivo ? 'Hai il Pak 11: i tuoi ingressi li trovi qui sopra.' : 'Se hai lo stagionale o il Pak 11, il tuo abbonamento copre già il secondo quadrimestre.'))];
    const ricarica = () => vistaCasa(daIscritto);
    const parti = {
      corsi: [...allenamenti, schedaBuonoBenvenuto(), avvisoDatiMancanti(), schedaPak(pak, ricarica, offerta), schede, schedaRate(rate, ricarica), schedaCertificato(cert, ricarica), schedaTesseraAsi(tesseraAsi)],
      tornei: [schedaDiretta(), ...schedeEventi(eventi, io, ricarica),
        evento ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PROSSIMO EVENTO'), h('h2', {}, evento.titolo), evento.testo ? h('p', {}, evento.testo) : null,
          h('a', { class: 'btn', href: evento.link, target: '_blank', rel: 'noopener' }, 'Iscriviti al torneo')) : null,
        schedaMutiners(), schedaRisultati(false, io && io.cognome), schedaCalendario(false, true), schedaCercaSocio(), fipav ? schedaFipav(fipav, `${io.nome} ${io.cognome}`, io.fipav_matricola) : null],
      community: [schedaBacheca(false), schedaSocial(), schedaPremi(premi, ricarica), schedaPortaAmico(amicoK)],
      profilo: [schedaMieiDati(), schedaMiaFoto(), h('section', { class: 'card' }, h('p', { class: 'hand' }, 'IL TUO PROFILO'),
        h('div', { class: 'row' }, h('span', { class: 'muted' }, 'Nome'), h('b', {}, `${io.nome} ${io.cognome}`)),
        SEDI[io.sede_id] ? h('div', { class: 'row' }, h('span', { class: 'muted' }, 'Sede'), h('b', {}, SEDI[io.sede_id])) : null,
        io.livello ? h('div', { class: 'row' }, h('span', { class: 'muted' }, 'Livello'), h('b', {}, LIVELLI[io.livello] || io.livello)) : null, ...campiProfilo(io)),
        schedaNotifiche(), linkFaq()] };
    if (!PARTI_CASA[parteCasa]) parteCasa = 'corsi';
    const corpo = h('div', { class: 'parte-casa' });
    const mostraParte = (k, daStoria = false) => { if (!daStoria && parteCasa !== k) { const prima = parteCasa; ricorda(() => { mostraParte(prima, true); menuCasa.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', String(b.textContent === PARTI_CASA[prima]))); }); } const cambia = parteCasa !== k; parteCasa = k; corpo.replaceChildren(...parti[k].flat().filter(Boolean)); if (cambia && corpo.isConnected) window.scrollTo({ top: 0 }); };
    mostraParte(parteCasa);
    const menuCasa = h('nav', { class: 'menu-casa', 'aria-label': 'Sezioni' }, scelta(PARTI_CASA, parteCasa, (k) => { mostraParte(k); }, 'Sezioni'));
    const mioAvatar = avatar(io.nome, io.cognome, null, 52);
    api.miaFoto().then(async (f) => { if (f && f.percorso) { const l = await api.linkFotoProfilo([f.percorso]); if (l[f.percorso]) metti(mioAvatar, l[f.percorso]); } }).catch(() => {});
    mostra(h('div', { class: 'hero corta' }, h('div', { class: 'hero-riga' }, mioAvatar, h('div', {}, h('p', { class: 'brand' }, 'MUTINA BEACH ACADEMY'), h('h1', {}, `Ciao ${io.nome}`),
      SEDI[io.sede_id] ? h('p', { class: 'sub' }, [SEDI[io.sede_id], io.livello ? LIVELLI[io.livello] || io.livello : null].filter(Boolean).join(' · ')) : null))), avviso(), schedaChiusure(),
      corpo,
      menuCasa,
      ruolo === 'admin' ? h('button', { class: 'link', type: 'button', onclick: () => vistaCasa() }, 'Torna all\'area responsabile') : null,
      ruolo === 'coach' ? h('button', { class: 'link', type: 'button', onclick: () => vistaCasa() }, 'Torna alle mie lezioni') : null, esci);
    document.body.classList.add('con-menu-basso');
    if (!window.__tastieraMenu) { window.__tastieraMenu = true;
      const campi = 'input:not([type=checkbox]):not([type=radio]):not([type=file]),textarea,select';
      document.addEventListener('focusin', (ev) => { if (ev.target.matches && ev.target.matches(campi)) document.body.classList.add('tastiera'); });
      document.addEventListener('focusout', () => setTimeout(() => { if (!(document.activeElement && document.activeElement.matches && document.activeElement.matches(campi))) document.body.classList.remove('tastiera'); }, 50)); }
    if (ricontrolli > 0 && inRegistrazione()) { ricontrolli--; setTimeout(() => { if (inRegistrazione()) vistaCasa(daIscritto); }, 5000); }
  } catch (e) { errore(e); vistaAccesso(); }
}

// L'area dell'iscritto è divisa in quattro parti: si vede una parte alla volta.
const PARTI_CASA = { corsi: '🏐 Corsi', tornei: '🏆 Tornei', community: '💬 Club', profilo: '👤 Profilo' };
let parteCasa = 'corsi';

/* ---------------- chi è nuovo: prova gratuita e proposta del corso ---------------- */
const ESPERIENZE = ['Mai giocato', 'Qualche partita in spiaggia', 'Gioco a pallavolo indoor', 'Gioco già a beach volley', 'Faccio tornei'];
const waNumero = (t) => { let n = String(t || '').replace(/\D/g, ''); if (n.startsWith('00')) n = n.slice(2); if (n.length === 10 && n.startsWith('3')) n = '39' + n; return n.length >= 10 ? n : null; };
const waBottone = (tel, testo, etichetta, classe = 'link') => { const n = waNumero(tel); return n ? h('a', { class: classe, href: `https://wa.me/${n}?text=${encodeURIComponent(testo)}`, target: '_blank', rel: 'noopener' }, etichetta) : null; };
// Tasto WhatsApp per i solleciti: l'app ricorda quando è stato mandato e poi scrive "Risollecita".
const sollecitiNoti = new Map(); let sollecitiCoda = [];
function caricaSolleciti() {
  if (!sollecitiCoda.length) return; const chiavi = [...new Set(sollecitiCoda.map((x) => x.chiave))]; const coda = sollecitiCoda; sollecitiCoda = [];
  api.admin.solleciti(chiavi).then((m) => { Object.entries(m || {}).forEach(([k, v]) => sollecitiNoti.set(k, v)); coda.forEach((x) => x.aggiorna()); }).catch((e) => console.error(e));
}
function waSollecito(tel, testo, chiave, etichetta) {
  const n = waNumero(tel); if (!n) return null;
  const a = h('a', { class: 'link', href: `https://wa.me/${n}?text=${encodeURIComponent(testo)}`, target: '_blank', rel: 'noopener' }, etichetta);
  const aggiorna = () => { const s = sollecitiNoti.get(chiave);
    a.textContent = s ? `🔁 Risollecita su WhatsApp · ${s.quante === 1 ? 'già sollecitato' : `sollecitato ${s.quante} volte`}, l'ultima il ${new Date(s.ultimo_il).toLocaleDateString('it-IT', { day: 'numeric', month: 'short' })}` : etichetta;
    a.classList.toggle('gia-sollecitato', !!s); };
  a.addEventListener('click', () => { api.admin.sollecitoFatto(chiave).then((s) => { sollecitiNoti.set(chiave, s); aggiorna(); }).catch((e) => console.error(e)); });
  if (sollecitiNoti.has(chiave)) aggiorna(); else { if (!sollecitiCoda.length) setTimeout(caricaSolleciti, 0); sollecitiCoda.push({ chiave, aggiorna }); }
  return a;
}
const anni = (iso) => { if (!iso) return null; const n = new Date(iso + 'T12:00:00'), o = new Date(); if (isNaN(n)) return null; let a = o.getFullYear() - n.getFullYear(); if (o.getMonth() < n.getMonth() || (o.getMonth() === n.getMonth() && o.getDate() < n.getDate())) a--; return a; };
const copiabile = (etichetta, valore) => h('div', { class: 'row' }, h('span', { class: 'muted' }, etichetta),
  h('button', { class: 'link', type: 'button', 'aria-label': `Copia ${etichetta}`, onclick: async () => { try { await navigator.clipboard.writeText(valore); toast(`${etichetta} copiato`); } catch (_e) { toast('Copia non riuscita: tieni premuto sul testo.'); } } }, valore));
const giornoBreve = (iso) => new Date(iso + 'T12:00:00').toLocaleDateString('it-IT', { day: 'numeric', month: 'long' });

function moduloProva(ricarica) {
  let sede = 'modena';
  const c = { nome: h('input', { type: 'text', autocomplete: 'given-name' }), cognome: h('input', { type: 'text', autocomplete: 'family-name' }),
    cellulare: h('input', { type: 'tel', autocomplete: 'tel', inputmode: 'tel', placeholder: '333 1234567' }), nato: h('input', { type: 'date', autocomplete: 'bday', max: dataISO(new Date()) }),
    esperienza: h('select', {}, h('option', { value: '' }, 'Scegli'), ...ESPERIENZE.map((e) => h('option', { value: e }, e))),
    genitore: h('input', { type: 'text', autocomplete: 'off' }), genitoreTel: h('input', { type: 'tel', inputmode: 'tel' }), consenso: h('input', { type: 'checkbox' }) };
  const minore = h('div', { class: 'azione', hidden: true }, h('p', { class: 'allerta' }, 'Hai meno di 18 anni: serve un genitore.'), campo('Nome e cognome del genitore', c.genitore), campo('Cellulare del genitore', c.genitoreTel),
    h('label', { class: 'spunta' }, c.consenso, h('span', {}, 'Sono il genitore, o chi ne fa le veci, e acconsento alla prova e al trattamento dei dati di mio figlio o mia figlia.')));
  const minorenne = () => { const a = anni(c.nato.value); return a != null && a < 18; };
  c.nato.addEventListener('change', () => { minore.hidden = !minorenne(); });
  const invia = h('button', { class: 'btn', type: 'submit' }, 'Richiedi la prova');
  return h('form', { class: 'card', novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    const cifre = (v) => String(v).replace(/\D/g, '').length;
    if (!c.nome.value.trim() || !c.cognome.value.trim()) { toast('Scrivi nome e cognome.'); return; }
    if (cifre(c.cellulare.value) < 8) { toast('Scrivi il tuo numero di cellulare.'); return; }
    if (!c.nato.value || anni(c.nato.value) == null) { toast('Scrivi la tua data di nascita.'); return; }
    if (!c.esperienza.value) { toast('Dicci quanto hai giocato finora.'); return; }
    if (minorenne() && (!c.genitore.value.trim() || cifre(c.genitoreTel.value) < 8 || !c.consenso.checked)) { minore.hidden = false; toast('Servono nome, cellulare e consenso di un genitore.'); return; }
    invia.disabled = true;
    try { await api.richiediProva({ nome: c.nome.value.trim(), cognome: c.cognome.value.trim(), cellulare: c.cellulare.value.trim(), nato: c.nato.value, esperienza: c.esperienza.value, sede,
        genitore: c.genitore.value.trim(), genitoreTel: c.genitoreTel.value.trim(), consenso: c.consenso.checked });
      toast('Richiesta inviata. Ti contattiamo per fissare la prova.'); await ricarica(); }
    catch (e) { errore(e); invia.disabled = false; }
  } },
    h('p', { class: 'hand' }, 'SEI NUOVO? LA TUA PROVA GRATUITA'),
    h('p', {}, 'Non serve essere tesserato. Raccontaci come giochi e ti proponiamo l\'allenamento giusto.'),
    campo('Nome', c.nome), campo('Cognome', c.cognome), campo('Cellulare', c.cellulare), campo('Data di nascita', c.nato), minore,
    campo('Quanto hai giocato finora?', c.esperienza),
    h('p', { class: 'muted' }, 'Dove vuoi allenarti?'), scelta(SEDI, sede, (k) => { sede = k; }, 'Dove vuoi allenarti'), invia);
}

function schedaProposta(io, prop, ricarica) {
  const p = prop.proposta; const zona = h('div', { class: 'azione' });
  const base = () => {
    const bonifico = h('button', { class: 'btn', type: 'button', onclick: () => {
      const file = h('input', { type: 'file', accept: 'image/*,application/pdf' });
      const invia = h('button', { class: 'btn', type: 'button', onclick: async () => {
        const f = file.files && file.files[0];
        if (!f) { toast('Scegli la foto o il PDF della ricevuta.'); return; }
        if (f.size > 8 * 1024 * 1024) { toast('Il file è troppo grande: massimo 8 MB.'); return; }
        invia.disabled = true; invia.textContent = 'Invio in corso…';
        try { await api.ricevutaIscrizione(f); toast('Ricevuta inviata. La verifichiamo e ti confermiamo il posto.'); await ricarica(); }
        catch (e) { errore(e); invia.disabled = false; invia.textContent = 'Invia la ricevuta'; }
      } }, 'Invia la ricevuta');
      zona.replaceChildren(h('p', { class: 'muted' }, `Fai un bonifico di ${euro(p.totale)} con questi dati (tocca per copiare):`),
        copiabile('Intestatario', prop.bonifico.intestatario), copiabile('IBAN', prop.bonifico.iban), copiabile('Causale', `Iscrizione - ${io.nome} ${io.cognome}`),
        campo('Foto o screenshot della ricevuta', file), invia, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
    } }, `Pago con bonifico · ${euro(p.totale)}`);
    const parliamone = h('button', { class: 'link', type: 'button', onclick: () => {
      const testo = h('input', { type: 'text', maxlength: 300, placeholder: 'Es. potrei solo il giovedì' });
      const manda = h('button', { class: 'btn vuoto', type: 'button', onclick: async () => { manda.disabled = true;
        try { await api.neParliamo(testo.value.trim()); toast('Ricevuto. Ti contattiamo noi.'); await ricarica(); } catch (e) { errore(e); manda.disabled = false; } } }, 'Invia');
      zona.replaceChildren(campo('Cosa vorresti cambiare?', testo), manda, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
    } }, 'Vorrei un altro giorno: ne parliamo');
    const carta = h('button', { class: 'btn', type: 'button' }, `Paga con carta · ${euro(p.totale)}`);
    carta.addEventListener('click', vaiAPagare(carta, () => api.pagaProposta(), ricarica));
    const notaBuonoProp = conBuono(carta, p.totale, 'Paga con carta');
    bonifico.className = 'btn vuoto';
    const rateBox = h('div', { class: 'azione' });
    const apriRate = h('button', { class: 'link', type: 'button', onclick: async () => { apriRate.disabled = true;
      try { const pn = await api.pianoRateProposta(prop.id, 'carta');
        if (!pn || !pn.possibile) { rateBox.replaceChildren(h('p', { class: 'muted' }, `A rate non si può: ${String((pn && pn.motivo) || 'per questo corso non sono previste').toLowerCase()}.`)); return; }
        const paga = h('button', { class: 'btn vuoto', type: 'button' }, `Paga ora con carta · ${euro(pn.oggi)}`); paga.addEventListener('click', vaiAPagare(paga, () => api.pagaPropostaRate(), ricarica));
        rateBox.replaceChildren(h('p', { class: 'hand' }, 'A RATE'), h('p', { class: 'muted' }, `A rate il corso costa il ${pn.maggiorazione}% in più: ${euro(pn.totale)} invece di ${euro(pn.corso)}.${Number(pn.tessera) ? ' La tessera si paga subito.' : ''}`),
          ...pn.rate.map((r) => h('div', { class: 'row' }, h('span', {}, r.numero === 1 ? `Oggi · rata 1${Number(pn.tessera) ? ' + tessera' : ''}` : `Rata ${r.numero} · entro il ${giornoBreve(r.scade_il)}`), h('b', {}, euro(r.numero === 1 ? pn.oggi : r.importo)))), paga);
      } catch (e) { errore(e); apriRate.disabled = false; } } }, 'Preferisci pagare a rate?');
    rateBox.append(apriRate);
    return [notaBuonoProp, carta, rateBox, bonifico, h('p', { class: 'muted' }, 'Preferisci pagare in sede? Contanti, POS o Satispay: dillo alla segreteria. Il posto è tuo appena registriamo il pagamento.'), parliamone];
  };
  if (inRegistrazione()) zona.append(h('p', { class: 'ok' }, 'Pagamento ricevuto: lo stiamo registrando. Questa pagina si aggiorna da sola tra pochi secondi.'));
  else if (prop.stato === 'ne_parliamo') zona.append(...[h('p', { class: 'allerta' }, 'Ci hai chiesto di cambiare qualcosa: ti contattiamo noi.'),
    prop.messaggio ? h('p', { class: 'muted' }, `Hai scritto: ${prop.messaggio}`) : null, waBottone(prop.segreteria, `Ciao, sono ${io.nome} ${io.cognome}: vorrei parlare della proposta di corso.`, 'Scrivici su WhatsApp', 'btn vuoto')].filter(Boolean));
  else if (prop.ricevuta_inviata) zona.append(h('p', { class: 'ok' }, 'Ricevuta inviata. La verifichiamo e ti confermiamo il posto qui.'));
  else zona.append(...base());
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LA NOSTRA PROPOSTA'), h('h2', {}, nomeProdotto(p.prodotto_id)),
    h('div', { class: 'lista' }, ...(p.gruppi || []).map((g) => h('div', { class: 'riga' }, h('b', {}, `${GIORNI[g.giorno]} · ${g.inizia} – ${g.finisce}`),
      h('p', { class: 'muted' }, [g.campo, SEDI[g.sede_id], g.coach ? `con ${g.coach}` : null].filter(Boolean).join(' · '))))),
    h('p', { class: 'muted' }, `${p.lezioni} lezioni, dal ${giornoBreve(p.dal)} al ${giornoBreve(p.al)}.`),
    p.nota ? h('p', {}, p.nota) : null,
    h('div', { class: 'row' }, h('span', { class: 'muted' }, 'Corso'), h('b', {}, euro(p.prezzo))),
    Number(p.tessera) > 0 ? h('div', { class: 'row' }, h('span', { class: 'muted' }, 'Tessera associativa'), h('b', {}, euro(p.tessera))) : null,
    h('div', { class: 'row total' }, h('span', {}, 'Totale'), h('span', { class: 'price' }, euro(p.totale))), zona);
}

// Quello che vede anche chi non e' ancora iscritto: tornei MBA, risultati, calendario FIPAV/AIBVC, cerco socio.
async function pubblicheNuovo(io) {
  const ev = await api.eventiPubblici().catch((e) => { console.error(e); return []; });
  return [schedaAvvisoEvidenza(), schedaDiretta(), h('p', { class: 'hand', style: 'margin:22px 4px 0' }, 'INTANTO, NELL\'APP'), schedaEventiPubblici(ev, false), schedaRisultati(false), schedaCalendario(false), schedaCercaSocio(), schedaSocial()];
}
async function vistaNuovo(io, prop, daIscritto) {
  const sess = await api.sessione(); const email = sess && sess.user ? sess.user.email : '';
  const ricarica = () => vistaCasa(daIscritto);
  const esci = h('div', { class: 'pagina' }, daIscritto ? h('button', { class: 'link', type: 'button', onclick: () => vistaCasa() }, 'Torna all\'area responsabile') : null);
  const stato = prop ? prop.stato : null;
  if (!io || stato === 'chiusa') {
    mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, io ? `Ciao ${io.nome}` : 'Benvenuto'), h('p', { class: 'sub' }, 'Prova un allenamento con noi')), avviso(),
      !io ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'SEI GIÀ ISCRITTO ALLA SCUOLA?'),
        h('p', {}, `Sei entrato con ${email || 'un\'email'}, che non è quella che abbiamo in archivio.`),
        h('p', { class: 'muted' }, 'Non compilare il modulo qui sotto: esci ed entra con l\'email che hai dato alla scuola, oppure scrivi alla segreteria (mutinabeachacademy@gmail.com).'),
        h('button', { class: 'btn vuoto', type: 'button', onclick: async () => { await api.esci(); vistaAccesso(); } }, 'Esci e cambia email'))
        : h('section', { class: 'card' }, h('p', {}, 'La tua richiesta precedente è stata chiusa. Se vuoi riprovare, compila di nuovo il modulo.')),
      moduloProva(ricarica), ...(await pubblicheNuovo(io)), !io ? null : esci);
    return;
  }
  const passi = ['Richiesta', 'Prova', 'Valutazione', 'Proposta'];
  const aChePunto = { prova_richiesta: 0, prova_fissata: 1, in_valutazione: 2, proposta_inviata: 3, ne_parliamo: 3 }[stato] ?? 0;
  const strada = h('div', { class: 'targhe', role: 'list', 'aria-label': 'A che punto sei' }, ...passi.map((t, k) => h('span', { class: k <= aChePunto ? 'targa mini' : 'targa mini vuota', role: 'listitem', 'aria-current': k === aChePunto ? 'step' : null }, t)));
  const cert = stato === 'prova_richiesta' ? null : await api.mioCertificato().catch((e) => { console.error(e); return null; });
  let scheda;
  if (stato === 'prova_richiesta') scheda = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'RICHIESTA INVIATA'), h('h2', {}, 'Ti contattiamo per fissare la prova'),
    h('p', { class: 'muted' }, 'Di solito rispondiamo entro un giorno. Il giorno della prova compare qui appena è fissato.'),
    waBottone(prop.segreteria, `Ciao, sono ${io.nome} ${io.cognome}: ho chiesto la prova gratuita dall'app.`, 'Scrivici su WhatsApp', 'btn vuoto'));
  else if (stato === 'prova_fissata') { const pr = prop.prova || {};
    scheda = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LA TUA PROVA GRATUITA'),
      pr.annullata ? h('p', { class: 'allerta' }, 'La lezione della tua prova è stata annullata. Ti fissiamo un altro giorno e lo vedi qui.')
        : [h('h2', { class: 'capo' }, pr.giorno ? giornoLungo(pr.giorno) : ''), h('p', {}, h('b', {}, `${pr.inizia} – ${pr.finisce}`), ` · ${[pr.campo, SEDI[pr.sede_id], pr.coach ? `con ${pr.coach}` : null].filter(Boolean).join(' · ')}`),
          h('p', { class: 'muted' }, 'Per la prova non paghi nulla e non sei vincolato a nessun abbonamento.')],
      waBottone(prop.segreteria, `Ciao, sono ${io.nome} ${io.cognome}: non riesco a venire alla prova${pr.giorno ? ` di ${giornoLungo(pr.giorno)}` : ''}.`, 'Non puoi venire? Scrivici', 'link')); }
  else if (stato === 'in_valutazione') scheda = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'DOPO LA PROVA'), h('h2', {}, 'Stiamo scegliendo il corso giusto per te'),
    h('p', { class: 'muted' }, 'Il responsabile tecnico decide livello e gruppo. La proposta compare qui: da quel momento puoi iscriverti.'),
    h('p', { class: 'muted' }, 'Intanto puoi caricare il certificato medico qui sotto.'));
  else if (prop.proposta) {
    // prima di pagare servono i dati per la tessera
    const dove = h('div', { class: 'pagina' }, h('p', { class: 'muted' }, 'Carico…'));
    const mostraProposta = () => dove.replaceChildren(schedaProposta(io, prop, ricarica));
    api.mieiDati().then((d) => { if (d && d.mancano && d.mancano.length) dove.replaceChildren(schedaMieiDati({ titolo: 'PRIMA DI ISCRIVERTI: I TUOI DATI', completati: mostraProposta }),
        h('section', { class: 'card' }, h('p', { class: 'muted' }, 'Compila i tuoi dati qui sopra: servono per la tessera assicurativa. Poi qui compare la proposta con il pagamento.'))); else mostraProposta(); })
      .catch((e) => { console.error(e); mostraProposta(); });
    scheda = dove;
  } else scheda = h('section', { class: 'card' }, h('p', { class: 'muted' }, 'La proposta è in preparazione.'));
  mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, `Ciao ${io.nome}`), strada), avviso(), scheda, stato !== 'acquistata' ? schedaCodiceAmicoNuovo(io, ricarica) : null, schedaCertificato(cert, ricarica),
    ...(await pubblicheNuovo(io)),
    DEMO && stato !== 'proposta_inviata' && stato !== 'ne_parliamo' ? h('button', { class: 'link', type: 'button', onclick: async () => { await api.demoAvanti(); await ricarica(); } }, 'Demo: vai al passo successivo') : null, esci);
}

/* ---------------- area responsabile ---------------- */
const METODI_SEDE = { bonifico: 'Bonifico', satispay: 'Satispay', contanti: 'Contanti', pos: 'POS' };
const data = (d) => d ? new Date(d).toLocaleDateString('it-IT', { day: 'numeric', month: 'short', year: 'numeric' }) : '';
const dataOra = (d) => new Date(d).toLocaleString('it-IT', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
const perCampo = (iso) => { if (!iso) return ''; const d = new Date(iso); const z = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${z(d.getMonth() + 1)}-${z(d.getDate())}T${z(d.getHours())}:${z(d.getMinutes())}`; };
const campo = (etichetta, input) => { const id = input.id || (input.id = 'c' + Math.random().toString(36).slice(2, 8)); return h('label', { for: id }, etichetta, input); };
const scelta = (voci, attuale, cambia, etichetta) => {
  const b = {}; const box = h('div', { class: 'seg', role: 'group', 'aria-label': etichetta });
  const dip = () => { for (const [k, el] of Object.entries(b)) el.setAttribute('aria-pressed', String(k === attuale)); };
  for (const [k, l] of Object.entries(voci)) { b[k] = h('button', { type: 'button', onclick: () => { attuale = k; dip(); cambia(k); } }, l); box.append(b[k]); }
  dip(); return box;
};
const TIPI_EXTRA = { delegato: 'Delegato FIPAV', evento: 'Evento/torneo', lezione: 'Lezione extra', altro: 'Altro' };
// Riquadro che si apre e si chiude (per scorrere meno). Ricorda se era aperto.
const piegaAperta = (chiave, def) => { try { const v = localStorage.getItem('piega:' + chiave); return v == null ? def : v === '1'; } catch (e) { return def; } };
const piega = ({ titolo, chiave, aperta = false, nota = null, classe = 'card' }, ...dentro) => {
  let su = piegaAperta(chiave, aperta);
  const corpo = h('div', { class: 'piega-corpo' }, ...dentro.filter(Boolean));
  const testa = h('button', { type: 'button', class: 'piega-testa', 'aria-expanded': String(su) }, h('span', { class: 'hand' }, titolo), nota ? h('span', { class: 'piega-nota' }, nota) : null, h('span', { class: 'piega-freccia', 'aria-hidden': 'true' }, '›'));
  const dip = () => { testa.setAttribute('aria-expanded', String(su)); corpo.hidden = !su; };
  testa.addEventListener('click', () => { su = !su; try { localStorage.setItem('piega:' + chiave, su ? '1' : '0'); } catch (e) { /* niente */ } dip(); });
  dip();
  return h('section', { class: classe + ' piega' }, testa, corpo);
};
const nomeGruppo = (g) => [FORMULE[g.formula] || g.formula, LIVELLI[g.livello] || g.livello].filter(Boolean).join(' ') || 'Lezione';
const targaLivello = (l) => l ? h('span', { class: 'targa mini' }, LIVELLI[l] || l) : h('span', { class: 'targa mini vuota' }, 'Senza livello');
const nomeConLivello = (testo, l) => h('span', { class: 'chi' }, h('b', {}, testo), targaLivello(l));
const prezzoScontato = (listino, p) => Math.max(0, Math.round(listino - Number(p.sconto_euro || 0) - listino * Number(p.sconto_percento || 0) / 100));

async function adminRinnovi(box) {
  const { righe, nuovi } = await api.admin.rinnovi();
  const rateAperte = await api.admin.rateAperte().catch((e) => { console.error(e); return null; });
  const nuovoDi = new Map(nuovi.map((n) => [n.iscritto_id, n]));
  const fatte = righe.filter((r) => r.gia_rinnovato), aperte = righe.filter((r) => !r.gia_rinnovato);
  const incasso = nuovi.filter((n) => !n.sospeso).reduce((t, n) => t + Number(n.prezzo || 0), 0);
  const promo = righe.find((r) => r.promozione_id);
  let filtro = 'aperte', cerca = '';
  const lista = h('div', { class: 'lista' });

  const rigaAperta = (r) => {
    const prezzo = r.promozione_id ? Number(r.prezzo_early_bird) : Number(r.prezzo_listino);
    const zona = h('div', { class: 'azione' });
    const apri = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Segna pagato');
    apri.addEventListener('click', () => {
      let come = 'bonifico', modo = 'unica', piano = null;
      const importo = h('input', { type: 'number', inputmode: 'decimal', min: '0', step: '0.01', value: String(prezzo) });
      const campoImporto = campo('Importo pagato (€)', importo), pianoBox = h('div', { class: 'lista', hidden: true });
      const conferma = h('button', { class: 'btn', type: 'button', onclick: async () => {
        const v = Number(String(importo.value).replace(',', '.'));
        if (modo === 'unica' && (!(v >= 0) || importo.value === '')) { toast('Scrivi l\'importo pagato.'); return; }
        conferma.disabled = true;
        try { if (modo === 'rate') await api.admin.segnaPagatoRate(r.abbonamento_attuale, come); else await api.admin.segnaPagato(r.abbonamento_attuale, come, v);
          toast(modo === 'rate' ? `Rinnovo a rate di ${r.nome} ${r.cognome} registrato: prima rata incassata.` : `Rinnovo di ${r.nome} ${r.cognome} registrato.`); await adminRinnovi(box); }
        catch (e) { errore(e); conferma.disabled = false; }
      } }, 'Conferma rinnovo');
      const mostraPiano = async () => {
        campoImporto.hidden = modo === 'rate'; pianoBox.hidden = modo !== 'rate'; conferma.disabled = false; conferma.textContent = 'Conferma rinnovo';
        if (modo !== 'rate') return;
        pianoBox.replaceChildren(h('p', { class: 'muted' }, 'Calcolo le rate…')); conferma.disabled = true;
        try { piano = await api.admin.pianoRate(r.abbonamento_attuale, come); } catch (e) { console.error(e); piano = { possibile: false, motivo: 'Le rate non sono ancora attive: va eseguito il file 21 su Supabase' }; }
        if (modo !== 'rate') return;
        if (!piano || !piano.possibile) { pianoBox.replaceChildren(h('p', { class: 'allerta' }, `${(piano && piano.motivo) || 'Per questo corso non sono previste rate'}.`)); return; }
        conferma.disabled = false; conferma.textContent = `Conferma: incassata la prima rata · ${euro(piano.rate[0].importo)}`;
        pianoBox.replaceChildren(h('p', { class: 'muted' }, `A rate: ${euro(piano.totale)} in tutto (listino ${euro(piano.listino)} + ${piano.maggiorazione}%). Non vale l'early bird.`),
          ...piano.rate.map((x) => h('div', { class: 'row' }, h('span', {}, x.numero === 1 ? 'Rata 1 · incassata ora' : `Rata ${x.numero} · entro il ${giornoBreve(x.scade_il)}`), h('b', {}, euro(x.importo)))));
      };
      zona.replaceChildren(scelta({ unica: 'Unica soluzione', rate: 'A rate' }, modo, (k) => { modo = k; mostraPiano(); }, 'Unica soluzione o a rate'),
        scelta(METODI_SEDE, come, (k) => { come = k; }, 'Come ha pagato'), campoImporto, pianoBox, conferma,
        h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(apri) }, 'Chiudi'));
    });
    zona.append(apri);
    if (r.promozione_id && r.cellulare) zona.append(waSollecito(r.cellulare, `Ciao ${r.nome}! 🏐 Il 2° quadrimestre parte il 25 gennaio: se rinnovi entro il ${data(r.offerta_fino_al)} paghi ${euro(prezzo)} invece di ${euro(Number(r.prezzo_listino))} con l'${r.promozione || 'early bird'}. Rinnovi in un minuto dall'app: app.mutinabeachacademy.it`, `earlybird:${r.abbonamento_id || r.id}`, 'Ricorda l\'early bird su WhatsApp'));
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, nomeConLivello(`${r.cognome} ${r.nome}`, r.livello), h('b', {}, euro(prezzo))),
      h('p', { class: 'muted' }, `${nomeProdotto(r.prodotto_id)} · ${SEDI[r.sede_id] || r.sede_id}`), zona);
  };
  const rigaFatta = (r) => {
    const n = nuovoDi.get(r.iscritto_id) || {};
    const rata = (n.rate || [])[0] || {};
    const inSede = n.origine === 'rinnovo in sede';
    const pagate = (n.rate || []).filter((x) => x.stato === 'pagata').length;
    const stato = n.a_rate ? `A rate · ${pagate} di ${(n.rate || []).length} pagate${n.sospeso ? ' · sospeso' : ''}${inSede ? ' · in sede' : ' · in app'}`
      : n.sospeso ? 'Addebito respinto: da sentire' : rata.stato === 'da_pagare' ? 'Addebito sul conto in corso'
      : inSede ? `Pagato in sede · ${METODI_SEDE[n.metodo] || n.metodo}` : `Pagato in app · ${n.metodo === 'sepa' ? 'addebito sul conto' : 'carta'}`;
    const zona = h('div', { class: 'azione' });
    if (inSede) {
      const annulla = h('button', { class: 'link', type: 'button' }, 'Annulla questo rinnovo');
      annulla.addEventListener('click', () => {
        const si = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
          si.disabled = true;
          try { await api.admin.annullaRinnovo(n.id); toast('Rinnovo annullato.'); await adminRinnovi(box); } catch (e) { errore(e); si.disabled = false; }
        } }, 'Sì, annulla');
        zona.replaceChildren(h('p', { class: 'muted' }, 'Torna tra quelli da rinnovare. Confermi?'), si, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(annulla) }, 'No, lascia'));
      });
      zona.append(annulla);
    }
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, nomeConLivello(`${r.cognome} ${r.nome}`, r.livello), h('b', {}, n.prezzo != null ? euro(n.prezzo) : '')),
      h('p', { class: 'muted' }, `${nomeProdotto(r.prodotto_id)} · ${SEDI[r.sede_id] || r.sede_id}`), h('p', { class: n.sospeso ? 'allerta' : 'muted' }, stato), inSede ? zona : null);
  };
  const dipingi = () => {
    const q = cerca.trim().toLowerCase();
    const scelte = (filtro === 'aperte' ? aperte : fatte).filter((r) => !q || `${r.cognome} ${r.nome}`.toLowerCase().includes(q) || `${r.nome} ${r.cognome}`.toLowerCase().includes(q));
    lista.replaceChildren(...(scelte.length ? scelte.map(filtro === 'aperte' ? rigaAperta : rigaFatta)
      : [h('p', { class: 'muted' }, q ? 'Nessuno con questo nome.' : filtro === 'aperte' ? 'Hanno rinnovato tutti.' : 'Ancora nessun rinnovo.')]));
  };
  const cercaIn = h('input', { type: 'search', placeholder: 'Cerca per nome', 'aria-label': 'Cerca per nome', oninput: (e) => { cerca = e.target.value; dipingi(); } });
  dipingi();
  box.replaceChildren(
    h('div', { class: 'numeri' },
      h('div', {}, h('b', {}, fatte.length), h('span', {}, `rinnovi su ${righe.length}`)),
      h('div', {}, h('b', {}, aperte.length), h('span', {}, 'da rinnovare')),
      h('div', {}, h('b', {}, euro(incasso)), h('span', {}, 'incassati'))),
    h('p', { class: 'muted' }, promo ? `${promo.promozione} in corso fino al ${dataOra(promo.offerta_fino_al)}: i prezzi qui sotto sono già scontati.` : 'Nessuna promozione in corso: i prezzi sono quelli di listino.'),
    schedaRateAperte(rateAperte, () => adminRinnovi(box)),
    h('section', { class: 'card' },
      scelta({ aperte: `Da rinnovare (${aperte.length})`, fatte: `Rinnovati (${fatte.length})` }, filtro, (k) => { filtro = k; dipingi(); }, 'Quali vedere'),
      cercaIn, lista));
}

// Le rate ancora da incassare: chi e' in ritardo sta in cima.
function schedaRateAperte(rate, ricarica) {
  if (!rate || !rate.length) return null;
  const ritardo = rate.filter((x) => x.giorni_ritardo > 0).length;
  const riga = (x) => {
    const zona = h('div', { class: 'azione' });
    const apri = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Segna pagata');
    const chiuso = () => zona.replaceChildren(...[apri,
      waSollecito(x.cellulare, `Ciao ${x.nome}, ti ricordo la rata ${x.numero} di ${x.di} del corso (${euro(x.importo)})${x.scade_il ? `, ${x.giorni_ritardo > 0 ? 'scaduta il' : 'entro il'} ${giornoBreve(x.scade_il)}` : ''}. Puoi pagarla dall'app o in sede. Grazie!`, `rata:${x.id}`, 'Ricorda su WhatsApp'),
      x.sospeso ? h('button', { class: 'link', type: 'button', onclick: async (e) => { e.target.disabled = true; try { await api.admin.sospendiPerRata(x.id, false); toast('Abbonamento riattivato.'); await ricarica(); } catch (er) { errore(er); e.target.disabled = false; } } }, 'Riattiva l\'abbonamento')
        : x.da_sospendere ? h('button', { class: 'link', type: 'button', onclick: async (e) => { e.target.disabled = true; try { await api.admin.sospendiPerRata(x.id, true); toast('Abbonamento sospeso.'); await ricarica(); } catch (er) { errore(er); e.target.disabled = false; } } }, 'Sospendi l\'abbonamento') : null].filter(Boolean));
    apri.addEventListener('click', () => {
      let come = 'contanti';
      const si = h('button', { class: 'btn', type: 'button', onclick: async () => { si.disabled = true;
        try { await api.admin.rataInSede(x.id, come); toast(`Rata di ${x.nome} ${x.cognome} registrata.`); await ricarica(); } catch (e) { errore(e); si.disabled = false; } } }, `Conferma · ${euro(x.importo)}`);
      zona.replaceChildren(scelta(METODI_SEDE, come, (k) => { come = k; }, 'Come ha pagato'), si, h('button', { class: 'link', type: 'button', onclick: chiuso }, 'Chiudi'));
    });
    chiuso();
    const stato = x.in_corso ? ['muted', 'Addebito sul conto in corso'] : x.respinta ? ['allerta', 'Addebito sul conto respinto']
      : x.giorni_ritardo > 0 ? ['allerta', `In ritardo di ${x.giorni_ritardo} ${x.giorni_ritardo === 1 ? 'giorno' : 'giorni'}${x.da_sospendere && !x.sospeso ? ': da sospendere' : ''}`] : null;
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, `${x.cognome} ${x.nome}`), h('b', {}, euro(x.importo))),
      h('p', { class: 'muted' }, `Rata ${x.numero} di ${x.di}${x.scade_il ? ` · entro il ${giornoBreve(x.scade_il)}` : ''} · ${nomeProdotto(x.prodotto_id)}`),
      stato ? h('p', { class: stato[0] }, stato[1]) : null, x.sospeso ? h('p', { class: 'allerta' }, 'Abbonamento sospeso') : null, zona);
  };
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'RATE DA INCASSARE'),
    h('p', { class: 'muted' }, `${rate.length} ${rate.length === 1 ? 'rata' : 'rate'}, ${euro(rate.reduce((n, x) => n + Number(x.importo), 0))} in tutto${ritardo ? ` · ${ritardo} in ritardo` : ''}.`),
    h('div', { class: 'lista' }, ...rate.map(riga)));
}

async function adminPromoEarly(box) {
  const [salvata, { righe }] = await Promise.all([api.admin.promo(), api.admin.rinnovi()]);
  const p = salvata ? { ...salvata } : { nome: 'Early bird', sconto_euro: 0, sconto_percento: 0, attiva: true, dal: null, al: null };
  let tipo = Number(p.sconto_percento) > 0 ? 'percento' : 'euro';
  const nome = h('input', { type: 'text', value: p.nome || '', maxlength: 40 });
  const valore = h('input', { type: 'number', inputmode: 'decimal', min: '0', step: '0.5', value: String(Number(tipo === 'euro' ? p.sconto_euro : p.sconto_percento) || '') });
  const dal = h('input', { type: 'datetime-local', value: perCampo(p.dal) });
  const al = h('input', { type: 'datetime-local', value: perCampo(p.al) });
  let attiva = p.attiva !== false;
  const esempi = []; const visti = new Set();
  for (const r of righe) { const k = r.prodotto_id + r.sede_id; if (!visti.has(k) && esempi.length < 4) { visti.add(k); esempi.push(r); } }
  const anteprima = h('div', { class: 'lista' });
  const stato = h('p', { class: 'hand' });
  const letta = () => { const v = Number(String(valore.value).replace(',', '.')) || 0;
    return { id: p.id, nome: nome.value.trim(), sconto_euro: tipo === 'euro' ? v : 0, sconto_percento: tipo === 'percento' ? v : 0,
      dal: dal.value ? new Date(dal.value).toISOString() : null, al: al.value ? new Date(al.value).toISOString() : null, attiva }; };
  const dipingi = () => {
    const x = letta(); const ora = new Date();
    stato.textContent = !salvata ? 'NON ANCORA IMPOSTATA' : !salvata.attiva ? 'SPENTA' : new Date(salvata.dal) > ora ? `PARTE IL ${dataOra(salvata.dal).toUpperCase()}`
      : new Date(salvata.al) < ora ? 'FINITA' : `IN CORSO FINO AL ${dataOra(salvata.al).toUpperCase()}`;
    anteprima.replaceChildren(...esempi.map((r) => h('div', { class: 'row' }, h('span', { class: 'muted' }, `${nomeProdotto(r.prodotto_id)} · ${SEDI[r.sede_id] || r.sede_id}`),
      h('b', {}, `${euro(r.prezzo_listino)} → ${euro(r.early_bird_listino != null ? Number(r.early_bird_listino) : prezzoScontato(Number(r.prezzo_listino), x))}`))),
      esempi.some((r) => r.early_bird_listino != null) ? h('p', { class: 'muted' }, 'Per il 2° blocco i prezzi early bird sono già fissati nel listino: 8 € in meno sui corsi da 1 volta, 12 € su quelli da 2 volte. Qui scegli solo le date.') : null);
  };
  for (const el of [nome, valore, dal, al]) el.addEventListener('input', dipingi);
  const salva = h('button', { class: 'btn', type: 'button', onclick: async () => {
    const x = letta();
    if (!x.nome) { toast('Dai un nome alla promozione.'); return; }
    if (!(x.sconto_euro > 0 || x.sconto_percento > 0)) { toast('Scrivi lo sconto.'); return; }
    if (x.sconto_percento > 100) { toast('Lo sconto non può superare il 100%.'); return; }
    if (!x.dal || !x.al) { toast('Scegli quando inizia e quando finisce.'); return; }
    if (new Date(x.al) <= new Date(x.dal)) { toast('La fine deve venire dopo l\'inizio.'); return; }
    salva.disabled = true;
    try { await api.admin.salvaPromo(x); toast('Promozione salvata.'); await adminPromoEarly(box); } catch (e) { errore(e); salva.disabled = false; }
  } }, 'Salva promozione');
  dipingi();
  box.replaceChildren(h('section', { class: 'card' }, stato, h('h2', {}, 'Early bird'),
    h('p', { class: 'muted' }, 'Vale per chi rinnova il quadrimestrale pagando in un\'unica soluzione. Scatta da sola nelle date che scegli e non si somma ad altri sconti.'),
    campo('Nome che vedono gli iscritti', nome),
    scelta({ euro: 'Sconto in euro', percento: 'Sconto in %' }, tipo, (k) => { tipo = k; dipingi(); }, 'Tipo di sconto'),
    campo('Quanto', valore), campo('Inizia', dal), campo('Finisce', al),
    scelta({ si: 'Accesa', no: 'Spenta' }, attiva ? 'si' : 'no', (k) => { attiva = k === 'si'; }, 'Accesa o spenta'),
    esempi.length ? h('p', { class: 'hand' }, 'COSA PAGHEREBBERO') : null, anteprima, salva));
}

async function adminFipav(box) {
  const tornei = h('div'), sopra = h('div'), sotto = h('div');
  box.replaceChildren(tornei, sopra, sotto);
  await schedaRichiesteTornei(tornei);
  await adminFipavSolo(sopra);
  await schedaAsi(sotto);
}

// Tesseramento ASI. La creazione nasce spenta: da spenta l'app legge soltanto (controlla chi e' gia' tesserato).
const TESSERE_ASI = ['A', 'B', 'C', 'C1', 'C1_GOLD', 'S', 'K', 'KM', 'LKR', 'VOLONTARIO', 'VOLONTARIO_SPORT'], QUALIFICHE_ASI = ['A', 'D', 'S', 'T', 'U', 'V'];
const RUOLI_ASI = { A: 'Atleta', T: 'Allenatore (tecnico)', D: 'Dirigente' };
const CAMPI_ASI = { disciplina: 'Disciplina', qualifica: 'Qualifica', tipo_tessera: 'Tipo di tessera', codice_affiliazione: 'Codice affiliazione', nome: 'Nome', cognome: 'Cognome', codice_fiscale: 'Codice fiscale', data_scadenza_certificato: 'Certificato fino al', indirizzo: 'Indirizzo', cap: 'CAP', email: 'Email' };
let asiUltimoImport = null;
async function schedaAsi(zona) {
  let s;
  try { s = await api.admin.asiStato(); } catch (e) { console.error(e); zona.replaceChildren(); return; }
  const ricarica = () => schedaAsi(zona).catch(errore);
  const im = s.impostazioni || {};
  // impostazioni
  const codice = h('input', { type: 'text', maxlength: 30, value: im.codice_affiliazione || '' }), stagione = h('input', { type: 'text', inputmode: 'numeric', maxlength: 4, placeholder: 'es. 2027', value: im.stagione || '' });
  const disciplina = h('input', { type: 'text', inputmode: 'numeric', maxlength: 6, placeholder: 'numero', value: im.disciplina_id || '' });
  const tipo = h('select', {}, h('option', { value: '' }, 'Scegli'), ...TESSERE_ASI.map((x) => h('option', { value: x, selected: x === im.tipo_tessera }, x)));
  const qualifica = h('select', {}, ...QUALIFICHE_ASI.map((x) => h('option', { value: x, selected: x === (im.qualifica || 'A') }, x)));
  let accesa = !!s.attivo;
  const esitoProva = h('p', { class: 'muted' });
  const provaCollegamento = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { provaCollegamento.disabled = true; esitoProva.textContent = 'Provo…';
    try { const r = await api.admin.asi('prova'); esitoProva.textContent = r.discipline && r.discipline.length ? `Collegamento riuscito. Discipline trovate: ${r.discipline.map((d) => `${d.disciplina} = ${d.id}`).join(', ')}.` : 'Collegamento riuscito, ma nessuna disciplina con "beach" nel nome.'; }
    catch (e) { esitoProva.textContent = ''; errore(e); } provaCollegamento.disabled = false; } }, 'Prova il collegamento (sola lettura)');
  const salva = h('button', { class: 'btn', type: 'button', onclick: async () => { salva.disabled = true;
    try { await api.admin.asiImposta({ attivo: accesa, codice_affiliazione: codice.value, disciplina_id: disciplina.value, tipo_tessera: tipo.value, qualifica: qualifica.value, stagione: stagione.value }); toast(accesa ? 'Salvato. La creazione delle tessere è ACCESA.' : 'Salvato. La creazione delle tessere resta spenta.'); await ricarica(); }
    catch (e) { errore(e); salva.disabled = false; } } }, 'Salva le impostazioni');
  // persone
  const riga = (x) => {
    const azioni = h('div', { class: 'azione' });
    const esito = (r) => r.esito === 'gia_tesserato' ? `È già tesserato su ASI: tessera ${r.codice_tessera} salvata.` : r.esito === 'creata' ? `Tessera creata: ${r.codice_tessera}.` : 'Su ASI non risulta una tessera per questa stagione.';
    const controlla = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { controlla.disabled = true; try { const r = await api.admin.asi('controlla', x.iscritto_id); toast(esito(r)); if (r.esito === 'gia_tesserato') await ricarica(); else controlla.disabled = false; } catch (e) { errore(e); controlla.disabled = false; } } }, 'Controlla su ASI');
    const crea = h('button', { class: 'link', type: 'button', onclick: async () => { crea.disabled = true;
      try { const a = await api.admin.asi('anteprima', x.iscritto_id); const manca = a.mancano || [];
        const conferma = h('button', { class: 'btn', type: 'button', disabled: manca.length > 0 || !s.attivo, onclick: async () => { conferma.disabled = true; try { const r = await api.admin.asi('crea', x.iscritto_id); toast(esito(r)); await ricarica(); } catch (e) { errore(e); conferma.disabled = false; } } }, 'Conferma: crea la tessera vera');
        azioni.replaceChildren(h('p', { class: 'hand' }, 'COSA PARTE VERSO ASI'), ...Object.entries(a.corpo || {}).filter(([, v]) => v != null && v !== '').map(([k, v]) => h('div', { class: 'row' }, h('span', { class: 'muted' }, CAMPI_ASI[k] || k), h('b', {}, k === 'qualifica' && RUOLI_ASI[v] ? `${v} · ${RUOLI_ASI[v]}` : String(v)))),
          ...[manca.length ? h('p', { class: 'allerta' }, `Non si può creare: manca ${manca.join(', ')}.`) : null, !s.attivo ? h('p', { class: 'allerta' }, 'La creazione è spenta: questa è solo un\'anteprima.') : h('p', { class: 'muted' }, 'Prima di creare, l\'app controlla su ASI che la tessera non esista già.'),
          conferma, h('button', { class: 'link', type: 'button', onclick: ricarica }, 'Chiudi')].filter(Boolean)); }
      catch (e) { errore(e); crea.disabled = false; } } }, s.attivo ? 'Crea la tessera' : 'Vedi i dati che partirebbero');
    azioni.append(controlla, crea);
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('span', { class: 'chi' }, h('b', {}, `${x.cognome} ${x.nome}`), x.qualifica && RUOLI_ASI[x.qualifica] ? h('span', { class: 'targa mini' }, RUOLI_ASI[x.qualifica]) : null), h('span', { class: 'muted' }, x.certificato_scade_il ? `cert. ${giornoBreve(x.certificato_scade_il)}` : 'senza certificato')),
      x.ha_cf ? null : h('p', { class: 'allerta' }, 'Manca il codice fiscale'), azioni);
  };
  let quanti = 15; const elenco = h('div', { class: 'lista' });
  const dipingi = () => elenco.replaceChildren(...s.da_fare.slice(0, quanti).map(riga), ...(s.da_fare.length > quanti ? [h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { quanti += 15; dipingi(); } }, `Mostra altri (${s.da_fare.length - quanti})`)] : []));
  dipingi();
  const tutti = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { tutti.disabled = true; let trovati = 0, visti = 0;
    for (const x of s.da_fare.filter((y) => y.ha_cf).slice(0, 25)) { tutti.textContent = `Controllo… ${++visti}`; try { const r = await api.admin.asi('controlla', x.iscritto_id); if (r.esito === 'gia_tesserato') trovati++; } catch (e) { errore(e); break; } }
    toast(`Controllate ${visti} persone: ${trovati} già tesserate su ASI.`); await ricarica(); } }, 'Controlla su ASI le prime 25');
  const u = asiUltimoImport, fuori = u ? u.non_trovate || [] : [];
  const esitoImporta = u ? h('div', { class: 'riga' },
    h('p', { class: 'ok' }, `Lette da ASI ${u.lette} tessere della stagione. Caricate ora: ${u.nuove}${u.cambiate ? `, aggiornate ${u.cambiate}` : ''}. Erano già nell'app: ${u.gia_presenti}.`),
    h('p', { class: u.senza_tessera ? 'allerta' : 'muted' }, `Con la quota pagata ma senza tessera ASI: ${u.senza_tessera}.`),
    fuori.length ? h('p', { class: 'allerta' }, `${fuori.length} ${fuori.length === 1 ? 'tessera' : 'tessere'} su ASI senza nessuno nell'app con lo stesso codice fiscale (manca nella scheda o è scritto diverso):`) : null,
    fuori.length ? h('ul', { class: 'dati' }, ...fuori.map((x) => h('li', {}, `${x.nome} · ${x.cod_fisc} · tessera ${x.cod_tessera}`))) : null) : null;
  const importa = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { importa.disabled = true; importa.textContent = 'Leggo da ASI…';
    try { asiUltimoImport = await api.admin.asi('importa'); toast(`Lette ${asiUltimoImport.lette} tessere da ASI: ${asiUltimoImport.nuove} caricate.`); await ricarica(); }
    catch (e) { errore(e); importa.disabled = false; importa.textContent = 'Carica da ASI le tessere già fatte'; } } }, 'Carica da ASI le tessere già fatte');
  zona.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'TESSERAMENTO ASI'),
    h('p', { class: s.attivo ? 'allerta' : 'muted' }, s.attivo ? 'Creazione tessere ACCESA: ogni "Crea la tessera" fa una tessera vera su ASI.' : 'Creazione tessere spenta: da qui l\'app legge soltanto da ASI. Finché tesserate da APPpalestre, lasciatela spenta.'),
    h('p', {}, h('b', {}, s.da_fare.length), ' da tesserare (quota pagata, tessera ASI non registrata) · ', h('b', {}, s.fatte), ' con tessera registrata.'),
    importa, esitoImporta, s.da_fare.length ? tutti : null, elenco,
    h('h2', {}, 'Impostazioni'), campo('Codice di affiliazione della società', codice), campo('Stagione, come la scrive ASI', stagione), campo('Disciplina (numero)', disciplina), provaCollegamento, esitoProva,
    campo('Tipo di tessera', tipo), campo('Qualifica', qualifica), scelta({ no: 'Creazione spenta', si: 'Creazione accesa' }, accesa ? 'si' : 'no', (k) => { accesa = k === 'si'; }, 'Creazione delle tessere'), salva,
    s.registro && s.registro.length ? h('p', { class: 'hand' }, 'ULTIME OPERAZIONI') : null,
    s.registro && s.registro.length ? h('div', { class: 'lista' }, ...s.registro.map((r) => h('p', { class: 'muted' }, `${dataOra(r.quando)} · ${r.azione}${r.persona ? ` · ${r.persona}` : ''} · ${r.esito}${r.codice_tessera ? ` · ${r.codice_tessera}` : ''}${r.dettaglio ? ` · ${r.dettaglio}` : ''}`))) : null));
}

// Richieste di iscrizione ai tornei FIPAV del Campionato per società: arrivano tutte qui, raggruppate per torneo.
const STATI_RICH_TORNEO = { nuova: 'Da iscrivere', iscritta: 'Iscritto ✓', rifiutata: 'Non possibile' };
async function schedaRichiesteTornei(box) {
  let tutte = [];
  try { tutte = await api.admin.richiesteTornei(); } catch (e) { console.error(e); box.replaceChildren(); return; }
  const oggi = new Date(new Date().toDateString());
  const nuove = tutte.filter((r) => r.stato === 'nuova').length;
  let solo = nuove ? 'nuove' : 'tutte';
  const lista = h('div', {});
  const persona = (r) => {
    const chi = `${r.cognome} ${r.nome}`;
    const tessera = r.matricola ? `Matricola FIPAV ${r.matricola}${r.fipav_scade_il && new Date(r.fipav_scade_il) < oggi ? ' (tessera scaduta)' : ''}` : 'Senza tessera FIPAV';
    const certOk = r.cert_agonistico && new Date(r.cert_agonistico) >= oggi;
    const avvisi = [!r.matricola || (r.fipav_scade_il && new Date(r.fipav_scade_il) < oggi) ? 'manca tessera FIPAV' : null, !certOk ? (r.cert_agonistico ? `certificato agonistico scaduto il ${data(r.cert_agonistico)}` : 'nessun certificato agonistico') : null].filter(Boolean);
    const msg = h('input', { type: 'text', maxlength: 300, placeholder: 'Messaggio per l\'iscritto (facoltativo)' });
    const azione = (stato, testo, classe) => {
      const b = h('button', { class: classe, type: 'button' }, testo);
      b.addEventListener('click', async () => { b.disabled = true;
        try { await api.admin.gestisciRichiestaTorneo(r.id, stato, msg.value.trim()); toast(stato === 'iscritta' ? `${chi}: segnato come iscritto. Gli arriva un avviso.` : stato === 'rifiutata' ? `${chi}: avvisato che non è possibile.` : 'Rimessa da iscrivere.'); await schedaRichiesteTornei(box); }
        catch (e) { errore(e); b.disabled = false; } });
      return b;
    };
    const bottoni = r.stato === 'nuova' ? [msg, h('div', { class: 'row' }, azione('iscritta', 'Iscritto ✓', 'btn piccolo'), azione('rifiutata', 'Non possibile', 'btn vuoto piccolo'))]
      : [r.risposta ? h('p', { class: 'muted' }, `Risposta: ${r.risposta}`) : null, azione('nuova', 'Rimetti da iscrivere', 'link')];
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, chi), h('span', { class: 'targa mini' + (r.stato === 'nuova' ? '' : ' vuota') }, STATI_RICH_TORNEO[r.stato] || r.stato)),
      h('p', {}, r.compagno ? `Con ${r.compagno}` : 'Compagno non indicato'), r.nota ? h('p', { class: 'muted' }, `Nota: ${r.nota}`) : null,
      h('p', { class: 'muted' }, [tessera, certOk ? `certificato agonistico fino al ${data(r.cert_agonistico)}` : null, r.cellulare ? `tel. ${r.cellulare}` : null].filter(Boolean).join(' · ')),
      avvisi.length ? h('p', { class: 'allerta' }, `Attenzione: ${avvisi.join(', ')}.`) : null, ...bottoni.filter(Boolean));
  };
  const dipingi = () => {
    const scelte = tutte.filter((r) => solo === 'tutte' || r.stato === 'nuova');
    const gruppi = new Map();
    for (const r of scelte) { if (!gruppi.has(r.codice)) gruppi.set(r.codice, []); gruppi.get(r.codice).push(r); }
    if (!gruppi.size) { lista.replaceChildren(h('p', { class: 'muted' }, solo === 'nuove' ? 'Nessuna richiesta da gestire.' : 'Nessuna richiesta per i prossimi tornei.')); return; }
    lista.replaceChildren(...[...gruppi.values()].map((rr) => {
      const t = rr[0];
      const testo = [`${t.torneo} ${GENERI[t.genere] || ''} · ${giornoLungo(String(t.dal).slice(0, 10))}${t.citta ? ' · ' + t.citta : ''}`,
        ...rr.map((r) => `- ${r.cognome} ${r.nome}${r.matricola ? ' (matr. ' + r.matricola + ')' : ''}${r.compagno ? ' con ' + r.compagno : ''}${r.nota ? ' — ' + r.nota : ''}`)].join('\n');
      const copia = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
        try { await navigator.clipboard.writeText(testo); toast('Elenco copiato.'); } catch (e) { console.error(e); toast('Copia non riuscita su questo telefono.'); } } }, 'Copia l\'elenco');
      return h('div', { class: 'gruppo-torneo' }, h('p', {}, h('b', {}, t.torneo), ` · ${GENERI[t.genere] || ''}`),
        h('p', { class: 'muted' }, [giornoLungo(String(t.dal).slice(0, 10)), t.citta, t.scadenza_iscrizioni ? `iscrizioni fino al ${dataOra(t.scadenza_iscrizioni)}` : null].filter(Boolean).join(' · ')),
        h('p', {}, `${rr.length} ${rr.length === 1 ? 'richiesta' : 'richieste'}`), ...rr.map(persona),
        h('div', { class: 'row' }, copia, /^https:\/\//.test(t.link || '') ? h('a', { class: 'link', href: t.link, target: '_blank', rel: 'noopener' }, 'Apri su federvolley.it') : null));
    }));
  };
  dipingi();
  box.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'RICHIESTE TORNEI FIPAV'),
    h('p', { class: 'muted' }, 'Gli iscritti chiedono dall\'app di essere iscritti alle tappe del Campionato Italiano per società. Qui le trovi tutte insieme, divise per torneo: iscrivili sul portale FIPAV e poi premi «Iscritto ✓» (gli arriva un avviso).'),
    scelta({ nuove: `Da iscrivere (${nuove})`, tutte: 'Tutte' }, solo, (k) => { solo = k; dipingi(); }, 'Quali richieste'), lista));
}

async function adminFipavSolo(box) {
  const [rich, testi] = await Promise.all([api.admin.fipav(), api.admin.testi()]);
  const scheda = (r) => {
    const chi = r.iscritti ? `${r.iscritti.cognome} ${r.iscritti.nome}` : 'Iscritto';
    const ago = (r.certificati || []).filter((c) => c.tipo === 'agonistico').sort((a, b) => String(b.scade_il).localeCompare(String(a.scade_il)))[0];
    const certOk = ago && ago.scade_il && new Date(ago.scade_il) >= new Date(new Date().toDateString());
    const cert = h('p', { class: certOk ? 'muted' : 'allerta' }, certOk ? `Certificato agonistico valido fino al ${data(ago.scade_il)}.`
      : ago ? `Certificato agonistico scaduto il ${data(ago.scade_il)}.` : 'Nessun certificato agonistico in archivio: da chiedere.');
    const paga = r.pagata ? `Pagato in app (${r.metodo === 'sepa' ? 'addebito sul conto' : 'carta'})` : r.metodo === 'bonifico' ? 'Bonifico da verificare' : 'Addebito sul conto in corso';
    const testa = [h('div', { class: 'row' }, nomeConLivello(chi, r.iscritti && r.iscritti.livello), h('b', {}, euro(r.importo))), h('p', { class: 'muted' }, `${paga} · ${dataOra(r.creata_il)}`), cert];
    const mat = r.iscritti && r.iscritti.fipav_matricola;
    const rimborso = () => {
      if (!r.pagata || !['carta', 'sepa'].includes(r.metodo) || !r.riferimento_pagamento) return null;
      const z = h('div', { class: 'azione' });
      const apri = h('button', { class: 'link', type: 'button' }, `Rimborsa ${euro(r.importo)}`);
      apri.addEventListener('click', () => {
        const motivo = h('input', { type: 'text', maxlength: 120, placeholder: 'Es. pagamento di prova' });
        const si = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
          si.disabled = true;
          try { const x = await api.admin.rimborsa(r.id, motivo.value.trim()); toast(x && x.avviso ? x.avviso : `${chi}: ${euro(r.importo)} rimborsati sulla carta.`); await adminFipavSolo(box); }
          catch (e) { errore(e); si.disabled = false; }
        } }, `Sì, rimborsa ${euro(r.importo)}`);
        z.replaceChildren(h('p', { class: 'allerta' }, `I soldi tornano sulla carta di ${chi} in 5-10 giorni e la richiesta si cancella. Non si può annullare.`),
          campo('Motivo (facoltativo)', motivo), si, h('button', { class: 'link', type: 'button', onclick: () => z.replaceChildren(apri) }, 'No, lascia'));
      });
      z.append(apri); return z;
    };
    if (r.stato === 'confermata') return h('div', { class: 'riga' }, ...testa, h('p', { class: 'ok' }, `Confermata${mat ? ` · matricola ${mat}` : ''}${r.tessera_scade_il ? ` · tessera fino al ${data(r.tessera_scade_il)}` : ''}`), rimborso());
    if (r.stato === 'da_integrare') return h('div', { class: 'riga' }, ...testa, h('p', { class: 'muted' }, `Rimandata all'iscritto: ${r.nota_responsabile || 'manca qualcosa'}`));
    const zona = h('div', { class: 'azione' });
    const base = () => {
      const pezzi = [];
      if (r.ricevuta_path) {
        const vedi = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
          vedi.disabled = true;
          try {
            const url = await api.admin.ricevuta(r.ricevuta_path);
            if (!url) { toast('Demo: qui si apre la foto della ricevuta.'); vedi.disabled = false; return; }
            vedi.replaceWith(h('a', { class: 'link', href: url, target: '_blank', rel: 'noopener' }, 'Apri la ricevuta (link valido 2 minuti)'));
          } catch (e) { errore(e); vedi.disabled = false; }
        } }, 'Vedi ricevuta');
        pezzi.push(vedi);
      }
      const scade = h('input', { type: 'date' });
      const conferma = h('button', { class: 'btn', type: 'button', onclick: async () => {
        conferma.disabled = true;
        try { await api.admin.gestisciFipav(r.id, { stato: 'confermata', pagata: true, nota_responsabile: null, tessera_scade_il: scade.value || null }); toast(`${chi}: tesseramento confermato.`); await adminFipavSolo(box); }
        catch (e) { errore(e); conferma.disabled = false; }
      } }, 'Conferma tesseramento');
      const manca = h('button', { class: 'link', type: 'button', onclick: () => {
        const nota = h('input', { type: 'text', maxlength: 200, placeholder: 'Es. ricevuta illeggibile' });
        const manda = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
          if (!nota.value.trim()) { toast('Scrivi cosa manca.'); return; }
          manda.disabled = true;
          try { await api.admin.gestisciFipav(r.id, { stato: 'da_integrare', nota_responsabile: nota.value.trim() }); toast('Rimandata all\'iscritto.'); await adminFipavSolo(box); }
          catch (e) { errore(e); manda.disabled = false; }
        } }, 'Rimanda all\'iscritto');
        zona.replaceChildren(campo('Cosa manca (lo legge l\'iscritto)', nota), manda, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
      } }, 'Manca qualcosa');
      pezzi.push(campo('Tessera valida fino al (facoltativo)', scade), conferma, manca);
      return pezzi;
    };
    zona.append(...base());
    return h('div', { class: 'riga' }, ...testa, zona, rimborso());
  };
  const attesa = rich.filter((r) => r.stato === 'in_attesa'), altre = rich.filter((r) => r.stato !== 'in_attesa');
  const ti = { bonifico_intestatario: h('input', { type: 'text', value: testi.bonifico_intestatario || '' }), bonifico_iban: h('input', { type: 'text', value: testi.bonifico_iban || '', autocapitalize: 'characters' }),
    bonifico_causale_fipav: h('input', { type: 'text', value: testi.bonifico_causale_fipav || '' }) };
  const daCompilare = Object.values(testi).some((v) => String(v).startsWith('DA COMPILARE'));
  const salva = h('button', { class: 'btn', type: 'button', onclick: async () => {
    const t = Object.fromEntries(Object.entries(ti).map(([k, el]) => [k, el.value.trim()]));
    if (Object.values(t).some((v) => !v)) { toast('Compila tutti e tre i campi.'); return; }
    salva.disabled = true;
    try { await api.admin.salvaTesti(t); toast('Dati del bonifico salvati.'); await adminFipavSolo(box); } catch (e) { errore(e); salva.disabled = false; }
  } }, 'Salva dati bonifico');
  box.replaceChildren(...[
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'DA VERIFICARE'), h('h2', {}, `${attesa.length} ${attesa.length === 1 ? 'richiesta' : 'richieste'}`),
      h('div', { class: 'lista' }, ...(attesa.length ? attesa.map(scheda) : [h('p', { class: 'muted' }, 'Nessuna richiesta in attesa.')]))),
    altre.length ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'GIÀ GESTITE'), h('div', { class: 'lista' }, ...altre.map(scheda))) : null,
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'DATI PER IL BONIFICO'),
      daCompilare ? h('p', { class: 'allerta' }, 'Da compilare: finché mancano, gli iscritti non sanno dove fare il bonifico.') : h('p', { class: 'muted' }, 'Li vede chi sceglie di pagare la tessera con bonifico.'),
      campo('Intestatario del conto', ti.bonifico_intestatario), campo('IBAN', ti.bonifico_iban), campo('Causale', ti.bonifico_causale_fipav), salva)].filter(Boolean));
}

async function adminScheda(box, id, indietro) {
  if (indietro) ricorda(indietro);
  const nuova = !id;
  const [p, gruppi, listino, paks] = await Promise.all([nuova ? Promise.resolve({ gruppi: [], abbonamenti: [], certificati: [], sede_id: 'modena' }) : api.admin.scheda(id), api.admin.gruppi(), nuova ? Promise.resolve([]) : api.admin.listino(),
    nuova ? Promise.resolve([]) : api.admin.pakDi(id).catch((e) => { console.error(e); return []; })]);
  const ricarica = (nuovoId) => adminScheda(box, nuovoId || id, indietro);
  const fai = (b, azione, messaggio, poi) => async () => { b.disabled = true; try { const r = await azione(); toast(messaggio); await (poi ? poi(r) : ricarica()); } catch (e) { errore(e); b.disabled = false; } };
  const c = { nome: h('input', { type: 'text', value: p.nome || '' }), cognome: h('input', { type: 'text', value: p.cognome || '' }), email: h('input', { type: 'email', value: p.email || '', autocomplete: 'off' }),
    cellulare: h('input', { type: 'tel', value: p.cellulare || '' }),
    sede: h('select', {}, ...Object.entries(SEDI).map(([k, l]) => h('option', { value: k, selected: p.sede_id === k }, l))),
    livello: h('select', {}, h('option', { value: '' }, 'Senza livello'), ...Object.entries(LIVELLI).map(([k, l]) => h('option', { value: k, selected: p.livello === k }, l))) };
  const salva = h('button', { class: 'btn', type: 'button' }, nuova ? 'Aggiungi la persona' : 'Salva i dati');
  salva.addEventListener('click', async () => {
    if (!c.nome.value.trim() || !c.cognome.value.trim()) { toast('Nome e cognome sono obbligatori.'); return; }
    await fai(salva, () => api.admin.salvaIscritto(nuova ? null : id, { nome: c.nome.value, cognome: c.cognome.value, email: c.email.value, cellulare: c.cellulare.value, sede_id: c.sede.value, livello: c.livello.value || null }),
      nuova ? 'Persona aggiunta. Ora mettila in un gruppo.' : 'Dati salvati.', (r) => ricarica(r))();
  });
  const dati = h('section', { class: 'card' }, h('p', { class: 'hand' }, nuova ? 'NUOVA PERSONA' : 'DATI'),
    campo('Nome', c.nome), campo('Cognome', c.cognome), campo('Email (quella con cui entra nell\'app)', c.email), campo('Cellulare', c.cellulare), campo('Sede', c.sede), campo('Livello', c.livello),
    !nuova && p.entrato_in_app ? h('p', { class: 'muted' }, 'È già entrata nell\'app. Se cambi l\'email, dovrà rientrare con quella nuova.') : null, salva,
    nuova ? null : h('p', { class: 'muted' }, [`Canotta: ${p.taglia || 'non indicata'}`, `Vuole giocare le Club Series: ${p.club_series === true ? 'sì' : p.club_series === false ? 'no' : 'non indicato'}`, p.tessera_scade_il ? `Tessera fino al ${data(p.tessera_scade_il)}` : 'Senza tessera'].join(' · ')),
    nuova ? null : h('p', {}, p.fipav_matricola ? h('b', {}, `Matricola FIPAV ${p.fipav_matricola}`) : h('span', { class: 'muted' }, 'Nessuna matricola FIPAV'),
      p.fipav_matricola && p.fipav_scade_il ? h('span', { class: 'muted' }, ` · tesseramento FIPAV fino al ${data(p.fipav_scade_il)}`) : null));
  const torna = h('button', { class: 'link', type: 'button', onclick: indietro }, '‹ Torna all\'elenco');
  if (nuova) { box.replaceChildren(torna, dati); return; }
  // Tessera ASI: codice fiscale e con che qualifica tesserarla (allenatori e dirigenti non pagano la quota)
  const asiCard = h('section', { class: 'card' }, h('p', { class: 'muted' }, 'Carico la tessera ASI…'));
  api.admin.asiPersona(id).then((a) => {
    const cf = h('input', { type: 'text', maxlength: 16, autocapitalize: 'characters', placeholder: '16 lettere e numeri', value: a.codice_fiscale || '' });
    const ruolo = h('select', {}, ...Object.entries(RUOLI_ASI).map(([k, l]) => h('option', { value: k, selected: k === (a.qualifica || 'A') }, l)));
    const salvaAsi = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Salva');
    salvaAsi.addEventListener('click', async () => { salvaAsi.disabled = true; try { await api.admin.asiPersonaImposta(id, cf.value, ruolo.value); toast(ruolo.value === 'A' ? 'Salvato.' : `Salvato: su ASI sarà tesserato come ${RUOLI_ASI[ruolo.value].toLowerCase()}, senza quota tessera.`); } catch (e) { errore(e); } salvaAsi.disabled = false; });
    asiCard.replaceChildren(h('p', { class: 'hand' }, 'TESSERA ASI'),
      a.tessera ? h('p', { class: 'ok' }, `Tessera ${a.tessera} · stagione ${a.stagione || '?'}`) : h('p', { class: 'muted' }, 'Nessuna tessera ASI registrata per questa stagione.'),
      campo('Codice fiscale (serve ad ASI)', cf), campo('Tesserato come', ruolo),
      h('p', { class: 'muted' }, 'Per gli iscritti la tessera ASI è compresa nella tessera associativa annuale da 35 €: si crea quando l\'hanno pagata. Allenatori e dirigenti non la pagano: compaiono comunque in Altro → FIPAV → "Tesseramento ASI", dove si crea la tessera.'), salvaAsi);
  }).catch((e) => { console.error(e); asiCard.remove(); });

  const miei = new Set(p.gruppi.map((g) => g.id));
  const sel = h('select', { 'aria-label': 'Gruppo da aggiungere' }, h('option', { value: '' }, 'Scegli un gruppo'),
    ...gruppi.filter((g) => !miei.has(g.id)).map((g) => h('option', { value: g.id }, `${GIORNI[g.giorno]} ${String(g.inizia).slice(0, 5)} · ${FORMULE[g.formula]} ${LIVELLI[g.livello]} · ${SEDI[g.sede_id]} · ${g.iscritti}/${g.posti}`)));
  const agg = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Aggiungi al gruppo');
  agg.addEventListener('click', async () => { if (!sel.value) { toast('Scegli un gruppo.'); return; } await fai(agg, () => api.admin.aggiungiAGruppo(id, sel.value), 'Aggiunta al gruppo.')(); });
  const schedaGruppi = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'GRUPPI'),
    h('div', { class: 'lista' }, ...(p.gruppi.length ? p.gruppi.map((g) => { const b = h('button', { class: 'link', type: 'button' }, 'Togli'); b.addEventListener('click', fai(b, () => api.admin.togliDaGruppo(id, g.id), 'Tolta dal gruppo.'));
      return h('div', { class: 'row' }, h('span', {}, `${GIORNI[g.giorno]} ${g.inizia} · ${FORMULE[g.formula]} ${LIVELLI[g.livello]} · ${SEDI[g.sede_id]}`), b); }) : [h('p', { class: 'allerta' }, 'Non è in nessun gruppo: nell\'app non vede allenamenti.')])), sel, agg);

  const zonaAbb = h('div', { class: 'azione' });
  const apriAbb = h('button', { class: 'link', type: 'button' }, 'Registra un abbonamento pagato in sede');
  apriAbb.addEventListener('click', () => {
    let metodo = 'bonifico';
    const prodotti = [...new Set(listino.map((l) => l.prodotto_id))].filter((x) => !x.startsWith('tessera'));
    const prod = h('select', {}, ...prodotti.map((x) => h('option', { value: x }, nomeProdotto(x))));
    const sede = h('select', {}, ...Object.entries(SEDI).map(([k, l]) => h('option', { value: k, selected: p.sede_id === k }, l)));
    const dal = h('input', { type: 'date', value: dataISO(new Date()) }), al = h('input', { type: 'date', value: dataISO(new Date()) < '2027-01-23' ? '2027-01-22' : '2027-05-17' });
    const prezzo = h('input', { type: 'number', inputmode: 'decimal', min: '0', step: '0.5' });
    const listinoOra = () => { const l = listino.find((x) => x.prodotto_id === prod.value && x.sede_id === sede.value); prezzo.value = l ? String(Number(l.prezzo)) : ''; };
    const fineGiusta = () => { const v = prod.value; al.value = v.startsWith('pak11') ? '2027-08-31' : v.endsWith('-stagione') ? '2027-05-17' : dal.value < '2027-01-23' ? '2027-01-22' : '2027-05-17'; };
    prod.addEventListener('change', () => { listinoOra(); fineGiusta(); }); sede.addEventListener('change', listinoOra); dal.addEventListener('change', fineGiusta); listinoOra(); fineGiusta();
    const ok = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Registra abbonamento');
    ok.addEventListener('click', async () => { const v = Number(String(prezzo.value).replace(',', '.'));
      if (prezzo.value === '' || !(v >= 0) || !dal.value || !al.value) { toast('Controlla importo e date.'); return; }
      await fai(ok, () => api.admin.nuovoAbbonamento(id, { prodotto: prod.value, sede: sede.value, dal: dal.value, al: al.value, prezzo: v, metodo }), 'Abbonamento registrato.')(); });
    zonaAbb.replaceChildren(campo('Corso', prod), campo('Sede', sede), campo('Dal', dal), campo('Al', al), campo('Importo pagato (€): parte dal listino, correggilo se serve', prezzo),
      scelta(METODI_SEDE, metodo, (k) => { metodo = k; }, 'Come ha pagato'), ok, h('button', { class: 'link', type: 'button', onclick: () => zonaAbb.replaceChildren(apriAbb) }, 'Annulla'));
  });
  zonaAbb.append(apriAbb);
  const schedaAbb = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'ABBONAMENTI'),
    h('div', { class: 'lista' }, ...(p.abbonamenti.length ? p.abbonamenti.map((x) => h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, nomeProdotto(x.prodotto_id)), h('b', {}, x.prezzo != null ? euro(x.prezzo) : '')),
      h('p', { class: 'muted' }, `${SEDI[x.sede_id] || ''} · dal ${data(x.dal)} al ${data(x.al)}${x.sospeso ? ' · sospeso' : ''}`), x.da_verificare ? h('p', { class: 'allerta' }, `Da verificare: ${x.da_verificare}`) : null))
      : [h('p', { class: 'allerta' }, 'Nessun abbonamento: non può prenotare recuperi.')])), zonaAbb);

  const schedaCert = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'CERTIFICATI'),
    h('div', { class: 'lista' }, ...(p.certificati.length ? p.certificati.map((x) => h('div', { class: 'row' },
      h('span', {}, `${x.tipo === 'agonistico' ? 'Agonistico' : 'Non agonistico'} · ${x.scade_il ? `scade il ${data(x.scade_il)}` : x.rifiutato ? 'rifiutato' : 'in verifica'}`),
      h('span', { class: 'muted' }, x.ha_file ? 'con file' : 'da APPpalestre'))) : [h('p', { class: 'allerta' }, 'Nessun certificato in archivio.')])));
  const schedaPakAdmin = paks.length ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PAK 11'), ...paks.map((k) => {
    const usati = h('input', { type: 'number', inputmode: 'numeric', min: '0', max: String(k.totali), step: '1', value: k.usati_prima != null ? String(k.usati_prima) : '' });
    const al = h('input', { type: 'date', value: k.contati_al || dataISO(new Date()), max: dataISO(new Date()) });
    const salvaU = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Salva gli ingressi usati');
    salvaU.addEventListener('click', async () => { const n = Number(usati.value); if (usati.value === '' || !Number.isInteger(n) || n < 0 || n > k.totali) { toast(`Scrivi un numero da 0 a ${k.totali}.`); return; }
      await fai(salvaU, () => api.admin.pakUsati(k.abbonamento_id, n, al.value), 'Ingressi aggiornati.')(); });
    const gr = h('select', { 'aria-label': 'Gruppo della lezione' }, h('option', { value: '' }, 'Scegli il gruppo'), ...gruppi.map((g) => h('option', { value: g.id }, `${GIORNI[g.giorno]} ${String(g.inizia).slice(0, 5)} · ${FORMULE[g.formula]} ${LIVELLI[g.livello]} · ${SEDI[g.sede_id]}`)));
    const quando = h('select', { 'aria-label': 'Giorno della lezione', disabled: true }, h('option', { value: '' }, 'Prima scegli il gruppo'));
    gr.addEventListener('change', async () => { quando.disabled = true; if (!gr.value) { quando.replaceChildren(h('option', { value: '' }, 'Prima scegli il gruppo')); return; }
      quando.replaceChildren(h('option', { value: '' }, 'Carico…'));
      try { const d = await api.admin.prossimeLezioni(gr.value); quando.replaceChildren(...(d.length ? d.map((y) => h('option', { value: y.giorno }, `${giornoLungo(y.giorno)} · ${y.liberi > 0 ? `${y.liberi} ${y.liberi === 1 ? 'posto libero' : 'posti liberi'}` : 'gruppo pieno'}`)) : [h('option', { value: '' }, 'Nessuna lezione in calendario')])); quando.disabled = !d.length; } catch (e) { errore(e); } });
    const pren = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Prenota la lezione');
    pren.addEventListener('click', async () => { if (!gr.value || !quando.value) { toast('Scegli gruppo e giorno.'); return; } await fai(pren, () => api.admin.prenotaPakPer(id, gr.value, quando.value), 'Lezione prenotata.')(); });
    return h('div', { class: 'azione' },
      h('div', { class: 'row' }, h('b', {}, k.scaduto ? 'Scaduto' : `${k.rimasti} ${k.rimasti === 1 ? 'ingresso rimasto' : 'ingressi rimasti'} su ${k.totali}`), h('span', { class: 'muted' }, `fino al ${data(k.al)}`)),
      h('p', { class: 'muted' }, `Usati ${k.usati}${k.prenotati ? ` · prenotati ${k.prenotati}` : ''}. L'ingresso si scala solo quando risulta presente.`),
      k.usati_prima == null ? h('p', { class: 'allerta' }, 'Mancano gli ingressi già usati su APPpalestre: finché non li scrivi, l\'app parte da 11.') : null,
      campo('Ingressi già usati prima dell\'app', usati), campo('Contati fino al giorno', al), salvaU,
      k.prenotazioni.length ? h('div', { class: 'lista' }, ...k.prenotazioni.map((x) => { const t = h('button', { class: 'link', type: 'button' }, 'Togli');
        t.addEventListener('click', fai(t, () => api.admin.togliPakPer(id, x.gruppo_id, x.giorno), 'Prenotazione tolta.'));
        return h('div', { class: 'row' }, h('span', {}, `${giornoLungo(x.giorno)} ${x.inizia}${x.stato === 'presente' ? ' · presente' : x.stato === 'assente' ? ' · assente' : ''}`), x.stato === 'prenotato' ? t : null); })) : null,
      k.scaduto ? null : h('p', { class: 'hand' }, 'PRENOTA A MANO'), k.scaduto ? null : gr, k.scaduto ? null : quando, k.scaduto ? null : pren);
  })) : null;
  const prop = h('button', { class: 'link', type: 'button' }, 'Prepara una proposta di corso (con il conto in proporzione)');
  prop.addEventListener('click', async () => { prop.disabled = true; try { await api.admin.apriProposta(id); await vistaAdmin('nuovi', adminHaScheda); } catch (e) { errore(e); prop.disabled = false; } });
  const schedaPal = nuova ? null : h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LEZIONI DA APPPALESTRE'), h('p', { class: 'muted' }, 'Carico…'));
  if (schedaPal) api.admin.saldiAppalestre(id).then((righe) => {
    if (!righe.length) { schedaPal.remove(); return; }
    schedaPal.replaceChildren(h('p', { class: 'hand' }, 'LEZIONI DA APPPALESTRE'), h('div', { class: 'lista' }, ...righe.map((x) => h('div', { class: 'riga' },
      h('b', { class: 'capo' }, x.abbonamento), h('p', { class: 'muted' }, `dal ${data(x.dal)} al ${data(x.al)}`),
      h('p', {}, x.illimitate ? 'Lezioni illimitate' : [x.totali != null ? `${x.usate} usate su ${x.totali}` : null, `${x.prenotate} prenotate`,
        x.restanti != null ? `${x.restanti} ${Number(x.restanti) === 1 ? 'lezione' : 'lezioni'} da recuperare` : null].filter(Boolean).join(' · '))))),
      h('p', { class: 'muted' }, `Dati di APPpalestre al ${data(righe[0].al_giorno)}. "Usate" comprende presenze e assenze non disdette.`));
  }).catch((e) => { console.error(e); schedaPal.remove(); });
  const guarda = h('button', { class: 'btn vuoto', type: 'button' }, 'Guarda la sua app');
  guarda.addEventListener('click', async () => { guarda.disabled = true; try { await apriAnteprima(id); } catch (e) { errore(e); guarda.disabled = false; } });
  box.replaceChildren(...[torna, h('h2', {}, `${p.cognome} ${p.nome}`), h('p', { class: 'muted' }, 'Vedi la sua app come la vede lui o lei, solo da guardare.'), guarda, dati, schedaGruppi, schedaPakAdmin, schedaAbb, schedaPal, prop, schedaCert, asiCard].filter(Boolean));
}

async function certificatiInAttesa() {
  let lista = [];
  try { lista = await api.admin.certificatiDaVerificare(); } catch (e) { console.error(e); }
  return lista;
}

async function adminIscritti(box) {
  const [persone, attesa] = await Promise.all([api.admin.iscritti(), certificatiInAttesa()]);
  const torna = () => adminIscritti(box).catch(errore);
  const apriScheda = (id) => adminScheda(box, id, torna).catch(errore);
  if (schedaDaRiaprire) { const id = schedaDaRiaprire; schedaDaRiaprire = null; await adminScheda(box, id, torna); return; }
  let filtro = 'tutti', cerca = '';
  const lista = h('div', { class: 'lista' });
  const conta = h('p', { class: 'muted' });
  const senza = () => persone.filter((p) => !p.livello).length;
  const riga = (p) => {
    const targa = h('span', {}, targaLivello(p.livello));
    const sel = h('select', { 'aria-label': `Livello di ${p.nome} ${p.cognome}` }, h('option', { value: '' }, 'Senza livello'),
      ...Object.entries(LIVELLI).map(([k, l]) => h('option', { value: k, selected: p.livello === k }, l)));
    sel.addEventListener('change', async () => {
      const prima = p.livello; sel.disabled = true;
      try { await api.admin.assegnaLivello(p.id, sel.value || null); p.livello = sel.value || null; targa.replaceChildren(targaLivello(p.livello)); aggiornaConta(); toast(`${p.nome} ${p.cognome}: ${p.livello ? LIVELLI[p.livello] : 'senza livello'}.`); }
      catch (e) { errore(e); sel.value = prima || ''; }
      sel.disabled = false;
    });
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('span', { class: 'chi' }, h('b', {}, `${p.cognome} ${p.nome}`), targa), h('span', { class: 'muted' }, SEDI[p.sede_id] || '')), sel,
      h('button', { class: 'link', type: 'button', onclick: () => apriScheda(p.id) }, 'Apri la scheda'));
  };
  const aggiornaConta = () => { conta.textContent = senza() ? `${senza()} su ${persone.length} ${senza() === 1 ? 'è' : 'sono'} ancora senza livello.` : `Tutti i ${persone.length} iscritti hanno un livello.`; };
  const dipingi = () => {
    const q = cerca.trim().toLowerCase();
    const scelte = persone.filter((p) => (filtro === 'tutti' || !p.livello) && (!q || `${p.cognome} ${p.nome}`.toLowerCase().includes(q) || `${p.nome} ${p.cognome}`.toLowerCase().includes(q)));
    const mostrate = scelte.slice(0, 60);
    lista.replaceChildren(...(mostrate.length ? mostrate.map(riga) : [h('p', { class: 'muted' }, q ? 'Nessuno con questo nome.' : 'Nessuno senza livello.')]),
      ...(scelte.length > mostrate.length ? [h('p', { class: 'muted' }, `Ne vedi 60 su ${scelte.length}: cerca per nome per trovare gli altri.`)] : []));
  };
  aggiornaConta(); dipingi();
  const rigaCert = (x) => {
    const zona = h('div', { class: 'azione' });
    const base = () => {
      const vedi = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Vedi il certificato');
      vedi.addEventListener('click', async () => { vedi.disabled = true;
        try { const url = await api.admin.apriCertificato(x.id); if (!url) { toast('Demo: qui si apre il file del certificato.'); vedi.disabled = false; return; }
          vedi.replaceWith(h('a', { class: 'link', href: url, target: '_blank', rel: 'noopener' }, 'Apri il file (link valido 2 minuti)')); } catch (e) { errore(e); vedi.disabled = false; } });
      const scade = h('input', { type: 'date', value: x.scade_dichiarata || '' });
      const tipo = h('select', {}, h('option', { value: 'non_agonistico', selected: x.tipo !== 'agonistico' }, 'Non agonistico'), h('option', { value: 'agonistico', selected: x.tipo === 'agonistico' }, 'Agonistico'));
      const va = h('button', { class: 'btn', type: 'button' }, 'Controllato, è a posto');
      va.addEventListener('click', async () => { if (!scade.value) { toast('Scrivi la scadenza che leggi sul certificato.'); return; } va.disabled = true;
        try { await api.admin.verificaCertificato(x.id, scade.value, tipo.value); toast(`${x.cognome} ${x.nome}: certificato confermato.`); await adminIscritti(box); } catch (e) { errore(e); va.disabled = false; } });
      const no = h('button', { class: 'link', type: 'button', onclick: () => {
        const nota = h('input', { type: 'text', maxlength: 160, placeholder: 'Es. foto sfocata, manca la data' });
        const manda = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Chiedi di rifarlo');
        manda.addEventListener('click', async () => { if (!nota.value.trim()) { toast('Scrivi cosa non va.'); return; } manda.disabled = true;
          try { await api.admin.rifiutaCertificato(x.id, nota.value.trim()); toast('Rimandato all\'iscritto.'); await adminIscritti(box); } catch (e) { errore(e); manda.disabled = false; } });
        zona.replaceChildren(campo('Cosa non va (lo legge l\'iscritto)', nota), manda, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
      } }, 'Non va bene');
      return [vedi, campo('Scadenza letta sul certificato', scade), campo('Tipo', tipo), va, no];
    };
    zona.append(...base());
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, `${x.cognome} ${x.nome}`), h('span', { class: 'muted' }, dataOra(x.caricato_il))), zona);
  };
  const zonaPak = h('div', { class: 'azione' });
  const apriPak = h('button', { class: 'link', type: 'button' }, 'Vedi tutti i Pak 11');
  apriPak.addEventListener('click', async () => { apriPak.disabled = true;
    try { const r = await api.admin.pakRiepilogo(); const manca = r.filter((x) => x.da_caricare).length, senzaLiv = r.filter((x) => !x.livello).length;
      zonaPak.replaceChildren(...[h('p', { class: 'muted' }, `${r.length} Pak 11 in corso, da chi ha meno ingressi.`),
        manca ? h('p', { class: 'allerta' }, `${manca} senza gli ingressi già usati su APPpalestre: per loro l'app parte da 11.`) : null,
        senzaLiv ? h('p', { class: 'allerta' }, `${senzaLiv} senza livello: finché non lo assegni non possono prenotare dall'app.`) : null,
        h('div', { class: 'lista' }, ...r.map((x) => h('div', { class: 'riga' }, h('div', { class: 'row' }, nomeConLivello(`${x.cognome} ${x.nome}`, x.livello), h('b', {}, `${x.rimasti} su ${x.totali}`)),
          h('p', { class: x.da_caricare ? 'allerta' : 'muted' }, [`fino al ${data(x.al)}`, SEDI[x.sede_id], x.prenotati ? `${x.prenotati} prenotati` : null, x.da_caricare ? 'ingressi usati da scrivere' : null, x.in_gruppo ? 'è in un gruppo fisso' : null].filter(Boolean).join(' · ')),
          h('button', { class: 'link', type: 'button', onclick: () => apriScheda(x.iscritto_id) }, 'Apri la scheda'))))].filter(Boolean));
    } catch (e) { errore(e); apriPak.disabled = false; } });
  zonaPak.append(apriPak);
  const schedaPakTutti = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PAK 11'), h('p', { class: 'muted' }, 'Ingressi rimasti, scadenze e prenotazioni a mano.'), zonaPak);
  const zonaTaglie = h('div', { class: 'azione' });
  const apriTaglie = h('button', { class: 'link', type: 'button' }, 'Vedi taglie e Club Series');
  apriTaglie.addEventListener('click', async () => { apriTaglie.disabled = true;
    try { const r = await api.admin.taglieEClub(); const conta = (f) => r.filter(f).length; const club = r.filter((x) => x.club_series === true);
      const csv = h('button', { class: 'link', type: 'button', onclick: () => { const q = (v) => `"${String(v ?? '').replace(/"/g, '""')}"`;
        const testo = [['Cognome', 'Nome', 'Sede', 'Livello', 'Canotta', 'Pantaloncino', 'Vuole giocare le Club Series'].map(q).join(';'), ...r.map((x) => [x.cognome, x.nome, SEDI[x.sede_id] || '', LIVELLI[x.livello] || '', x.taglia || '', x.pantaloncino || '', x.club_series === true ? 'Sì' : x.club_series === false ? 'No' : ''].map(q).join(';'))].join('\r\n');
        const a = h('a', { href: URL.createObjectURL(new Blob(['﻿' + testo], { type: 'text/csv;charset=utf-8' })), download: 'taglie-club-series.csv' }); document.body.append(a); a.click(); a.remove(); } }, 'Scarica l\'elenco (Excel)');
      zonaTaglie.replaceChildren(h('p', { class: 'etichetta' }, 'Canotte'), h('div', { class: 'targhe' }, ...TAGLIE.map((t) => h('span', { class: conta((x) => x.taglia === t) ? 'targa mini' : 'targa mini vuota' }, `${t}: ${conta((x) => x.taglia === t)}`))),
        h('p', { class: 'etichetta' }, 'Pantaloncini'), h('div', { class: 'targhe' }, ...TAGLIE.map((t) => h('span', { class: conta((x) => x.pantaloncino === t) ? 'targa mini' : 'targa mini vuota' }, `${t}: ${conta((x) => x.pantaloncino === t)}`))),
        h('p', { class: 'muted' }, `Canotta non indicata da ${conta((x) => !x.taglia)} su ${r.length}, pantaloncino da ${conta((x) => !x.pantaloncino)}.`),
        h('p', {}, h('b', {}, `Vogliono giocare le Club Series: ${club.length}`), ` · ${conta((x) => x.club_series === false)} no · ${conta((x) => x.club_series == null)} non hanno risposto`),
        club.length ? h('p', { class: 'muted' }, club.map((x) => `${x.cognome} ${x.nome}`).join(', ')) : '', csv);
    } catch (e) { errore(e); apriTaglie.disabled = false; } });
  zonaTaglie.append(apriTaglie);
  const schedaTaglie = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'TAGLIE E CLUB SERIES'), h('p', { class: 'muted' }, 'Le indicano gli iscritti dal loro profilo.'), zonaTaglie);
  box.replaceChildren(...[schedaSenzaLivello(), schedaCertificatiDaSollecitare(), attesa.length ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'CERTIFICATI DA CONTROLLARE'), h('p', { class: 'muted' }, 'Valgono già con la data scritta dall\'iscritto: controllali quando puoi. Se la data è sbagliata la correggi, se il certificato non va bene lo rimandi. Ogni apertura di un certificato viene registrata.'), h('div', { class: 'lista' }, ...attesa.map(rigaCert))) : null,
    h('button', { class: 'btn vuoto', type: 'button', onclick: () => apriScheda(null) }, 'Aggiungi una persona'), schedaExportClienti(), schedaPakTutti, schedaTaglie,
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'ISCRITTI E LIVELLI'), conta,
    scelta({ tutti: 'Tutti', senza: 'Senza livello' }, filtro, (k) => { filtro = k; dipingi(); }, 'Quali vedere'),
    h('input', { type: 'search', placeholder: 'Cerca per nome', 'aria-label': 'Cerca per nome', oninput: (e) => { cerca = e.target.value; dipingi(); } }), lista)].filter(Boolean));
}

/* ---------------- lezioni e presenze (allenatori e responsabile) ---------------- */
const giornoLungo = (iso) => new Date(iso + 'T12:00:00').toLocaleDateString('it-IT', { weekday: 'long', day: 'numeric', month: 'long' });
const sposta = (iso, n) => { const d = new Date(iso + 'T12:00:00'); d.setDate(d.getDate() + n); return dataISO(d); };

let lezioniDaResponsabile = false, lezioniApriScheda = null;
function azioniLezione(g, giorno, dopo) {
  const zona = h('div', { class: 'azione' });
  const fai = (b, azione, messaggio) => async () => { b.disabled = true; try { await azione(); toast(messaggio); await dopo(); } catch (e) { errore(e); b.disabled = false; } };
  const base = () => {
    const pezzi = [];
    const s = g.sostituzione;
    if (g.sostituto) pezzi.push(h('p', { class: 'ok' }, `Questa lezione la tiene ${g.sostituto}${g.coach && g.coach !== g.sostituto ? ` (al posto di ${g.coach})` : ''}.`));
    else if (s && s.stato === 'richiesta') pezzi.push(h('p', { class: 'allerta' }, `Sostituzione chiesta da ${s.chiesta_da}: nessuno ha ancora accettato.`));
    if (s && s.mia && !g.iniziata) { const b = h('button', { class: 'link', type: 'button' }, 'Ritira la richiesta di sostituzione'); b.addEventListener('click', fai(b, () => api.ritiraSostituzione(s.id), 'Richiesta ritirata.')); pezzi.push(b); }
    if (!s && !g.sostituto && g.titolare && !g.iniziata) { const b = h('button', { class: 'link', type: 'button' }, 'Chiedi una sostituzione'); b.addEventListener('click', fai(b, () => api.chiediSostituzione(g.gruppo_id, giorno), 'Richiesta inviata ai colleghi.')); pezzi.push(b); }
    if (g.mio && !g.salvate_il) pezzi.push(h('button', { class: 'link', type: 'button', onclick: () => {
      const motivo = h('input', { type: 'text', maxlength: 80, placeholder: 'Es. pioggia' });
      const si = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Conferma annullamento');
      si.addEventListener('click', async () => { if (!motivo.value.trim()) { toast('Scrivi il motivo.'); return; } await fai(si, () => api.annullaLezione(g.gruppo_id, giorno, motivo.value.trim()), `${nomeGruppo(g)}: lezione annullata. Tutti hanno un recupero.`)(); });
      zona.replaceChildren(h('p', { class: 'muted' }, 'Tutti gli iscritti del gruppo ricevono un recupero. La lezione non entra nei compensi.'), campo('Motivo', motivo), si,
        h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
    } }, 'Annulla la lezione (pioggia o altro)'));
    if (lezioniDaResponsabile) pezzi.push(h('button', { class: 'link', type: 'button', onclick: () => { const box = zona.closest('.pagina'); const prima = [...box.childNodes]; schedaCompleta(box, g.gruppo_id, giorno, async () => box.replaceChildren(...prima)).catch(errore); } }, 'Vedi tutto'));
    if (lezioniDaResponsabile || (g.mio && !g.salvate_il)) pezzi.push(h('button', { class: 'link', type: 'button', onclick: async () => {
      const resp = lezioniDaResponsabile;
      zona.replaceChildren(h('p', { class: 'muted' }, 'Carico gli allenatori…'));
      let tutti = [];
      try { tutti = await api.allenatoriPerLezione(); } catch (e) { errore(e); zona.replaceChildren(...base()); return; }
      const ora = g.sostituto || g.coach;
      const sel = h('select', { 'aria-label': 'Nuovo allenatore' }, h('option', { value: '' }, 'Scegli l\'allenatore'),
        ...tutti.map((c) => h('option', { value: c.id }, c.nome + (c.nome === ora ? ' (adesso)' : ''))));
      const quando = (v, testo, sel0) => { const r = h('input', { type: 'radio', name: 'quando-' + g.gruppo_id, value: v }); r.checked = !!sel0; return h('label', { class: 'scelta' }, r, ' ', testo); };
      const scelte = resp ? h('div', { class: 'scelte' }, quando('una', `Solo questa lezione (${giornoBreve(giorno)})`, true), quando('sempre', 'Da questa lezione in poi (cambia l\'allenatore del gruppo)'))
        : h('p', { class: 'hand piccolo' }, `SOLO LA LEZIONE DEL ${giornoBreve(giorno).toUpperCase()}`);
      const si = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Cambia allenatore');
      si.addEventListener('click', async () => {
        if (!sel.value) { toast('Scegli l\'allenatore.'); return; }
        const sempre = resp && scelte.querySelector('input:checked').value === 'sempre';
        const nome = (tutti.find((c) => c.id === sel.value) || {}).nome || '';
        await fai(si, () => api.cambiaAllenatore(g.gruppo_id, giorno, sel.value, sempre), sempre ? `${nomeGruppo(g)}: da ora l'allenatore è ${nome}.` : `${nomeGruppo(g)}: questa lezione la tiene ${nome}.`)();
      });
      const togli = g.sostituto ? h('button', { class: 'link', type: 'button' }, `Rimetti ${g.coach || 'l\'allenatore del gruppo'} per questa lezione`) : null;
      if (togli) togli.addEventListener('click', fai(togli, () => api.cambiaAllenatore(g.gruppo_id, giorno, null, false), `${nomeGruppo(g)}: torna l'allenatore del gruppo.`));
      zona.replaceChildren(h('p', { class: 'muted' }, `Adesso: ${ora || 'nessun allenatore'}. Il compenso della lezione va a chi la tiene.${resp ? ' Le lezioni già fatte restano a chi le ha tenute.' : ''} Chi entra e chi viene sostituito ricevono un avviso${resp ? '' : ', e anche il responsabile'}.`),
        campo('Nuovo allenatore', sel), scelte, si, togli, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
    } }, 'Cambia allenatore'));
    if (lezioniDaResponsabile && !g.iniziata) pezzi.push(h('button', { class: 'link', type: 'button', onclick: async () => {
      zona.replaceChildren(h('p', { class: 'muted' }, 'Carico chi ha recuperi…'));
      let chi = [];
      try { chi = await api.chiHaRecuperi(giorno); } catch (e) { errore(e); zona.replaceChildren(...base()); return; }
      const dentro = new Set(g.iscritti.map((p) => p.id));
      chi = chi.filter((x) => !dentro.has(x.id));
      const sel = h('select', { 'aria-label': 'Chi recupera' }, h('option', { value: '' }, chi.length ? 'Scegli la persona' : 'Nessuno ha recuperi da usare'),
        ...chi.map((x) => h('option', { value: x.id }, `${x.cognome} ${x.nome}${x.livello ? ` · ${LIVELLI[x.livello] || x.livello}` : ''} · ${x.quanti} ${Number(x.quanti) === 1 ? 'recupero' : 'recuperi'}`)));
      const si = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Metti il recupero');
      si.addEventListener('click', async () => { if (!sel.value) { toast('Scegli la persona.'); return; } await fai(si, () => api.recuperoAMano(sel.value, g.gruppo_id, giorno), `${nomeGruppo(g)}: recupero messo.`)(); });
      zona.replaceChildren(h('p', { class: 'muted' }, g.formula === 'my6' ? 'Nei My6 nessuno può prenotare un recupero da solo: lo metti tu, d\'accordo con chi partecipa.' : 'Il recupero usa uno dei recuperi della persona, anche se il gruppo è di un altro livello.'),
        campo('Chi recupera', sel), si, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
    } }, 'Aggiungi un recupero'));
    return pezzi;
  };
  zona.append(...base());
  return zona;
}

function schedaLezione(g, giorno, scrivibile, dopo) {
  if (g.stato === 'annullata') {
    const b = g.mio ? h('button', { class: 'link', type: 'button' }, 'Ripristina la lezione') : null;
    if (b) b.addEventListener('click', async () => { b.disabled = true; try { await api.ripristinaLezione(g.gruppo_id, giorno); toast(`${nomeGruppo(g)}: lezione ripristinata.`); await dopo(); } catch (e) { errore(e); b.disabled = false; } });
    return h('section', { class: 'card' }, h('div', { class: 'row' }, h('h2', {}, `${g.inizia} – ${g.finisce}`), h('b', {}, nomeGruppo(g))),
      h('p', { class: 'muted' }, [`${FORMULE[g.formula] || g.formula} ${LIVELLI[g.livello] || g.livello}`, g.campo, SEDI[g.sede_id]].filter(Boolean).join(' · ')),
      h('p', { class: 'allerta' }, `Annullata dalla scuola${g.motivo ? `: ${g.motivo}` : ''}. Gli iscritti hanno un recupero.`), b);
  }
  const stato = new Map(g.iscritti.map((p) => [p.id, p.presenza === 'assente' || p.presenza === 'annullato_da_iscritto' ? 'assente' : 'presente']));
  const conta = h('p', { class: 'hand' });
  const aggiorna = () => { const a = [...stato.values()].filter((x) => x === 'assente').length; conta.textContent = `${g.iscritti.length - a} PRESENTI · ${a} ASSENTI`; };
  const salvata = g.salvate_il ? h('p', { class: 'ok' }, `Presenze salvate il ${dataOra(g.salvate_il)}`) : null;
  const commentiP = g.iscritti.some((p) => p.prova) ? api.commentiProveLezione(g.gruppo_id, giorno).catch((e) => { console.error(e); return {}; }) : null;
  const feedbackProva = (p) => {
    const box = h('div', { class: 'feedback-prova' });
    const disegna = (c) => {
      const testo = h('textarea', { rows: 2, maxlength: 600, placeholder: 'Com\'è andata? Livello, punti forti, cosa migliorare…' });
      testo.value = (c && c.testo) || '';
      const salvaC = h('button', { class: 'btn vuoto piccolo', type: 'button' }, c ? 'Aggiorna il commento' : 'Salva il commento');
      salvaC.addEventListener('click', async () => { salvaC.disabled = true;
        try { await api.commentaProva(p.id, g.gruppo_id, giorno, testo.value); toast(testo.value.trim() ? 'Commento salvato: lo vede solo il responsabile.' : 'Commento tolto.'); disegna(testo.value.trim() ? { testo: testo.value.trim(), da: c && c.da, il: new Date().toISOString() } : null); }
        catch (e) { errore(e); salvaC.disabled = false; } });
      box.replaceChildren(h('p', { class: 'hand piccolo' }, 'FEEDBACK SULLA PROVA'), h('p', { class: 'muted' }, '🔒 Lo vede solo il responsabile: la persona non lo vede mai.'),
        c && c.da ? h('p', { class: 'muted' }, `Scritto da ${c.da}${c.il ? ` il ${dataOra(c.il)}` : ''}`) : null, testo, salvaC);
    };
    box.append(h('p', { class: 'muted' }, 'Carico il commento…'));
    if (commentiP) commentiP.then((m) => disegna(m[p.id] || null));
    return box;
  };
  const togliExtra = (p) => {
    if (!p.extra || !g.mio) return null;
    const t = h('button', { class: 'link', type: 'button' }, 'Togli (solo per oggi)');
    t.addEventListener('click', async () => { t.disabled = true;
      try { await api.togliPerUnGiorno(p.id, g.gruppo_id, giorno); toast(`${p.nome} ${p.cognome} tolto da questa lezione.`); await dopo(); } catch (e) { errore(e); t.disabled = false; } });
    return t;
  };
  const piu = g.mio ? (() => {
    const zona = h('div', { class: 'azione' });
    const apri = h('button', { class: 'btn vuoto piccolo', type: 'button' }, '+ Aggiungi una persona per questo giorno');
    apri.addEventListener('click', () => {
      const cerca = h('input', { type: 'search', placeholder: 'Scrivi nome o cognome', autocomplete: 'off' });
      const esiti = h('div', { class: 'lista' });
      let timer;
      cerca.addEventListener('input', () => { clearTimeout(timer); timer = setTimeout(async () => {
        const t = cerca.value.trim(); if (t.length < 2) { esiti.replaceChildren(); return; }
        let lista = []; try { lista = await api.cercaPerLezione(t); } catch (e) { errore(e); return; }
        const gia = new Set(g.iscritti.map((x) => x.id));
        esiti.replaceChildren(...(lista.filter((x) => !gia.has(x.id)).map((x) => {
          const b = h('button', { class: 'link', type: 'button' }, 'Aggiungi');
          b.addEventListener('click', async () => { b.disabled = true;
            try { await api.aggiungiPerUnGiorno(x.id, g.gruppo_id, giorno); toast(`${x.nome} ${x.cognome} aggiunto solo per ${giornoBreve(giorno)}.`); await dopo(); } catch (e) { errore(e); b.disabled = false; } });
          const inCoda = lezioniDaResponsabile ? h('button', { class: 'link', type: 'button' }, 'Metti in coda') : null;
          if (inCoda) inCoda.addEventListener('click', async () => { inCoda.disabled = true;
            try { await api.mettiInCodaPer(x.id, g.gruppo_id, giorno); toast(`${x.nome} ${x.cognome} è in coda: entra appena si libera un posto.`); await dopo(); } catch (e) { errore(e); inCoda.disabled = false; } });
          return h('div', { class: 'row' }, h('span', { class: 'chi' }, h('span', {}, `${x.cognome} ${x.nome}`), targaLivello(x.livello)), h('span', { class: 'row' }, b, inCoda));
        })), ...(lista.length ? [] : [h('p', { class: 'muted' }, 'Nessuno con questo nome.')]));
      }, 300); });
      const nuova = lezioniDaResponsabile ? (() => {
        const z = h('div', {});
        const mostra = h('button', { class: 'link', type: 'button' }, 'Non è ancora iscritto? Basta il nome');
        mostra.addEventListener('click', () => {
          const n = h('input', { type: 'text', placeholder: 'Nome', autocomplete: 'off' }), c = h('input', { type: 'text', placeholder: 'Cognome (se lo sai)', autocomplete: 'off' }), tel = h('input', { type: 'tel', placeholder: 'Cellulare (se ce l\'hai)', autocomplete: 'off' });
          const ok = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Aggiungi in prova');
          ok.addEventListener('click', async () => { ok.disabled = true;
            try { await api.aggiungiProvaPerUnGiorno(n.value.trim(), c.value.trim(), tel.value.trim(), g.gruppo_id, giorno); toast(`${n.value.trim()} ${c.value.trim()} aggiunto in prova solo per ${giornoBreve(giorno)}.`); await dopo(); }
            catch (e) { errore(e); ok.disabled = false; } });
          const coda = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Metti in coda');
          coda.addEventListener('click', async () => { coda.disabled = true;
            try { await api.mettiInCodaNuovo(n.value.trim(), c.value.trim(), tel.value.trim(), g.gruppo_id, giorno); toast(`${n.value.trim()} è in coda: entra in prova appena si libera un posto.`); await dopo(); }
            catch (e) { errore(e); coda.disabled = false; } });
          z.replaceChildren(h('p', { class: 'hand piccolo' }, 'PERSONA NON ANCORA ISCRITTA'), h('p', { class: 'muted' }, 'Basta il nome. "Aggiungi in prova" la mette subito nella lezione; "Metti in coda" la fa entrare appena si libera un posto. Fa la prova gratuita; se poi si iscrive, la trovi già tra gli iscritti.'),
            n, c, tel, h('div', { class: 'row' }, ok, coda));
          n.focus();
        });
        const ospite = h('button', { class: 'btn vuoto piccolo', type: 'button' }, '+ Ospite');
        ospite.addEventListener('click', async () => { ospite.disabled = true;
          try { await api.aggiungiProvaPerUnGiorno('Ospite', '', '', g.gruppo_id, giorno); toast('Ospite aggiunto. Se vuoi, scrivi il nome dalla sua scheda.'); await dopo(); } catch (e) { errore(e); ospite.disabled = false; } });
        const ospiteCoda = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Ospite in coda');
        ospiteCoda.addEventListener('click', async () => { ospiteCoda.disabled = true;
          try { await api.mettiInCodaNuovo('Ospite', '', '', g.gruppo_id, giorno); toast('Ospite in coda: entra appena si libera un posto.'); await dopo(); } catch (e) { errore(e); ospiteCoda.disabled = false; } });
        z.append(h('div', { class: 'row' }, ospite, ospiteCoda), mostra);
        return z;
      })() : null;
      zona.replaceChildren(h('p', { class: 'muted' }, 'Solo per questa lezione (es. per non essere dispari): non usa recuperi e non cambia il gruppo. Si può togliere fino all\'ultimo.'),
        lezioniDaResponsabile ? h('p', { class: 'muted' }, '"Metti in coda": entra da sola appena si libera un posto. Puoi mettere chi vuoi, anche di un altro livello.') : null,
        cerca, esiti, nuova, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(apri) }, 'Chiudi'));
      cerca.focus();
    });
    zona.append(apri);
    return zona;
  })() : null;
  const coda = g.in_coda ? (() => {
    const box = h('div', { class: 'coda-lezione' }, h('p', { class: 'muted' }, 'Carico la coda…'));
    const carica = async () => {
      let lista = []; try { lista = await api.codaLezione(g.gruppo_id, giorno); } catch (e) { console.error(e); }
      if (!lista.length) { box.replaceChildren(); return; }
      box.replaceChildren(h('p', { class: 'hand piccolo' }, `IN CODA (${lista.length})`),
        h('p', { class: 'muted' }, 'La lezione è piena. Quando si libera un posto entra da solo il primo della lista e riceve un avviso.'),
        h('div', { class: 'lista' }, ...lista.map((x, k) => {
          const az = [];
          if (lezioniDaResponsabile) {
            const pr = h('button', { class: 'link', type: 'button' }, x.priorita ? 'Togli priorità' : 'Dai priorità');
            pr.addEventListener('click', async () => { pr.disabled = true; try { await api.prioritaCoda(x.id, !x.priorita); toast(x.priorita ? 'Priorità tolta.' : `${x.nome} passa davanti in coda.`); await dopo(); } catch (e) { errore(e); pr.disabled = false; } });
            const en = h('button', { class: 'link', type: 'button' }, 'Fai entrare adesso');
            en.addEventListener('click', async () => { en.disabled = true; try { await api.faiEntrareDallaCoda(x.id); toast(`${x.nome} ${x.cognome} è dentro (usa un suo recupero).`); await dopo(); } catch (e) { errore(e); en.disabled = false; } });
            az.push(h('div', { class: 'row' }, pr, en));
          }
          return h('div', { class: 'riga' }, h('span', { class: 'chi' }, h('b', {}, `${k + 1}. ${x.cognome} ${x.nome}`), x.priorita ? h('span', { class: 'targa mini' }, '★ Priorità') : null, x.da_responsabile ? h('span', { class: 'targa mini vuota' }, 'Messo dal responsabile') : null, targaLivello(x.livello)), ...az);
        })));
    };
    carica();
    return box;
  })() : null;
  const avatari = {}, avvisiNomi = {};
  const righe = g.iscritti.map((p) => {
    const avvisi = [p.extra ? 'Solo per oggi' : null, p.prova ? 'Prova gratuita' : null, p.pak ? 'Pak 11' : null, p.recupero ? 'Recupero' : null, p.presenza === 'annullato_da_iscritto' ? 'Ha avvisato che non viene' : null,
      p.certificato === 'scaduto' ? 'Certificato scaduto' : p.certificato === 'mancante' ? 'Certificato mancante' : null].filter(Boolean);
    const linkScheda = lezioniApriScheda ? h('button', { class: 'link piccolo', type: 'button', onclick: () => lezioniApriScheda(p.id) }, 'Scheda ›') : null;
    const tel = scrivibile && p.cellulare ? h('a', { class: 'link tel', href: `tel:${String(p.cellulare).replace(/[^+\d]/g, '')}` }, '📞 ' + p.cellulare) : null;
    const av = avatar(p.nome, p.cognome, null, 40); if (p.id) avatari[p.id] = av;
    const nomeB = h('b', {}, `${p.cognome} ${p.nome}`), segni = h('span', { class: 'segni' }); if (p.id) avvisiNomi[p.id] = { nomeB, segni, cert: p.certificato };
    const nome = h('span', { class: 'chi chi-foto' }, av, h('span', { class: 'chi' }, nomeB, ...avvisi.map((a) => h('span', { class: 'targa mini vuota' }, a)), segni));
    const sotto = linkScheda || tel ? h('div', { class: 'link-riga mini-link' }, linkScheda, tel) : null;
    if (!scrivibile) return h('div', { class: 'riga' }, h('div', { class: 'row' }, nome, g.salvate_il && p.presenza ? h('span', { class: p.presenza === 'presente' ? 'ok' : 'allerta' }, p.presenza === 'presente' ? 'Presente' : 'Assente') : null), sotto, togliExtra(p));
    // Tutta la riga si tocca: il pallino diventa verde con ✓ quando la persona c'è.
    const cerchio = h('span', { class: 'pallino', 'aria-hidden': 'true' }), stato_t = h('span', { class: 'stato-presenza' });
    const b = h('button', { class: 'tocco', type: 'button' }, cerchio, nome, stato_t);
    const dip = () => { const c = stato.get(p.id) === 'presente'; b.classList.toggle('presente', c); cerchio.textContent = c ? '✓' : ''; stato_t.textContent = c ? 'C\'è' : 'Assente';
      b.setAttribute('aria-pressed', String(c)); b.setAttribute('aria-label', `${p.nome} ${p.cognome}: ${c ? 'presente' : 'assente'}. Tocca per cambiare`); };
    b.addEventListener('click', () => { stato.set(p.id, stato.get(p.id) === 'presente' ? 'assente' : 'presente'); dip(); aggiorna(); });
    dip();
    return h('div', { class: 'riga riga-presenza' }, b, sotto, p.prova && p.esperienza ? h('p', { class: 'muted' }, `Prima volta con noi · ${p.esperienza}`) : null,
      p.prova ? feedbackProva(p) : null, togliExtra(p));
  });
  riempiAvatarIscritti(avatari);
  segnaAvvisi(avvisiNomi);
  const salva = scrivibile && g.iscritti.length ? h('button', { class: 'btn', type: 'button', onclick: async () => {
    salva.disabled = true;
    const presenti = [...stato].filter(([, v]) => v === 'presente').map(([k]) => k), assenti = [...stato].filter(([, v]) => v === 'assente').map(([k]) => k);
    try { await api.salvaPresenze(g.gruppo_id, giorno, presenti, assenti); toast(`${nomeGruppo(g)}: presenze salvate.`); await dopo(); }
    catch (e) { errore(e); salva.disabled = false; }
  } }, g.salvate_il ? 'Aggiorna presenze' : 'Salva presenze') : null;
  aggiorna();
  return h('section', { class: 'card' },
    h('div', { class: 'row' }, h('h2', {}, `${g.inizia} – ${g.finisce}`), h('b', {}, nomeGruppo(g))),
    h('p', { class: 'muted' }, [g.campo, SEDI[g.sede_id], g.coach ? `con ${g.coach}` : 'senza allenatore'].filter(Boolean).join(' · ')),
    scrivibile ? conta : null, salvata,
    g.iscritti.length ? h('div', { class: 'lista' }, ...righe) : h('p', { class: 'muted' }, 'Nessun iscritto in questo gruppo.'), salva, coda, piu, azioniLezione(g, giorno, dopo));
}

// Scuola chiusa nei prossimi 14 giorni: un riquadro ben visibile in cima, per iscritti, allenatori e responsabile.
// Avviso in evidenza (es. "domani c'è la Serie A"): lo scrive il responsabile in Promo, si vede in cima a tutte le aree fino alla scadenza.
function schedaAvvisoEvidenza() {
  const box = h('div', {});
  api.avvisoEvidenza().then((a) => {
    if (!a || !a.titolo) return;
    if (a.fino_al && new Date(a.fino_al) < new Date()) return;
    box.replaceChildren(h('section', { class: 'card avviso-evidenza', role: 'status' }, h('p', { class: 'hand' }, `📣 ${a.titolo}`),
      ...String(a.testo || '').split(/\n+/).filter(Boolean).map((r) => h('p', {}, r))));
  }).catch((e) => console.error(e));
  return box;
}

function schedaChiusure() {
  const box = h('div', {});
  box.append(schedaAvvisoEvidenza());
  api.prossimeChiusure().then((lista) => {
    if (!lista || !lista.length) return;
    const periodi = [];
    for (const x of lista) { const u = periodi[periodi.length - 1]; if (u && sposta(u.al, 1) === x.giorno) { u.al = x.giorno; u.motivi.add(x.motivo); } else periodi.push({ dal: x.giorno, al: x.giorno, motivi: new Set([x.motivo]) }); }
    const oggi = dataISO(new Date());
    // si mostrano solo le chiusure che iniziano entro 14 giorni, ma fino all'ultimo giorno (prima la pausa di Natale sembrava finire il 25)
    const vicini = periodi.filter((p) => p.dal <= sposta(oggi, 14));
    if (!vicini.length) return;
    periodi.splice(0, periodi.length, ...vicini);
    const maiuscola = (s) => s.charAt(0).toUpperCase() + s.slice(1);
    const quando = (p) => p.dal === p.al ? maiuscola(giornoLungo(p.dal)) : sposta(p.dal, 1) === p.al ? `${maiuscola(giornoLungo(p.dal))} e ${giornoLungo(p.al)}` : `Da ${giornoLungo(p.dal)} a ${giornoLungo(p.al)}`;
    const perche = (p) => [...p.motivi].filter((m) => m && m !== 'Chiusura').join(', ');
    box.append(h('section', { class: 'card chiusa', role: 'status' },
      h('p', { class: 'hand' }, lista.some((x) => x.giorno === oggi) ? '🏖️ OGGI LA SCUOLA È CHIUSA' : '🏖️ SCUOLA CHIUSA'),
      ...periodi.map((p) => h('p', { class: 'grande' }, quando(p), perche(p) ? h('span', { class: 'motivo' }, ` · ${perche(p)}`) : null)),
      h('p', {}, periodi.length === 1 && periodi[0].dal === periodi[0].al ? 'Quel giorno non ci sono allenamenti.' : 'In quei giorni non ci sono allenamenti.')));
  }).catch((e) => console.error(e));
  return box;
}

// Presenze mancanti: un riquadro rosso in cima, con un pulsante per ogni lezione da segnare.
let lezioniGiornoDaAprire = null;
async function schedaPresenzeMancanti(box, apri) {
  let lista = [];
  try { lista = await api.lezioniDaSegnare(); } catch (e) { console.error(e); }
  if (!lista.length) { box.replaceChildren(); return; }
  const n = lista.length;
  box.replaceChildren(h('section', { class: 'card urgente', role: 'alert' },
    h('p', { class: 'hand' }, n === 1 ? '⚠️ MANCANO LE PRESENZE' : `⚠️ MANCANO LE PRESENZE DI ${n} LEZIONI`),
    h('p', {}, 'Segnale adesso: servono per i recuperi, i Pak 11 e i compensi. Tocca la lezione.'),
    h('div', { class: 'lista' }, ...lista.map((x) => h('button', { class: 'btn', type: 'button', onclick: () => apri(x.giorno) },
      `${giornoLungo(x.giorno)} · ${x.inizia} · ${nomeGruppo(x)}${x.sede_id === 'mantova' ? ' (Mantova)' : ''}`)))));
}

const filtriLezioni = { sede: '', coach: '' }, lezioniAperte = new Set(), lezioniChiuse = new Set();
async function vistaLezioni(box, { responsabile = false, ancheAllenatore = false, dopoAzione = null } = {}) {
  lezioniDaResponsabile = responsabile;
  lezioniApriScheda = responsabile ? (id) => { const torna = giorno; adminScheda(box, id, () => { lezioniGiornoDaAprire = torna; return vistaLezioni(box, { responsabile, ancheAllenatore, dopoAzione }).catch(errore); }).catch(errore); } : null;
  let giorno = lezioniGiornoDaAprire || dataISO(new Date()), tutti = responsabile && !ancheAllenatore;
  lezioniGiornoDaAprire = null;
  const corpo = h('div', { class: 'pagina' });
  const titolo = h('b', { class: 'giorno' });
  const torna = h('button', { class: 'link', type: 'button' }, 'Torna a oggi');
  const carica = async () => {
    titolo.textContent = giornoLungo(giorno);
    corpo.replaceChildren(h('p', { class: 'muted' }, 'Carico…'));
    try {
      const r = await api.lezioni(giorno, tutti);
      if (responsabile && !tutti) r.gruppi = r.gruppi.filter((g) => g.mio_gruppo);
      const passato = giorno <= r.oggi;
      const fatte = r.gruppi.filter((g) => g.salvate_il).length;
      const pezzi = [];
      torna.hidden = giorno === dataISO(new Date());
      if (r.chiusura) {   // giorno di chiusura: un solo riquadro grande, niente lezioni
        corpo.replaceChildren(h('section', { class: 'card chiusa', role: 'status' }, h('p', { class: 'hand' }, '🏖️ SCUOLA CHIUSA'),
          h('p', { class: 'grande' }, r.chiusura && r.chiusura !== 'Chiusura' ? r.chiusura : 'Oggi niente allenamenti'), h('p', {}, 'Nessuna lezione e niente presenze da segnare.')));
        return;
      }
      if (!r.in_calendario) pezzi.push(h('p', { class: 'muted' }, 'Giorno fuori dal calendario dei corsi.'));
      if (!r.gruppi.length) pezzi.push(h('p', { class: 'muted' }, tutti || responsabile ? 'Nessuna lezione in questo giorno.' : 'Non hai lezioni in questo giorno.'));
      else if (passato && !r.chiusura) pezzi.push(h('p', { class: fatte === r.gruppi.filter((g) => g.mio).length ? 'ok' : 'muted' }, `Presenze salvate in ${fatte} ${fatte === 1 ? 'lezione' : 'lezioni'} su ${r.gruppi.filter((g) => g.mio).length}.`));
      if (!passato && r.gruppi.length) pezzi.push(h('p', { class: 'muted' }, 'Lezioni future: le presenze si segnano dal giorno della lezione.'));
      const dopo = async () => { await carica(); if (dopoAzione) await dopoAzione(); };
      // filtri (quando si vedono tanti gruppi) e schede chiuse: si apre solo quella che serve
      const L = filtriLezioni, molti = r.gruppi.length > 1;
      const visibili = r.gruppi.filter((g) => (!L.sede || g.sede_id === L.sede) && (!L.coach || (g.sostituto || g.coach) === L.coach));
      const filtro = (chiave, etichetta, voci) => h('select', { 'aria-label': etichetta, onchange: (e) => { L[chiave] = e.target.value; carica(); } },
        h('option', { value: '' }, etichetta), ...voci.map((v) => h('option', { value: v, selected: L[chiave] === v }, SEDI[v] || v)));
      if (molti) pezzi.unshift(h('div', { class: 'filtri' }, filtro('sede', 'Tutte le sedi', [...new Set(r.gruppi.map((g) => g.sede_id))]),
        filtro('coach', 'Tutti gli allenatori', [...new Set(r.gruppi.map((g) => g.sostituto || g.coach).filter(Boolean))].sort())));
      const chiusa = (g) => {
        const chiave = giorno + g.gruppo_id, scr = g.mio && passato && !r.chiusura;
        const daSegnare = scr && !g.salvate_il && g.stato !== 'annullata';
        if (!lezioniAperte.has(chiave) && !lezioniChiuse.has(chiave) && (!molti || daSegnare && !tutti)) lezioniAperte.add(chiave);
        const aperta = lezioniAperte.has(chiave);
        const dentro = h('div', {}); if (aperta) dentro.append(schedaLezione(g, giorno, scr, dopo));
        const stato = g.stato === 'annullata' ? h('span', { class: 'meta allerta' }, 'annullata') : g.salvate_il ? h('span', { class: 'meta ok' }, '✓ presenze') : daSegnare ? h('span', { class: 'meta allerta' }, 'da segnare') : null;
        const testa = h('button', { type: 'button', class: 'riga-corta', 'aria-expanded': String(aperta) },
          h('span', { class: 'chi' }, h('b', {}, g.inizia), ` ${nomeGruppo(g)}${tutti || responsabile ? ` · ${g.sostituto || g.coach || 'senza allenatore'}` : ''}${r.gruppi.some((x) => x.sede_id !== g.sede_id) ? ` · ${SEDI[g.sede_id]}` : ''}`),
          stato, h('span', { class: 'meta' }, `${(g.iscritti || []).length}/${g.posti}`), h('span', { class: 'piega-freccia', 'aria-hidden': 'true' }, '›'));
        testa.addEventListener('click', () => {
          if (lezioniAperte.has(chiave)) { lezioniAperte.delete(chiave); lezioniChiuse.add(chiave); dentro.replaceChildren(); }
          else { lezioniAperte.add(chiave); lezioniChiuse.delete(chiave); dentro.replaceChildren(schedaLezione(g, giorno, scr, dopo)); }
          testa.setAttribute('aria-expanded', String(lezioniAperte.has(chiave)));
        });
        return h('section', { class: 'card lezione-corta' }, testa, dentro);
      };
      if (molti && visibili.length < r.gruppi.length) pezzi.push(h('p', { class: 'muted' }, `${visibili.length} lezioni su ${r.gruppi.length} con questi filtri.`));
      corpo.replaceChildren(...pezzi, ...(molti ? visibili.map(chiusa) : visibili.map((g) => schedaLezione(g, giorno, g.mio && passato && !r.chiusura, dopo))));
    } catch (e) { errore(e); corpo.replaceChildren(h('p', { class: 'muted' }, 'Lezioni non caricate. Riprova tra poco.')); }
  };
  const vai = (n) => () => { giorno = n === 0 ? dataISO(new Date()) : sposta(giorno, n); carica(); };
  torna.hidden = giorno === dataISO(new Date());
  torna.addEventListener('click', vai(0));
  box.replaceChildren(...[
    h('div', { class: 'giorni' }, h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Giorno prima', onclick: vai(-1) }, '‹'), titolo,
      h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Giorno dopo', onclick: vai(1) }, '›')),
    torna,
    responsabile && !ancheAllenatore ? null : scelta({ miei: 'I miei gruppi', tutti: 'Tutti i gruppi' }, 'miei', (k) => { tutti = k === 'tutti'; carica(); }, 'Quali gruppi vedere'),
    corpo].filter(Boolean));
  await carica();
}

const meseISO = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-01`;
const meseLungo = (iso) => new Date(iso + 'T12:00:00').toLocaleDateString('it-IT', { month: 'long', year: 'numeric' });
const spostaMese = (iso, n) => { const d = new Date(iso + 'T12:00:00'); d.setMonth(d.getMonth() + n); return meseISO(d); };

async function schedaSostituzioni(box, dopo) {
  let lista = [];
  try { lista = await api.sostituzioni(); } catch (e) { console.error(e); }
  if (!lista.length) { box.replaceChildren(); return; }
  const fai = (b, azione, messaggio) => async () => { b.disabled = true; try { await azione(); toast(messaggio); await schedaSostituzioni(box, dopo); if (dopo) await dopo(); } catch (e) { errore(e); b.disabled = false; } };
  box.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'SOSTITUZIONI'), h('div', { class: 'lista' }, ...lista.map((s) => {
    const zona = h('div', { class: 'azione' });
    if (s.stato === 'accettata') zona.append(h('p', { class: 'ok' }, s.accettata_da_me ? 'La tieni tu.' : `La tiene ${s.accettata_da}.`));
    else if (s.mia) zona.append(h('p', { class: s.urgente ? 'allerta' : 'muted' }, s.urgente ? 'Mancano meno di 24 ore e nessuno ha accettato.' : 'In attesa che un collega accetti.'));
    else { const b = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Accetto, la tengo io'); b.addEventListener('click', fai(b, () => api.accettaSostituzione(s.id), 'Sostituzione accettata. Il responsabile è stato avvisato.')); zona.append(b); }
    if (s.mia) { const b = h('button', { class: 'link', type: 'button' }, 'Ritira la richiesta'); b.addEventListener('click', fai(b, () => api.ritiraSostituzione(s.id), 'Richiesta ritirata.')); zona.append(b); }
    return h('div', { class: 'riga' }, h('b', { class: 'capo' }, `${giornoLungo(s.giorno)} · ${s.inizia} – ${s.finisce}`),
      h('p', { class: 'muted' }, [`${FORMULE[s.formula] || s.formula} ${LIVELLI[s.livello] || s.livello}`, s.campo, SEDI[s.sede_id], `chiesta da ${s.chiesta_da}`].filter(Boolean).join(' · ')), zona);
  }))));
}

async function schedaMieiCompensi(box) {
  let mese = meseISO(new Date());
  const corpo = h('div', { class: 'lista' }); const titolo = h('b', { class: 'giorno' }); const conta = h('div', {}); const extra = h('div', {});
  const carica = async () => {
    titolo.textContent = meseLungo(mese);
    try {
      const [cc, cnt] = await Promise.all([api.compensi(mese), api.contatori(mese).catch(() => [])]);
      const c = cc[0], k = cnt[0];
      conta.replaceChildren(...(k ? [h('table', { class: 'contatori' },
        h('tr', {}, h('th', {}, ''), h('th', {}, 'Mese'), h('th', {}, 'Stagione')),
        ...[['Lezioni', 'lezioni'], ['di cui sostituzioni', 'sostituzioni'], ['Delegato FIPAV', 'deleghe'], ['Eventi e tornei', 'eventi'], ['Altri extra', 'extra']]
          .map(([l, x]) => h('tr', {}, h('td', {}, l), h('td', {}, String(k.mese[x] || 0)), h('td', {}, String(k.stagione[x] || 0)))))] : []));
      if (!c) { corpo.replaceChildren(h('p', { class: 'muted' }, 'Nessun dato.')); return; }
      const totale = Number(c.importo_lezioni) + Number(c.importo_voci);
      corpo.replaceChildren(...[
        h('div', { class: 'row' }, h('span', { class: 'muted' }, `${c.lezioni} ${Number(c.lezioni) === 1 ? 'lezione' : 'lezioni'}${c.compenso_ora != null ? ` × ${euro(c.compenso_ora)}` : ''}`), h('b', {}, euro(c.importo_lezioni))),
        ...c.voci.map((v) => h('div', { class: 'row' }, h('span', { class: 'muted' }, v.descrizione), h('b', {}, euro(v.importo)))),
        Number(c.senza_compenso) ? h('p', { class: 'allerta' }, 'Il compenso a lezione non è ancora stato impostato: chiedi al responsabile.') : null,
        h('div', { class: 'row' }, h('b', {}, 'Totale del mese'), h('b', {}, euro(totale))),
        h('p', { class: 'muted' }, 'Conta le lezioni con le presenze salvate. Quelle annullate non entrano.')].filter(Boolean));
    } catch (e) { errore(e); corpo.replaceChildren(h('p', { class: 'muted' }, 'Compensi non caricati.')); }
  };
  const caricaExtra = async () => {
    let lista = []; try { lista = await api.extraElenco(); } catch (e) { console.error(e); }
    const giorno = h('input', { type: 'date', value: dataISO(new Date()) });
    const tipo = h('select', {}, ...Object.entries(TIPI_EXTRA).map(([k, l]) => h('option', { value: k }, l)));
    const descr = h('input', { type: 'text', maxlength: 200, placeholder: 'Es. delegato al torneo FIPAV di Carpi' });
    const invia = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Manda a Davis');
    invia.addEventListener('click', async () => {
      if (!giorno.value || !descr.value.trim()) { toast('Scrivi il giorno e cosa hai fatto.'); return; }
      invia.disabled = true;
      try { await api.segnaExtra(giorno.value, tipo.value, descr.value.trim()); toast('Mandato: Davis decide quanto pagarlo.'); await Promise.all([caricaExtra(), carica()]); } catch (e) { errore(e); invia.disabled = false; } });
    const STATI = { in_attesa: 'In attesa di Davis', approvato: 'Approvato', non_pagato: 'Non pagato' };
    extra.replaceChildren(h('p', { class: 'hand piccolo' }, 'SEGNA UN EXTRA'),
      h('p', { class: 'muted' }, 'Hai fatto il delegato FIPAV, un evento o una lezione in più? Scrivilo qui: Davis decide quanto pagarlo e poi entra nei compensi.'),
      h('div', { class: 'date-tornei' }, campo('Giorno', giorno), campo('Tipo', tipo)), campo('Cosa hai fatto', descr), invia,
      lista.length ? h('div', { class: 'lista' }, ...lista.map((e) => {
        const t = e.stato === 'in_attesa' ? h('button', { class: 'link', type: 'button' }, 'Togli') : null;
        if (t) t.addEventListener('click', async () => { t.disabled = true; try { await api.togliExtra(e.id); toast('Tolto.'); await caricaExtra(); } catch (er) { errore(er); t.disabled = false; } });
        return h('div', { class: 'riga' }, h('b', { class: 'capo' }, `${giornoBreve(e.giorno)} · ${e.tipo_nome || TIPI_EXTRA[e.tipo]}`),
          h('p', { class: 'muted' }, e.descrizione),
          h('p', { class: e.stato === 'approvato' ? 'ok' : e.stato === 'non_pagato' ? 'allerta' : 'muted' }, e.stato === 'approvato' ? `${STATI[e.stato]} · ${euro(e.importo)}` : STATI[e.stato]), t); })) : null);
  };
  box.replaceChildren(piega({ titolo: 'I MIEI COMPENSI E GLI EXTRA', chiave: 'compensi-coach' },
    h('div', { class: 'giorni' }, h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Mese prima', onclick: () => { mese = spostaMese(mese, -1); carica(); } }, '‹'), titolo,
      h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Mese dopo', onclick: () => { mese = spostaMese(mese, 1); carica(); } }, '›')), conta, corpo, extra));
  await Promise.all([carica(), caricaExtra()]);
}

async function vistaCoach(nome, haScheda, daResponsabile = false) {
  loggato = true;
  const box = h('div', { class: 'pagina' }), sost = h('div', { class: 'pagina' }), comp = h('div', { class: 'pagina' }), manca = h('div', { class: 'pagina' });
  mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, nome ? `Ciao ${nome}` : 'Area allenatori'), h('p', { class: 'sub' }, 'Le tue lezioni e le presenze')),
    avviso(), daResponsabile ? h('button', { class: 'link indietro', type: 'button', onclick: () => vistaAdmin('oggi', haScheda).catch(errore) }, '‹ Torna all’area responsabile') : null,
    daResponsabile && !nome ? h('p', { class: 'muted' }, 'Stai guardando l’area degli allenatori da responsabile: vedi le lezioni di tutti i gruppi. Gli allenatori vedono solo le loro.') : null, h('div', { class: 'colonne-pc' },
      h('div', { class: 'col-princ' }, manca, schedaChiusure(), schedaSenzaLivello({ soloMiei: true }), sost, box, comp),
      h('div', { class: 'col-lato' }, schedaDiretta(), schedaMutiners(), schedaRisultati(true), schedaSocial(), schedaCalendario(false), schedaBacheca(false), schedaNotifiche())),
    haScheda ? h('button', { class: 'link', type: 'button', onclick: () => vistaCasa(true) }, 'Vai alla mia area iscritto') : null);
  document.body.classList.add('area-largo');
  const mio = !daResponsabile || nome;
  const dopoLezione = async () => { await schedaSostituzioni(sost); if (mio) await schedaPresenzeMancanti(manca, apri); };
  const apri = (giorno) => { lezioniGiornoDaAprire = giorno; vistaLezioni(box, { dopoAzione: dopoLezione }).then(() => box.scrollIntoView({ behavior: 'smooth', block: 'start' })).catch(errore); };
  if (mio) await schedaPresenzeMancanti(manca, apri);
  await schedaSostituzioni(sost);
  if (mio) { const cf = h('div', {}), as = h('div', {}); sost.before(cf); sost.after(as); await Promise.all([schedaCompiti(cf, { inCima: true }), schedaAssenze(as)]); }
  await vistaLezioni(box, { dopoAzione: dopoLezione });
  if (!daResponsabile || nome) await schedaMieiCompensi(comp);
  if (!daResponsabile) comp.after(schedaMiaFoto());
}

async function adminLezioni(box) {
  let c = null; try { c = await api.mioCoach(); } catch (e) { console.error(e); }
  const sotto = h('div', { class: 'pagina' });
  const mostra = (k) => { document.body.classList.toggle('largo', k === 'settimana'); return (k === 'settimana' ? vistaSettimana(sotto) : vistaLezioni(sotto, { responsabile: true, ancheAllenatore: !!c })).catch(errore); };
  box.replaceChildren(scelta({ giorno: 'Giorno per giorno', settimana: 'Palinsesto della settimana' }, adminVista, (k) => { adminVista = k; mostra(k); }, 'Come vedere le lezioni'), sotto);
  await mostra(adminVista);
}
let adminVista = 'giorno', settimanaLunedi = null, settimanaSede = 'modena';
const lunediDi = (iso) => { const d = new Date(iso + 'T12:00:00'); return sposta(iso, -((d.getDay() + 6) % 7)); };
const giornoCorto = (iso) => new Date(iso + 'T12:00:00').toLocaleDateString('it-IT', { weekday: 'short', day: 'numeric', month: 'short' });

async function vistaSettimana(box) {
  settimanaLunedi = settimanaLunedi || lunediDi(dataISO(new Date()));
  const titolo = h('b', { class: 'giorno' }, `${giornoCorto(settimanaLunedi)} – ${giornoCorto(sposta(settimanaLunedi, 6))}`);
  const corpo = h('div', {}, h('p', { class: 'muted' }, 'Carico…'));
  const vai = (n) => () => { settimanaLunedi = n === 0 ? lunediDi(dataISO(new Date())) : sposta(settimanaLunedi, 7 * n); vistaSettimana(box).catch(errore); };
  box.replaceChildren(
    h('div', { class: 'giorni' }, h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Settimana prima', onclick: vai(-1) }, '‹'), titolo,
      h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Settimana dopo', onclick: vai(1) }, '›')),
    ...(settimanaLunedi === lunediDi(dataISO(new Date())) ? [] : [h('button', { class: 'link', type: 'button', onclick: vai(0) }, 'Torna a questa settimana')]),
    scelta({ modena: 'Modena', mantova: 'Mantova' }, settimanaSede, (k) => { settimanaSede = k; vistaSettimana(box).catch(errore); }, 'Quale sede'),
    corpo);
  const lezioni = await api.settimana(settimanaLunedi, settimanaSede);
  const oggi = dataISO(new Date());
  const giorni = [...new Set(lezioni.map((x) => x.giorno))].sort();
  if (!giorni.length) { corpo.replaceChildren(h('p', { class: 'muted' }, 'Nessuna lezione in questa settimana.')); return; }
  const tot = lezioni.filter((x) => x.stato !== 'annullata' && !x.chiusa);
  const iscritti = tot.reduce((t, x) => t + Number(x.fissi), 0), posti = tot.reduce((t, x) => t + Number(x.posti), 0);
  const card = (x) => {
    const dentro = Number(x.fissi) + Number(x.recuperi) + Number(x.prove) + Number(x.pak) - Number(x.avvisati);
    const pieno = dentro >= Number(x.posti);
    const segni = [x.recuperi > 0 ? `+${x.recuperi} recupero${x.recuperi > 1 ? 'i' : ''}` : null, x.prove > 0 ? `+${x.prove} prova` : null, x.pak > 0 ? `+${x.pak} Pak 11` : null,
      x.avvisati > 0 ? `${x.avvisati} non ${x.avvisati > 1 ? 'vengono' : 'viene'}` : null].filter(Boolean);
    const guai = [x.rate_scadute > 0 ? `€ ${x.rate_scadute}` : null, x.certificati > 0 ? `cert. ${x.certificati}` : null].filter(Boolean);
    const b = h('button', { type: 'button', class: `lez liv-${x.livello}${x.stato === 'annullata' || x.chiusa ? ' annullata' : ''}`, 'aria-label': `${nomeGruppo(x)} ${giornoLungo(x.giorno)} ${x.inizia}: apri tutto` },
      h('span', { class: 'ora' }, `${x.inizia} – ${x.finisce}`),
      h('b', {}, `${FORMULE[x.formula] || x.formula} ${LIVELLI[x.livello] || x.livello}`),
      h('span', { class: 'chi' }, `${x.coach || 'senza allenatore'}${x.sostituto ? ' (sostituto)' : ''}${x.campo ? ` · ${x.campo}` : ''}`),
      x.stato === 'annullata' ? h('span', { class: 'allerta' }, 'Annullata') : x.chiusa ? h('span', { class: 'allerta' }, 'Scuola chiusa') :
        h('span', { class: 'conti' }, h('span', { class: pieno ? 'pieno' : '' }, `${dentro}/${x.posti}`), ...segni.map((s) => h('span', {}, s))),
      guai.length ? h('span', { class: 'guai' }, ...guai.map((s) => h('span', {}, s))) : null,
      x.salvate_il ? h('span', { class: 'ok' }, `Presenze: ${x.presenti} presenti`) : x.giorno < oggi && x.stato !== 'annullata' && !x.chiusa ? h('span', { class: 'muted' }, 'Presenze non salvate') : null);
    b.addEventListener('click', () => schedaCompleta(box, x.gruppo_id, x.giorno, () => vistaSettimana(box)).catch(errore));
    return b;
  };
  corpo.replaceChildren(
    h('div', { class: 'numeri' }, h('div', {}, h('b', {}, tot.length), h('span', {}, 'lezioni')), h('div', {}, h('b', {}, `${iscritti}/${posti}`), h('span', {}, 'iscritti fissi su posti'))),
    h('p', { class: 'muted' }, 'Tocca una lezione per vedere tutto: chi c’è, quando ha prenotato o avvisato, abbonamento, rate, certificato e presenze. € = persone con rate scadute, cert. = certificati scaduti o mancanti.'),
    h('div', { class: 'settimana', style: `--n:${giorni.length}` }, ...giorni.map((d) => h('div', { class: `giornata${d === oggi ? ' oggi' : ''}` },
      h('p', { class: 'hand' }, giornoCorto(d).toUpperCase()),
      ...(lezioni.filter((x) => x.giorno === d).every((x) => x.chiusa)
        ? [h('div', { class: 'giorno-chiuso' }, h('b', {}, '🏖️ SCUOLA CHIUSA'), h('span', {}, 'Niente allenamenti'))]   // giorno di chiusura: un solo blocco
        : lezioni.filter((x) => x.giorno === d).sort((a, b) => a.inizia.localeCompare(b.inizia)).map(card))))));
}

async function schedaCompleta(box, gruppo, giorno, indietro) {
  box.replaceChildren(h('p', { class: 'muted' }, 'Carico…'));
  const x = await api.dettaglioLezione(gruppo, giorno);
  const d = (s) => s ? new Date(String(s).slice(0, 10) + 'T12:00:00').toLocaleDateString('it-IT', { day: 'numeric', month: 'short', year: 'numeric' }) : '';
  const TIPI = { fisso: 'Iscritto al gruppo', recupero: 'Recupero', prova: 'Prova gratuita', pak: 'Pak 11' };
  const PRES = { presente: 'Presente', assente: 'Assente', annullato_da_iscritto: 'Ha avvisato che non viene', annullato_da_scuola: 'Lezione annullata', prenotato: 'Prenotato' };
  const ps = x.persone;
  const vengono = ps.filter((p) => p.presenza !== 'annullato_da_iscritto').length;
  const riga = (p) => {
    const ab = p.abbonamento;
    const cert = !p.certificato_al ? h('span', { class: 'allerta' }, 'Certificato mancante') : p.certificato_al < giorno ? h('span', { class: 'allerta' }, `Certificato scaduto il ${d(p.certificato_al)}`) : `Certificato fino al ${d(p.certificato_al)}`;
    const tel = (p.cellulare || '').replace(/[^+\d]/g, '');
    return h('details', { class: 'riga persona' },
      h('summary', {}, h('span', { class: 'chi' }, h('b', {}, `${p.cognome} ${p.nome}`), h('span', { class: 'targa mini vuota' }, TIPI[p.tipo]),
        p.presenza && p.presenza !== 'prenotato' ? h('span', { class: `targa mini ${p.presenza === 'presente' ? '' : 'vuota'}` }, PRES[p.presenza]) : null,
        ab && Number(ab.scadute) ? h('span', { class: 'targa mini vuota' }, '€ rata scaduta') : null),
        h('span', { class: 'muted' }, p.livello ? LIVELLI[p.livello] : '')),
      h('ul', { class: 'dati' },
        p.tipo === 'fisso' ? h('li', {}, `Nel gruppo${p.nel_gruppo_dal ? ` dal ${d(p.nel_gruppo_dal)}` : ''}${p.altri_gruppi ? ` · anche in ${p.altri_gruppi}` : ''}`) : null,
        p.aggiornato_il && p.presenza ? h('li', {}, `${p.presenza === 'annullato_da_iscritto' ? 'Ha avvisato' : p.tipo === 'fisso' ? 'Segnato' : 'Ha prenotato'} il ${dataOra(p.aggiornato_il)}`) : null,
        ab ? h('li', {}, `${nomeProdotto(ab.prodotto_id)} · dal ${d(ab.dal)} al ${d(ab.al)}${ab.sospeso ? ' · SOSPESO' : ''}`) : h('li', { class: 'allerta' }, p.tipo === 'prova' ? 'Nessun abbonamento (è in prova)' : 'Nessun abbonamento attivo in questa data'),
        ab && Number(ab.da_pagare) ? h('li', { class: Number(ab.scadute) ? 'allerta' : '' }, `Da pagare ${euro(ab.da_pagare)}${Number(ab.scadute) ? ` · ${ab.scadute} ${Number(ab.scadute) === 1 ? 'rata scaduta' : 'rate scadute'}` : ab.prossima ? ` · prossima rata il ${d(ab.prossima)}` : ''}`) : null,
        h('li', {}, cert),
        h('li', {}, p.tessera_al ? `Tessera fino al ${d(p.tessera_al)}${p.tessera_asi ? ` · ASI n. ${p.tessera_asi}` : ''}` : 'Tessera non pagata'),
        p.tipo !== 'prova' ? h('li', {}, `In questo quadrimestre: ${p.presenti_blocco} ${Number(p.presenti_blocco) === 1 ? 'presenza' : 'presenze'}, ${p.assenti_blocco} ${Number(p.assenti_blocco) === 1 ? 'assenza' : 'assenze'} · ${p.recuperi_da_usare} ${Number(p.recuperi_da_usare) === 1 ? 'recupero' : 'recuperi'} da usare`) : null,
        p.genitore ? h('li', {}, `Genitore: ${p.genitore}${p.genitore_cellulare ? ` · ${p.genitore_cellulare}` : ''}`) : null,
        h('li', { class: 'contatti' }, tel ? h('a', { class: 'link', href: `tel:${tel}` }, p.cellulare) : null, tel ? h('a', { class: 'link', href: `https://wa.me/${tel.replace(/^\+/, '').replace(/^3/, '393')}`, target: '_blank', rel: 'noopener' }, 'WhatsApp') : null,
          p.email ? h('a', { class: 'link', href: `mailto:${p.email}` }, p.email) : null)));
  };
  const scarica = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => {
    const q = (s) => `"${String(s ?? '').replace(/"/g, '""')}"`;
    const righe = [['Cognome', 'Nome', 'Come', 'Stato', 'Livello', 'Cellulare', 'Email', 'Abbonamento', 'Fino al', 'Da pagare', 'Rate scadute', 'Certificato fino al', 'Tessera fino al', 'Presenze nel quadrimestre', 'Assenze', 'Recuperi da usare'].map(q).join(';'),
      ...ps.map((p) => [p.cognome, p.nome, TIPI[p.tipo], PRES[p.presenza] || '', LIVELLI[p.livello] || '', p.cellulare, p.email, p.abbonamento ? nomeProdotto(p.abbonamento.prodotto_id) : '', p.abbonamento ? d(p.abbonamento.al) : '',
        p.abbonamento ? String(p.abbonamento.da_pagare).replace('.', ',') : '', p.abbonamento ? p.abbonamento.scadute : '', d(p.certificato_al), d(p.tessera_al), p.presenti_blocco, p.assenti_blocco, p.recuperi_da_usare].map(q).join(';'))];
    const link = h('a', { href: URL.createObjectURL(new Blob(['\ufeff' + righe.join('\r\n')], { type: 'text/csv;charset=utf-8' })), download: `${nomeGruppo(x)} ${giorno}.csv` });
    document.body.append(link); link.click(); link.remove();
  } }, 'Scarica l’elenco');
  // annullare (o ripristinare) la lezione direttamente dal palinsesto
  const zonaAnnulla = h('div', { class: 'azione' });
  const ricarica = () => schedaCompleta(box, gruppo, giorno, indietro);
  const annulla = () => {
    if (x.stato === 'annullata') {
      const b = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Ripristina la lezione');
      b.addEventListener('click', async () => { b.disabled = true; try { await api.ripristinaLezione(gruppo, giorno); toast(`${nomeGruppo(x)}: lezione ripristinata.`); await ricarica(); } catch (e) { errore(e); b.disabled = false; } });
      zonaAnnulla.replaceChildren(b); return;
    }
    if (x.salvate_il) { zonaAnnulla.replaceChildren(); return; }
    const apri = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Annulla la lezione');
    apri.addEventListener('click', () => {
      const motivo = h('input', { type: 'text', maxlength: 80, placeholder: 'Es. pioggia, campo non disponibile' });
      const si = h('button', { class: 'btn', type: 'button' }, 'Conferma annullamento');
      si.addEventListener('click', async () => {
        if (!motivo.value.trim()) { toast('Scrivi il motivo.'); return; }
        si.disabled = true;
        try { await api.annullaLezione(gruppo, giorno, motivo.value.trim()); toast(`${nomeGruppo(x)}: lezione annullata. Tutti hanno un recupero.`); await ricarica(); } catch (e) { errore(e); si.disabled = false; }
      });
      zonaAnnulla.replaceChildren(h('p', { class: 'muted' }, 'Tutti gli iscritti del gruppo ricevono un recupero. La lezione non entra nei compensi.'), campo('Motivo', motivo), si,
        h('button', { class: 'link', type: 'button', onclick: annulla }, 'Indietro'));
      motivo.focus();
    });
    zonaAnnulla.replaceChildren(apri);
  };
  annulla();
  box.replaceChildren(
    h('button', { class: 'link indietro', type: 'button', onclick: () => indietro().catch(errore) }, '‹ Indietro'),
    h('section', { class: 'card' },
      h('div', { class: 'row' }, h('h2', {}, `${x.inizia} – ${x.finisce}`)),
      h('p', { class: 'muted' }, [giornoLungo(giorno), `${FORMULE[x.formula] || x.formula} ${LIVELLI[x.livello] || x.livello}`, SEDI[x.sede_id], x.sostituto ? `con ${x.sostituto} (sostituisce ${x.coach || ''})` : x.coach ? `con ${x.coach}` : 'senza allenatore'].join(' · ')),
      x.stato === 'annullata' ? h('p', { class: 'allerta' }, `Annullata${x.motivo ? `: ${x.motivo}` : ''}.`) : null,
      x.salvate_il ? h('p', { class: 'ok' }, `Presenze salvate il ${dataOra(x.salvate_il)}`) : null,
      zonaAnnulla,
      h('div', { class: 'numeri' },
        h('div', {}, h('b', {}, `${vengono}/${x.posti}`), h('span', {}, 'vengono')),
        h('div', {}, h('b', {}, ps.filter((p) => p.presenza === 'annullato_da_iscritto').length), h('span', {}, 'hanno avvisato')),
        h('div', {}, h('b', {}, ps.filter((p) => p.tipo !== 'fisso').length), h('span', {}, 'recuperi, prove, Pak 11'))),
      h('p', { class: 'muted' }, 'Tocca un nome per vedere tutto.'),
      ps.length ? h('div', { class: 'lista' }, ...ps.map(riga)) : h('p', { class: 'muted' }, 'Nessuno in questa lezione.'),
      scarica));
}

const filtriGruppi = { sede: '', giorno: '', coach: '', formula: '', livello: '' }, gruppiAperti = new Set();
async function adminGruppi(box, esito) {
  const [gruppi, coach, chiusi, campi, chiusure] = await Promise.all([api.admin.gruppi(), api.admin.allenatori(), api.admin.gruppiChiusi(), api.admin.campi(), api.admin.chiusure()]);
  const senza = gruppi.filter((g) => !g.coach_id).length;
  const ricarica = (e) => adminGruppi(box, e).catch(errore);
  const modulo = (g, annulla) => {
    const n = g || { sede_id: 'modena', giorno: 1, inizia: '18:30', finisce: '20:00', formula: 'standard', livello: 'first', posti: 10 };
    const c = { codice: h('input', { type: 'text', maxlength: 8, value: n.codice || '', placeholder: 'Es. G51' }),
      sede: h('select', {}, ...Object.entries(SEDI).map(([k, l]) => h('option', { value: k, selected: n.sede_id === k }, l))), campo: h('select', {}),
      giorno: h('select', {}, ...GIORNI.slice(1).map((l, k) => h('option', { value: k + 1, selected: n.giorno === k + 1 }, l))),
      inizia: h('input', { type: 'time', value: String(n.inizia).slice(0, 5) }), finisce: h('input', { type: 'time', value: String(n.finisce).slice(0, 5) }),
      formula: h('select', {}, ...Object.entries(FORMULE).map(([k, l]) => h('option', { value: k, selected: n.formula === k }, l))),
      livello: h('select', {}, ...Object.entries(LIVELLI).map(([k, l]) => h('option', { value: k, selected: n.livello === k }, l))),
      posti: h('input', { type: 'number', inputmode: 'numeric', min: '1', max: '30', step: '1', value: String(n.posti) }),
      coach: h('select', {}, h('option', { value: '' }, 'Senza allenatore'), ...coach.filter((x) => x.attivo).map((x) => h('option', { value: x.id, selected: n.coach_id === x.id }, x.nome))) };
    const riempiCampi = () => c.campo.replaceChildren(h('option', { value: '' }, 'Senza campo'), ...campi.filter((x) => x.sede_id === c.sede.value).map((x) => h('option', { value: x.nome, selected: x.nome === n.campo && c.sede.value === n.sede_id }, x.nome)));
    c.sede.addEventListener('change', riempiCampi); riempiCampi();
    const salva = h('button', { class: 'btn', type: 'button' }, g ? 'Salva le modifiche' : 'Crea il gruppo');
    salva.addEventListener('click', async () => {
      if (!c.codice.value.trim()) c.codice.value = 'G' + Date.now().toString(36).slice(-6).toUpperCase();   // sigla interna, non si vede
      if (!c.inizia.value || !c.finisce.value || c.finisce.value <= c.inizia.value) { toast('Controlla gli orari: la fine deve essere dopo l\'inizio.'); return; }
      const posti = Number(c.posti.value); if (!Number.isInteger(posti) || posti < 1 || posti > 30) { toast('I posti vanno da 1 a 30.'); return; }
      salva.disabled = true;
      try { const r = await api.admin.salvaGruppo(g ? g.id : null, { codice: c.codice.value.trim(), sede_id: c.sede.value, campo: c.campo.value, giorno: Number(c.giorno.value), inizia: c.inizia.value, finisce: c.finisce.value,
          formula: c.formula.value, livello: c.livello.value, posti, coach_id: c.coach.value || null });
        toast(g ? 'Gruppo aggiornato.' : 'Gruppo creato.'); await ricarica({ titolo: g ? 'Modifiche salvate' : 'Gruppo creato', avvisi: r.avvisi || [], tolte: r.tolte || [] }); }
      catch (e) { errore(e); salva.disabled = false; } });
    const chiudi = g ? h('button', { class: 'link', type: 'button' }, 'Chiudi questo gruppo') : null;
    if (chiudi) chiudi.addEventListener('click', async () => { chiudi.disabled = true;
      try { const r = await api.admin.chiudiGruppo(g.id); toast('Gruppo chiuso.'); await ricarica({ titolo: `${GIORNI[g.giorno]} ${String(g.inizia).slice(0, 5)} · ${nomeGruppo(g)}: gruppo chiuso`, avvisi: [], tolte: r.tolte || [] }); } catch (e) { errore(e); chiudi.disabled = false; } });
    return [campo('Sede', c.sede), campo('Campo', c.campo), campo('Giorno', c.giorno), campo('Inizia', c.inizia), campo('Finisce', c.finisce), campo('Formula', c.formula), campo('Livello', c.livello),
      campo('Posti', c.posti), campo('Allenatore', c.coach), g ? h('p', { class: 'muted' }, 'Se cambi giorno, i recuperi e le prove già prenotati in questo gruppo vengono tolti e tornano alle persone.') : null, salva, chiudi,
      h('button', { class: 'link', type: 'button', onclick: annulla }, 'Annulla')].filter(Boolean);
  };
  const riga = (g) => {
    const sel = h('select', { 'aria-label': `Allenatore del gruppo di ${GIORNI[g.giorno]} ${String(g.inizia).slice(0, 5)}` }, h('option', { value: '' }, 'Senza allenatore'),
      ...coach.filter((c) => c.attivo).map((c) => h('option', { value: c.id, selected: g.coach_id === c.id }, c.nome)));
    sel.addEventListener('change', async () => {
      const prima = g.coach_id; sel.disabled = true;
      try { await api.admin.assegnaCoach(g.id, sel.value || null); g.coach_id = sel.value || null; toast(`${GIORNI[g.giorno]} ${String(g.inizia).slice(0, 5)}: ${sel.value ? coach.find((c) => c.id === sel.value).nome : 'senza allenatore'}.`); }
      catch (e) { errore(e); sel.value = prima || ''; }
      sel.disabled = false;
    });
    const zona = h('div', { class: 'azione' });
    const base = () => {
      const vedi = h('button', { class: 'link', type: 'button', onclick: async () => {
        vedi.disabled = true;
        try { const m = await api.admin.membri(g.id);
          vedi.replaceWith(...(m.length ? m.sort((a, b) => a.cognome.localeCompare(b.cognome)).map((p) => {
            const riga = h('div', { class: 'row' }, h('span', { class: 'chi' }, h('span', {}, `${p.cognome} ${p.nome}`), targaLivello(p.livello)));
            if (p.id) { const t = h('button', { class: 'link', type: 'button' }, 'Togli');
              t.addEventListener('click', async () => { if (!confirm(`Togliere ${p.nome} ${p.cognome} dal gruppo di ${GIORNI[g.giorno]} ${String(g.inizia).slice(0, 5)}?`)) return; t.disabled = true;
                try { await api.admin.togliDaGruppo(p.id, g.id); riga.remove(); toast(`${p.nome} ${p.cognome} tolto dal gruppo. Per metterlo in un altro: Iscritti › la sua scheda › Gruppi.`); } catch (e) { errore(e); t.disabled = false; } });
              riga.append(t); }
            return riga; }) : [h('p', { class: 'muted' }, 'Nessun iscritto.')])); }
        catch (e) { errore(e); vedi.disabled = false; }
      } }, 'Vedi iscritti');
      return [vedi, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...modulo(g, () => zona.replaceChildren(...base()))) }, 'Modifica il gruppo')];
    };
    zona.append(...base());
    const nomeCoach = (coach.find((c) => c.id === g.coach_id) || {}).nome || 'senza allenatore';
    const dentro = h('div', { class: 'riga-dentro' }, h('p', { class: 'muted' }, [g.campo, SEDI[g.sede_id]].filter(Boolean).join(' · ')), sel, zona);
    const testa = h('button', { type: 'button', class: 'riga-corta', 'aria-expanded': String(gruppiAperti.has(g.id)) },
      h('span', { class: 'chi' }, h('b', {}, `${GIORNI[g.giorno].slice(0, 3)} ${String(g.inizia).slice(0, 5)}`), ` ${FORMULE[g.formula] || g.formula} ${LIVELLI[g.livello] || g.livello} · `, h('span', { class: g.coach_id ? '' : 'allerta' }, nomeCoach)),
      h('span', { class: Number(g.iscritti) > g.posti ? 'meta allerta' : 'meta' }, `${g.iscritti}/${g.posti}`), h('span', { class: 'piega-freccia', 'aria-hidden': 'true' }, '›'));
    dentro.hidden = !gruppiAperti.has(g.id);
    testa.addEventListener('click', () => { if (gruppiAperti.has(g.id)) gruppiAperti.delete(g.id); else gruppiAperti.add(g.id); dentro.hidden = !gruppiAperti.has(g.id); testa.setAttribute('aria-expanded', String(!dentro.hidden)); });
    return h('div', { class: 'riga' }, testa, dentro);
  };
  const F = filtriGruppi;
  const passa = (g) => (!F.sede || g.sede_id === F.sede) && (!F.giorno || String(g.giorno) === F.giorno) && (!F.coach || (F.coach === 'nessuno' ? !g.coach_id : g.coach_id === F.coach))
    && (!F.formula || g.formula === F.formula) && (!F.livello || g.livello === F.livello);
  const perSede = (s) => gruppi.filter((g) => g.sede_id === s && passa(g));
  const filtro = (chiave, etichetta, voci) => h('select', { 'aria-label': etichetta, onchange: (e) => { F[chiave] = e.target.value; ricarica(); } },
    h('option', { value: '' }, etichetta), ...voci.map(([v, l]) => h('option', { value: v, selected: F[chiave] === v }, l)));
  const barraFiltri = h('div', { class: 'filtri' },
    filtro('sede', 'Tutte le sedi', Object.entries(SEDI)),
    filtro('giorno', 'Tutti i giorni', GIORNI.slice(1, 7).map((l, k) => [String(k + 1), l])),
    filtro('coach', 'Tutti gli allenatori', [...coach.filter((c) => c.attivo).map((c) => [c.id, c.nome]), ['nessuno', 'Senza allenatore']]),
    filtro('formula', 'Tutte le formule', Object.entries(FORMULE)),
    filtro('livello', 'Tutti i livelli', Object.entries(LIVELLI)));
  const quanti = gruppi.filter(passa).length, filtrato = Object.values(F).some(Boolean);
  const rigaCoach = (c) => {
    const email = h('input', { type: 'email', value: c.email || '', placeholder: 'email dell\'allenatore', autocomplete: 'off', 'aria-label': `Email di ${c.nome}` });
    const salva = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
      salva.disabled = true;
      try { await api.admin.emailCoach(c.id, email.value.trim()); toast(`${c.nome}: email salvata.`); await ricarica(); } catch (e) { errore(e); salva.disabled = false; }
    } }, 'Salva email');
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, c.nome), h('span', { class: 'muted' }, `${c.gruppi} ${Number(c.gruppi) === 1 ? 'gruppo' : 'gruppi'}`)),
      h('p', { class: c.collegato ? 'ok' : 'muted' }, c.collegato ? 'È già entrato nell\'app.' : c.email ? 'Non è ancora entrato.' : 'Senza email non può entrare.'), email, salva);
  };
  const nuovo = h('input', { type: 'text', maxlength: 40, placeholder: 'Nome del nuovo allenatore', 'aria-label': 'Nome del nuovo allenatore' });
  const aggiungi = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
    if (!nuovo.value.trim()) { toast('Scrivi il nome.'); return; }
    aggiungi.disabled = true;
    try { await api.admin.nuovoCoach(nuovo.value.trim()); toast('Allenatore aggiunto.'); await ricarica(); } catch (e) { errore(e); aggiungi.disabled = false; }
  } }, 'Aggiungi allenatore');
  // nuovo gruppo
  const zonaNuovo = h('div', { class: 'azione' });
  const apriNuovo = h('button', { class: 'btn vuoto', type: 'button', onclick: () => zonaNuovo.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'NUOVO GRUPPO'), ...modulo(null, () => zonaNuovo.replaceChildren(apriNuovo)))) }, 'Nuovo gruppo');
  zonaNuovo.append(apriNuovo);
  // giorni di chiusura, raggruppati in periodi
  const periodi = []; for (const x of chiusure) { const u = periodi[periodi.length - 1]; if (u && u.motivo === x.motivo && sposta(u.al, 1) === x.giorno) { u.al = x.giorno; u.giorni.push(x.giorno); } else periodi.push({ dal: x.giorno, al: x.giorno, motivo: x.motivo, giorni: [x.giorno] }); }
  const rigaChiusura = (p) => { const t = h('button', { class: 'link', type: 'button' }, 'Togli');
    t.addEventListener('click', async () => { t.disabled = true; try { for (const g of p.giorni) await api.admin.togliChiusura(g); toast('Chiusura tolta: quei giorni tornano in calendario.'); await ricarica(); } catch (e) { errore(e); t.disabled = false; } });
    return h('div', { class: 'row' }, h('span', {}, h('b', { class: 'capo' }, p.dal === p.al ? giornoLungo(p.dal) : `dal ${giornoBreve(p.dal)} al ${giornoBreve(p.al)}`), p.motivo ? ` · ${p.motivo}` : ''), t); };
  const cDal = h('input', { type: 'date', min: dataISO(new Date()) }), cAl = h('input', { type: 'date', min: dataISO(new Date()) }), cMotivo = h('input', { type: 'text', maxlength: 60, placeholder: 'Es. Festa, torneo, manutenzione' });
  const cAgg = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Aggiungi chiusura');
  cAgg.addEventListener('click', async () => { if (!cDal.value) { toast('Scegli il giorno.'); return; } if (cAl.value && cAl.value < cDal.value) { toast('La fine del periodo è prima dell\'inizio.'); return; }
    cAgg.disabled = true; try { const r = await api.admin.aggiungiChiusura(cDal.value, cAl.value || null, cMotivo.value.trim()); toast('Chiusura aggiunta.');
      await ricarica({ titolo: `Chiusura aggiunta (${r.giorni} ${r.giorni === 1 ? 'giorno' : 'giorni'})`, avvisi: [], tolte: r.tolte || [] }); } catch (e) { errore(e); cAgg.disabled = false; } });
  const rigaChiuso = (g) => { const r = h('button', { class: 'link', type: 'button' }, 'Riapri');
    r.addEventListener('click', async () => { r.disabled = true; try { await api.admin.riapriGruppo(g.id); toast('Gruppo riaperto.'); await ricarica(); } catch (e) { errore(e); r.disabled = false; } });
    return h('div', { class: 'row' }, h('span', {}, `${GIORNI[g.giorno]} ${String(g.inizia).slice(0, 5)} · ${FORMULE[g.formula]} ${LIVELLI[g.livello]} · ${SEDI[g.sede_id]}`), r); };
  box.replaceChildren(...[
    esito ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'FATTO'), h('p', {}, h('b', {}, esito.titolo)), ...esito.avvisi.map((a) => h('p', { class: 'allerta' }, a)),
      esito.tolte.length ? h('p', { class: 'allerta' }, `Prenotazioni tolte, persone da avvisare: ${esito.tolte.join(', ')}.`) : null) : null,
    h('p', { class: senza ? 'allerta' : 'muted' }, senza ? `${senza} ${senza === 1 ? 'gruppo è' : 'gruppi sono'} senza allenatore.` : `${gruppi.length} gruppi, tutti con un allenatore.`), zonaNuovo,
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'CERCA I GRUPPI'), barraFiltri,
      h('p', { class: 'muted' }, filtrato ? `${quanti} ${quanti === 1 ? 'gruppo' : 'gruppi'} con questi filtri. ` : 'Tocca un gruppo per vedere iscritti, allenatore e modifiche.',
        filtrato ? h('button', { class: 'link', type: 'button', onclick: () => { for (const k of Object.keys(F)) F[k] = ''; ricarica(); } }, 'Togli i filtri') : null)),
    ...['modena', 'mantova'].filter((s) => perSede(s).length).map((s) => h('section', { class: 'card' }, h('p', { class: 'hand' }, `GRUPPI ${SEDI[s].toUpperCase()} (${perSede(s).length})`), h('div', { class: 'lista' }, ...perSede(s).map(riga)))),
    chiusi.length ? piega({ titolo: `GRUPPI CHIUSI (${chiusi.length})`, chiave: 'gruppi-chiusi' }, h('div', { class: 'lista' }, ...chiusi.map(rigaChiuso))) : null,
    piega({ titolo: 'GIORNI DI CHIUSURA', chiave: 'giorni-chiusura', nota: periodi.length ? `${periodi.length} in programma` : null }, h('p', { class: 'muted' }, 'In questi giorni non ci sono lezioni: spariscono dal calendario di iscritti e allenatori.'),
      periodi.length ? h('div', { class: 'lista' }, ...periodi.map(rigaChiusura)) : h('p', { class: 'muted' }, 'Nessuna chiusura in programma.'),
      campo('Giorno (o primo giorno del periodo)', cDal), campo('Ultimo giorno (vuoto = un giorno solo)', cAl), campo('Motivo', cMotivo), cAgg),
    piega({ titolo: 'ALLENATORI', chiave: 'allenatori-email' },
      h('p', { class: 'muted' }, 'Ogni allenatore entra nell\'app con l\'email scritta qui e trova i suoi gruppi.'),
      h('div', { class: 'lista' }, ...coach.map(rigaCoach)), nuovo, aggiungi)].filter(Boolean));
}

async function adminCompensi(box, meseScelto) {
  await adminCompensiBase(box, meseScelto);
  await schedaStoricoAppalestre(box);
}
async function adminCompensiBase(box, meseScelto) {
  let mese = meseScelto || meseISO(new Date());
  const [elenco, incassi, extra, contatori] = await Promise.all([api.compensi(mese), api.incassi(mese).catch(() => null), api.extraElenco().catch(() => []), api.contatori(mese).catch(() => [])]);
  const totale = elenco.reduce((t, c) => t + Number(c.importo_lezioni) + Number(c.importo_voci), 0);
  const ricarica = () => adminCompensi(box, mese);
  const scheda = (c) => {
    const tot = Number(c.importo_lezioni) + Number(c.importo_voci);
    const zona = h('div', { class: 'azione' });
    const base = () => {
      const cambia = h('button', { class: 'link', type: 'button', onclick: () => {
        const importo = h('input', { type: 'number', inputmode: 'decimal', min: '0', step: '0.5', value: c.compenso_ora != null ? String(c.compenso_ora) : '' });
        const dal = h('input', { type: 'date', value: dataISO(new Date()) });
        const ok = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
          const v = Number(String(importo.value).replace(',', '.'));
          if (!(v >= 0) || importo.value === '' || !dal.value) { toast('Scrivi compenso e data.'); return; }
          ok.disabled = true; try { await api.admin.impostaCompenso(c.coach_id, v, dal.value); toast(`${c.nome}: compenso salvato.`); await ricarica(); } catch (e) { errore(e); ok.disabled = false; }
        } }, 'Salva compenso');
        zona.replaceChildren(campo('Compenso a lezione (€)', importo), campo('Vale dal', dal), h('p', { class: 'muted' }, 'Le lezioni prima di questa data restano al compenso di prima.'), ok,
          h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
      } }, c.compenso_ora != null ? 'Cambia il compenso a lezione' : 'Imposta il compenso a lezione');
      const voce = h('button', { class: 'link', type: 'button', onclick: () => {
        const descr = h('input', { type: 'text', maxlength: 80, placeholder: 'Es. torneo di Natale, bonus' });
        const importo = h('input', { type: 'number', inputmode: 'decimal', step: '0.5', placeholder: 'Negativo per togliere' });
        const giorno = h('input', { type: 'date', value: mese === meseISO(new Date()) ? dataISO(new Date()) : mese });
        const ok = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
          const v = Number(String(importo.value).replace(',', '.'));
          if (!descr.value.trim() || !v || !giorno.value) { toast('Scrivi descrizione, importo e giorno.'); return; }
          ok.disabled = true; try { await api.admin.aggiungiVoce(c.coach_id, giorno.value, v, descr.value.trim()); toast('Voce aggiunta.'); await ricarica(); } catch (e) { errore(e); ok.disabled = false; }
        } }, 'Aggiungi');
        zona.replaceChildren(campo('Cosa', descr), campo('Importo (€)', importo), campo('Giorno', giorno), ok, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
      } }, 'Aggiungi premio, bonus o torneo');
      return [cambia, voce];
    };
    zona.append(...base());
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, c.nome), h('b', {}, euro(tot))),
      h('p', { class: 'muted' }, `${c.lezioni} ${Number(c.lezioni) === 1 ? 'lezione' : 'lezioni'}${c.compenso_ora != null ? ` × ${euro(c.compenso_ora)}` : ''} = ${euro(c.importo_lezioni)}${Number(c.sostituzioni) ? ` · ${c.sostituzioni} in sostituzione` : ''}`),
      Number(c.senza_compenso) || c.compenso_ora == null ? h('p', { class: 'allerta' }, c.compenso_ora == null ? 'Compenso a lezione non impostato.' : `${c.senza_compenso} lezioni sono prima della data del compenso: valgono 0.`) : null,
      ...c.voci.map((v) => { if (!v.id) return h('div', { class: 'row' }, h('span', { class: 'muted' }, `${v.descrizione} · ${euro(v.importo)}`), h('span', { class: 'targa mini vuota', style: 'flex:none;white-space:nowrap' }, 'automatico'));
        const x = h('button', { class: 'link', type: 'button', 'aria-label': `Togli ${v.descrizione}` }, 'Togli');
        x.addEventListener('click', async () => { x.disabled = true; try { await api.admin.togliVoce(v.id); toast('Voce tolta.'); await ricarica(); } catch (e) { errore(e); x.disabled = false; } });
        return h('div', { class: 'row' }, h('span', { class: 'muted' }, `${v.descrizione} · ${euro(v.importo)}`), x); }), zona);
  };
  const scarica = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => {
    const q = (s) => `"${String(s ?? '').replace(/"/g, '""')}"`;
    const righe = [['Allenatore', 'Lezioni', 'Di cui sostituzioni', 'Compenso a lezione', 'Importo lezioni', 'Premi e bonus', 'Totale'].map(q).join(';'),
      ...elenco.map((c) => [c.nome, c.lezioni, c.sostituzioni, c.compenso_ora ?? '', c.importo_lezioni, c.importo_voci, Number(c.importo_lezioni) + Number(c.importo_voci)].map(q).join(';'))];
    const link = h('a', { href: URL.createObjectURL(new Blob(['﻿' + righe.join('\r\n')], { type: 'text/csv;charset=utf-8' })), download: `compensi-${mese.slice(0, 7)}.csv` });
    document.body.append(link); link.click(); link.remove();
  } }, 'Scarica il riepilogo');
  box.replaceChildren(
    h('div', { class: 'giorni' }, h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Mese prima', onclick: () => adminCompensi(box, spostaMese(mese, -1)).catch(errore) }, '‹'), h('b', { class: 'giorno' }, meseLungo(mese)),
      h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Mese dopo', onclick: () => adminCompensi(box, spostaMese(mese, 1)).catch(errore) }, '›')),
    h('div', { class: 'numeri' }, h('div', {}, h('b', {}, euro(totale)), h('span', {}, 'da pagare nel mese')), h('div', {}, h('b', {}, elenco.reduce((t, c) => t + Number(c.lezioni), 0)), h('span', {}, 'lezioni tenute'))),
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'COMPENSI'),
      h('p', { class: 'muted' }, 'Contano le lezioni con le presenze salvate. Chi sostituisce è pagato al suo compenso. Le lezioni annullate non entrano.'),
      h('div', { class: 'lista' }, ...elenco.map(scheda)), scarica),
    incassi ? schedaIncassi(incassi, mese) : null);
  // Extra segnati dagli allenatori: Davis decide quanto pagarli
  const attesa = extra.filter((e) => e.stato === 'in_attesa'), decisi = extra.filter((e) => e.stato !== 'in_attesa').slice(0, 15);
  const rigaExtra = (e) => {
    const importo = h('input', { type: 'number', inputmode: 'decimal', min: '0', step: '0.5', placeholder: '€', 'aria-label': `Quanto pagare ${e.coach}`, value: e.importo != null ? String(e.importo) : '' });
    const si = h('button', { class: 'btn vuoto piccolo', type: 'button' }, e.stato === 'approvato' ? 'Cambia importo' : 'Approva');
    si.addEventListener('click', async () => { const v = Number(String(importo.value).replace(',', '.'));
      if (importo.value === '' || !(v >= 0)) { toast('Scrivi quanto pagarlo.'); return; }
      si.disabled = true; try { await api.decidiExtra(e.id, true, v); toast(`${e.coach}: ${euro(v)} nei compensi di ${meseLungo(meseISO(new Date(e.giorno + 'T12:00:00')))}.`); await ricarica(); } catch (er) { errore(er); si.disabled = false; } });
    const no = e.stato === 'non_pagato' ? null : h('button', { class: 'link', type: 'button' }, 'Non pagare');
    if (no) no.addEventListener('click', async () => { no.disabled = true; try { await api.decidiExtra(e.id, false); toast('Segnato come non pagato.'); await ricarica(); } catch (er) { errore(er); no.disabled = false; } });
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, `${e.coach} · ${giornoBreve(e.giorno)}`), h('span', { class: 'targa mini' }, e.tipo_nome || TIPI_EXTRA[e.tipo])),
      h('p', { class: 'muted' }, e.descrizione), e.stato === 'non_pagato' ? h('p', { class: 'allerta' }, 'Non pagato') : null,
      h('div', { class: 'row extra-azioni' }, importo, si), no);
  };
  box.insertBefore(h('section', { class: 'card' }, h('p', { class: 'hand' }, attesa.length ? `EXTRA DA APPROVARE (${attesa.length})` : 'EXTRA DEGLI ALLENATORI'),
    h('p', { class: 'muted' }, 'Gli allenatori segnano qui delegato FIPAV, eventi e lezioni in più. Tu scrivi quanto pagarli: entrano nei compensi del mese di quel giorno.'),
    attesa.length ? h('div', { class: 'lista' }, ...attesa.map(rigaExtra)) : h('p', { class: 'ok' }, 'Nessun extra in attesa.'),
    decisi.length ? piega({ titolo: 'GIÀ DECISI', chiave: 'extra-decisi', classe: 'sotto' }, h('div', { class: 'lista' }, ...decisi.map(rigaExtra))) : null), box.children[2] || null);
  if (contatori.length) box.append(piega({ titolo: 'CONTATORI', chiave: 'contatori-admin', aperta: true, nota: meseLungo(mese) },
    h('p', { class: 'muted' }, 'Lezioni con le presenze salvate, sostituzioni, deleghe FIPAV, eventi ed extra di ogni allenatore. Tra parentesi la stagione (dal 1° settembre).'),
    h('table', { class: 'contatori' }, h('tr', {}, ...['', 'Lezioni', 'Sost.', 'Deleghe', 'Eventi', 'Extra'].map((x) => h('th', {}, x))),
      ...contatori.map((k) => h('tr', {}, h('td', {}, k.nome), ...['lezioni', 'sostituzioni', 'deleghe', 'eventi', 'extra'].map((x) => h('td', {}, `${k.mese[x] || 0} (${k.stagione[x] || 0})`)))))));
}

const METODI = { carta: 'Carta', sepa: 'Addebito sul conto', bonifico: 'Bonifico', satispay: 'Satispay', contanti: 'Contanti', pos: 'POS' };
function schedaIncassi(righe, mese) {
  const tot = righe.reduce((t, x) => t + Number(x.importo), 0);
  const perMetodo = {}; for (const x of righe) perMetodo[x.metodo || 'non indicato'] = (perMetodo[x.metodo || 'non indicato'] || 0) + Number(x.importo);
  const perTipo = {}; for (const x of righe) perTipo[x.tipo] = (perTipo[x.tipo] || 0) + Number(x.importo);
  const num = (n) => Number(n).toFixed(2).replace('.', ',');
  const scarica = h('button', { class: 'btn vuoto piccolo', type: 'button', disabled: !righe.length, onclick: () => {
    const q = (s) => `"${String(s ?? '').replace(/"/g, '""')}"`;
    const giorno = (s) => new Date(s).toLocaleDateString('it-IT', { timeZone: 'Europe/Rome', day: '2-digit', month: '2-digit', year: 'numeric' });
    const testa = ['Data', 'Tipo', 'Descrizione', 'Sede', 'Importo', 'Metodo', 'Cognome', 'Nome', 'Codice fiscale', 'Nato il', 'Indirizzo', 'CAP', 'Comune', 'Provincia', 'Email', 'Genitore (se minorenne)', 'Riferimento pagamento'];
    const corpo = righe.map((x) => [giorno(x.quando), x.tipo, x.descrizione, SEDI[x.sede] || x.sede || '', num(x.importo), METODI[x.metodo] || x.metodo || '', x.cognome, x.nome, x.codice_fiscale, x.nato_il ? giorno(x.nato_il) : '', x.indirizzo, x.cap, x.comune, x.provincia, x.email, x.genitore_nome, x.riferimento].map(q).join(';'));
    const link = h('a', { href: URL.createObjectURL(new Blob(['\ufeff' + [testa.map(q).join(';'), ...corpo, '', q('Totale') + ';;;;' + q(num(tot))].join('\r\n')], { type: 'text/csv;charset=utf-8' })), download: `incassi-${mese.slice(0, 7)}.csv` });
    document.body.append(link); link.click(); link.remove();
  } }, 'Scarica gli incassi per la commercialista');
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'INCASSI DEL MESE'),
    h('p', { class: 'muted' }, 'Tutto quello che è entrato nel mese: corsi e rate, quote associative, tornei e camp, tesseramenti FIPAV. Il file si apre con Excel e ha nome, codice fiscale e indirizzo di chi ha pagato.'),
    h('div', { class: 'row' }, h('b', {}, 'Totale'), h('b', {}, euro(tot))),
    ...Object.entries(perTipo).map(([k, v]) => h('div', { class: 'row' }, h('span', { class: 'muted' }, k), h('span', {}, euro(v)))),
    h('p', { class: 'muted' }, Object.entries(perMetodo).map(([k, v]) => `${METODI[k] || k}: ${euro(v)}`).join(' · ') || 'Nessun incasso nel mese.'),
    scarica);
}

// Chi ha fatto la prova (o ha ricevuto la proposta) ma non si è ancora iscritto: sollecito su WhatsApp, lo manda il responsabile.
function schedaProveNonProseguite(righe) {
  const oggi = oggiIso();
  const fermi = righe.filter((x) => ['proposta_inviata', 'ne_parliamo', 'non_ha_risposto', 'in_valutazione'].includes(x.stato) || (x.stato === 'prova_fissata' && x.prova && x.prova.giorno && x.prova.giorno < oggi));
  if (!fermi.length) return null;
  const testo = (x) => x.stato === 'prova_fissata' || x.stato === 'in_valutazione'
    ? `Ciao ${x.nome}! 🏐 Com'è andata la prova con Mutina Beach Academy? Ci farebbe piacere sapere se vuoi continuare con noi: ti prepariamo la proposta del corso più adatto a te.`
    : `Ciao ${x.nome}! 🏐 Ti ricordo che nell'app MBA trovi la proposta del corso che ti abbiamo consigliato dopo la prova. Se hai dubbi su giorni, orari o prezzo scrivimi pure qui!`;
  return piega({ titolo: `PROVA FATTA, NON ANCORA ISCRITTI (${fermi.length})`, chiave: 'prove-ferme', aperta: true },
    h('p', { class: 'muted' }, 'Il messaggio è già scritto: si apre WhatsApp e lo mandi tu. L\'app si ricorda quando li hai sollecitati.'),
    h('div', { class: 'lista' }, ...fermi.map((x) => h('div', { class: 'riga' },
      h('div', { class: 'row' }, h('b', {}, `${x.cognome} ${x.nome}`), h('span', { class: 'targa mini vuota' }, STATI_NUOVI[x.stato] || x.stato)),
      x.prova && x.prova.giorno ? h('p', { class: 'muted' }, `Prova ${giornoBreve(x.prova.giorno)}${x.inviata_il ? ` · proposta mandata il ${data(x.inviata_il)}` : ''}`) : null,
      h('div', { class: 'link-riga mini-link' }, waSollecito(x.cellulare || x.genitore_cellulare, testo(x), `prova:${x.id}`, '💬 Sollecita su WhatsApp') || h('span', { class: 'muted' }, 'Nessun cellulare'))))));
}
const STATI_NUOVI = { prova_richiesta: 'Prova da fissare', prova_fissata: 'Prova fissata', in_valutazione: 'Da valutare', proposta_inviata: 'Proposta mandata', ne_parliamo: 'Ne parliamo', acquistata: 'Iscrizione pagata' };
const etichettaGruppo = (g) => `${GIORNI[g.giorno]} ${String(g.inizia).slice(0, 5)} · ${FORMULE[g.formula]} ${LIVELLI[g.livello]} · ${SEDI[g.sede_id]} · ${g.iscritti}/${g.posti}`;
const daFareNuovi = (righe) => righe.filter((x) => x.stato === 'prova_richiesta' || x.stato === 'in_valutazione' || x.stato === 'ne_parliamo' || (x.stato === 'proposta_inviata' && x.ricevuta_path) || (x.stato === 'prova_fissata' && x.prova && x.prova.annullata)).length;

async function adminNuovi(box) {
  const [righe, gruppi, listino, amici, commenti] = await Promise.all([api.admin.nuovi(), api.admin.gruppi(), api.admin.listino(), api.admin.amiciPortati().catch((e) => { console.error(e); return {}; }), api.admin.commentiProve().catch((e) => { console.error(e); return {}; })]);
  const ricarica = () => adminNuovi(box).catch(errore);
  const fai = (b, azione, messaggio) => async () => { b.disabled = true; try { await azione(); toast(messaggio); await ricarica(); } catch (e) { errore(e); b.disabled = false; } };
  const corsi = [...new Set(listino.map((l) => l.prodotto_id))].filter((x) => /-(quadrimestre|stagione)$/.test(x)).sort();
  const nomeCorso = (id) => `${nomeProdotto(id)} · ${String(id).endsWith('stagione') ? 'stagione' : 'quadrimestre'}`;
  const selGruppo = (sede, scelto, vuota) => h('select', {}, h('option', { value: '' }, vuota),
    ...[...gruppi].sort((a, b) => (a.sede_id === sede ? 0 : 1) - (b.sede_id === sede ? 0 : 1)).map((g) => h('option', { value: g.id, selected: g.id === scelto }, etichettaGruppo(g))));

  const formProva = (x, zona, base) => {
    const gr = selGruppo(x.sede_id, x.prova && x.prova.gruppo_id, 'Scegli il gruppo');
    const quando = h('select', { disabled: true }, h('option', { value: '' }, 'Prima scegli il gruppo'));
    const ok = h('button', { class: 'btn', type: 'button' }, 'Conferma la prova');
    const carica = async () => {
      quando.disabled = true;
      if (!gr.value) { quando.replaceChildren(h('option', { value: '' }, 'Prima scegli il gruppo')); return; }
      quando.replaceChildren(h('option', { value: '' }, 'Carico…'));
      try { const d = await api.admin.prossimeLezioni(gr.value);
        quando.replaceChildren(...(d.length ? d.map((y) => h('option', { value: y.giorno }, `${giornoLungo(y.giorno)} · ${y.liberi > 0 ? `${y.liberi} ${y.liberi === 1 ? 'posto libero' : 'posti liberi'}` : 'gruppo pieno'}`))
          : [h('option', { value: '' }, 'Nessuna lezione in calendario')]));
        quando.disabled = !d.length; } catch (e) { errore(e); }
    };
    gr.addEventListener('change', carica);
    ok.addEventListener('click', async () => { if (!gr.value || !quando.value) { toast('Scegli gruppo e giorno.'); return; }
      await fai(ok, () => api.admin.fissaProva(x.id, gr.value, quando.value), `Prova fissata per ${x.nome} ${x.cognome}. Ora avvisa la persona.`)(); });
    zona.replaceChildren(campo('Gruppo della prova', gr), campo('Giorno', quando), ok, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Annulla'));
    if (gr.value) carica();
  };

  const formProposta = (x, zona, base) => {
    const pr = x.proposta || {}; const g0 = pr.gruppi || [];
    const liv = h('select', {}, h('option', { value: '' }, 'Scegli il livello'), ...Object.entries(LIVELLI).map(([k, l]) => h('option', { value: k, selected: x.livello === k }, l)));
    const corso = h('select', {}, ...corsi.map((id) => h('option', { value: id, selected: id === (pr.prodotto_id || 'standard-1-quadrimestre') }, nomeCorso(id))));
    const g1 = selGruppo(x.sede_id, g0[0] || (x.prova && x.prova.gruppo_id), 'Scegli il gruppo'), g2 = selGruppo(x.sede_id, g0[1], 'Scegli il secondo gruppo');
    const campo2 = campo('Secondo gruppo', g2);
    const dal = h('input', { type: 'date', value: pr.dal || '' });
    const prezzo = h('input', { type: 'number', inputmode: 'decimal', min: '0', step: '1', value: pr.prezzo != null ? String(Number(pr.prezzo)) : '' });
    const tessera = h('input', { type: 'number', inputmode: 'decimal', min: '0', step: '1', value: pr.tessera != null ? String(Number(pr.tessera)) : '' });
    const nota = h('input', { type: 'text', maxlength: 300, value: pr.nota || '', placeholder: 'Facoltativo' });
    const conto = h('div', { class: 'azione' }); const notaTessera = h('p', { class: 'muted' });
    const manda = h('button', { class: 'btn', type: 'button', disabled: true }, 'Manda la proposta');
    let prezzoToccato = pr.prezzo != null, giro = 0;
    prezzo.addEventListener('input', () => { prezzoToccato = true; });
    const due = () => String(corso.value).split('-')[1] === '2';
    const scelti = () => due() ? [g1.value, g2.value] : [g1.value];
    const calcola = async () => {
      campo2.hidden = !due(); manda.disabled = true; const mio = ++giro;
      if (scelti().some((v) => !v)) { conto.replaceChildren(h('p', { class: 'muted' }, 'Scegli il gruppo per vedere il conto.')); return; }
      conto.replaceChildren(h('p', { class: 'muted' }, 'Calcolo…'));
      try { const c = await api.admin.calcolaProposta(scelti(), corso.value, dal.value || null); if (mio !== giro) return;
        if (!prezzoToccato) prezzo.value = String(Number(c.prezzo));
        const haTessera = !!x.tessera_scade_il && x.tessera_scade_il >= c.dal;
        if (tessera.value === '') tessera.value = String(haTessera ? 0 : Number(c.tessera ?? 35));
        notaTessera.textContent = haTessera ? `Ha già la tessera valida fino al ${data(x.tessera_scade_il)}: non va aggiunta.` : 'Non ha una tessera valida: al pagamento viene segnata fino al 31 agosto.';
        conto.replaceChildren(h('p', {}, h('b', {}, `${c.lezioni_rimaste} lezioni su ${c.lezioni_totali}`), ` · dal ${data(c.dal)} al ${data(c.al)}`),
          h('p', { class: 'muted' }, `Listino ${euro(c.listino)} · in proporzione ${euro(c.prezzo)}${c.solo_unica ? ' · sotto i 200 €: solo soluzione unica' : ''}`),
          ...(c.avvisi || []).map((a) => h('p', { class: 'allerta' }, a)));
        manda.disabled = !!c.non_vendibile;
      } catch (e) { if (mio !== giro) return; console.error(e); conto.replaceChildren(h('p', { class: 'allerta' }, e && e.message ? e.message : 'Conto non riuscito. Riprova.')); }
    };
    for (const el of [corso, g1, g2, dal]) el.addEventListener('change', () => { prezzoToccato = false; calcola(); });
    manda.addEventListener('click', async () => { const v = Number(String(prezzo.value).replace(',', '.')), t = Number(String(tessera.value || '0').replace(',', '.'));
      if (!liv.value) { toast('Scegli il livello.'); return; }
      if (prezzo.value === '' || !(v >= 0) || !(t >= 0)) { toast('Controlla gli importi.'); return; }
      await fai(manda, () => api.admin.inviaProposta(x.id, { livello: liv.value, gruppi: scelti(), prodotto: corso.value, dal: dal.value || null, prezzo: v, tessera: t, nota: nota.value.trim() }),
        `Proposta mandata a ${x.nome} ${x.cognome}. Ora avvisa la persona.`)(); });
    zona.replaceChildren(campo('Livello', liv), campo('Corso', corso), campo('Gruppo', g1), campo2, campo('Parte dal (vuoto = dalla prossima lezione)', dal), conto,
      campo('Prezzo del corso (€): correggilo se serve', prezzo), campo('Tessera associativa (€)', tessera), notaTessera, campo('Messaggio per la persona', nota), manda,
      h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Annulla'));
    calcola();
  };

  const riga = (x) => {
    const zona = h('div', { class: 'azione' }); const pr = x.proposta; const tot = pr ? Number(pr.prezzo) + Number(pr.tessera || 0) : 0;
    const indietro = () => h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro');
    const chiudi = () => { const m = h('input', { type: 'text', maxlength: 200, placeholder: 'Es. non è più interessata' }); const ok = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Sì, chiudi la richiesta');
      ok.addEventListener('click', fai(ok, () => api.admin.chiudiProposta(x.id, m.value.trim()), `Richiesta di ${x.nome} ${x.cognome} chiusa.`));
      zona.replaceChildren(campo('Motivo (lo vedi solo tu)', m), ok, indietro()); };
    const base = () => {
      const el = [];
      const bProva = (testo, classe) => h('button', { class: classe, type: 'button', onclick: () => formProva(x, zona, base) }, testo);
      const bProposta = (testo, classe) => h('button', { class: classe, type: 'button', onclick: () => formProposta(x, zona, base) }, testo);
      if (x.stato === 'prova_richiesta') el.push(bProva('Fissa la prova', 'btn'), bProposta('Salta la prova: prepara la proposta', 'link'));
      if (x.stato === 'prova_fissata') el.push(x.prova && x.prova.annullata ? bProva('Fissa un\'altra prova', 'btn')
        : waBottone(x.cellulare, `Ciao ${x.nome}, la tua prova gratuita con Mutina Beach Academy è ${giornoLungo(x.prova.giorno)} alle ${x.prova.inizia}, ${[x.prova.campo, SEDI[x.prova.sede_id]].filter(Boolean).join(', ')}. Ti aspettiamo!`, 'Avvisa su WhatsApp', 'btn vuoto piccolo'),
        x.prova && x.prova.annullata ? null : bProva('Sposta la prova', 'link'));
      if (x.stato === 'in_valutazione') el.push(bProposta('Prepara la proposta', 'btn'), bProva('Fissa un\'altra prova', 'link'));
      if (x.stato === 'proposta_inviata' || x.stato === 'ne_parliamo') {
        el.push(waBottone(x.cellulare, `Ciao ${x.nome}, la tua proposta di corso con Mutina Beach Academy è pronta: aprila nell'app per confermare il posto. ${location.origin}`, pr.giorni >= 3 ? 'Manda il promemoria su WhatsApp' : 'Avvisa su WhatsApp', 'btn vuoto piccolo'));
        if (x.ricevuta_path) { const v = h('button', { class: 'link', type: 'button' }, 'Vedi la ricevuta del bonifico');
          v.addEventListener('click', async () => { v.disabled = true;
            try { const url = await api.admin.ricevuta(x.ricevuta_path); if (!url) { toast('Demo: qui si apre la ricevuta.'); v.disabled = false; return; }
              v.replaceWith(h('a', { class: 'link', href: url, target: '_blank', rel: 'noopener' }, 'Apri la ricevuta (link valido 2 minuti)')); } catch (e) { errore(e); v.disabled = false; } });
          el.push(v); }
        el.push(h('button', { class: 'btn', type: 'button', onclick: () => { let metodo = x.ricevuta_path ? 'bonifico' : 'contanti';
          const ok = h('button', { class: 'btn', type: 'button' }, `Registra il pagamento · ${euro(tot)}`);
          ok.addEventListener('click', async () => { await fai(ok, () => api.admin.confermaAcquisto(x.id, metodo), `${x.nome} ${x.cognome}: iscrizione registrata.`)(); });
          const aRate = h('button', { class: 'link', type: 'button', onclick: async () => { aRate.disabled = true;
            try { const pn = await api.pianoRateProposta(x.id, metodo); if (!pn || !pn.possibile) { toast(`${(pn && pn.motivo) || 'Rate non previste'}.`); aRate.disabled = false; return; }
              const si = h('button', { class: 'btn', type: 'button' }, `Conferma a rate: incassati ${euro(pn.oggi)}`); si.addEventListener('click', async () => { await fai(si, () => api.admin.confermaAcquistoRate(x.id, metodo), `${x.nome} ${x.cognome}: iscrizione a rate registrata.`)(); });
              zona.replaceChildren(h('p', { class: 'muted' }, `A rate, pagato con ${(METODI_SEDE[metodo] || metodo).toLowerCase()}: corso ${euro(pn.totale)} (${euro(pn.corso)} + ${pn.maggiorazione}%). Oggi incassi la prima rata${Number(pn.tessera) ? ' e la tessera' : ''}.`),
                ...pn.rate.map((r) => h('div', { class: 'row' }, h('span', {}, r.numero === 1 ? `Oggi · rata 1${Number(pn.tessera) ? ' + tessera' : ''}` : `Rata ${r.numero} · entro il ${giornoBreve(r.scade_il)}`), h('b', {}, euro(r.numero === 1 ? pn.oggi : r.importo)))), si, indietro()); }
            catch (e) { errore(e); aRate.disabled = false; } } }, 'Paga a rate');
          zona.replaceChildren(h('p', { class: 'muted' }, `Corso ${euro(pr.prezzo)} + tessera ${euro(pr.tessera || 0)}. Dopo la conferma la persona ha l'abbonamento ed entra nel gruppo dal ${data(pr.dal)}.`),
            scelta(METODI_SEDE, metodo, (k) => { metodo = k; }, 'Come ha pagato'), ok, aRate, indietro()); } }, 'Segna pagato'), bProposta('Cambia la proposta', 'link'));
      }
      if (x.stato === 'acquistata') el.push(h('button', { class: 'link', type: 'button', onclick: () => adminScheda(box, x.iscritto_id, ricarica).catch(errore) }, 'Apri la scheda'));
      else el.push(h('button', { class: 'link', type: 'button', onclick: chiudi }, 'Chiudi la richiesta'));
      return el.filter(Boolean);
    };
    zona.append(...base());
    const eta = anni(x.nato_il); const fa = pr ? (pr.giorni <= 0 ? 'Mandata oggi' : pr.giorni === 1 ? 'Mandata ieri' : `Mandata ${pr.giorni} giorni fa`) : '';
    return h('div', { class: 'riga' },
      h('div', { class: 'row' }, x.livello ? nomeConLivello(`${x.cognome} ${x.nome}`, x.livello) : h('b', {}, `${x.cognome} ${x.nome}`), h('span', { class: 'muted' }, SEDI[x.sede_id] || '')),
      h('p', { class: 'muted' }, [x.esperienza, eta != null ? `${eta} anni` : null].filter(Boolean).join(' · ')),
      x.cellulare ? h('a', { class: 'link tel', href: `tel:${String(x.cellulare).replace(/[^+\d]/g, '')}` }, x.cellulare) : h('p', { class: 'allerta' }, 'Senza cellulare'),
      x.minorenne ? h('p', { class: 'allerta' }, `Minorenne · genitore: ${[x.genitore_nome, x.genitore_cellulare].filter(Boolean).join(', ') || 'dati mancanti'}`) : null,
      x.prova && x.stato === 'prova_fissata' && !x.prova.annullata ? h('p', {}, h('b', { class: 'capo' }, `${giornoLungo(x.prova.giorno)} · ${x.prova.inizia}`), ` · ${[x.prova.campo, x.prova.coach ? `con ${x.prova.coach}` : null].filter(Boolean).join(' · ')}`) : null,
      x.prova && x.stato === 'prova_fissata' && x.prova.annullata ? h('p', { class: 'allerta' }, `La lezione della prova (${giornoBreve(x.prova.giorno)}) è stata annullata.`) : null,
      x.prova && x.stato === 'in_valutazione' ? h('p', { class: x.prova.presenza === 'assente' ? 'allerta' : 'muted' }, `Prova del ${giornoBreve(x.prova.giorno)}: ${x.prova.presenza === 'presente' ? 'presente' : x.prova.presenza === 'assente' ? 'assente' : 'presenze non ancora salvate'}`) : null,
      x.iscritto_id && commenti[x.iscritto_id] && x.stato !== 'acquistata' ? h('div', { class: 'feedback-prova' }, h('p', {}, h('b', {}, `🔒 Feedback di ${commenti[x.iscritto_id].da || 'allenatore'}`), commenti[x.iscritto_id].giorno ? h('span', { class: 'muted' }, ` · prova del ${giornoBreve(String(commenti[x.iscritto_id].giorno).slice(0, 10))}`) : null), h('p', {}, commenti[x.iscritto_id].testo))
        : x.stato === 'in_valutazione' ? h('p', { class: 'muted' }, 'Nessun feedback dell\'allenatore sulla prova.') : null,
      pr && x.stato !== 'acquistata' ? h('p', {}, h('b', {}, nomeCorso(pr.prodotto_id))) : null,
      pr && x.stato !== 'acquistata' ? h('p', { class: 'muted' }, `${pr.lezioni} lezioni dal ${data(pr.dal)} · corso ${euro(pr.prezzo)} + tessera ${euro(pr.tessera || 0)}`) : null,
      pr && x.stato !== 'acquistata' ? h('p', { class: pr.giorni >= 3 && !x.ricevuta_path ? 'allerta' : 'muted' }, pr.giorni >= 7 && !x.ricevuta_path ? `${fa}: secondo promemoria` : pr.giorni >= 3 && !x.ricevuta_path ? `${fa}: da richiamare` : fa) : null,
      x.messaggio ? h('p', { class: 'allerta' }, `Ha scritto: ${x.messaggio}`) : x.stato === 'ne_parliamo' ? h('p', { class: 'allerta' }, 'Vorrebbe cambiare qualcosa: da sentire.') : null,
      x.ricevuta_path && x.stato !== 'acquistata' ? h('p', { class: 'ok' }, 'Ha caricato la ricevuta del bonifico.') : null,
      amici[x.iscritto_id] ? h('p', { class: 'ok' }, `Portato da ${amici[x.iscritto_id].da}${amici[x.iscritto_id].premiato ? ' · lezioni omaggio date' : ' · lezione omaggio a tutti e due quando compra'}`)
        : x.stato !== 'acquistata' && x.iscritto_id ? (() => { const z = h('div', { class: 'azione' }); const apri = h('button', { class: 'link', type: 'button' }, 'L\'ha portato un amico?');
            apri.addEventListener('click', () => { const k = h('input', { type: 'text', autocapitalize: 'characters', maxlength: 20, placeholder: 'Codice amico, es. SARA-4821' });
              const ok2 = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Segna');
              ok2.addEventListener('click', () => { if (!k.value.trim()) { toast('Scrivi il codice.'); return; } fai(ok2, () => api.admin.segnaAmico(x.iscritto_id, k.value.trim()), 'Amico segnato: la lezione omaggio arriva quando compra.')(); });
              z.replaceChildren(campo('Codice di chi l\'ha portato', k), ok2, h('button', { class: 'link', type: 'button', onclick: () => z.replaceChildren(apri) }, 'Lascia stare')); });
            z.append(apri); return z; })() : null,
      x.stato === 'acquistata' ? h('p', { class: 'ok' }, `Pagata il ${data(x.acquistata_il)}${x.metodo ? ` (${METODI_SEDE[x.metodo] || x.metodo})` : ''}. Ricorda il tesseramento ASI.`) : null,
      zona);
  };
  const annullata = (x) => x.stato === 'prova_fissata' && x.prova && x.prova.annullata;
  const sezioni = [['PROVE DA FISSARE', (x) => x.stato === 'prova_richiesta' || annullata(x)], ['PROVE FISSATE', (x) => x.stato === 'prova_fissata' && !annullata(x)], ['DA VALUTARE', (x) => x.stato === 'in_valutazione'],
    ['PROPOSTE MANDATE', (x) => x.stato === 'proposta_inviata' || x.stato === 'ne_parliamo'], ['ISCRITTI DA POCO', (x) => x.stato === 'acquistata']];
  const conta = (f) => righe.filter(f).length;
  box.replaceChildren(
    h('div', { class: 'numeri' }, h('div', {}, h('b', {}, conta(sezioni[0][1])), h('span', {}, 'prove da fissare')), h('div', {}, h('b', {}, conta(sezioni[2][1])), h('span', {}, 'da valutare')), h('div', {}, h('b', {}, conta(sezioni[3][1])), h('span', {}, 'in attesa di risposta'))),
    schedaProveNonProseguite(righe),
    ...sezioni.map(([titolo, f]) => { const sue = righe.filter(f); return sue.length ? h('section', { class: 'card' }, h('p', { class: 'hand' }, titolo), h('div', { class: 'lista' }, ...sue.map(riga))) : null; }).filter(Boolean),
    righe.length ? h('p', { class: 'muted' }, 'Con le email automatiche accese la persona viene avvisata da sola a ogni passaggio. "Avvisa su WhatsApp" serve per scriverle di persona.')
      : h('section', { class: 'card' }, h('p', {}, 'Nessuna richiesta aperta.'), h('p', { class: 'muted' }, 'Chi entra nell\'app con un\'email che non è in archivio può chiedere la prova gratuita: la trovi qui.')));
}

async function adminEventi(box, aperto) {
  const lista = await api.admin.eventi();
  const ricarica = (id) => adminEventi(box, id).catch(errore);
  const modulo = (e) => {
    const n = e || { tipo: 'torneo', sede_id: 'modena', iscrizioni_aperte: true, categoria: 'misto' }; let tipo = n.tipo, aperte = !!n.iscrizioni_aperte;
    const c = { nome: h('input', { type: 'text', maxlength: 80, value: n.nome || '' }), sede: h('select', {}, ...Object.entries(SEDI).map(([k, l]) => h('option', { value: k, selected: n.sede_id === k }, l))),
      inizia: h('input', { type: 'datetime-local', value: perCampo(n.inizia) }), finisce: h('input', { type: 'datetime-local', value: perCampo(n.finisce) }),
      quota: h('input', { type: 'number', inputmode: 'decimal', min: '0', step: '1', value: n.quota != null ? String(Number(n.quota)) : '' }), max: h('input', { type: 'number', inputmode: 'numeric', min: '1', step: '1', value: n.max_coppie != null ? String(n.max_coppie) : '' }),
      categoria: h('select', {}, h('option', { value: '' }, 'Non indicata'), ...Object.entries(CATEGORIE).map(([k, l]) => h('option', { value: k, selected: n.categoria === k }, l))),
      descrizione: h('input', { type: 'text', maxlength: 300, value: n.descrizione || '', placeholder: 'Es. set unico a 21, pacco gara per tutti' }), link: h('input', { type: 'url', value: n.link_esterno || '', placeholder: 'https://… (solo se le iscrizioni sono altrove)' }),
      diretta: h('input', { type: 'url', value: n.diretta_url || '', placeholder: 'https://www.youtube.com/live/…' }) };
    const etMax = h('span', {}); const campoMax = h('label', {}, etMax, c.max); const campoFine = campo('Finisce (solo per i camp di più giorni)', c.finisce); const campoCat = campo('Categoria', c.categoria);
    const dip = () => { etMax.textContent = tipo === 'torneo' ? 'Numero massimo di coppie (vuoto = senza limite)' : 'Numero massimo di posti (vuoto = senza limite)'; campoFine.hidden = tipo !== 'camp'; campoCat.hidden = tipo !== 'torneo'; };
    const salva = h('button', { class: 'btn', type: 'button' }, e ? 'Salva le modifiche' : 'Crea l\'evento');
    salva.addEventListener('click', async () => {
      if (!c.nome.value.trim()) { toast('Scrivi il nome dell\'evento.'); return; } if (!c.inizia.value) { toast('Scrivi giorno e ora di inizio.'); return; }
      if (c.link.value.trim() && !/^https:\/\//.test(c.link.value.trim())) { toast('Il link deve iniziare con https://'); return; }
      if (c.diretta.value.trim() && !idYoutube(c.diretta.value.trim())) { toast('Il link della diretta deve essere un video YouTube (es. https://www.youtube.com/live/…).'); return; }
      const riga = { tipo, nome: c.nome.value.trim(), sede_id: c.sede.value, inizia: new Date(c.inizia.value).toISOString(), finisce: tipo === 'camp' && c.finisce.value ? new Date(c.finisce.value).toISOString() : null,
        quota: c.quota.value === '' ? null : Number(c.quota.value), max_coppie: c.max.value === '' ? null : Number(c.max.value), categoria: tipo === 'torneo' ? (c.categoria.value || null) : null,
        descrizione: c.descrizione.value.trim() || null, link_esterno: c.link.value.trim() || null, diretta_url: c.diretta.value.trim() || null, iscrizioni_aperte: aperte };
      salva.disabled = true; try { const r = await api.admin.salvaEvento(e ? e.id : null, riga); toast(e ? 'Evento aggiornato.' : 'Evento creato.'); await ricarica(e ? e.id : r && r.id); } catch (err) { errore(err); salva.disabled = false; } });
    dip();
    return h('section', { class: 'card' }, h('p', { class: 'hand' }, e ? 'MODIFICA L\'EVENTO' : 'NUOVO EVENTO'), e ? null : scelta({ torneo: 'Torneo', camp: 'Camp' }, tipo, (k) => { tipo = k; dip(); }, 'Tipo di evento'),
      campo('Nome', c.nome), campo('Sede', c.sede), campo('Inizia', c.inizia), campoFine, campo('Quota a persona (€)', c.quota), campoMax, campoCat, campo('Descrizione (la leggono gli iscritti)', c.descrizione), campo('Link esterno per iscriversi', c.link), campo('Diretta YouTube (facoltativa): il link della live programmata', c.diretta), h('p', { class: 'muted' }, 'Con il link, l\'app mostra a tutti il riquadro della diretta da una settimana prima fino a fine torneo.'),
      h('p', { class: 'muted' }, 'Iscrizioni dall\'app'), scelta({ si: 'Aperte', no: 'Chiuse' }, aperte ? 'si' : 'no', (k) => { aperte = k === 'si'; }, 'Iscrizioni'), salva,
      h('button', { class: 'link', type: 'button', onclick: () => ricarica(e ? e.id : null) }, 'Annulla'));
  };
  if (aperto === 'nuovo') { box.replaceChildren(modulo(null)); return; }
  const ev = aperto ? lista.find((x) => x.id === aperto) : null;
  if (ev) {
    const righe = (await api.admin.iscrittiEvento(ev.id)).filter((r) => !r.ritirata); const torneo = ev.tipo === 'torneo';
    const fai = (b, azione, messaggio) => async () => { b.disabled = true; try { await azione(); toast(messaggio); await ricarica(ev.id); } catch (e) { errore(e); b.disabled = false; } };
    const nomeDi = (r) => r.iscritti ? `${r.iscritti.cognome} ${r.iscritti.nome}` : (r.nome_esterno || 'Senza nome');
    const telDi = (r) => r.iscritti ? r.iscritti.cellulare : r.cellulare_esterno;
    const compagnoDi = (r) => { const o = r.compagno_id ? righe.find((x) => x.id === r.compagno_id) : null; return o ? nomeDi(o) : r.compagno_nome; };
    const riga = (r) => { const zona = h('div', { class: 'azione' });
      const base = () => { const el = [];
        if (r.in_lista_attesa) { const b = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Fai entrare'); b.addEventListener('click', fai(b, () => api.admin.eventoAmmetti(r.id), `${nomeDi(r)}: dentro.`)); el.push(b); }
        else if (!r.pagata) { if (r.ricevuta_path) { const v = h('button', { class: 'link', type: 'button' }, 'Vedi la ricevuta del bonifico');
            v.addEventListener('click', async () => { v.disabled = true; try { const url = await api.admin.ricevuta(r.ricevuta_path); if (!url) { toast('Demo: qui si apre la ricevuta.'); v.disabled = false; return; }
              v.replaceWith(h('a', { class: 'link', href: url, target: '_blank', rel: 'noopener' }, 'Apri la ricevuta (link valido 2 minuti)')); } catch (e) { errore(e); v.disabled = false; } }); el.push(v); }
          el.push(h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { let metodo = r.ricevuta_path ? 'bonifico' : 'contanti'; const ok = h('button', { class: 'btn', type: 'button' }, `Registra ${ev.quota != null ? euro(ev.quota) : 'il pagamento'}`);
            ok.addEventListener('click', fai(ok, () => api.admin.eventoPagato(r.id, metodo), `${nomeDi(r)}: quota pagata.`));
            zona.replaceChildren(scelta(METODI_SEDE, metodo, (k) => { metodo = k; }, 'Come ha pagato'), ok, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro')); } }, 'Segna pagato')); }
        el.push(h('button', { class: 'link', type: 'button', onclick: () => { const no = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Ritira e basta'); no.addEventListener('click', fai(no, () => api.admin.eventoRitira(r.id, false), `${nomeDi(r)}: ritirato.`));
          const si = r.pagata && r.iscritto_id && torneo ? h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Ritira e lascia un ingresso per il prossimo torneo') : null; if (si) si.addEventListener('click', fai(si, () => api.admin.eventoRitira(r.id, true), `${nomeDi(r)}: ritirato, con un ingresso da parte.`));
          zona.replaceChildren(...[si, no, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro')].filter(Boolean)); } }, 'Ritira'));
        return el; };
      zona.append(...base());
      return h('div', { class: 'riga' }, h('div', { class: 'row' }, r.iscritti ? nomeConLivello(nomeDi(r), r.iscritti.livello) : h('span', { class: 'chi' }, h('b', {}, nomeDi(r)), h('span', { class: 'targa mini vuota' }, 'Non iscritto')),
          h('span', { class: r.pagata ? 'ok' : 'allerta' }, r.in_lista_attesa ? 'In attesa' : r.pagata ? `Pagato${r.metodo ? ` · ${METODI_SEDE[r.metodo] || r.metodo}` : r.nota ? ' · ingresso' : ''}` : 'Da pagare')),
        torneo ? h('p', { class: 'muted' }, compagnoDi(r) ? `Con ${compagnoDi(r)}` : 'Cerca compagno') : null,
        r.nota && /Tally/.test(r.nota) ? h('p', { class: 'muted' }, r.nota) : null,
        telDi(r) ? h('a', { class: 'link tel', href: `tel:${String(telDi(r)).replace(/[^+\d]/g, '')}` }, telDi(r)) : null,
        r.ricevuta_path && !r.pagata ? h('p', { class: 'ok' }, 'Ha caricato la ricevuta.') : null, zona); };
    const dentro = righe.filter((r) => !r.in_lista_attesa), attesa = righe.filter((r) => r.in_lista_attesa), pagati = dentro.filter((r) => r.pagata).length;
    const zonaAgg = h('div', { class: 'azione' }); const apriAgg = h('button', { class: 'link', type: 'button' }, 'Aggiungi una persona a mano');
    apriAgg.addEventListener('click', () => { const nome = h('input', { type: 'text', maxlength: 80 }), cell = h('input', { type: 'tel', inputmode: 'tel' }), comp = h('input', { type: 'text', maxlength: 80, placeholder: 'Vuoto = cerca compagno' });
      const ok = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Aggiungi'); ok.addEventListener('click', async () => { if (!nome.value.trim()) { toast('Scrivi nome e cognome.'); return; }
        await fai(ok, () => api.admin.eventoAggiungi(ev.id, { nome: nome.value.trim(), cell: cell.value.trim(), compagno: comp.value.trim(), cerca: torneo && !comp.value.trim() }), 'Persona aggiunta.')(); });
      zonaAgg.replaceChildren(...[campo('Nome e cognome', nome), campo('Cellulare', cell), torneo ? campo('Compagno', comp) : null, ok, h('button', { class: 'link', type: 'button', onclick: () => zonaAgg.replaceChildren(apriAgg) }, 'Annulla')].filter(Boolean)); });
    zonaAgg.append(apriAgg);
    const csv = h('button', { class: 'link', type: 'button', onclick: () => { const q = (v) => `"${String(v ?? '').replace(/"/g, '""')}"`;
      const testo = [['Nome', 'Cellulare', 'Compagno', 'Stato', 'Pagato'].map(q).join(';'), ...righe.map((r) => [nomeDi(r), telDi(r) || '', compagnoDi(r) || '', r.in_lista_attesa ? 'Lista d\'attesa' : 'Iscritto', r.pagata ? 'Sì' : 'No'].map(q).join(';'))].join('\r\n');
      const a = h('a', { href: URL.createObjectURL(new Blob(['﻿' + testo], { type: 'text/csv;charset=utf-8' })), download: `${ev.nome.replace(/[^\w]+/g, '-')}.csv` }); document.body.append(a); a.click(); a.remove(); } }, 'Scarica l\'elenco (Excel)');
    const modifica = h('div', { class: 'pagina' }); const apriMod = h('button', { class: 'link', type: 'button', onclick: () => modifica.replaceChildren(modulo(ev)) }, 'Modifica l\'evento');
    box.replaceChildren(...[h('button', { class: 'link', type: 'button', onclick: () => ricarica(null) }, '‹ Tutti gli eventi'), h('h2', {}, ev.nome), torneo ? h('button', { class: 'btn vuoto', type: 'button', onclick: () => adminTabellone(box, ev, () => ricarica(ev.id)).catch(errore) }, 'Gironi, tabellone e risultati') : null,
      h('p', { class: 'muted' }, [quandoEvento(ev), SEDI[ev.sede_id], ev.quota != null ? `${euro(ev.quota)} a persona` : null, ev.iscrizioni_aperte ? 'iscrizioni aperte' : 'iscrizioni chiuse'].filter(Boolean).join(' · ')),
      ev.link_esterno ? h('p', { class: 'allerta' }, 'Le iscrizioni di questo evento sono su un modulo esterno: qui non arrivano.') : null,
      h('div', { class: 'numeri' }, h('div', {}, h('b', {}, torneo ? `${Math.ceil(dentro.length / 2)}${ev.max_coppie ? `/${ev.max_coppie}` : ''}` : `${dentro.length}${ev.max_coppie ? `/${ev.max_coppie}` : ''}`), h('span', {}, torneo ? 'coppie' : 'iscritti')),
        h('div', {}, h('b', {}, `${pagati}/${dentro.length}`), h('span', {}, 'hanno pagato')), h('div', {}, h('b', {}, ev.quota != null ? euro(pagati * Number(ev.quota)) : '–'), h('span', {}, 'incassati'))),
      h('section', { class: 'card' }, h('p', { class: 'hand' }, 'ISCRITTI'), dentro.length ? h('div', { class: 'lista' }, ...dentro.map(riga)) : h('p', { class: 'muted' }, 'Ancora nessuno.'), zonaAgg, righe.length ? csv : null),
      attesa.length ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LISTA D\'ATTESA'), h('div', { class: 'lista' }, ...attesa.map(riga))) : null, apriMod, modifica].filter(Boolean));
    return;
  }
  const adesso = Date.now(); const futuri = lista.filter((e) => new Date(e.finisce || e.inizia).getTime() > adesso - 864e5).sort((x, y) => new Date(x.inizia) - new Date(y.inizia)), passati = lista.filter((e) => !futuri.includes(e)).sort((x, y) => new Date(y.inizia) - new Date(x.inizia));
  const voce = (e) => h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, e.nome), h('span', { class: 'muted' }, e.tipo === 'torneo' ? 'Torneo' : 'Camp')),
    h('p', { class: 'muted' }, [quandoEvento(e), SEDI[e.sede_id], e.link_esterno ? 'iscrizioni su modulo esterno' : e.iscrizioni_aperte ? 'iscrizioni aperte' : 'iscrizioni chiuse'].filter(Boolean).join(' · ')),
    e.link_esterno ? null : h('p', {}, `${e.iscritti} ${e.iscritti === 1 ? 'iscritto' : 'iscritti'} · ${e.pagati} ${e.pagati === 1 ? 'ha pagato' : 'hanno pagato'}${e.attesa ? ` · ${e.attesa} in lista d'attesa` : ''}`),
    h('button', { class: 'link', type: 'button', onclick: () => ricarica(e.id) }, 'Apri'));
  box.replaceChildren(...[h('button', { class: 'btn vuoto', type: 'button', onclick: () => ricarica('nuovo') }, 'Nuovo torneo o camp'), schedaCanaleYoutube(), schedaAtletiMba(),
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'IN PROGRAMMA'), futuri.length ? h('div', { class: 'lista' }, ...futuri.map(voce)) : h('p', { class: 'muted' }, 'Nessun evento in programma. Creane uno: gli iscritti lo vedono nella loro pagina e si iscrivono da lì.')),
    passati.length ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PASSATI'), h('div', { class: 'lista' }, ...passati.slice(0, 10).map(voce))) : null,
    schedaMutiners(true), schedaCalendario(true),
    h('p', { class: 'muted' }, 'Gironi, tabellone e risultati: apri un torneo e tocca "Gironi, tabellone e risultati".')].filter(Boolean));
}

async function schedaEmail(zona) {
  let s;
  try { s = await api.admin.emailStato(); } catch (e) { console.error(e); zona.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'EMAIL AUTOMATICHE'), h('p', { class: 'muted' }, 'Non ancora installate: serve il file 20.'))); return; }
  const ricarica = () => schedaEmail(zona).catch(errore);
  const fai = (b, azione, messaggio) => async () => { b.disabled = true; try { const r = await azione(); toast(typeof messaggio === 'function' ? messaggio(r) : messaggio); await ricarica(); } catch (e) { errore(e); b.disabled = false; } };
  const spedisci = async () => { const r = await api.admin.emailInvia(); if (r.fallite) throw new Error(`Spedite ${r.inviate}, non riuscite ${r.fallite}: ${r.problema || 'motivo non indicato'}`); return r; };
  const prova = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Mandami un\'email di prova');
  prova.addEventListener('click', fai(prova, async () => { const a = await api.admin.emailProva(); await spedisci(); return a; }, (a) => `Email di prova spedita a ${a}. Controlla la posta (anche lo spam).`));
  const invia = h('button', { class: 'btn vuoto piccolo', type: 'button' }, `Invia adesso (${s.in_coda} in attesa)`);
  invia.addEventListener('click', fai(invia, spedisci, (r) => `Spedite ${r.inviate}.`));
  const resp = h('input', { type: 'checkbox', checked: s.al_responsabile });
  resp.addEventListener('change', async () => { try { await api.admin.emailImposta(s.attive, resp.checked); toast(resp.checked ? 'Gli avvisi ti arrivano anche via email.' : 'Gli avvisi restano solo nell\'app.'); await ricarica(); } catch (e) { errore(e); } });
  zona.replaceChildren(h('section', { class: 'card' }, ...[h('p', { class: 'hand' }, 'EMAIL AUTOMATICHE'),
    h('p', { class: 'muted' }, 'Prova fissata, proposta pronta, lezione annullata, sostituzioni, certificato e tessera FIPAV: l\'app avvisa da sola iscritti e allenatori.'),
    scelta({ si: 'Accese', no: 'Spente' }, s.attive ? 'si' : 'no', async (k) => { try { await api.admin.emailImposta(k === 'si', s.al_responsabile); toast(k === 'si' ? 'Email accese: da ora partono da sole.' : 'Email spente.'); await ricarica(); } catch (e) { errore(e); } }, 'Email automatiche'),
    s.attive ? null : h('p', { class: 'allerta' }, 'Sono spente: non parte niente. Prima di accenderle manda un\'email di prova.'),
    h('label', { class: 'spunta' }, resp, h('span', {}, 'Manda anche a me, via email, gli avvisi per il responsabile.')),
    h('p', { class: 'muted' }, `Negli ultimi 7 giorni: ${s.inviate_7_giorni} spedite${Number(s.fallite) ? `, ${s.fallite} non riuscite` : ''}.`),
    prova, Number(s.in_coda) > 0 ? invia : null,
    s.ultime && s.ultime.length ? h('div', { class: 'lista' }, ...s.ultime.map((x) => h('div', { class: 'riga' }, h('div', { class: 'row' }, h('span', {}, x.oggetto), h('span', { class: x.errore ? 'allerta' : x.inviata ? 'ok' : 'muted' }, x.errore ? 'Non riuscita' : x.inviata ? 'Spedita' : 'In attesa')),
      h('p', { class: 'muted' }, `${x.a} · ${dataOra(x.creata_il)}${x.errore ? ` · ${x.errore}` : ''}`)))) : null].filter(Boolean)));
}

// Da un avviso alla sezione dove si sistema la cosa.
const sezioneAvviso = (t) => /FIPAV/i.test(t) ? 'fipav' : /Evento/i.test(t) ? 'eventi' : /prova|Proposta|Iscrizione|iscritto|abbonamento/i.test(t) ? 'nuovi'
  : /Rata|Pagamento|Pak 11/i.test(t) ? 'rinnovi' : /Certificato/i.test(t) ? 'iscritti' : /Codice/i.test(t) ? 'promo' : /Lezione|Sostituzione|Posto/i.test(t) ? 'lezioni' : null;
const vaiASezione = (k) => { const b = [...document.querySelectorAll('nav button')].find((x) => x.textContent.startsWith(SCHEDE_ADMIN[k][0])); if (b) { b.click(); window.scrollTo({ top: 0, behavior: 'smooth' }); } };
async function adminAvvisi(box) {
  const avvisi = await api.admin.avvisi();
  const sost = h('div', { class: 'pagina' }), posta = h('div', { class: 'pagina' });
  box.replaceChildren(sost, h('section', { class: 'card' }, h('p', { class: 'hand' }, 'AVVISI'),
    h('div', { class: 'lista' }, ...(avvisi.length ? avvisi.map((a) => { const dove = sezioneAvviso(a.titolo);
      const dentro = [h('div', { class: 'row' }, h('b', {}, a.titolo), h('span', { class: 'muted' }, dataOra(a.creata_il))), a.testo ? h('p', { class: 'muted' }, a.testo) : null,
        dove ? h('span', { class: 'link' }, `Apri ${SCHEDE_ADMIN[dove][0]} ›`) : null];
      return dove ? h('button', { type: 'button', class: a.letta_il ? 'riga cliccabile' : 'riga nuova cliccabile', onclick: () => vaiASezione(dove) }, ...dentro)
        : h('div', { class: a.letta_il ? 'riga' : 'riga nuova' }, ...dentro); })
      : [h('p', { class: 'muted' }, 'Nessun avviso.')]))), posta);
  await schedaSostituzioni(sost);
  await schedaEmail(posta);
  const prom = h('div', {}); posta.after(prom); await schedaPromemoria(prom);
  prom.after(schedaNotifiche(), schedaBacheca(true));
  if (avvisi.some((a) => !a.letta_il)) {
    api.admin.avvisiLetti().catch((e) => console.error(e));
    const voce = document.querySelector('nav button[aria-pressed=true]'); if (voce) voce.textContent = 'Avvisi';
  }
}

async function adminAvvisoEvidenza(zona) {
  const a = await api.avvisoEvidenza().catch((e) => { console.error(e); return null; });
  const titolo = h('input', { type: 'text', maxlength: 80, value: a ? a.titolo : '', placeholder: 'Domani a Mutina c\'è la Serie A' });
  const testo = h('textarea', { rows: 5, maxlength: 600 }); testo.value = a ? a.testo : '';
  const fine = h('input', { type: 'datetime-local' });
  if (a && a.fino_al) { const d = new Date(a.fino_al); if (!isNaN(d)) fine.value = new Date(d.getTime() - d.getTimezoneOffset() * 6e4).toISOString().slice(0, 16); }
  const salva = h('button', { class: 'btn', type: 'button' }, a ? 'Aggiorna l\'avviso' : 'Pubblica l\'avviso');
  salva.addEventListener('click', async () => { if (!titolo.value.trim()) { toast('Scrivi il titolo.'); return; } salva.disabled = true;
    try { await api.salvaAvvisoEvidenza({ titolo: titolo.value.trim(), testo: testo.value.trim(), fino_al: fine.value ? new Date(fine.value).toISOString() : '' }); toast('Avviso pubblicato: lo vedono tutti in cima all\'app.'); await adminAvvisoEvidenza(zona); }
    catch (e) { errore(e); salva.disabled = false; } });
  const togli = a ? h('button', { class: 'link', type: 'button' }, 'Togli l\'avviso') : null;
  if (togli) togli.addEventListener('click', async () => { togli.disabled = true; try { await api.salvaAvvisoEvidenza(null); toast('Avviso tolto.'); await adminAvvisoEvidenza(zona); } catch (e) { errore(e); togli.disabled = false; } });
  const scaduto = a && a.fino_al && new Date(a.fino_al) < new Date();
  zona.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'AVVISO IN EVIDENZA'),
    h('p', { class: 'muted' }, 'Compare in cima all\'app per iscritti, allenatori e nuovi, fino alla data che scegli. Un avviso alla volta.'),
    a ? h('p', { class: scaduto ? 'allerta' : 'ok' }, scaduto ? 'L\'avviso è scaduto: non si vede più.' : 'In questo momento l\'avviso si vede.') : null,
    campo('Titolo', titolo), campo('Testo (vai a capo per fare più righe)', testo), campo('Si vede fino a', fine), salva, togli));
}

async function adminPromo(box) {
  const sopra = h('div'), sotto = h('div'), avv = h('div');
  box.replaceChildren(avv, sopra, sotto);
  await adminAvvisoEvidenza(avv);
  await adminPromoEarly(sopra);
  await adminCodici(sotto);
}

const PREMI = { lezione_gratuita: 'Lezione gratuita', buono_euro: 'Buono in euro', ingresso_torneo: 'Ingresso torneo' };
async function adminCodici(box) {
  let dati, persone = [], gruppi = [];
  try { [dati, persone, gruppi] = await Promise.all([api.admin.codiciEPremi(), api.admin.iscritti(), api.admin.gruppi()]); }
  catch (e) { console.error(e); box.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'CODICI E PREMI'), h('p', { class: 'muted' }, 'Per usare questa parte va eseguito il file 22 su Supabase.'))); return; }
  const ricarica = () => adminCodici(box);
  // scegli una persona: si scrive il nome e si tocca quella giusta
  const scegliPersona = (etichetta, cambia) => {
    const cerca = h('input', { type: 'search', placeholder: 'Scrivi il nome' }), trovati = h('div', { class: 'lista' }), scelta1 = h('p', { class: 'muted', hidden: true });
    cerca.addEventListener('input', () => { const q = cerca.value.trim().toLowerCase();
      const r = q.length < 2 ? [] : persone.filter((x) => `${x.cognome} ${x.nome}`.toLowerCase().includes(q) || `${x.nome} ${x.cognome}`.toLowerCase().includes(q)).slice(0, 6);
      trovati.replaceChildren(...r.map((x) => h('button', { class: 'link', type: 'button', onclick: () => { cambia(x.id); scelta1.hidden = false; scelta1.textContent = `Scelto: ${x.cognome} ${x.nome}`; cerca.value = ''; trovati.replaceChildren(); } }, `${x.cognome} ${x.nome}`))); });
    return h('div', {}, campo(etichetta, cerca), trovati, scelta1);
  };
  const campiPremio = (stato) => {
    const importo = h('input', { type: 'number', inputmode: 'decimal', min: '1', step: '1', placeholder: 'es. 20' }); const ci = campo('Di quanti euro', importo); ci.hidden = stato.tipo !== 'buono_euro';
    importo.addEventListener('input', () => { stato.importo = Number(String(importo.value).replace(',', '.')) || null; });
    return [scelta(PREMI, stato.tipo, (k) => { stato.tipo = k; ci.hidden = k !== 'buono_euro'; }, 'Cosa regala'), ci];
  };

  // ---- premi da usare
  const rigaPremio = (x) => {
    const zona = h('div', { class: 'azione' });
    const chiuso = () => zona.replaceChildren(...[
      x.tipo === 'lezione_gratuita' ? h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: prenota }, 'Prenota la lezione') : null,
      h('button', { class: x.tipo === 'lezione_gratuita' ? 'link' : 'btn vuoto piccolo', type: 'button', onclick: async (e) => { e.target.disabled = true; try { await api.admin.segnaPremio(x.id, true); toast('Premio segnato come usato.'); await ricarica(); } catch (er) { errore(er); e.target.disabled = false; } } }, 'Segna usato'),
      h('button', { class: 'link', type: 'button', onclick: async (e) => { e.target.disabled = true; try { await api.admin.togliPremio(x.id); toast('Premio tolto.'); await ricarica(); } catch (er) { errore(er); e.target.disabled = false; } } }, 'Togli')].filter(Boolean));
    const prenota = () => {
      const gr = h('select', {}, h('option', { value: '' }, 'Scegli il gruppo'), ...gruppi.map((g) => h('option', { value: g.id }, `${GIORNI[g.giorno] || ''} ${String(g.inizia || '').slice(0, 5)} · ${SEDI[g.sede_id] || g.sede_id}`)));
      const quando = h('select', {}, h('option', { value: '' }, 'Prima scegli il gruppo'));
      gr.addEventListener('change', async () => { quando.replaceChildren(h('option', { value: '' }, 'Carico…')); if (!gr.value) return;
        try { const d = await api.admin.prossimeLezioni(gr.value); quando.replaceChildren(...(d.length ? d.map((y) => h('option', { value: y.giorno, disabled: !(y.liberi > 0) }, `${giornoLungo(y.giorno)} · ${y.liberi > 0 ? `${y.liberi} ${y.liberi === 1 ? 'posto' : 'posti'}` : 'pieno'}`)) : [h('option', { value: '' }, 'Nessuna lezione in arrivo')])); }
        catch (e) { errore(e); } });
      const si = h('button', { class: 'btn', type: 'button', onclick: async () => { if (!gr.value || !quando.value) { toast('Scegli gruppo e giorno.'); return; } si.disabled = true;
        try { await api.admin.prenotaGratuita(x.id, gr.value, quando.value); toast(`${x.nome} è in lezione ${giornoLungo(quando.value)}. Premio usato.`); await ricarica(); } catch (e) { errore(e); si.disabled = false; } } }, 'Conferma la lezione');
      zona.replaceChildren(campo('Gruppo', gr), campo('Giorno', quando), si, h('button', { class: 'link', type: 'button', onclick: chiuso }, 'Chiudi'));
    };
    chiuso();
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, `${x.cognome} ${x.nome}`), h('b', {}, x.premio)),
      h('p', { class: 'muted' }, [x.descrizione, x.codice ? `codice ${x.codice}` : null, x.scade_il ? `fino al ${giornoBreve(x.scade_il)}` : null].filter(Boolean).join(' · ')), zona);
  };
  const nuovoPremio = { iscritto: null, tipo: 'lezione_gratuita', importo: null };
  const perche = h('input', { type: 'text', maxlength: 80, placeholder: 'es. Primo posto al torneo di Natale' });
  const dai = h('button', { class: 'btn', type: 'button', onclick: async () => {
    if (!nuovoPremio.iscritto) { toast('Scegli la persona.'); return; }
    if (nuovoPremio.tipo === 'buono_euro' && !(nuovoPremio.importo > 0)) { toast('Scrivi di quanti euro è il buono.'); return; }
    dai.disabled = true;
    try { await api.admin.daiPremio({ ...nuovoPremio, descrizione: perche.value.trim() }); toast('Premio dato: lo vede nella sua app.'); await ricarica(); } catch (e) { errore(e); dai.disabled = false; }
  } }, 'Dai il premio');

  // ---- codici
  const rigaCodice = (c) => h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, c.codice), h('span', { class: c.chiuso ? 'allerta' : 'muted' }, c.chiuso ? 'Chiuso' : c.premio)),
    h('p', { class: 'muted' }, [c.descrizione, c.proprietario ? `codice amico di ${c.proprietario}` : null, c.solo_non_iscritti ? 'solo per chi è nuovo' : null,
      `usato ${c.usato_da.length}${c.max_utilizzi ? ` su ${c.max_utilizzi}` : ''} ${c.usato_da.length === 1 && !c.max_utilizzi ? 'volta' : 'volte'}`, c.scade_il ? `fino al ${giornoBreve(c.scade_il)}` : null].filter(Boolean).join(' · ')),
    c.usato_da.length ? h('p', { class: 'muted' }, `Da: ${c.usato_da.join(', ')}`) : null,
    h('div', { class: 'azione' }, h('button', { class: 'link', type: 'button', onclick: async (e) => { const era = c.chiuso; e.target.disabled = true; try { await api.admin.chiudiCodice(c.codice, !era); toast(era ? 'Codice riaperto.' : 'Codice chiuso: non si può più usare.'); await ricarica(); } catch (er) { errore(er); e.target.disabled = false; } } }, c.chiuso ? 'Riapri' : 'Chiudi il codice')));
  const nuovoCodice = { tipo: 'lezione_gratuita', importo: null, proprietario: null };
  const parola = h('input', { type: 'text', autocapitalize: 'characters', maxlength: 24, placeholder: 'es. NATALE26' }), descr = h('input', { type: 'text', maxlength: 80, placeholder: 'es. Premio torneo di Natale' });
  const volte = h('input', { type: 'number', inputmode: 'numeric', min: '1', step: '1', placeholder: 'vuoto = senza limite' }), fino = h('input', { type: 'date' });
  const soloNuovi = h('input', { type: 'checkbox' });
  const crea = h('button', { class: 'btn', type: 'button', onclick: async () => {
    if (parola.value.trim().length < 3) { toast('Scrivi il codice: almeno 3 lettere o numeri.'); return; }
    if (nuovoCodice.tipo === 'buono_euro' && !(nuovoCodice.importo > 0)) { toast('Scrivi di quanti euro è il buono.'); return; }
    crea.disabled = true;
    try { const k = await api.admin.salvaCodice({ codice: parola.value, descrizione: descr.value.trim(), tipo: nuovoCodice.tipo, importo: nuovoCodice.importo, max_utilizzi: volte.value ? Number(volte.value) : null, scade_il: fino.value || null, solo_non_iscritti: soloNuovi.checked, proprietario: nuovoCodice.proprietario });
      toast(`Codice ${k} pronto.`); await ricarica(); } catch (e) { errore(e); crea.disabled = false; }
  } }, 'Crea il codice');

  box.replaceChildren(
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PREMI DA USARE'),
      h('p', { class: 'muted' }, 'Lezioni gratuite, buoni e ingressi torneo che le persone hanno e non hanno ancora usato. Il buono si scala da solo dal rinnovo pagato in app; l\'ingresso torneo alla prossima iscrizione a un torneo.'),
      dati.premi.length ? h('div', { class: 'lista' }, ...dati.premi.map(rigaPremio)) : h('p', { class: 'muted' }, 'Nessun premio in giro.'),
      h('h2', {}, 'Dai un premio'), scegliPersona('A chi', (id) => { nuovoPremio.iscritto = id; }), ...campiPremio(nuovoPremio), campo('Perché (lo legge la persona)', perche), dai,
      formGratuitaNuovo(ricarica)),
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'CODICI'),
      h('p', { class: 'muted' }, 'Chi scrive il codice nella sua app riceve il premio, una volta sola.'),
      dati.codici.length ? h('div', { class: 'lista' }, ...dati.codici.map(rigaCodice)) : h('p', { class: 'muted' }, 'Ancora nessun codice.'),
      h('h2', {}, 'Nuovo codice'), campo('Codice', parola), ...campiPremio(nuovoCodice), campo('Descrizione (la legge chi lo usa)', descr),
      campo('Quante persone possono usarlo', volte), campo('Vale fino al', fino),
      h('label', { class: 'spunta' }, soloNuovi, h('span', {}, 'Solo per chi non ha mai fatto un corso con noi')),
      scegliPersona('Codice amico di (facoltativo)', (id) => { nuovoCodice.proprietario = id; }), crea));
}

// Gironi, tabellone e risultati di un torneo. "capo" = il responsabile, che scrive i punteggi.
const FORMULE_PARTITA = { set21: 'Un set a 21', due_su_tre_15: 'Due set su tre a 15, con i vantaggi', primo_a_16: 'Vince chi arriva prima a 16' };
// Come si dividono le coppie dopo i gironi: [chiave, descrizione, [[tabellone, dalla posizione, alla posizione], ...]]
const SCHEMI_TABELLONI = [
  ['gsb', 'Gold le 1ª, Silver le 2ª, Bronze le 3ª', [['Gold', 1, 1], ['Silver', 2, 2], ['Bronze', 3, 3]]],
  ['gsb4', 'Gold le 1ª, Silver le 2ª, Bronze le 3ª e 4ª', [['Gold', 1, 1], ['Silver', 2, 2], ['Bronze', 3, 4]]],
  ['gs', 'Gold le 1ª, Silver le 2ª', [['Gold', 1, 1], ['Silver', 2, 2]]],
  ['gs2', 'Gold le prime 2, Silver la 3ª e 4ª', [['Gold', 1, 2], ['Silver', 3, 4]]],
  ['gsb2', 'Gold le prime 2, Silver le 3ª, Bronze le 4ª', [['Gold', 1, 2], ['Silver', 3, 3], ['Bronze', 4, 4]]],
  ...[1, 2, 3, 4].map((n) => [`u${n}`, n === 1 ? 'Un tabellone solo con le 1ª di ogni girone' : `Un tabellone solo con le prime ${n} di ogni girone`, [['', 1, n]]])];
// Gli schemi che hanno senso con i gironi di questo torneo (tutti, se i gironi non ci sono ancora).
function schemiPossibili(v) {
  if (!(v.gironi || []).length) return SCHEMI_TABELLONI;
  const piu = Math.max(...v.gironi.map((g) => (g.classifica || []).length));
  const conta = (da, a) => v.gironi.reduce((n, g) => n + (g.classifica || []).filter((c) => c.posizione >= da && c.posizione <= a).length, 0);
  return SCHEMI_TABELLONI
    .filter(([, , t]) => t.every(([, da, a]) => da <= piu && (t.length === 1 || a <= piu || da === Math.min(a, piu)) && conta(da, a) >= 2))
    .filter(([, , t], i, tutti) => { const firma = (x) => x.map(([n, da, a]) => `${n}${da}-${Math.min(a, piu)}`).join(); return tutti.findIndex(([, , y]) => firma(y) === firma(t)) === i; });
}
const NOMI_TURNO = { 1: 'Finale', 2: 'Semifinali', 4: 'Quarti di finale', 8: 'Ottavi di finale', 16: 'Sedicesimi di finale', 32: 'Trentaduesimi di finale' };
// L'ordine delle teste di serie, come nel database: 1-2, poi 1-4-2-3, poi 1-8-4-5-2-7-3-6...
const ordineTabellone = (s) => { let o = [1, 2]; while (o.length < s) { const n = o.length * 2; o = o.flatMap((x) => [x, n + 1 - x]); } return o; };

// Prima che il tabellone esista: come sarebbe se i gironi finissero adesso (con la divisione scelta dal responsabile).
function tabelloniPrevisti(v) {
  const sch = SCHEMI_TABELLONI.find(([k]) => k === (v.evento || {}).schema_tabelloni);
  if (!sch || !(v.gironi || []).length) return null;
  const righe = v.gironi.flatMap((g) => (g.classifica || []).map((c) => ({ ...c, girone: g.nome })));
  return sch[2].map(([nome, da, a]) => {
    const teste = righe.filter((c) => c.posizione >= da && c.posizione <= a)
      .sort((x, y) => x.posizione - y.posizione || y.vinte - x.vinte || (y.fatti - y.subiti) - (x.fatti - x.subiti) || y.fatti - x.fatti || String(x.girone).localeCompare(String(y.girone)));
    const q = teste.length; if (q < 2) return null;
    let s = 2; while (s < q) s *= 2;
    const o = ordineTabellone(s);
    const chi = (k) => k <= q ? { nome: teste[k - 1].nome, seme: `${teste[k - 1].posizione}ª girone ${teste[k - 1].girone}` } : null;
    const turni = [];
    for (let t = s / 2; t >= 1; t /= 2) turni.push({ turno: t, nome: NOMI_TURNO[t] || 'Primo turno', partite: Array.from({ length: t }, (_, i) => ({ id: `prev-${nome}-${t}-${i + 1}`, posto: i + 1, a: null, b: null, punti_a: null, punti_b: null, previsto: true })) });
    turni[0].partite.forEach((p, i) => { const A = chi(o[2 * i]), B = chi(o[2 * i + 1]); p.a = A.nome; p.seme_a = A.seme; if (B) { p.b = B.nome; p.seme_b = B.seme; } else p.passa_da_sola = true; });
    if (turni.length > 1) turni[0].partite.forEach((p, i) => { if (!p.passa_da_sola) return; const su = turni[1].partite[Math.floor(i / 2)];
      if (i % 2 === 0) { su.a = p.a; su.seme_a = p.seme_a; } else { su.b = p.a; su.seme_b = p.seme_a; } });
    return { nome, turni, previsto: true, classifica: [],
      terzo_posto: s >= 4 ? { id: `prev-${nome}-terzo`, a: null, b: null, punti_a: null, punti_b: null, previsto: true, passa_da_sola: s === 4 && q === 3 } : null };
  }).filter(Boolean);
}

// Il programma: ogni partita con il suo numero (P1, P2...), da dove arrivano le coppie e, se il responsabile ha scritto
// campi e minuti, l'orario e il campo indicativi. Gli orari si spostano da soli se si va in ritardo.
function programmaTorneo(v, tabelloni) {
  const ev = v.evento || {}, campi = Number(ev.campi) || 0, minuti = Number(ev.minuti_partita) || 0;
  const voci = [], chiave = {};
  const metti = (x, extra) => { const w = { x, ...extra }; voci.push(w); return w; };
  const gir = v.gironi || [];
  const giri = [...new Set(gir.flatMap((g) => (g.partite || []).map((p) => p.turno || 1)))].sort((a, b) => a - b);
  for (const t of giri) for (const g of gir) for (const p of (g.partite || []).filter((y) => (y.turno || 1) === t)) metti(p, { fase: 'girone', dove: `Girone ${g.nome}` });
  const tabs = tabelloni || [];
  const turni = [...new Set(tabs.flatMap((t) => (t.turni || []).map((u) => u.turno)))].sort((a, b) => b - a);
  for (const T of turni) {
    if (T === 1) for (const t of tabs) if (t.terzo_posto) chiave[`${t.nome}|terzo`] = metti(t.terzo_posto, { fase: 'terzo', tab: t.nome, dove: `${t.nome ? t.nome + ' · ' : ''}finale 3° posto` });
    for (const t of tabs) { const u = (t.turni || []).find((z) => z.turno === T); if (!u) continue;
      for (const p of (u.partite || [])) chiave[`${t.nome}|${T}|${p.posto}`] = metti(p, { fase: 'finale', tab: t.nome, turno: T, posto: p.posto, dove: `${t.nome ? t.nome + ' · ' : ''}${u.nome}` }); }
  }
  for (const w of voci) {
    if (w.fase === 'finale') { w.daA = chiave[`${w.tab}|${w.turno * 2}|${w.posto * 2 - 1}`]; w.daB = chiave[`${w.tab}|${w.turno * 2}|${w.posto * 2}`]; for (const d of [w.daA, w.daB]) if (d) d.poi = w; }
    if (w.fase === 'terzo') { w.daA = chiave[`${w.tab}|2|1`]; w.daB = chiave[`${w.tab}|2|2`]; w.perdenti = true; for (const d of [w.daA, w.daB]) if (d) d.sePerde = w; }
  }
  let n = 0; for (const w of voci) if (!w.x.passa_da_sola) w.n = ++n;
  const inizio = ev.inizia ? new Date(ev.inizia).getTime() : NaN;
  const orari = campi > 0 && minuti > 0 && !isNaN(inizio);
  if (orari) {
    const durata = minuti * 6e4, ora = Date.now(), inCorso = ora > inizio && ora < inizio + 16 * 36e5, adesso = Math.ceil(ora / 3e5) * 3e5;
    const libero = Array(campi).fill(inizio), coppia = {}; let fineGironi = inizio;
    for (const w of voci) {
      const x = w.x, giocata = x.punti_a != null;
      let pronto = Math.max(w.fase === 'girone' ? inizio : fineGironi, (w.daA && w.daA.fine) || 0, (w.daB && w.daB.fine) || 0);
      if (w.fase === 'girone') pronto = Math.max(pronto, coppia[x.a] || 0, coppia[x.b] || 0);
      if (x.passa_da_sola) { w.fine = pronto; continue; }
      let c = 0; for (let k = 1; k < campi; k++) if (libero[k] < libero[c]) c = k;
      let via = Math.max(libero[c], pronto);
      if (inCorso && !giocata) via = Math.max(via, adesso);
      w.inizio = via; w.campo = c + 1; w.fine = via + durata;
      if (inCorso && giocata) w.fine = Math.min(w.fine, adesso);
      libero[c] = w.fine;
      if (w.fase === 'girone') { coppia[x.a] = w.fine; coppia[x.b] = w.fine; fineGironi = Math.max(fineGironi, w.fine); }
    }
  }
  return { voci, perId: new Map(voci.map((w) => [w.x.id, w])), orari };
}
const oraTorneo = (t) => new Date(t).toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Rome' });
const quandoDove = (w) => w ? [w.n ? `P${w.n}` : null, w.inizio ? `≈ ${oraTorneo(w.inizio)}` : null, w.campo ? `campo ${w.campo}` : null].filter(Boolean).join(' · ') : '';
// Chi gioca da una parte: il nome, oppure da dove arriverà ("Vincente P12").
const chiGioca = (w, lato) => {
  const nome = w.x[lato]; if (nome) return { nome, seme: w.x['seme_' + lato] };
  const da = lato === 'a' ? w.daA : w.daB;
  if (da && da.n) return { segnaposto: `${w.perdenti ? 'Perdente' : 'Vincente'} P${da.n}` };
  return { segnaposto: w.fase === 'terzo' ? 'Perdente semifinale' : 'da definire' };
};
const etichettaLato = (w, lato, { forte = false } = {}) => {
  const c = chiGioca(w, lato), x = w.x;
  const vince = x.punti_a != null && (lato === 'a' ? x.punti_a > x.punti_b : x.punti_b > x.punti_a);
  if (c.segnaposto) return h('span', { class: 'segnaposto' }, c.segnaposto);
  const testo = x.previsto && c.seme ? h('span', {}, c.seme, h('small', { class: 'ora-cosi' }, ` (ora: ${c.nome})`)) : c.nome;
  return h(forte || vince ? 'b' : 'span', { class: 'coppia-nome' + (x.previsto ? ' ipotesi' : '') + (x.punti_a != null && !vince ? ' leggero' : ''), 'data-coppia': c.nome }, testo);
};
const contro = (w, nome) => { const c = chiGioca(w, w.x.a === nome ? 'b' : 'a'); return c.nome ? (w.x.previsto && c.seme ? `${c.seme} (ora: ${c.nome})` : c.nome) : c.segnaposto; };

// Riquadro di una partita nel tabellone disegnato.
function boxPartita(w) {
  if (!w) return h('div', { class: 'albero-partita vuota' });
  const x = w.x, giocata = x.punti_a != null;
  const lato = (k) => h('div', { class: 'lato' }, etichettaLato(w, k), giocata ? h('b', { class: 'punti' }, String(k === 'a' ? x.punti_a : x.punti_b)) : null);
  if (x.passa_da_sola) return h('div', { class: 'albero-partita bye' }, h('p', { class: 'albero-info' }, 'passa senza giocare'), lato(x.a ? 'a' : 'b'));
  return h('div', { class: 'albero-partita' + (giocata ? ' giocata' : '') + (x.previsto ? ' prevista' : '') }, h('p', { class: 'albero-info' }, quandoDove(w) || ' '), lato('a'), lato('b'));
}
function alberoTabellone(t, prog) {
  const colonne = (t.turni || []).map((u) => h('div', { class: 'albero-turno' }, h('p', { class: 'albero-titolo' }, u.nome),
    h('div', { class: 'albero-partite' }, ...(u.partite || []).map((p) => boxPartita(prog.perId.get(p.id))))));
  return h('div', {}, h('div', { class: 'albero', role: 'group', 'aria-label': `Tabellone ${t.nome || 'finale'}` }, ...colonne),
    colonne.length > 2 ? h('p', { class: 'muted piccolo' }, '← scorri di lato per vedere tutto il tabellone →') : null,
    t.terzo_posto && !(t.terzo_posto.passa_da_sola && !t.terzo_posto.a && !t.terzo_posto.b) ? h('div', { class: 'albero-terzo' }, h('p', { class: 'albero-titolo' }, 'Finale 3° e 4° posto'), boxPartita(prog.perId.get(t.terzo_posto.id))) : null);
}
// Una riga del programma (gironi e "a seguire").
const rigaProgramma = (w, conDove = false) => h('div', { class: 'riga partita-programma' + (w.x.punti_a != null ? ' giocata' : '') },
  h('p', { class: 'muted piccolo' }, [quandoDove(w), conDove ? w.dove : null].filter(Boolean).join(' · ')),
  h('p', {}, etichettaLato(w, 'a'), ' – ', etichettaLato(w, 'b'), w.x.punti_a != null ? h('b', { class: 'punti' }, `  ${w.x.punti_a} – ${w.x.punti_b}`) : null));

// La coppia seguita: risultati, prossima partita e cosa succede se vince o perde.
function pannelloCoppia(nome, v, prog) {
  if (!nome) return h('p', { class: 'muted' }, 'Scegli una coppia: vedi le sue partite, gli orari e contro chi può giocare dopo.');
  const mie = prog.voci.filter((w) => w.x.a === nome || w.x.b === nome);
  const fatte = mie.filter((w) => w.x.punti_a != null && !w.x.passa_da_sola);
  const daFare = mie.filter((w) => w.x.punti_a == null && !w.x.passa_da_sola);
  const pezzi = [];
  for (const g of (v.gironi || [])) { const c = (g.classifica || []).find((r) => r.nome === nome);
    if (c) pezzi.push(h('p', {}, `Girone ${g.nome}: `, h('b', {}, `${c.posizione}° posto`), h('span', { class: 'muted' }, ` · ${c.vinte} vinte, ${c.perse} perse`))); }
  if (fatte.length) pezzi.push(h('div', { class: 'lista' }, ...fatte.map((w) => { const vinta = (w.x.a === nome) === (w.x.punti_a > w.x.punti_b);
    return h('p', {}, h('span', { class: vinta ? 'ok' : 'muted' }, vinta ? '✓ Vinta ' : '✗ Persa '), `${w.x.a === nome ? w.x.punti_a : w.x.punti_b}-${w.x.a === nome ? w.x.punti_b : w.x.punti_a} contro ${contro(w, nome)}`, h('span', { class: 'muted' }, ` · ${w.dove}`)); })));
  const prossima = daFare.find((w) => !w.x.previsto) || daFare[0];
  if (prossima) {
    pezzi.push(h('div', { class: 'prossima-partita' }, h('p', { class: 'hand' }, prossima.x.previsto ? 'SE I GIRONI FINISSERO ORA' : 'PROSSIMA PARTITA'),
      h('p', {}, h('b', {}, `contro ${contro(prossima, nome)}`)), h('p', { class: 'muted' }, [quandoDove(prossima), prossima.dove].filter(Boolean).join(' · '))));
    const altreGirone = daFare.filter((w) => w !== prossima && w.fase === 'girone');
    if (altreGirone.length) pezzi.push(h('p', { class: 'muted' }, 'Poi nel girone: ' + altreGirone.map((w) => `${quandoDove(w)} contro ${contro(w, nome)}`).join('; ')));
    if (prossima.fase === 'finale' || prossima.fase === 'terzo') {
      const tab = prossima.tab ? ` nel tabellone ${prossima.tab}` : '';
      const seVince = prossima.fase === 'terzo' ? `3° posto${tab} 🥉`
        : prossima.poi ? `${quandoDove(prossima.poi)} contro ${contro({ ...prossima.poi, x: { ...prossima.poi.x, [prossima.poi.daA === prossima ? 'a' : 'b']: nome } }, nome)}`
        : `1° posto${tab} 🏆`;
      const sePerde = prossima.fase === 'terzo' ? `4° posto${tab}` : prossima.sePerde ? `finale 3° posto (${quandoDove(prossima.sePerde)})` : prossima.turno === 1 ? `2° posto${tab} 🥈` : 'il torneo finisce qui';
      pezzi.push(h('div', { class: 'se-vince' }, h('p', {}, h('span', { class: 'ok' }, 'Se vince: '), seVince), h('p', {}, h('span', { class: 'muted' }, 'Se perde: '), sePerde)));
    }
    if (prossima.fase === 'girone') { const dopo = daFare.find((w) => w.x.previsto);
      if (dopo) pezzi.push(h('p', { class: 'muted' }, `Dopo i gironi, se la classifica restasse così: ${dopo.dove}, ${quandoDove(dopo)} contro ${contro(dopo, nome)}.`)); }
  } else if (fatte.length && (v.gironi || []).length && !(v.tabelloni || []).length) pezzi.push(h('p', { class: 'muted' }, 'Gironi finiti: tra poco il tabellone con le prossime partite.'));
  else if (fatte.length) { const ultima = fatte[fatte.length - 1]; const persa = (ultima.x.a === nome) !== (ultima.x.punti_a > ultima.x.punti_b);
    pezzi.push(h('p', { class: 'muted' }, persa || ultima.fase === 'terzo' || ultima.turno === 1 ? 'Torneo finito per questa coppia. Grazie di aver giocato!' : 'In attesa della prossima partita.')); }
  else pezzi.push(h('p', { class: 'muted' }, 'Le partite non sono ancora in programma.'));
  return h('div', {}, ...pezzi);
}

function pezziTorneo(v, capo, ricarica, { mio = '' } = {}) {
  const formula = (fase) => (v.evento && (fase === 'girone' ? v.evento.formato_gironi : v.evento.formato_finali)) || 'set21';
  const esito = (x) => x.punti_a == null ? '' : x.set_a && x.set_a.length > 1 ? `${x.punti_a} – ${x.punti_b} (${x.set_a.map((n, k) => `${n}-${x.set_b[k]}`).join(', ')})` : `${x.punti_a} – ${x.punti_b}`;
  // ogni tabellone (Gold, Silver, Bronze o unico); se non c'è ancora, quello previsto dalla classifica di adesso
  const reali = v.tabelloni || ((v.finali || []).length ? [{ nome: '', turni: v.finali, terzo_posto: v.terzo_posto, classifica: v.podio || [] }] : []);
  const previsti = reali.length ? null : tabelloniPrevisti(v);
  const tabelloni = reali.length ? reali : (previsti || []);
  const prog = programmaTorneo(v, tabelloni);
  const evId = (v.evento && v.evento.id) || '';
  const nomiCoppie = (v.squadre || []).map((s) => s.nome);
  const partita = (x, fase) => {
    const w = prog.perId.get(x.id) || { x, fase };
    const giocata = x.punti_a != null;
    const info = quandoDove(w) ? h('p', { class: 'muted piccolo' }, quandoDove(w)) : null;
    const nomi = h('p', {}, etichettaLato(w, 'a'), ' – ', etichettaLato(w, 'b'));
    if (x.passa_da_sola) return h('div', { class: 'riga' }, h('p', {}, h('b', {}, x.a || x.b || 'Chi perde la semifinale'), fase === 'terzo' ? ' è terza senza giocare' : ' passa il turno senza giocare'));
    if (!capo || !x.a || !x.b || x.previsto) return h('div', { class: 'riga' }, info, nomi, giocata ? h('p', {}, h('b', {}, esito(x))) : null);
    const quanti = formula(fase === 'terzo' ? 'finale' : fase) === 'due_su_tre_15' ? 3 : 1;
    const campi = Array.from({ length: quanti }, (_, k) => [
      h('input', { type: 'number', inputmode: 'numeric', min: '0', max: '99', 'aria-label': `Punti di ${x.a}${quanti > 1 ? `, set ${k + 1}` : ''}`, value: x.set_a && x.set_a[k] != null ? String(x.set_a[k]) : (quanti === 1 && giocata ? String(x.punti_a) : '') }),
      h('input', { type: 'number', inputmode: 'numeric', min: '0', max: '99', 'aria-label': `Punti di ${x.b}${quanti > 1 ? `, set ${k + 1}` : ''}`, value: x.set_b && x.set_b[k] != null ? String(x.set_b[k]) : (quanti === 1 && giocata ? String(x.punti_b) : '') })]);
    const salva = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => {
      const a = [], b = [];
      for (const [ia, ib] of campi) { if (ia.value === '' && ib.value === '') continue; if (ia.value === '' || ib.value === '') { toast('Scrivi tutti e due i punteggi.'); return; } a.push(Number(ia.value)); b.push(Number(ib.value)); }
      salva.disabled = true;
      try { await api.admin.torneoRisultatoSet(x.id, a, b); toast(a.length ? 'Punteggio salvato.' : 'Punteggio tolto.'); await ricarica(); } catch (e) { errore(e); salva.disabled = false; }
    } }, giocata ? 'Correggi' : 'Salva');
    return h('div', { class: 'riga' }, info, nomi, ...campi.map(([ia, ib], k) => h('div', { class: 'punteggio' }, ...[quanti > 1 ? h('span', { class: 'muted' }, `Set ${k + 1}`) : null, ia, h('span', {}, '–'), ib, k === quanti - 1 ? salva : null].filter(Boolean))));
  };
  const pezzi = [];
  if (v.nascoste) return [h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PARTITE IN ARRIVO'), h('p', { class: 'muted' }, 'Gironi, partite e orari compaiono qui appena lo staff li pubblica.'),
    (v.squadre || []).length ? h('p', { class: 'muted' }, `Coppie iscritte: ${v.squadre.length}.`) : null)];
  if (!prog.voci.length) return pezzi;

  // segui una coppia (si ricorda la scelta; all'inizio prova a trovare la tua dal cognome)
  let seguita = '';
  try { seguita = localStorage.getItem('mba-coppia:' + evId) || ''; } catch (e) { /* niente */ }
  if (!nomiCoppie.includes(seguita)) seguita = '';
  if (!seguita && mio) { const re = new RegExp(`\\b${String(mio).replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\b`, 'i'); const trovate = nomiCoppie.filter((n) => re.test(n)); if (trovate.length === 1) seguita = trovate[0]; }
  const contenitore = h('div', { class: 'programma-torneo' });
  const pannello = h('div', {});
  const evidenzia = () => { contenitore.querySelectorAll('[data-coppia]').forEach((el) => el.classList.toggle('seguita', !!seguita && el.dataset.coppia === seguita)); pannello.replaceChildren(pannelloCoppia(seguita, v, prog)); };
  const sel = h('select', { 'aria-label': 'Coppia da seguire' }, h('option', { value: '' }, 'Scegli la coppia'), ...[...nomiCoppie].sort((a, b) => a.localeCompare(b)).map((n) => h('option', { value: n, selected: n === seguita ? true : null }, n)));
  sel.addEventListener('change', () => { seguita = sel.value; try { localStorage.setItem('mba-coppia:' + evId, seguita); } catch (e) { /* niente */ } evidenzia(); });
  if (nomiCoppie.length) contenitore.append(h('section', { class: 'card segui-coppia' }, h('p', { class: 'hand' }, 'SEGUI UNA COPPIA'), sel, pannello));

  // a seguire: le prossime partite in ordine
  const prossime = prog.voci.filter((w) => w.n && w.x.punti_a == null).slice(0, 6);
  if (prossime.length) contenitore.append(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'A SEGUIRE'),
    prog.orari ? h('p', { class: 'muted piccolo' }, 'Orari e campi sono indicativi: si aggiornano mentre si gioca.') : null,
    h('div', { class: 'lista' }, ...prossime.map((w) => rigaProgramma(w, true)))));

  const gironiAperti = (v.gironi || []).some((g) => (g.partite || []).some((x) => x.punti_a == null));
  const pezziGironi = (v.gironi || []).map((g) => h('section', { class: 'card' }, h('p', { class: 'hand' }, `GIRONE ${g.nome}`),
    h('div', { class: 'lista' }, ...(g.classifica || []).map((c) => h('p', {}, `${c.posizione}. `, h('b', { 'data-coppia': c.nome, class: 'coppia-nome' }, c.nome), h('span', { class: 'muted' }, ` · ${c.vinte} vinte, ${c.perse} perse · ${c.fatti - c.subiti >= 0 ? '+' : ''}${c.fatti - c.subiti} punti`)))),
    h('p', { class: 'hand' }, 'PARTITE'), h('p', { class: 'muted' }, FORMULE_PARTITA[formula('girone')]),
    h('div', { class: 'lista' }, ...prog.voci.filter((w) => w.fase === 'girone' && w.dove === `Girone ${g.nome}`).map((w) => partita(w.x, 'girone')))));
  const MEDAGLIE = { 1: '🥇', 2: '🥈', 3: '🥉' };
  const pezziTab = [];
  for (const t of tabelloni) {
    const titolo = t.nome ? `TABELLONE ${t.nome.toUpperCase()}` : 'TABELLONE FINALE';
    const cl = t.classifica || [];
    if (cl.some((c) => c.posto <= 3)) pezziTab.push(h('section', { class: 'card oro' }, h('p', { class: 'hand' }, t.nome ? `PODIO ${t.nome.toUpperCase()}` : 'PODIO'),
      ...cl.filter((c) => c.posto <= 4).map((c) => h('div', { class: 'row' }, h('span', {}, `${MEDAGLIE[c.posto] || ''} ${c.posto}° posto`), h('b', {}, c.nome))),
      linkInstagram(), cl.some((c) => c.posto > 4) ? h('details', { class: 'fase' }, h('summary', {}, 'Classifica finale completa'),
        ...cl.map((c) => h('div', { class: 'row' }, h('span', {}, `${c.posto}°${cl.filter((x) => x.posto === c.posto).length > 1 ? ' a pari merito' : ''}`), h('b', {}, c.nome)))) : null));
    pezziTab.push(h('section', { class: 'card' }, h('p', { class: 'hand' }, titolo + (t.previsto ? ' · PREVISTO' : '')),
      t.previsto ? h('p', { class: 'muted' }, gironiAperti ? 'Come sarebbe se i gironi finissero adesso: cambia a ogni risultato.' : 'Gironi finiti: questo è il tabellone che sta per partire.') : h('p', { class: 'muted' }, FORMULE_PARTITA[formula('finale')]),
      alberoTabellone(t, prog)));
    // il responsabile scrive i punteggi turno per turno
    if (capo && !t.previsto) (t.turni || []).forEach((f) => {
      pezziTab.push(h('section', { class: 'card' }, h('p', { class: 'hand' }, `PUNTEGGI · ${t.nome ? t.nome.toUpperCase() + ' · ' : ''}${f.nome.toUpperCase()}`), h('div', { class: 'lista' }, ...(f.partite || []).map((x) => partita(x, 'finale')))));
      if (f.turno === 1 && t.terzo_posto) pezziTab.push(h('section', { class: 'card' }, h('p', { class: 'hand' }, `PUNTEGGI · ${t.nome ? t.nome.toUpperCase() + ' · ' : ''}FINALE 3° E 4° POSTO`), h('div', { class: 'lista' }, partita(t.terzo_posto, 'terzo'))));
    });
  }
  // durante i gironi prima i gironi, poi il tabellone previsto; dopo, prima il tabellone
  contenitore.append(...(gironiAperti ? [...pezziGironi, ...pezziTab] : [...pezziTab, ...pezziGironi]));
  evidenzia();
  pezzi.push(contenitore);
  return pezzi;
}

// Numeri del lancio: quanti iscritti sono entrati nell'app (solo il responsabile).
function schedaIngressiApp() {
  const zona = h('div', {});
  api.admin.ingressiApp().then((d) => {
    if (!d || !d.attivi) return;
    const pct = Math.round(100 * d.dentro / d.attivi);
    const giorni = (d.giorni || []).slice(-7), alto = Math.max(1, ...giorni.map((g) => g.entrati));
    zona.replaceChildren(piega({ titolo: `NELL'APP: ${d.dentro} SU ${d.attivi}`, chiave: 'ingressi-app', aperta: true, nota: `${pct}%` },
      h('div', { class: 'barra-app', role: 'img', 'aria-label': `${pct} per cento degli iscritti è entrato nell'app` }, h('span', { style: `width:${pct}%` })),
      h('div', { class: 'numeri' }, h('div', {}, h('b', {}, String(d.oggi)), 'oggi'), h('div', {}, h('b', {}, String(d.ieri)), 'ieri'), h('div', {}, h('b', {}, String(d.settimana)), 'in 7 giorni')),
      h('div', { class: 'giorni-app' }, ...giorni.map((g) => h('div', {}, h('span', { class: 'colonna', style: `height:${Math.round(44 * g.entrati / alto) + 2}px` }), h('b', {}, String(g.entrati)), h('small', {}, new Date(g.giorno + 'T12:00').toLocaleDateString('it-IT', { weekday: 'short' }))))),
      h('p', { class: 'muted' }, [`Mancano ${d.attivi - d.dentro} iscritti con l'abbonamento attivo`, Object.entries(d.sedi || {}).map(([k, s]) => `${SEDI[k] || k}: ${s.dentro} su ${s.attivi}`).join(' · '), `Buoni di benvenuto: ${d.buoni_dati} dati, ${d.buoni_usati} usati`, `Hanno aperto l'app negli ultimi 7 giorni: ${d.aperta_7_giorni}`].join('. ') + '.')));
  }).catch((e) => console.error(e));
  return zona;
}

// Il responsabile: coppie, gironi, tabellone e punteggi di un torneo.
// Punteggi dal campo: le prossime partite da giocare, con pulsanti grandi + e − per segnare il risultato dal telefono.
function puntiDalCampo(v, ricarica) {
  const reali = v.tabelloni || [];
  const prog = programmaTorneo(v, reali);
  const daFare = prog.voci.filter((w) => w.x.punti_a == null && !w.x.passa_da_sola && w.x.a && w.x.b && !w.x.previsto).slice(0, 6);
  if (!daFare.length) return null;
  const formula = (w) => (v.evento && (w.fase === 'girone' ? v.evento.formato_gironi : v.evento.formato_finali)) || 'set21';
  const scheda = (w) => {
    const quanti = formula(w) === 'due_su_tre_15' ? 3 : 1;
    const set = Array.from({ length: quanti }, () => [0, 0]);
    const contatore = (k, lato) => {
      const num = h('b', { class: 'campo-num' }, '0');
      const cambia = (d) => { set[k][lato] = Math.max(0, Math.min(99, set[k][lato] + d)); num.textContent = String(set[k][lato]); };
      return h('div', { class: 'campo-contatore' }, h('button', { class: 'campo-meno', type: 'button', 'aria-label': 'Meno uno', onclick: () => cambia(-1) }, '−'), num,
        h('button', { class: 'campo-piu', type: 'button', 'aria-label': 'Più uno', onclick: () => cambia(1) }, '+'));
    };
    const righe = set.map((_, k) => h('div', { class: 'campo-set' }, quanti > 1 ? h('p', { class: 'muted piccolo' }, `Set ${k + 1}${k === 2 ? ' (se serve)' : ''}`) : null,
      h('div', { class: 'campo-squadre' }, h('div', {}, h('p', { class: 'campo-nome' }, w.x.a), contatore(k, 0)), h('div', {}, h('p', { class: 'campo-nome' }, w.x.b), contatore(k, 1)))));
    const salva = h('button', { class: 'btn campo-salva', type: 'button', onclick: async () => {
      const giocati = set.filter(([a, b]) => a + b > 0);
      if (!giocati.length) { toast('Segna i punti prima di salvare.'); return; }
      if (giocati.some(([a, b]) => a === b)) { toast('Un set non può finire in parità.'); return; }
      if (!confirm(`Salvo ${giocati.map(([a, b]) => `${a}-${b}`).join(', ')} per ${w.x.a} contro ${w.x.b}?`)) return;
      salva.disabled = true;
      try { await api.admin.torneoRisultatoSet(w.x.id, giocati.map((x) => x[0]), giocati.map((x) => x[1])); toast('Risultato salvato.'); await ricarica(); } catch (e) { errore(e); salva.disabled = false; }
    } }, 'Salva il risultato');
    return h('div', { class: 'campo-partita' }, h('p', { class: 'campo-info' }, [quandoDove(w), w.dove].filter(Boolean).join(' · ')), ...righe, salva);
  };
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, '📱 PUNTEGGI DAL CAMPO'), h('p', { class: 'muted' }, 'Le prossime partite da giocare. Tocca + e − e salva appena finisce: chi gioca riceve il risultato sul telefono.'),
    ...daFare.map(scheda));
}

async function adminTabellone(box, ev, indietro) {
  const ricarica = () => adminTabellone(box, ev, indietro).catch(errore);
  let v;
  try { v = await api.torneo(ev.id); }
  catch (e) { console.error(e); box.replaceChildren(h('button', { class: 'link', type: 'button', onclick: indietro }, '‹ Indietro'), h('p', { class: 'muted' }, 'Per i tabelloni va eseguito il file 24 su Supabase.')); return; }
  const haGironi = v.gironi.length > 0, haFinali = v.finali.length > 0, fatto = haGironi || haFinali;
  const fai = (bottone, azione, detto) => async () => { bottone.disabled = true; try { const r = await azione(); toast(typeof detto === 'function' ? detto(r) : detto); await ricarica(); } catch (e) { errore(e); bottone.disabled = false; } };
  // coppie
  const rigaCoppia = (s) => {
    const zona = h('div', { class: 'row' }); const nome = h('b', {}, s.nome);
    const cambia = h('button', { class: 'link', type: 'button', onclick: () => {
      const campoNome = h('input', { type: 'text', maxlength: 80, value: s.nome }); const ok = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Salva');
      ok.addEventListener('click', fai(ok, () => api.admin.torneoCoppia(ev.id, campoNome.value, s.id), 'Nome cambiato.')); zona.replaceChildren(campoNome, ok);
    } }, 'Rinomina');
    const togli = fatto ? null : h('button', { class: 'link', type: 'button' }, 'Togli'); if (togli) togli.addEventListener('click', fai(togli, () => api.admin.torneoTogliCoppia(s.id), 'Coppia tolta.'));
    zona.append(...[h('span', {}, nome, s.girone ? h('span', { class: 'muted' }, ` · girone ${s.girone}`) : null), h('span', {}, cambia, togli ? ' ' : null, togli)].filter(Boolean));
    return zona;
  };
  const nuova = h('input', { type: 'text', maxlength: 80, placeholder: 'es. Rossi G. / Bianchi S.' }); const aggiungi = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Aggiungi coppia');
  aggiungi.addEventListener('click', () => { if (!nuova.value.trim()) { toast('Scrivi il nome della coppia.'); return; } fai(aggiungi, () => api.admin.torneoCoppia(ev.id, nuova.value), 'Coppia aggiunta.')(); });
  const importa = h('button', { class: 'btn', type: 'button' }, 'Prendi le coppie dagli iscritti'); importa.addEventListener('click', fai(importa, () => api.admin.torneoImporta(ev.id), (n) => `${n} ${n === 1 ? 'coppia presa' : 'coppie prese'} dagli iscritti.`));
  // creare gironi o tabellone
  let crea = null;
  if (!fatto && v.squadre.length >= 2) {
    const quanti = h('select', {}, ...Array.from({ length: 16 }, (_, k) => k + 1).filter((n) => n * 2 <= v.squadre.length).map((n) => h('option', { value: n, selected: n === Math.max(1, Math.round(v.squadre.length / 4)) }, n === 1 ? '1 girone unico' : `${n} gironi`)));
    const gironi = h('button', { class: 'btn', type: 'button' }, 'Sorteggia i gironi'); gironi.addEventListener('click', fai(gironi, () => api.admin.torneoGironi(ev.id, Number(quanti.value)), (n) => `Gironi fatti: ${n} partite.`));
    const diretta = h('button', { class: 'btn vuoto', type: 'button' }, 'Niente gironi: eliminazione diretta'); diretta.addEventListener('click', fai(diretta, () => api.admin.torneoFinali(ev.id, null), 'Tabellone sorteggiato.'));
    const zonaMano = h('div', { class: 'azione' });
    const aMano = h('button', { class: 'btn vuoto', type: 'button', onclick: () => { const n = Number(quanti.value), lettere = 'ABCDEFGHIJKLMNOP'.slice(0, n).split('');
      const scelte = v.squadre.map((s, k) => [s, h('select', { 'aria-label': `Girone di ${s.nome}` }, ...lettere.map((l, m) => h('option', { value: l, selected: m === k % n }, `Girone ${l}`)))]);
      const ok = h('button', { class: 'btn', type: 'button' }, 'Crea i gironi così'); ok.addEventListener('click', fai(ok, () => api.admin.torneoGironiScelti(ev.id, Object.fromEntries(scelte.map(([s, sel]) => [s.id, sel.value]))), (m) => `Gironi fatti: ${m} partite.`));
      zonaMano.replaceChildren(h('p', { class: 'muted' }, 'Metti ogni coppia nel suo girone: per livello, o come preferisci.'), ...scelte.map(([s, sel]) => h('div', { class: 'row' }, h('span', {}, s.nome), sel)), ok); } }, 'Scelgo io i gironi');
    crea = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'GIRONI'), h('p', { class: 'muted' }, 'Dentro un girone tutte le coppie si incontrano; poi le migliori vanno al tabellone finale. I gironi li componi tu, oppure li sorteggia l\'app.'), campo('Quanti gironi', quanti), aMano, zonaMano, gironi, v.squadre.length <= 64 ? diretta : null);
  } else if (haGironi && !haFinali) {
    // schemi: ogni tabellone prende alcune posizioni di ogni girone
    const SCHEMI = schemiPossibili(v);
    const conta = (da, a) => v.gironi.reduce((n, g) => n + g.classifica.filter((c) => c.posizione >= da && c.posizione <= a).length, 0);
    const salvato = SCHEMI.some(([k]) => k === v.evento.schema_tabelloni) ? v.evento.schema_tabelloni : (SCHEMI[0] || [])[0];
    const schema = h('select', {}, ...SCHEMI.map(([k, l, t]) => h('option', { value: k, selected: k === salvato ? true : null }, `${l} · ${t.map(([n, da, a]) => `${n || 'tabellone'} ${conta(da, a)} coppie`).join(', ')}`)));
    const finali = h('button', { class: 'btn', type: 'button' }, 'Crea i tabelloni finali');
    finali.addEventListener('click', fai(finali, async () => { const t = SCHEMI.find(([k]) => k === schema.value)[2]; for (const [n, da, a] of t) await api.admin.torneoTabellone(ev.id, n, da, a); return t.length; },
      (n) => n === 1 ? 'Tabellone finale fatto.' : `${n} tabelloni fatti.`));
    crea = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'TABELLONI FINALI'),
      h('p', { class: 'muted' }, 'Quando tutti i risultati dei gironi sono scritti, scegli come dividere le coppie. Ogni tabellone ha la sua finale, la finale 3°-4° posto e il suo podio. Fino a 64 coppie per tabellone.'),
      campo('Come dividere', schema), finali);
  }
  const sceltaFormula = (attuale) => h('select', {}, ...Object.entries(FORMULE_PARTITA).map(([k, l]) => h('option', { value: k, selected: k === (attuale || 'set21') }, l)));
  const fGironi = sceltaFormula(v.evento.formato_gironi), fFinali = sceltaFormula(v.evento.formato_finali);
  const salvaFormula = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Salva la formula'); salvaFormula.addEventListener('click', fai(salvaFormula, () => api.admin.torneoFormato(ev.id, fGironi.value, fFinali.value), 'Formula salvata.'));
  // programma: campi, minuti a partita e divisione prevista dopo i gironi (per orari indicativi e tabellone previsto)
  const pCampi = h('select', {}, h('option', { value: '' }, 'Non lo so ancora'), ...Array.from({ length: 12 }, (_, k) => k + 1).map((n) => h('option', { value: n, selected: Number(v.evento.campi) === n ? true : null }, n === 1 ? '1 campo' : `${n} campi`)));
  const pMinuti = h('select', {}, ...[10, 15, 20, 25, 30, 35, 40, 45, 50, 60].map((n) => h('option', { value: n, selected: (Number(v.evento.minuti_partita) || 20) === n ? true : null }, `${n} minuti`)));
  const pSchema = h('select', {}, h('option', { value: '' }, 'Lo decido alla fine dei gironi'), ...schemiPossibili(v).map(([k, l]) => h('option', { value: k, selected: v.evento.schema_tabelloni === k ? true : null }, l)));
  const salvaProg = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Salva il programma');
  salvaProg.addEventListener('click', fai(salvaProg, () => api.admin.torneoProgramma(ev.id, pCampi.value ? Number(pCampi.value) : null, Number(pMinuti.value), pSchema.value || null), 'Programma salvato: orari e tabellone previsto aggiornati.'));
  const visibili = !!v.evento.partite_visibili;
  const mostra = h('button', { class: visibili ? 'btn vuoto piccolo' : 'btn', type: 'button' }, visibili ? 'Nascondi di nuovo le partite' : 'Pubblica le partite: le vedono tutti');
  mostra.addEventListener('click', fai(mostra, () => api.admin.torneoMostraPartite(ev.id, !visibili), visibili ? 'Partite nascoste agli iscritti.' : 'Partite pubblicate: ora le vedono tutti.'));
  const pubblica = h('section', { class: 'card' + (visibili ? '' : ' urgente') }, h('p', { class: 'hand' }, visibili ? 'PARTITE PUBBLICATE' : 'PARTITE NASCOSTE AGLI ISCRITTI'),
    h('p', { class: visibili ? 'muted' : '' }, visibili ? 'Gli iscritti vedono gironi, partite, orari e tabellone.' : 'Gli iscritti vedono solo le coppie iscritte. Quando gironi e programma sono pronti, pubblica.'), mostra);
  const programma = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PROGRAMMA E ORARI'),
    h('p', { class: 'muted' }, 'Con campi e minuti l\'app calcola l\'orario e il campo indicativi di ogni partita. Con la divisione dopo i gironi mostra subito a tutti il tabellone previsto ("se i gironi finissero ora").'),
    campo('Campi a disposizione', pCampi), campo('Minuti per partita (compreso il cambio campo)', pMinuti), haFinali ? null : campo('Dopo i gironi', pSchema), salvaProg);
  const formule = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'FORMULA DELLE PARTITE'), campo('Nei gironi', fGironi), campo('Nel tabellone finale', fFinali), salvaFormula, h('p', { class: 'muted' }, 'Si può cambiare finché non ci sono risultati scritti.'));
  const azzera = (cosa, etichetta, domanda) => { const zona = h('span', {}); const apri = h('button', { class: 'link', type: 'button' }, etichetta);
    apri.addEventListener('click', () => { const si = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Sì, togli'); si.addEventListener('click', fai(si, () => api.admin.torneoAzzera(ev.id, cosa), 'Fatto.')); zona.replaceChildren(h('span', { class: 'muted' }, domanda + ' '), si); }); zona.append(apri); return zona; };
  box.replaceChildren(...[h('button', { class: 'link', type: 'button', onclick: indietro }, '‹ Indietro'), h('h2', {}, ev.nome),
    pubblica, puntiDalCampo(v, ricarica), formule, programma, crea, ...pezziTorneo(v, true, ricarica),
    h('section', { class: 'card' }, h('p', { class: 'hand' }, `COPPIE (${v.squadre.length})`),
      v.squadre.length ? h('div', { class: 'lista' }, ...v.squadre.map(rigaCoppia)) : h('p', { class: 'muted' }, 'Ancora nessuna coppia. Prendile dagli iscritti al torneo, poi correggi a mano se serve.'),
      !v.squadre.length ? importa : null, fatto ? null : h('div', { class: 'azione' }, campo('Nuova coppia', nuova), aggiungi)),
    fatto ? h('p', {}, haFinali ? azzera('finali', 'Togli i tabelloni finali', 'I gironi restano. Confermi?') : null, haFinali ? ' · ' : null, azzera('tutto', 'Togli gironi e tabellone', 'Si perdono tutti i punteggi. Confermi?')) : null].filter(Boolean));
}

// Gli iscritti: gironi, risultati e albo d'oro dei tornei della scuola.
function schedaRisultati(gestisce, mio = '') {
  const zona = h('div', {});
  (async () => {
    let tornei;
    try { tornei = await api.torneiRisultati(); } catch (e) { console.error(e); return; }
    if (!tornei || !tornei.length) return;
    const corpo = h('div', {});
    const elenco = () => corpo.replaceChildren(h('div', { class: 'lista' }, ...tornei.map((x) => h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, x.nome), h('span', { class: 'muted' }, giornoBreve(dataISO(new Date(x.inizia))))),
      x.vincitori ? h('p', { class: 'muted' }, `Hanno vinto: ${x.vincitori}`) : h('p', { class: 'muted' }, x.vuoto ? 'Gironi e tabellone ancora da preparare' : 'In corso o da giocare'),
      x.vuoto ? null : h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => apri(x) }, 'Gironi e risultati'),
      gestisce ? h('button', { class: x.vuoto ? 'btn vuoto piccolo' : 'link', type: 'button', onclick: () => adminTabellone(corpo, { id: x.id, nome: x.nome }, elenco).catch(errore) }, x.vuoto ? 'Prepara gironi e tabellone' : 'Gestisci: coppie, formula e punteggi') : null))));
    const apri = async (x) => {
      corpo.replaceChildren(h('p', { class: 'muted' }, 'Carico…'));
      try { const v = await api.torneo(x.id); const pezzi = pezziTorneo(v, false, () => apri(x), { mio });
        corpo.replaceChildren(h('button', { class: 'link', type: 'button', onclick: elenco }, '‹ Tutti i tornei'), h('h2', {}, x.nome), ...(pezzi.length ? pezzi : [h('p', { class: 'muted' }, 'Il tabellone non è ancora pronto.')]),
          h('button', { class: 'link', type: 'button', onclick: () => apri(x) }, 'Aggiorna i risultati')); }
      catch (e) { errore(e); elenco(); }
    };
    elenco();
    zona.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'TORNEI INTERNI: GIRONI E RISULTATI'), corpo));
  })();
  return zona;
}

// La foto si rimpicciolisce sul telefono prima di partire: occupa poco e si carica in fretta.
async function rimpicciolisci(file) {
  try {
    const img = await createImageBitmap(file); const k = Math.min(1, 1600 / Math.max(img.width, img.height));
    const tela = document.createElement('canvas'); tela.width = Math.round(img.width * k); tela.height = Math.round(img.height * k);
    tela.getContext('2d').drawImage(img, 0, 0, tela.width, tela.height);
    const piccola = await new Promise((fatto) => tela.toBlob(fatto, 'image/jpeg', 0.82));
    return piccola || file;
  } catch (e) { console.error(e); return file; }
}

// I tuoi dati per la tessera e le ricevute: codice fiscale, nascita, residenza (e codice fiscale del genitore se minorenne).
function schedaMieiDati({ completati, titolo } = {}) {
  const zona = h('section', { class: 'card' }, h('p', { class: 'muted' }, 'Carico i tuoi dati…'));
  const disegna = (d) => {
    if (!d) { zona.remove(); return; }
    const inp = (k, attr = {}) => h('input', { type: 'text', value: d[k] || '', ...attr });
    const c = { codice_fiscale: inp('codice_fiscale', { maxlength: 16, autocapitalize: 'characters', autocomplete: 'off', placeholder: '16 lettere e numeri' }),
      nato_il: h('input', { type: 'date', value: d.nato_il || '' }), luogo_nascita: inp('luogo_nascita', { placeholder: 'Comune (o Stato estero)' }),
      sesso: h('select', {}, h('option', { value: '' }, 'Scegli'), h('option', { value: 'F', selected: d.sesso === 'F' }, 'Femmina'), h('option', { value: 'M', selected: d.sesso === 'M' }, 'Maschio')),
      via: inp('via', { placeholder: 'Via / piazza', autocomplete: 'address-line1' }), civico: inp('civico', { maxlength: 10, placeholder: 'N.' }),
      cap: inp('cap', { maxlength: 5, inputmode: 'numeric', autocomplete: 'postal-code' }), comune: inp('comune', { autocomplete: 'address-level2' }), provincia: inp('provincia', { maxlength: 2, autocapitalize: 'characters', placeholder: 'MO' }),
      genitore_codice_fiscale: inp('genitore_codice_fiscale', { maxlength: 16, autocapitalize: 'characters', placeholder: '16 lettere e numeri' }) };
    const salva = h('button', { class: 'btn', type: 'button' }, 'Salva i miei dati');
    salva.addEventListener('click', async () => { salva.disabled = true;
      try { const dati = Object.fromEntries(Object.entries(c).map(([k, el]) => [k, el.value.trim()]));
        const r = await api.salvaMieiDati(dati);
        if (r.mancano && r.mancano.length) { toast(`Salvato. Manca ancora: ${r.mancano.join(', ')}.`); disegna(r); } else { toast('Dati salvati, grazie!'); disegna(r); if (completati) completati(); } }
      catch (e) { errore(e); salva.disabled = false; } });
    const manca = d.mancano || [];
    zona.className = manca.length ? 'card dati-da-completare' : 'card';
    zona.replaceChildren(h('p', { class: 'hand' }, titolo || 'I TUOI DATI'),
      manca.length ? h('p', { class: 'allerta' }, `Servono per la tessera assicurativa e per le ricevute. Manca: ${manca.join(', ')}.`) : h('p', { class: 'ok' }, '✓ I tuoi dati sono completi.'),
      campo('Codice fiscale', c.codice_fiscale), h('div', { class: 'due-campi' }, campo('Sesso', c.sesso), campo('Data di nascita', c.nato_il)), campo('Luogo di nascita', c.luogo_nascita),
      h('p', { class: 'etichetta' }, 'Residenza'), h('div', { class: 'via-civico' }, campo('Via', c.via), campo('N.', c.civico)),
      h('div', { class: 'cap-comune' }, campo('CAP', c.cap), campo('Comune', c.comune), campo('Prov.', c.provincia)),
      d.minorenne ? [h('p', { class: 'etichetta' }, `Hai meno di 18 anni: serve il codice fiscale del genitore${d.genitore_nome ? ` (${d.genitore_nome})` : ''}`), campo('Codice fiscale del genitore', c.genitore_codice_fiscale)] : null,
      salva);
  };
  api.mieiDati().then(disegna).catch((e) => { console.error(e); zona.remove(); });
  return zona;
}

// Su un pulsante "Paga con carta" mostra il prezzo con i buoni già scalati.
function conBuono(btn, prezzo, prefisso) {
  const nota = h('p', { class: 'ok', hidden: true });
  api.buoni(Number(prezzo)).then((b) => { const sc = Number(b && b.sconto) || 0; if (sc > 0) { const resto = Math.round((Number(prezzo) - sc) * 100) / 100;
    btn.textContent = `${prefisso} · ${euro(resto)}`; nota.hidden = false; nota.textContent = `🎁 Il tuo buono da ${euro(sc)} si scala pagando qui con la carta: paghi ${euro(resto)} invece di ${euro(prezzo)}.`; } }).catch((e) => console.error(e));
  return nota;
}

// Il buono di benvenuto (5 euro): spiegato chiaro.
function schedaBuonoBenvenuto() {
  const zona = h('div', {});
  api.premi().then((d) => {
    const b = ((d && d.premi) || []).find((x) => x.tipo === 'buono_euro' && /benvenuto/i.test(x.descrizione || ''));
    if (!b) return;
    const vai = (parte) => { const t = [...document.querySelectorAll('.menu-casa button')].find((x) => x.textContent === PARTI_CASA[parte]); if (t) t.click(); };
    zona.replaceChildren(h('section', { class: 'card buono-benvenuto' }, h('p', { class: 'hand' }, `🎁 HAI ${euro(b.importo)} DI REGALO`),
      h('p', {}, 'Non devi fare niente e non serve nessun codice: si scala da solo quando paghi qui nell\'app. Vale una volta, scegli tu dove:'),
      h('ul', { class: 'passi-buono' },
        h('li', {}, h('b', {}, 'un torneo: '), 'in Tornei tocca Iscriviti, poi "Paga con carta";'),
        h('li', {}, h('b', {}, 'il tuo corso: '), 'rinnovo, nuova iscrizione o Pak 11, pagato in un\'unica soluzione.')),
      h('p', { class: 'muted' }, 'Non vale per i pagamenti a rate, con bonifico o in sede. Il prezzo con il buono già scalato lo vedi sul pulsante di pagamento.'),
      h('button', { class: 'btn', type: 'button', onclick: () => vai('tornei') }, 'Usalo sul torneo')));
  }).catch((e) => console.error(e));
  return zona;
}

// Avviso in cima all'area iscritto se mancano codice fiscale o residenza.
function avvisoDatiMancanti() {
  const zona = h('div', {});
  api.mieiDati().then((d) => { if (!d || !d.mancano || !d.mancano.length) return;
    const vai = h('button', { class: 'btn', type: 'button' }, 'Completa i tuoi dati');
    vai.addEventListener('click', () => { const b = [...document.querySelectorAll('.menu-casa button')].find((x) => x.textContent === PARTI_CASA.profilo); if (b) b.click(); });
    zona.replaceChildren(h('section', { class: 'card dati-da-completare' }, h('p', { class: 'hand' }, 'MANCANO ALCUNI TUOI DATI'), h('p', {}, `Servono per la tessera assicurativa e le ricevute: ${d.mancano.join(', ')}.`), vai)); }).catch((e) => console.error(e));
  return zona;
}
// Chi si allena ma non ha ancora un livello: l'allenatore (o il responsabile) lo sceglie da qui.
function schedaSenzaLivello({ soloMiei = false } = {}) {
  const zona = h('div', {});
  api.senzaLivello().then((el) => {
    const lista = el.filter((x) => !soloMiei || x.mio); if (!lista.length) return;
    zona.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, `DA METTERE NEL LIVELLO (${lista.length})`),
      h('p', { class: 'muted' }, soloMiei ? 'Si allenano nei tuoi gruppi ma non hanno ancora un livello: sceglilo tu dopo averli visti in campo.' : 'Si allenano ma non hanno ancora un livello: lo sceglie l\'allenatore o il responsabile.'),
      h('div', { class: 'lista' }, ...lista.map((x) => {
        const sel = h('select', { 'aria-label': `Livello di ${x.nome} ${x.cognome}` }, h('option', { value: '' }, 'Scegli il livello'), ...Object.entries(LIVELLI).map(([k, l]) => h('option', { value: k }, l)));
        const riga = h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, `${x.cognome} ${x.nome}`), h('span', { class: 'muted' }, SEDI[x.sede_id] || '')), x.gruppi ? h('p', { class: 'muted' }, x.gruppi) : null, sel);
        sel.addEventListener('change', async () => { if (!sel.value) return; sel.disabled = true; try { await api.assegnaLivello(x.id, sel.value); toast(`${x.nome} ${x.cognome}: livello ${LIVELLI[sel.value]}.`); riga.remove(); } catch (e) { errore(e); sel.disabled = false; } });
        return riga; }))));
  }).catch((e) => console.error(e));
  return zona;
}

// Certificati da sollecitare: chi si allena senza certificato valido, da quanto, e il sollecito su WhatsApp (lo manda il responsabile).
// Chi si allena ma non è ancora entrato nell'app: il messaggio WhatsApp è pronto, lo manda il responsabile.
function schedaSenzaApp() {
  const zona = h('div', {});
  api.admin.senzaApp().then((d) => {
    const tutti = (d && d.persone) || []; if (!tutti.length) return;
    const fino = d.buono_fino_al ? new Date(String(d.buono_fino_al).replace(' Europe/Rome', '')) : null;
    const buonoAttivo = fino && !isNaN(fino) && fino > new Date();
    const giorno = buonoAttivo ? fino.toLocaleDateString('it-IT', { weekday: 'long', day: 'numeric', month: 'long' }) : '';
    const testo = (x) => `Ciao ${x.del_genitore ? '' : x.nome + '! '}🏐 ${x.del_genitore ? `per ${x.nome}: ` : ''}è arrivata l'app MBA: lezioni, recuperi, rinnovi e tornei in un posto solo. Entri in 30 secondi da app.mutinabeachacademy.it con l'email che hai dato alla scuola: ti arriva un codice, niente password.${buonoAttivo ? ` Se entri entro ${giorno} hai un buono di 5 € da usare su un torneo o sul tuo corso pagato in app.` : ''} Se hai problemi scrivimi qui!`;
    let sede = 'tutte', cerca = '', quanti = 20;
    const lista = h('div', { class: 'lista' });
    const input = h('input', { type: 'search', placeholder: 'Cerca per nome', 'aria-label': 'Cerca per nome' });
    const disegna = () => {
      const q = cerca.trim().toLowerCase();
      const vis = tutti.filter((x) => (sede === 'tutte' || x.sede_id === sede) && (!q || `${x.nome} ${x.cognome}`.toLowerCase().includes(q)));
      lista.replaceChildren(...vis.slice(0, quanti).map((x) => h('div', { class: 'riga' },
        h('div', { class: 'row' }, h('b', {}, `${x.cognome} ${x.nome}`), h('span', { class: 'muted' }, SEDI[x.sede_id] || '')),
        x.senza_email ? h('p', { class: 'allerta' }, 'Non ha l\'email in archivio: chiedigliela, se no non può entrare.') : null,
        x.del_genitore ? h('p', { class: 'muted' }, 'Il numero è del genitore.') : null,
        h('div', { class: 'link-riga mini-link' }, waSollecito(x.cellulare, testo(x), `app:${x.id}`, '💬 Sollecita su WhatsApp') || h('span', { class: 'muted' }, 'Nessun cellulare')))),
        vis.length > quanti ? h('button', { class: 'link', type: 'button', onclick: () => { quanti += 30; disegna(); } }, `Mostra altri (${vis.length - quanti})`) : null);
    };
    input.addEventListener('input', () => { cerca = input.value; quanti = 20; disegna(); });
    zona.replaceChildren(piega({ titolo: `NON ANCORA NELL'APP (${tutti.length})`, chiave: 'sol-app', aperta: true },
      h('p', { class: 'muted' }, 'Si allenano ma non sono mai entrati nell\'app. Il messaggio è già scritto: si apre WhatsApp e lo mandi tu, a pochi alla volta. L\'app si ricorda chi hai già sollecitato.'),
      scelta({ tutte: 'Tutte', modena: 'Modena', mantova: 'Mantova' }, sede, (k) => { sede = k; quanti = 20; disegna(); }, 'Sede'), input, lista));
    disegna();
  }).catch((e) => console.error(e));
  return zona;
}

// Rinnovi early bird non ancora fatti: lo stesso messaggio della sezione Rinnovi, qui tutti insieme.
function schedaEarlyDaFare() {
  const zona = h('div', {});
  api.admin.rinnovi().then((d) => {
    const fatti = new Set(((d && d.nuovi) || []).map((n) => n.iscritto_id));
    const da = ((d && d.righe) || []).filter((r) => r.promozione_id && !r.gia_rinnovato && !fatti.has(r.iscritto_id));
    if (!da.length) return;
    let quanti = 20; const lista = h('div', { class: 'lista' });
    const disegna = () => lista.replaceChildren(...da.slice(0, quanti).map((r) => { const prezzo = Number(r.prezzo_early_bird);
      return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, `${r.cognome} ${r.nome}`), h('span', { class: 'muted' }, `${euro(prezzo)} invece di ${euro(Number(r.prezzo_listino))}`)),
        h('div', { class: 'link-riga mini-link' }, waSollecito(r.cellulare, `Ciao ${r.nome}! 🏐 Il 2° quadrimestre parte il 25 gennaio: se rinnovi entro il ${data(r.offerta_fino_al)} paghi ${euro(prezzo)} invece di ${euro(Number(r.prezzo_listino))} con l'${r.promozione || 'early bird'}. Puoi rinnovare in sede oppure in un minuto dall'app (app.mutinabeachacademy.it), dove con il buono di benvenuto risparmi altri 5 €.`, `earlybird:${r.abbonamento_id || r.iscritto_id}`, '💬 Ricorda l\'early bird') || h('span', { class: 'muted' }, 'Nessun cellulare'))); }),
      da.length > quanti ? h('button', { class: 'link', type: 'button', onclick: () => { quanti += 30; disegna(); } }, `Mostra altri (${da.length - quanti})`) : null);
    zona.replaceChildren(piega({ titolo: `EARLY BIRD DA RINNOVARE (${da.length})`, chiave: 'sol-early' },
      h('p', { class: 'muted' }, `Hanno un quadrimestre da rinnovare e non l'hanno ancora fatto. L'offerta scade il ${data(da[0].offerta_fino_al)}.`), lista));
    disegna();
  }).catch((e) => console.error(e));
  return zona;
}

async function adminSolleciti(box) {
  const prove = h('div', {});
  box.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'SOLLECITI'),
    h('p', { class: 'muted' }, 'Tutte le persone da ricontattare, in un posto solo. Ogni pulsante apre WhatsApp con il messaggio pronto: lo mandi tu. Dopo l\'invio vedi quando hai già sollecitato.')),
    schedaIngressiApp(), schedaSenzaApp(), schedaEarlyDaFare(), schedaCertificatiDaSollecitare(), prove);
  api.admin.nuovi().then((righe) => { const c = schedaProveNonProseguite(righe || []); if (c) prove.replaceChildren(c); }).catch((e) => console.error(e));
}

function schedaCertificatiDaSollecitare() {
  const zona = h('div', {});
  (async () => {
    let elenco = []; try { elenco = await api.admin.certificatiDaSollecitare(); } catch (e) { console.error(e); return; }
    if (!elenco.length) return;
    let sede = 'tutte', quanti = 15;
    const lista = h('div', { class: 'lista' });
    const da = (x) => x.stato === 'mancante' ? `Manca da ${x.giorni} ${x.giorni === 1 ? 'giorno' : 'giorni'}` : `Scaduto da ${x.giorni} ${x.giorni === 1 ? 'giorno' : 'giorni'} · scadenza ${data(x.scaduto_il)}`;
    const testo = (x) => `Ciao ${x.nome}! Ti ricordiamo che per allenarti con Mutina Beach Academy serve il certificato medico valido: il tuo ${x.stato === 'mancante' ? 'non risulta ancora caricato' : `è scaduto il ${data(x.scaduto_il)}`}. Puoi caricarlo dall'app (Corsi → Certificato medico) in un attimo. Grazie! 🏐`;
    const dipingi = () => {
      const sc = elenco.filter((x) => sede === 'tutte' || x.sede_id === sede);
      lista.replaceChildren(...sc.slice(0, quanti).map((x) => h('div', { class: 'riga' },
        h('span', { class: 'chi' }, h('span', { class: 'pallino-rosso', 'aria-hidden': 'true' }), h('b', {}, `${x.cognome} ${x.nome}`)), h('p', { class: x.giorni > 30 ? 'allerta' : 'muted' }, da(x)),
        x.gruppi ? h('p', { class: 'muted' }, x.gruppi) : null,
        h('div', { class: 'link-riga mini-link' }, waSollecito(x.cellulare, testo(x), `certificato:${x.id}`, '💬 Sollecita su WhatsApp') || h('span', { class: 'muted' }, 'Nessun cellulare'),
          lezioniApriScheda ? h('button', { class: 'link', type: 'button', onclick: () => lezioniApriScheda(x.id) }, 'Scheda ›') : null))),
        ...(sc.length > quanti ? [h('button', { class: 'link', type: 'button', onclick: () => { quanti += 15; dipingi(); } }, `Mostra altri (${sc.length - quanti})`)] : []));
    };
    dipingi();
    const sedi = [...new Set(elenco.map((x) => x.sede_id))];
    zona.replaceChildren(piega({ titolo: `CERTIFICATI DA SOLLECITARE (${elenco.length})`, chiave: 'cert-sollecitare', aperta: true, nota: 'dal più vecchio' },
      h('p', { class: 'muted' }, 'Chi si allena con il certificato scaduto o mancante. Il messaggio è già scritto: si apre WhatsApp e lo mandi tu. L\'app si ricorda quando l\'hai sollecitato.'),
      sedi.length > 1 ? scelta({ tutte: 'Tutte', modena: 'Modena', mantova: 'Mantova' }, sede, (k) => { sede = k; quanti = 15; dipingi(); }, 'Sede') : null, lista));
  })();
  return zona;
}

// Foto profilo: ritaglio quadrato 480 px, così si carica in fretta.
async function fotoQuadrata(file) {
  const img = await createImageBitmap(file); const lato = Math.min(img.width, img.height);
  const tela = document.createElement('canvas'); tela.width = 480; tela.height = 480;
  tela.getContext('2d').drawImage(img, (img.width - lato) / 2, (img.height - lato) / 2, lato, lato, 0, 0, 480, 480);
  const b = await new Promise((fatto) => tela.toBlob(fatto, 'image/jpeg', 0.85));
  if (!b) throw new Error('Questa foto non si legge: provane un\'altra.');
  return b;
}
const iniziali = (nome, cognome) => `${(nome || '').trim().charAt(0)}${(cognome || '').trim().charAt(0)}`.toUpperCase() || '?';
function avatar(nome, cognome, url, lato = 40) {
  const el = h('span', { class: 'avatar', style: `width:${lato}px;height:${lato}px;font-size:${Math.round(lato * 0.38)}px`, 'aria-hidden': 'true' }, iniziali(nome, cognome));
  if (url) metti(el, url);
  return el;
}
function metti(el, url) { const testo = el.textContent; const img = h('img', { src: url, alt: '' }); img.addEventListener('error', () => { el.textContent = testo; }); el.replaceChildren(img); }
// Pallino rosso accanto al nome di chi non ha pagato una rata scaduta o non ha il certificato: l'allenatore glielo ricorda in campo.
async function segnaAvvisi(mappa) {
  try {
    const ids = Object.keys(mappa); if (!ids.length) return;
    const av = await api.avvisiIscritti(ids);
    for (const [id, a] of Object.entries(av || {})) {
      const m = mappa[id]; if (!m) continue;
      const cert = a.certificato === 'mancante' || a.certificato === 'scaduto';
      const cosa = [cert && !(m.cert === 'mancante' || m.cert === 'scaduto') ? (a.certificato === 'mancante' ? 'Certificato mancante' : 'Certificato scaduto') : null, Number(a.da_pagare) > 0 ? `Da pagare ${euro(a.da_pagare)}` : null].filter(Boolean);
      const motivo = [cert ? (a.certificato === 'mancante' ? 'manca il certificato' : 'certificato scaduto') : null, Number(a.da_pagare) > 0 ? 'una rata da pagare' : null].filter(Boolean).join(' e ');
      if (!motivo) continue;
      m.nomeB.prepend(h('span', { class: 'pallino-rosso', title: `Da ricordare: ${motivo}`, role: 'img', 'aria-label': `Da ricordare: ${motivo}` }));
      m.segni.replaceChildren(...cosa.map((c) => h('span', { class: 'targa mini rossa' }, c)));
    }
  } catch (e) { console.error(e); }
}
// Riempie gli avatar di una lista di iscritti: { id: elemento }.
async function riempiAvatarIscritti(mappa) {
  try {
    const ids = Object.keys(mappa); if (!ids.length) return;
    const percorsi = await api.fotoIscritti(ids); const link = await api.linkFotoProfilo(Object.values(percorsi));
    for (const [id, p] of Object.entries(percorsi)) if (link[p] && mappa[id]) metti(mappa[id], link[p]);
  } catch (e) { console.error(e); }
}
// La mia foto: si carica dalla pagina dell'iscritto e da quella dell'allenatore.
function schedaMiaFoto() {
  const zona = h('section', { class: 'card' }, h('p', { class: 'muted' }, 'Carico la tua foto…'));
  const disegna = async () => {
    let f; try { f = await api.miaFoto(); } catch (e) { console.error(e); zona.remove(); return; }
    if (!f || (!f.iscritto && !f.squadra)) { zona.remove(); return; }
    let url = null; if (f.percorso) { try { url = (await api.linkFotoProfilo([f.percorso]))[f.percorso]; } catch (e) { console.error(e); } }
    const scegli = h('input', { type: 'file', accept: 'image/*', class: 'nascosto', 'aria-label': 'Scegli una foto' });
    const genitore = h('input', { type: 'checkbox', checked: !!f.genitore_ok });
    const carica = h('button', { class: 'btn', type: 'button' }, url ? 'Cambia foto' : 'Metti una foto');
    carica.addEventListener('click', () => {
      if (f.minorenne && !genitore.checked) { toast('Prima spunta "il genitore è d\'accordo".'); return; }
      scegli.click(); });
    scegli.addEventListener('change', async () => {
      const file = scegli.files && scegli.files[0]; if (!file) return;
      carica.disabled = true; carica.textContent = 'Carico…';
      try { const piccola = await fotoQuadrata(file); const p = await api.caricaFotoProfilo(piccola); await api.impostaMiaFoto(p, genitore.checked); toast('Foto messa: ora la vedono tutti nell\'app.'); await disegna(); }
      catch (e) { errore(e); carica.disabled = false; carica.textContent = url ? 'Cambia foto' : 'Metti una foto'; } });
    const togli = url ? h('button', { class: 'link', type: 'button' }, 'Togli la foto') : null;
    if (togli) togli.addEventListener('click', async () => { togli.disabled = true; try { await api.impostaMiaFoto(null, false); toast('Foto tolta.'); await disegna(); } catch (e) { errore(e); togli.disabled = false; } });
    zona.replaceChildren(h('p', { class: 'hand' }, 'LA TUA FOTO'),
      h('div', { class: 'mia-foto' }, avatar(f.nome, f.cognome, url, 88),
        h('p', { class: 'muted' }, url ? 'La vedono gli allenatori e gli altri iscritti nell\'app: così ti riconoscono in campo.' : 'Metti una foto del viso: gli allenatori ti riconoscono subito, anche quando vieni a recuperare.')),
      f.minorenne ? h('label', { class: 'spunta-riga' }, genitore, h('span', { class: 'mz-spunta-testo' }, 'Ho meno di 18 anni: il genitore è d\'accordo a mettere la foto')) : null,
      scegli, h('div', { class: 'mz-azioni' }, carica, togli));
  };
  disegna();
  return zona;
}

// Bacheca: foto e video degli iscritti. La vede solo chi e' entrato nell'app.
function schedaBacheca(capo) {
  const corpo = h('div', {});
  const apri = h('button', { class: 'btn vuoto', type: 'button' }, 'Apri la bacheca');
  corpo.append(h('p', { class: 'muted' }, capo ? 'Foto e video pubblicati dagli iscritti. Qui elimini quello che non va e vedi i post segnalati.' : 'Foto e video della scuola, pubblicati da voi. La vede solo chi è entrato nell\'app.'), apri);
  const carica = async () => {
    corpo.replaceChildren(h('p', { class: 'muted' }, 'Carico la bacheca…'));
    let dati;
    try { dati = await api.bacheca(); } catch (e) { console.error(e); corpo.replaceChildren(h('p', { class: 'muted' }, 'La bacheca non è ancora attiva.')); return; }
    const post = (dati && dati.post) || [];
    const voce = (x) => {
      const zona = h('div', { class: 'azione' });
      const fai = (testo, classe, azione, fatto) => h('button', { class: classe, type: 'button', onclick: async (e) => { e.target.disabled = true; try { await azione(); toast(fatto); await carica(); } catch (er) { errore(er); e.target.disabled = false; } } }, testo);
      if (capo && x.nascosto) zona.append(fai('Rimetti visibile', 'btn vuoto piccolo', () => api.ripristinaPost(x.id), 'Post di nuovo visibile.'));
      if (x.mio || capo) zona.append(fai('Elimina', capo && !x.mio ? 'btn vuoto piccolo' : 'link', () => api.eliminaPost(x.id), 'Post eliminato.'));
      else zona.append(x.segnalato_da_me ? h('span', { class: 'muted' }, 'Segnalato alla segreteria') : fai('Segnala', 'link', () => api.segnalaPost(x.id), 'Segnalato: la segreteria lo guarda.'));
      return h('div', { class: 'riga' },
        x.url ? (x.tipo === 'video' ? h('video', { class: 'media', src: x.url, controls: true, preload: 'metadata', playsinline: true }) : h('img', { class: 'media', src: x.url, alt: x.testo || `Foto di ${x.autore}`, loading: 'lazy' })) : h('p', { class: 'muted' }, 'File non disponibile.'),
        h('div', { class: 'row' }, h('b', {}, x.autore), h('span', { class: 'muted' }, dataOra(x.creato_il))), x.testo ? h('p', {}, x.testo) : null,
        capo && Number(x.segnalazioni) ? h('p', { class: 'allerta' }, `${x.segnalazioni} ${Number(x.segnalazioni) === 1 ? 'segnalazione' : 'segnalazioni'}${x.nascosto ? ': nascosto agli iscritti finché non decidi' : ''}`) : null, zona);
    };
    let modulo = null;
    if (dati.posso_pubblicare) {
      const file = h('input', { type: 'file', accept: 'image/*,video/*' }), testo = h('input', { type: 'text', maxlength: 300, placeholder: 'Una riga di testo (facoltativa)' }), daccordo = h('input', { type: 'checkbox' });
      const pubblica = h('button', { class: 'btn', type: 'button', onclick: async () => {
        const f = file.files && file.files[0];
        if (!f) { toast('Scegli prima una foto o un video.'); return; }
        const video = (f.type || '').startsWith('video/');
        if (!video && !(f.type || '').startsWith('image/')) { toast('Si pubblicano solo foto o video.'); return; }
        if (video && f.size > 20 * 1024 * 1024) { toast('Il video è troppo grande: massimo 20 MB, circa 20-30 secondi.'); return; }
        if (!daccordo.checked) { toast('Conferma che le persone nella foto sono d\'accordo.'); return; }
        pubblica.disabled = true; pubblica.textContent = 'Carico…';
        try { await api.pubblica(video ? f : await rimpicciolisci(f), video ? 'video' : 'foto', testo.value.trim()); toast('Pubblicato.'); await carica(); }
        catch (e) { errore(e); pubblica.disabled = false; pubblica.textContent = 'Pubblica'; }
      } }, 'Pubblica');
      modulo = h('div', { class: 'azione' }, campo('Foto o video (video fino a 20 MB)', file), testo,
        h('label', { class: 'spunta' }, daccordo, h('span', {}, 'Le persone che si vedono sono d\'accordo. Niente minorenni senza il consenso dei genitori.')), pubblica);
    } else if (!capo) modulo = h('p', { class: 'muted' }, 'Chi ha meno di 18 anni può guardare la bacheca ma non pubblicare.');
    corpo.replaceChildren(...[modulo, post.length ? h('div', { class: 'lista' }, ...post.map(voce)) : h('p', { class: 'muted' }, 'Ancora nessuna foto: pubblica la prima.')].filter(Boolean));
  };
  apri.addEventListener('click', carica);
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'BACHECA'), corpo);
}

// Cerco socio: chi cerca un compagno per un torneo trova chi cerca la stessa cosa.
const CATEGORIE_SOCIO = { M: 'Maschile', F: 'Femminile', X: 'Misto' };
const LIVELLI_GIOCO = { principiante: 'Principiante', amatoriali: 'Tornei amatoriali', podi_amatoriali: 'Podi tornei amatoriali', podi_l1: 'Podi L1', podi_l2: 'Podi L2' };
const posto = (p) => (p === 1 ? '🥇 1°' : p === 2 ? '🥈 2°' : p === 3 ? '🥉 3°' : `${p}°`);
const ENTE_SITO = { fipav: 'federvolley.it', aibvc: 'aibvc.app' };

// Instagram e YouTube della scuola: li usa l'app nei riquadri "Seguici", nella diretta e sotto i podi dei tornei.
function schedaCanaleYoutube() {
  const ig = h('input', { type: 'text', placeholder: '@nomepagina oppure https://www.instagram.com/…' });
  const yt = h('input', { type: 'url', placeholder: 'https://www.youtube.com/@…' });
  api.social().then((d) => { if (d && d.instagram) ig.value = d.instagram; if (d && d.youtube) yt.value = d.youtube; }).catch(() => {});
  const salva = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { salva.disabled = true; try { await api.admin.impostaSocial(ig.value.trim(), yt.value.trim()); api._social = null; toast('Collegamenti salvati.'); } catch (e) { errore(e); } salva.disabled = false; } }, 'Salva');
  return h('details', { class: 'card' }, h('summary', { class: 'hand' }, 'INSTAGRAM, YOUTUBE E DIRETTE'),
    h('p', { class: 'muted' }, 'Per una diretta: programma la live su YouTube, copia il suo link e incollalo nell\'evento ("Diretta YouTube").'), campo('Pagina Instagram', ig), campo('Canale YouTube', yt), salva);
}

// Chi si colora nei tornei FIPAV e AIBVC oltre agli iscritti con abbonamento: atleti della Club Series e aggiunti a mano.
function schedaAtletiMba() {
  const lista = h('div', { class: 'lista' }), conto = h('p', { class: 'muted' });
  let tutti = [], cerca = '';
  const dipingi = () => {
    const q = cerca.toLowerCase(); const v = tutti.filter((a) => !q || a.nome.toLowerCase().includes(q));
    conto.textContent = `${tutti.length} atleti (${tutti.filter((a) => a.fonte === 'a_mano').length} aggiunti a mano).`;
    lista.replaceChildren(...v.slice(0, 60).map((a) => h('div', { class: 'row' }, h('span', {}, a.nome, h('span', { class: 'muted' }, a.fonte === 'a_mano' ? ' · a mano' : ` · Club Series ${(a.stagioni || []).map((x) => `${Number(x) - 1}/${String(x).slice(2)}`).join(', ')}`)),
      h('button', { class: 'link', type: 'button', onclick: async () => { if (!confirm(`Togliere ${a.nome}?`)) return; try { await api.admin.atletiMbaTogli(a.id); tutti = tutti.filter((x) => x.id !== a.id); dipingi(); } catch (e) { errore(e); } } }, 'Togli'))));
  };
  const carica = async () => { try { tutti = await api.admin.atletiMba(); dipingi(); } catch (e) { console.error(e); } };
  const nuovo = h('input', { type: 'text', placeholder: 'Nome e cognome' });
  const aggiungi = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { const n = nuovo.value.trim(); if (!n.includes(' ')) { toast('Scrivi nome e cognome.'); return; }
    aggiungi.disabled = true; try { await api.admin.atletiMbaAggiungi(n); nuovo.value = ''; toast(`${n} aggiunto.`); await carica(); } catch (e) { errore(e); } aggiungi.disabled = false; } }, 'Aggiungi');
  const box = h('details', { class: 'card', ontoggle: (e) => { if (e.target.open && !tutti.length) carica(); } }, h('summary', { class: 'hand' }, 'ATLETI MBA NEI TORNEI'),
    h('p', { class: 'muted' }, 'Nei tornei FIPAV e AIBVC si colorano in azzurro: chi ha un abbonamento in corso, gli atleti delle squadre Mutina Beach Academy della Club Series e chi aggiungi qui (es. allenatori, atleti senza abbonamento).'),
    campo('Aggiungi un atleta', nuovo), aggiungi,
    h('input', { type: 'search', placeholder: 'Cerca', 'aria-label': 'Cerca atleta', oninput: (e) => { cerca = e.target.value; dipingi(); } }), conto, lista);
  return box;
}

// Riquadro "Seguici": Instagram e YouTube della scuola.
function schedaSocial() {
  const zona = h('div', {});
  api.social().then((d) => {
    if (!d || (!d.instagram && !d.youtube)) return;
    zona.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'SEGUICI'),
      h('p', { class: 'muted' }, 'Foto dei tornei, video delle lezioni, dirette e novità della scuola.'),
      h('div', { class: 'azione' }, d.instagram ? h('a', { class: 'btn piccolo', href: d.instagram, target: '_blank', rel: 'noopener' }, '📸 Instagram') : null,
        d.youtube ? h('a', { class: 'btn vuoto piccolo', href: d.youtube, target: '_blank', rel: 'noopener' }, '▶ YouTube') : null)));
  });
  return zona;
}
// Sotto un podio o una diretta: "Foto e video su Instagram".
function linkInstagram(testo = 'Foto e video su Instagram') {
  const zona = h('span', {});
  api.social().then((d) => { if (d && d.instagram) zona.replaceChildren(h('a', { class: 'btn vuoto piccolo', href: d.instagram, target: '_blank', rel: 'noopener' }, '📸 ' + testo)); });
  return zona;
}

// Diretta YouTube dei tornei della scuola: il riquadro compare a tutti da una settimana prima fino alla sera del torneo.
const idYoutube = (u) => { const m = String(u || '').match(/(?:youtu\.be\/|[?&]v=|\/live\/|\/embed\/|\/shorts\/)([A-Za-z0-9_-]{11})/); return m ? m[1] : null; };
function schedaDiretta() {
  const zona = h('div', {});
  (async () => {
    let d; try { d = await api.dirette(); } catch (e) { console.error(e); return; }
    if (!d) return;
    const ora = Date.now();
    const pezzi = (d.dirette || []).map((x) => {
      const inizio = new Date(x.inizia).getTime(), live = ora >= inizio - 30 * 60000;
      const id = idYoutube(x.url);
      return h('section', { class: 'card diretta' }, h('p', { class: 'hand' }, live ? '🔴 IN DIRETTA' : 'DIRETTA IN PROGRAMMA'),
        h('p', {}, h('b', {}, x.nome), h('span', { class: 'muted' }, ` · ${live ? 'su YouTube' : new Date(x.inizia).toLocaleString('it-IT', { weekday: 'long', day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' })}`)),
        live && id ? h('div', { class: 'video' }, h('iframe', { src: `https://www.youtube-nocookie.com/embed/${id}?autoplay=0&rel=0&playsinline=1`, title: `Diretta: ${x.nome}`, allow: 'autoplay; encrypted-media; picture-in-picture; fullscreen', allowfullscreen: true, loading: 'lazy', referrerpolicy: 'strict-origin-when-cross-origin' })) : null,
        h('div', { class: 'azione' }, h('a', { class: 'btn piccolo', href: x.url, target: '_blank', rel: 'noopener' }, live ? 'Guarda su YouTube' : 'Attiva il promemoria su YouTube'),
          d.canale ? h('a', { class: 'btn vuoto piccolo', href: d.canale, target: '_blank', rel: 'noopener' }, 'Iscriviti al canale') : null, linkInstagram('Instagram')));
    });
    zona.replaceChildren(...pezzi);
  })();
  return zona;
}

// Lista d'ingresso, gironi e tabellone in tempo reale, dalle fonti ufficiali (aibvc.app e federvolley.it). Mentre il torneo è in corso si aggiorna da solo ogni minuto.
const INGRESSI = { MAIN_DRAW: 'Tabellone principale', QUALIFICATION: 'Qualificazioni', RESERVE: 'Riserve', WILDCARD: 'Wild card' };
const FASI_LIVE = { IN_PROGRESS: '🔴 In corso', COMPLETED: 'Concluso', FINISHED: 'Concluso', REGISTRATION: 'Iscrizioni aperte', REGISTRATION_OPEN: 'Iscrizioni aperte', REGISTRATION_CLOSED: 'Iscrizioni chiuse', SCHEDULED: 'In programma', DRAW_PUBLISHED: 'Tabellone pubblicato' };
function vistaLiveTorneo(ente, codice) {
  const zona = h('div', { class: 'risultati-torneo' }, h('p', { class: 'muted' }, 'Carico lista d\'ingresso e tabellone…'));
  let timer = null;
  let nostri = new Set();
  let seguita = null;
  try { const v = localStorage.getItem(`mba-live:${ente}:${codice}`); if (v) seguita = Number(v); } catch (e) { /* niente */ }
  const disegna = (d) => {
    const aperti = new Set([...zona.querySelectorAll('details[open] > summary')].map((x) => x.textContent.split(' · ')[0].split(' (')[0]));
    const sq = d.squadre || [];
    // si colora solo il singolo giocatore iscritto, non il compagno
    const cognome = (g) => g.split(' ').slice(-1)[0];
    const chi = (x) => {
      if (typeof x !== 'number') return x || 'da definire';
      const q = sq[x]; if (!q) return '?';
      if (!q.giocatori.length || !q.giocatori.some((g) => nostri.has(g))) return q.coppia || q.giocatori.join(' / ');
      const pezzi = []; q.giocatori.forEach((g, i) => { if (i) pezzi.push('/'); pezzi.push(nostri.has(g) ? h('span', { class: 'nostro' }, cognome(g)) : cognome(g)); });
      return h('span', {}, ...pezzi);
    };
    const pezzi = [h('p', { class: 'muted' }, [FASI_LIVE[d.fase] || d.fase, d.letto_il ? `aggiornato alle ${new Date(d.letto_il).toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit' })}` : null, `fonte ${d.fonte || 'ente'}`].filter(Boolean).join(' · ')), d.nota ? h('p', { class: 'muted' }, d.nota) : null, nostri.size ? h('p', {}, h('span', { class: 'nostro' }, '● di Mutina Beach Academy'), h('span', { class: 'muted' }, ` · ${nostri.size} ${nostri.size === 1 ? 'giocatore' : 'giocatori'} in gara`)) : null];
    // lista d'ingresso, divisa per tabellone principale, qualificazioni e riserve
    const gruppi = {};
    sq.forEach((s) => { const k = s.ingresso || 'MAIN_DRAW'; (gruppi[k] = gruppi[k] || []).push(s); });
    if (sq.length) pezzi.push(h('details', { class: 'fase', open: !(d.partite || []).some((p) => p.set && p.set.length) ? true : null }, h('summary', {}, `Lista d'ingresso (${sq.length} coppie)`),
      ...Object.entries(gruppi).map(([k, l]) => h('div', {}, h('p', { class: 'etichetta' }, `${INGRESSI[k] || k} · ${l.length}`),
        h('ol', { class: 'classifica' }, ...l.map((s) => h('li', {}, h('b', {}, ...s.giocatori.flatMap((g, i) => [i ? ' e ' : null, nostri.has(g) ? h('span', { class: 'nostro' }, g) : g])), s.punti != null ? h('span', { class: 'muted' }, ` · ${Math.round(s.punti)} punti`) : null, s.club ? h('span', { class: 'muted' }, ` · ${s.club}`) : null)))))));
    // gironi e turni, con le loro partite
    const partitePer = {};
    (d.partite || []).forEach((p) => { (partitePer[p.turno] = partitePer[p.turno] || []).push(p); });
    const tutte = d.partite || [];
    const giorni = new Set(tutte.map((p) => p.data).filter(Boolean));
    const quando = (p) => [p.numero != null ? `Gara ${p.numero}` : null, giorni.size > 1 && p.data ? giornoBreve(p.data) : null, p.ora ? `ore ${p.ora}` : null, p.campo ? `campo ${p.campo}` : null].filter(Boolean).join(' · ');
    const riga = (p) => {
      const set = (p.set || []).map(([x, y]) => `${x}-${y}`).join(' ');
      return h('div', { class: 'partita' + (seguita != null && (p.a === seguita || p.b === seguita) ? ' seguita-riga' : '') }, p.numero != null ? h('span', { class: 'muted' }, `G${p.numero} `) : null,
        h('span', { class: p.vince === 0 ? 'vince' : null }, chi(p.a)), h('span', { class: 'muted' }, ' vs '), h('span', { class: p.vince === 1 ? 'vince' : null }, chi(p.b)),
        p.in_campo ? h('span', { class: 'allerta' }, ' 🔴 in campo') : null,
        set ? h('span', { class: 'set' }, ` ${set}`) : h('span', { class: 'muted' }, [giorni.size > 1 && p.data ? ` ${giornoBreve(p.data)}` : '', p.ora ? ` ore ${p.ora}` : '', p.campo ? ` · campo ${p.campo}` : ''].join('') || ' da giocare'));
    };
    // ordine di gioco e collegamenti "Vincente gara 12" / "Perdente gara 12"
    const chiaveOrdine = (p) => `${p.data || '9999-99-99'} ${p.ora || '99:99'} ${String(p.numero ?? 99999).padStart(6, '0')}`;
    const daGiocare = tutte.filter((p) => !(p.set && p.set.length) && p.vince == null && p.a !== 'Bye' && p.b !== 'Bye').sort((x, y) => (y.in_campo - x.in_campo) || chiaveOrdine(x).localeCompare(chiaveOrdine(y)));
    const dopo = (p, vinto) => p.numero == null ? null : tutte.find((q) => [q.a, q.b].some((z) => typeof z === 'string' && new RegExp(`^(${vinto ? 'vinc|w' : 'perd|l|p'})\\D*${p.numero}$`, 'i').test(z.trim())));
    const nomeSq = (n) => { const q = sq[n]; return q ? (q.coppia || q.giocatori.join(' / ')) : '?'; };
    const testoChi = (x) => typeof x === 'number' ? nomeSq(x) : (x || 'da definire');
    const pannello = (n) => {
      const mie = tutte.filter((p) => p.a === n || p.b === n);
      const fatte = mie.filter((p) => p.vince != null);
      const prossima = daGiocare.find((p) => p.a === n || p.b === n);
      const righe = [];
      for (const t of (d.turni || [])) if (t.girone && t.classifica && t.classifica.includes(n)) righe.push(h('p', {}, `Girone ${t.girone}: `, h('b', {}, `${t.classifica.indexOf(n) + 1}° posto`)));
      fatte.forEach((p) => { const vinta = (p.a === n) === (p.vince === 0); righe.push(h('p', {}, h('span', { class: vinta ? 'ok' : 'muted' }, vinta ? '✓ Vinta ' : '✗ Persa '), `contro ${testoChi(p.a === n ? p.b : p.a)} `, h('span', { class: 'muted' }, (p.set || []).map(([x, y]) => p.a === n ? `${x}-${y}` : `${y}-${x}`).join(' ')))); });
      if (prossima) {
        righe.push(h('div', { class: 'prossima-partita' }, h('p', { class: 'hand' }, prossima.in_campo ? '🔴 IN CAMPO ORA' : 'PROSSIMA PARTITA'), h('p', {}, h('b', {}, `contro ${testoChi(prossima.a === n ? prossima.b : prossima.a)}`)), quando(prossima) ? h('p', { class: 'muted' }, quando(prossima)) : null));
        const v = dopo(prossima, true), l = dopo(prossima, false);
        const cosa = (q, lato) => q ? `Gara ${q.numero}${q.ora ? ' · ore ' + q.ora : ''}${q.campo ? ' · campo ' + q.campo : ''} contro ${testoChi(q.a === lato ? q.b : q.a)}` : null;
        const lv = v && ([v.a, v.b].find((z) => typeof z === 'string' && /^(vinc|w)/i.test(z.trim()) && z.includes(String(prossima.numero))));
        const ll = l && ([l.a, l.b].find((z) => typeof z === 'string' && /^(perd|l|p)/i.test(z.trim()) && z.includes(String(prossima.numero))));
        if (v || l) righe.push(h('div', { class: 'se-vince' }, v ? h('p', {}, h('span', { class: 'ok' }, 'Se vince: '), cosa(v, lv)) : null, l ? h('p', {}, h('span', { class: 'muted' }, 'Se perde: '), cosa(l, ll)) : null));
      } else righe.push(h('p', { class: 'muted' }, fatte.length ? 'Nessun\'altra partita in programma per ora.' : 'Partite non ancora pubblicate.'));
      return righe;
    };
    // le nostre coppie e la coppia seguita
    const nostreSq = sq.filter((q) => q.giocatori.some((g) => nostri.has(g))).map((q) => q.n);
    if (nostreSq.length && tutte.length) pezzi.push(h('details', { class: 'fase', open: true }, h('summary', {}, `Le coppie di MBA (${nostreSq.length})`),
      ...nostreSq.map((n) => h('div', { class: 'coppia-nostra' }, h('p', { class: 'hand' }, nomeSq(n).toUpperCase()), ...pannello(n)))));
    if (sq.length && tutte.length) {
      const sel = h('select', { 'aria-label': 'Coppia da seguire' }, h('option', { value: '' }, 'Scegli una coppia'), ...sq.map((q) => q.n).sort((x, y) => nomeSq(x).localeCompare(nomeSq(y))).map((n) => h('option', { value: String(n), selected: n === seguita ? true : null }, nomeSq(n))));
      sel.addEventListener('change', () => { seguita = sel.value === '' ? null : Number(sel.value); try { localStorage.setItem(`mba-live:${ente}:${codice}`, sel.value); } catch (e) { /* niente */ } disegna(d); });
      pezzi.push(h('details', { class: 'fase', open: seguita != null ? true : null }, h('summary', {}, 'Segui una coppia'), sel, ...(seguita != null && sq[seguita] ? pannello(seguita) : [])));
    }
    if (daGiocare.length) pezzi.push(h('details', { class: 'fase', open: true }, h('summary', {}, 'A seguire'),
      ...daGiocare.slice(0, 8).map((p) => h('div', { class: 'partita' + (seguita != null && (p.a === seguita || p.b === seguita) ? ' seguita-riga' : '') }, h('p', { class: 'muted piccolo' }, [quando(p), (d.turni || []).find((t) => t.n === p.turno) ? (((x) => x.nome + (x.girone ? ' ' + x.girone : ''))((d.turni || []).find((t) => t.n === p.turno))) : null].filter(Boolean).join(' · ')),
        h('p', {}, chi(p.a), h('span', { class: 'muted' }, ' vs '), chi(p.b), p.in_campo ? h('span', { class: 'allerta' }, ' 🔴 in campo') : null)))));
    (d.turni || []).forEach((t) => {
      const lista = partitePer[t.n] || [];
      if (!lista.length && !(t.classifica && t.classifica.length)) return;
      const giocate = lista.filter((p) => p.set && p.set.length).length;
      pezzi.push(h('details', { class: 'fase', open: giocate > 0 && giocate < lista.length ? true : null },
        h('summary', {}, `${t.nome}${t.girone ? ' ' + t.girone : ''}${t.fase === 'QUALIFICATION' ? ' (qualificazioni)' : ''} · ${giocate}/${lista.length}`),
        t.classifica && t.classifica.length ? h('ol', { class: 'classifica' }, ...t.classifica.map((n) => h('li', {}, chi(n)))) : null,
        ...lista.map(riga)));
    });
    if (!sq.length && !(d.partite || []).length) pezzi.push(h('p', { class: 'muted' }, 'Lista d\'ingresso e tabellone non sono ancora pubblicati.'));
    zona.replaceChildren(...pezzi);
    if (aperti.size) zona.querySelectorAll('details > summary').forEach((x) => { if (aperti.has(x.textContent.split(' · ')[0].split(' (')[0])) x.parentElement.open = true; });
  };
  const leggi = async () => {
    if (!zona.isConnected && timer) { clearInterval(timer); return; }
    try { const d = await api.torneoLive(ente, codice); if (!nostri.size) nostri = new Set(await api.nostriGiocatori([...new Set((d.squadre || []).flatMap((x) => x.giocatori))]).catch(() => [])); disegna(d); if (d.fase === 'IN_PROGRESS' && !timer) timer = setInterval(leggi, 60000); if (d.fase !== 'IN_PROGRESS' && timer) { clearInterval(timer); timer = null; } }
    catch (e) { console.error(e); if (!zona.querySelector('.partita, ol')) zona.replaceChildren(h('p', { class: 'muted' }, e.message || 'Dati in tempo reale non disponibili adesso.')); }
  };
  leggi();
  return zona;
}

// Classifica e tabellone di un torneo FIPAV o AIBVC, letti dai siti ufficiali e mostrati dentro l'app.
function vistaRisultatiTorneo(ente, codice) {
  const zona = h('div', { class: 'risultati-torneo' }, h('p', { class: 'muted' }, 'Carico classifica e partite…'));
  (async () => {
    let r;
    try { r = await api.risultatiTorneo(ente, codice); } catch (e) { console.error(e); zona.replaceChildren(h('p', { class: 'muted' }, 'Risultati non disponibili in questo momento.')); return; }
    if (!r) { zona.replaceChildren(h('p', { class: 'muted' }, 'I risultati di questo torneo non sono ancora arrivati: li leggiamo dai siti ufficiali più volte al giorno.')); return; }
    const t = r.torneo || {}, cl = r.classifica || [], pa = r.partite || [];
    const nostri = new Set(await api.nostriGiocatori([...new Set(cl.flatMap((x) => x.giocatori || []))]).catch(() => []));
    const pezzi = [];
    if (cl.length) {
      pezzi.push(h('p', { class: 'hand' }, 'CLASSIFICA FINALE'));
      pezzi.push(h('ol', { class: 'classifica' }, ...cl.map((x) => h('li', { class: x.posizione <= 3 ? 'podio' : null },
        h('b', {}, x.posizione ? posto(x.posizione) : '–'), ' ', h('span', {}, x.coppia),
        x.giocatori && x.giocatori.length ? h('span', { class: 'muted' }, ' · ', ...x.giocatori.flatMap((g, i) => [i ? ' e ' : null, nostri.has(g) ? h('span', { class: 'nostro' }, g) : g])) : null))));
    }
    if (pa.length) {
      const fasi = []; const perFase = {};
      pa.forEach((p) => { const f = p.fase || 'Partite'; if (!perFase[f]) { perFase[f] = []; fasi.push(f); } perFase[f].push(p); });
      pezzi.push(h('p', { class: 'hand' }, 'PARTITE'));
      fasi.forEach((f, k) => pezzi.push(h('details', { class: 'fase', open: k >= fasi.length - 2 ? true : null }, h('summary', {}, `${f} (${perFase[f].length})`),
        ...perFase[f].map((p) => {
          const set = (p.set_a || []).map((v, i) => `${v}-${(p.set_b || [])[i] ?? '?'}`).join(' ');
          return h('div', { class: 'partita' }, h('span', { class: p.vince === 1 ? 'vince' : null }, p.coppia_a), h('span', { class: 'muted' }, ' vs '), h('span', { class: p.vince === 2 ? 'vince' : null }, p.coppia_b),
            set ? h('span', { class: 'set' }, ` ${set}`) : h('span', { class: 'muted' }, ' da giocare'), p.campo ? h('span', { class: 'muted' }, ` · campo ${p.campo}`) : null);
        }))));
    } else if (cl.length) pezzi.push(h('p', { class: 'muted' }, 'Le partite una per una si tengono solo per i tornei degli ultimi 3 mesi.'));
    if (!pezzi.length) pezzi.push(h('p', { class: 'muted' }, 'Per questo torneo l\'ente non ha ancora pubblicato i risultati.'));
    if (/^https:\/\//.test(t.link || '')) pezzi.push(h('a', { class: 'link', href: t.link, target: '_blank', rel: 'noopener' }, `Pagina ufficiale su ${ENTE_SITO[t.ente || ente] || 'sito dell\'ente'}`));
    zona.replaceChildren(...pezzi);
  })();
  return zona;
}

// Piazzamenti dal 1° al 5° posto nei tornei FIPAV e AIBVC (dal 2025). Ogni torneo si apre con la sua classifica.
function bloccoStorico(st, vuoto) {
  if (!st) return null;
  const pz = st.piazzamenti || [];
  if (!pz.length) return h('p', { class: 'muted' }, vuoto || 'Nessun piazzamento nei primi 5 trovato nei tornei FIPAV e AIBVC dal 2025.');
  const sintesi = [Number(st.vittorie) ? `${st.vittorie} ${Number(st.vittorie) === 1 ? 'vittoria' : 'vittorie'}` : null, Number(st.podi) ? `${st.podi} ${Number(st.podi) === 1 ? 'podio' : 'podi'}` : null,
    `${st.top5 || pz.length} nei primi 5`].filter(Boolean).join(' · ');
  return h('details', { class: 'storico' }, h('summary', {}, h('b', {}, '🏐 ' + sintesi), h('span', { class: 'muted' }, ' — vedi i tornei')),
    ...pz.map((x) => {
      const dettaglio = h('div', {});
      const apri = h('button', { class: 'link', type: 'button', onclick: () => { if (dettaglio.childNodes.length) { dettaglio.replaceChildren(); return; } dettaglio.replaceChildren(vistaRisultatiTorneo(x.ente, x.codice)); } }, 'Classifica');
      return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, posto(x.posizione)), h('span', { class: 'targa mini' }, `${ENTI[x.ente] || x.ente}${x.livello ? ' · ' + x.livello : ''}`)),
        h('p', {}, x.torneo || x.tipologia || 'Torneo'), h('p', { class: 'muted' }, [giornoBreve(x.dal), x.citta, x.coppia ? `in coppia: ${x.coppia}` : null].filter(Boolean).join(' · ')), apri, dettaglio);
    }));
}

// Cerco socio: la bacheca di chi cerca un compagno per un torneo (FIPAV, AIBVC o della scuola), aperta a tutti quelli che entrano nell'app.
function schedaCercaSocio() {
  const zona = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'CERCO SOCIO'), h('p', { class: 'muted' }, 'Carico…'));
  let filtroGenere = 'tutti', filtroLivello = '';
  const carica = async (aperto) => {
    let s;
    try { s = await api.socioBacheca(); } catch (e) { console.error(e); zona.replaceChildren(h('p', { class: 'hand' }, 'CERCO SOCIO'), h('p', { class: 'muted' }, 'Cerco socio non è ancora attivo.')); return; }
    const io = s.io || {}, annunci = s.annunci || [], tornei = s.tornei || [];
    const percorsi = [s.mia && s.mia.foto_profilo, ...((s.mia && s.mia.foto) || []), ...annunci.flatMap((a) => [a.foto_profilo, ...(a.foto || [])])].filter(Boolean);
    const link = await api.linkFoto(percorsi).catch((e) => { console.error(e); return {}; });
    const titoloT = (t) => t ? `${t.nome}${t.dal ? ' · ' + giornoBreve(t.dal) : ''}${t.dove ? ' · ' + t.dove : ''}` : null;
    const galleria = (lista) => lista && lista.length ? h('div', { class: 'socio-galleria' }, ...lista.filter((p) => link[p]).map((p) => h('a', { href: link[p], target: '_blank', rel: 'noopener' }, h('img', { src: link[p], alt: 'Foto', loading: 'lazy' })))) : null;

    const schedaPersona = (a, mia) => h('div', { class: 'riga socio' },
      h('div', { class: 'socio-testa' }, link[a.foto_profilo] ? h('img', { class: 'socio-foto', src: link[a.foto_profilo], alt: `Foto di ${a.nome}` }) : h('div', { class: 'socio-foto vuota' }, (a.nome || '?')[0]),
        h('div', {}, h('b', {}, `${a.nome} ${a.cognome || ''}`.trim()), h('div', {}, h('span', { class: 'targa mini' }, LIVELLI_GIOCO[a.livello] || a.livello), ' ', h('span', { class: 'muted' }, CATEGORIE_SOCIO[a.genere] || '')))),
      a.torneo ? h('p', {}, '🎯 ', titoloT(a.torneo)) : h('p', { class: 'muted' }, 'Per qualsiasi torneo'),
      a.nota ? h('p', {}, `“${a.nota}”`) : null,
      galleria(a.foto),
      a.storico ? bloccoStorico(a.storico, mia ? 'Non troviamo tuoi piazzamenti nei primi 5 dal 2025: se nelle classifiche compari con un nome diverso, scrivilo in "Come compari nelle classifiche".' : null) : null,
      mia ? null : waBottone(a.cellulare, `Ciao ${a.nome}, ho visto nell'app MBA che cerchi socio${a.torneo ? ' per ' + a.torneo.nome : ''} (${LIVELLI_GIOCO[a.livello] || ''}). Ti va di giocare insieme?`, 'Scrivile/gli su WhatsApp', 'btn piccolo'),
      !mia && !a.cellulare ? h('p', { class: 'muted' }, 'Non mostra il numero: ti avvisiamo noi via email se cerca come te.') : null,
      !mia && io.admin ? h('button', { class: 'link', type: 'button', onclick: async (e) => { if (!confirm(`Togliere la ricerca di ${a.nome}?`)) return; e.target.disabled = true; try { await api.admin.socioTogli(a.id); toast('Ricerca tolta.'); await carica(); } catch (er) { errore(er); e.target.disabled = false; } } }, 'Togli dalla bacheca (responsabile)') : null);

    // --- il modulo
    const modulo = () => {
      const m = s.mia || {};
      let genere = m.genere || 'X', fotoProfilo = m.foto_profilo || null, altre = [...(m.foto || [])];
      const nome = io.ospite ? h('input', { type: 'text', maxlength: 60, autocomplete: 'given-name', value: m.nome || io.nome || '' }) : null;
      const cognome = io.ospite ? h('input', { type: 'text', maxlength: 60, autocomplete: 'family-name', value: m.cognome || io.cognome || '' }) : null;
      const maggiorenne = io.ospite ? h('input', { type: 'checkbox', checked: !!s.mia }) : null;
      const anteprima = h('div', { class: 'socio-testa' });
      const dipingiProfilo = () => anteprima.replaceChildren(fotoProfilo && link[fotoProfilo] ? h('img', { class: 'socio-foto', src: link[fotoProfilo], alt: 'La tua foto' }) : h('div', { class: 'socio-foto vuota' }, '📷'),
        h('span', { class: 'muted' }, fotoProfilo ? 'Foto profilo caricata.' : 'Obbligatoria: una foto dove ti si vede bene in viso.'));
      const caricaUna = async (file) => { const p = await api.fotoSocio(await rimpicciolisci(file)); Object.assign(link, await api.linkFoto([p]).catch(() => ({}))); return p; };
      const inProfilo = h('input', { type: 'file', accept: 'image/*', onchange: async (e) => { const f = e.target.files[0]; if (!f) return; e.target.disabled = true;
        try { fotoProfilo = await caricaUna(f); dipingiProfilo(); } catch (er) { errore(er); } e.target.disabled = false; e.target.value = ''; } });
      const zonaAltre = h('div', { class: 'socio-galleria' });
      const dipingiAltre = () => zonaAltre.replaceChildren(...altre.map((p) => h('span', { class: 'mini-foto' }, link[p] ? h('img', { src: link[p], alt: 'Foto' }) : 'foto',
        h('button', { type: 'button', class: 'togli', 'aria-label': 'Togli questa foto', onclick: () => { altre = altre.filter((x) => x !== p); dipingiAltre(); } }, '✕'))));
      const inAltre = h('input', { type: 'file', accept: 'image/*', multiple: true, onchange: async (e) => { const files = [...e.target.files].slice(0, 4 - altre.length); e.target.disabled = true;
        for (const f of files) { try { altre.push(await caricaUna(f)); dipingiAltre(); } catch (er) { errore(er); break; } }
        if (e.target.files.length > files.length) toast('Al massimo 4 foto oltre a quella del profilo.'); e.target.disabled = false; e.target.value = ''; } });
      dipingiProfilo(); dipingiAltre();
      const livello = h('select', {}, h('option', { value: '' }, 'Scegli…'), ...Object.entries(LIVELLI_GIOCO).map(([k, l]) => h('option', { value: k, selected: k === m.livello ? true : null }, l)));
      const regioni = [...new Set(tornei.map((t) => t.regione).filter(Boolean))].sort();
      let regione = m.torneo ? '' : (regioni.includes('Emilia Romagna') ? 'Emilia Romagna' : '');
      const selTorneo = h('select', {});
      const dipingiTornei = () => {
        const adatti = tornei.filter((t) => (!regione || t.regione === regione) && (!t.genere || t.genere === genere || (genere === 'X' && t.ente === 'mba')));
        const attuale = m.torneo && m.torneo.codice;
        selTorneo.replaceChildren(h('option', { value: '' }, 'Qualsiasi torneo'), ...adatti.map((t) => h('option', { value: `${t.ente}|${t.codice}`, selected: t.codice === attuale ? true : null },
          `${giornoBreve(t.dal)} · ${t.ente === 'mba' ? 'MBA' : ENTI[t.ente]} · ${t.nome}${t.dove ? ' · ' + t.dove : ''}`)));
      };
      const selRegione = h('select', { 'aria-label': 'Regione del torneo', onchange: (e) => { regione = e.target.value; dipingiTornei(); } }, h('option', { value: '' }, 'Tutte le regioni'),
        ...regioni.map((r) => h('option', { value: r, selected: r === regione ? true : null }, r)));
      dipingiTornei();
      const nota = h('input', { type: 'text', maxlength: 140, placeholder: 'es. difendo, cerco chi sta a muro', value: m.nota || '' });
      const cell = h('input', { type: 'tel', autocomplete: 'tel', placeholder: '+39…', value: (s.mia && s.mia.cellulare) || io.cellulare || '' });
      const mostraNum = h('input', { type: 'checkbox', checked: s.mia ? !!m.mostra_numero : true });
      const nomeCl = h('input', { type: 'text', maxlength: 80, placeholder: 'es. Rossi Maria Giulia', value: m.nome_classifiche || '' });
      const mostraSt = h('input', { type: 'checkbox', checked: s.mia ? !!m.mostra_storico : true });
      const prova = h('div', {});
      const controlla = h('button', { class: 'link', type: 'button', onclick: async () => {
        const chi = nomeCl.value.trim() || [nome ? nome.value : io.nome, cognome ? cognome.value : io.cognome].filter(Boolean).join(' ');
        if (!chi.includes(' ')) { toast('Scrivi nome e cognome.'); return; }
        prova.replaceChildren(h('p', { class: 'muted' }, 'Cerco…'));
        try { prova.replaceChildren(bloccoStorico(await api.storico(chi), `Nessun piazzamento nei primi 5 trovato per "${chi}". Se in classifica compari con un altro nome, scrivilo qui sopra.`)); } catch (e) { prova.replaceChildren(); errore(e); } } }, 'Controlla i miei risultati');
      const vai = h('button', { class: 'btn', type: 'button', onclick: async () => {
        if (!fotoProfilo) { toast('Carica la tua foto profilo: è obbligatoria.'); return; }
        if (!livello.value) { toast('Scegli il tuo livello di gioco.'); return; }
        if (maggiorenne && !maggiorenne.checked) { toast('Cerco socio è solo per chi ha almeno 18 anni.'); return; }
        const [tEnte, tCodice] = selTorneo.value ? selTorneo.value.split('|') : [null, null];
        vai.disabled = true;
        try {
          const n = await api.socioPubblica({ genere, livello: livello.value, torneo_ente: tEnte, torneo_codice: tCodice, nota: nota.value.trim(), foto_profilo: fotoProfilo, foto: altre,
            cellulare: cell.value.trim(), mostra_numero: mostraNum.checked, mostra_storico: mostraSt.checked, nome_classifiche: nomeCl.value.trim(),
            nome: nome ? nome.value.trim() : null, cognome: cognome ? cognome.value.trim() : null, maggiorenne: maggiorenne ? maggiorenne.checked : null });
          toast(n ? `Pubblicata: abbiamo avvisato ${n === 1 ? '1 persona che cerca' : n + ' persone che cercano'} come te.` : 'Pubblicata: quando qualcuno cerca come te, vi avvisiamo via email.');
          await carica();
        } catch (e) { errore(e); vai.disabled = false; } } }, s.mia ? 'Salva le modifiche' : 'Pubblica la mia ricerca');
      return h('div', { class: 'socio-modulo' },
        io.ospite ? [campo('Nome', nome), campo('Cognome', cognome)] : null,
        h('p', { class: 'etichetta' }, 'Foto profilo (obbligatoria)'), anteprima, inProfilo,
        h('p', { class: 'etichetta' }, 'Altre tue foto (facoltative, massimo 4): in campo, in partita…'), zonaAltre, inAltre,
        scelta(CATEGORIE_SOCIO, genere, (k) => { genere = k; dipingiTornei(); }, 'Categoria del torneo'),
        campo('Il tuo livello di gioco', livello),
        campo('Per quale torneo? (facoltativo)', h('div', {}, selRegione, selTorneo)),
        campo('Vuoi aggiungere qualcosa?', nota),
        campo('Il tuo numero WhatsApp', cell), h('label', { class: 'spunta' }, mostraNum, h('span', {}, 'Mostra il mio numero a chi cerca socio')),
        campo('Come compari nelle classifiche FIPAV e AIBVC (solo se diverso dal tuo nome)', nomeCl), controlla, prova,
        h('label', { class: 'spunta' }, mostraSt, h('span', {}, 'Mostra i miei piazzamenti FIPAV e AIBVC (dal 1° al 5° posto)')),
        maggiorenne ? h('label', { class: 'spunta' }, maggiorenne, h('span', {}, 'Ho almeno 18 anni')) : null,
        h('p', { class: 'muted' }, 'Foto, nome, livello e piazzamenti li vede solo chi è entrato nell\'app. La ricerca resta su per 3 settimane (o fino al torneo scelto).'),
        vai);
    };

    // --- la bacheca
    const lista = h('div', { class: 'lista' }), conto = h('p', { class: 'muted' });
    const dipingi = () => {
      const scelti = annunci.filter((a) => (filtroGenere === 'tutti' || a.genere === filtroGenere) && (!filtroLivello || a.livello === filtroLivello));
      conto.textContent = annunci.length ? `${scelti.length} ${scelti.length === 1 ? 'persona cerca' : 'persone cercano'} socio${scelti.length !== annunci.length ? ' con questi filtri' : ''}.` : 'Per ora nessuno cerca socio: pubblica tu la prima ricerca.';
      lista.replaceChildren(...scelti.map((a) => schedaPersona(a, false)));
    };
    const selLiv = h('select', { 'aria-label': 'Livello', onchange: (e) => { filtroLivello = e.target.value; dipingi(); } }, h('option', { value: '' }, 'Tutti i livelli'),
      ...Object.entries(LIVELLI_GIOCO).map(([k, l]) => h('option', { value: k, selected: k === filtroLivello ? true : null }, l)));
    dipingi();

    // --- cerca i risultati di un giocatore
    const chi = h('input', { type: 'text', placeholder: 'Nome e cognome', 'aria-label': 'Nome e cognome del giocatore' }), esito = h('div', {});
    const cerca = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { const n = chi.value.trim(); if (!n.includes(' ')) { toast('Scrivi nome e cognome.'); return; }
      esito.replaceChildren(h('p', { class: 'muted' }, 'Cerco…')); try { esito.replaceChildren(bloccoStorico(await api.storico(n), `Nessun piazzamento nei primi 5 trovato per "${n}" dal 2025.`)); } catch (e) { esito.replaceChildren(); errore(e); } } }, 'Cerca');

    const zonaModulo = h('div', {});
    const apriModulo = () => zonaModulo.replaceChildren(modulo());
    const mia = s.mia ? [h('p', { class: 'etichetta' }, 'LA TUA RICERCA'), schedaPersona({ ...s.mia, nome: s.mia.nome, cognome: s.mia.cognome }, true),
      h('p', { class: 'muted' }, `In bacheca fino al ${giornoBreve(s.mia.scade_il)}.`),
      h('div', { class: 'azione' }, h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async (e) => { e.target.disabled = true; try { await api.socioTrovato(); toast('Ricerca chiusa. Buon torneo!'); await carica(); } catch (er) { errore(er); e.target.disabled = false; } } }, 'Ho trovato socio'),
        h('button', { class: 'link', type: 'button', onclick: apriModulo }, 'Modifica'))]
      : [io.minorenne ? h('p', { class: 'muted' }, 'Per chi ha meno di 18 anni il socio lo cerca la segreteria: scrivici.') : h('button', { class: 'btn', type: 'button', onclick: apriModulo }, 'Cerco socio: pubblica la tua ricerca')];
    zona.replaceChildren(h('p', { class: 'hand' }, 'CERCO SOCIO'),
      h('p', { class: 'muted' }, 'Il punto di ritrovo per chi cerca compagno di torneo: FIPAV, AIBVC e tornei interni. Scegli il tuo livello, guarda foto e piazzamenti degli altri, scrivetevi su WhatsApp.'),
      ...mia, zonaModulo,
      h('p', { class: 'hand', style: 'margin-top:18px' }, 'CHI CERCA SOCIO'),
      scelta({ tutti: 'Tutti', ...CATEGORIE_SOCIO }, filtroGenere, (k) => { filtroGenere = k; dipingi(); }, 'Categoria'), selLiv, conto, lista,
      h('p', { class: 'hand', style: 'margin-top:18px' }, 'I RISULTATI DI UN GIOCATORE'),
      h('p', { class: 'muted' }, 'Piazzamenti dal 1° al 5° posto nei tornei FIPAV e AIBVC dal 2025.'), h('div', { class: 'row' }, chi, cerca), esito);
    if (aperto && !s.mia) apriModulo();
  };
  carica();
  return zona;
}

// Notifiche sul telefono: ogni persona le attiva sul proprio telefono. Arrivano gli stessi avvisi delle email.
function schedaNotifiche() {
  const corpo = h('div', {});
  const chiaveInByte = (s) => { const b = atob((s + '==='.slice((s.length + 3) % 4)).replace(/-/g, '+').replace(/_/g, '/')); return Uint8Array.from(b, (c) => c.charCodeAt(0)); };
  const dipingi = async () => {
    const possibile = typeof navigator !== 'undefined' && 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;
    if (!possibile) { corpo.replaceChildren(h('p', { class: 'muted' }, 'Aperta così, su questo telefono l\'app non può mandare notifiche. Su iPhone funzionano solo dall\'app aggiunta alla schermata Home: apri questo indirizzo in Safari, tocca Condividi, poi "Aggiungi alla schermata Home", ed entra da lì.')); return; }
    if (Notification.permission === 'denied') { corpo.replaceChildren(h('p', { class: 'allerta' }, 'Le notifiche sono bloccate per questa app. Riattivale dalle impostazioni del telefono, poi torna qui.')); return; }
    let attiva = null;
    try { const reg = await navigator.serviceWorker.getRegistration(); attiva = reg ? await reg.pushManager.getSubscription() : null; } catch (e) { console.error(e); }
    if (attiva) {
      const prova = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { prova.disabled = true; try { await api.pushProva(); toast('Notifica di prova in arrivo: può metterci qualche secondo.'); } catch (e) { errore(e); } prova.disabled = false; } }, 'Mandami una notifica di prova');
      const spegni = h('button', { class: 'link', type: 'button', onclick: async () => { spegni.disabled = true; try { await api.pushDisiscrivi(attiva.endpoint); await attiva.unsubscribe(); toast('Notifiche disattivate su questo telefono.'); await dipingi(); } catch (e) { errore(e); spegni.disabled = false; } } }, 'Disattiva su questo telefono');
      corpo.replaceChildren(h('p', { class: 'ok' }, 'Attive su questo telefono.'), h('p', { class: 'muted' }, 'Ricevi qui gli stessi avvisi che arrivano via email: lezione annullata, prova fissata, rata in scadenza, chi cerca socio come te.'), prova, spegni);
      return;
    }
    const accendi = h('button', { class: 'btn', type: 'button', onclick: async () => { accendi.disabled = true;
      try {
        const permesso = await Notification.requestPermission();   // va chiesto subito dopo il tocco, prima di ogni altra cosa
        if (permesso !== 'granted') { toast('Senza il permesso le notifiche non possono arrivare.'); await dipingi(); return; }
        const chiave = await api.pushChiave();
        if (chiave === 'demo') { toast('Demo: sul sito vero qui si attivano le notifiche di questo telefono.'); accendi.disabled = false; return; }
        const reg = await navigator.serviceWorker.register('sw.js'); await navigator.serviceWorker.ready;
        const nuova = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: chiaveInByte(chiave) });
        await api.pushIscrivi(nuova, navigator.userAgent.slice(0, 110)); toast('Notifiche attive su questo telefono.'); await dipingi();
      } catch (e) { errore(e); accendi.disabled = false; } } }, 'Attiva le notifiche su questo telefono');
    corpo.replaceChildren(h('p', { class: 'muted' }, 'Lezione annullata, prova fissata, rata in scadenza: ricevi l\'avviso anche come notifica, oltre che via email. Si attivano telefono per telefono.'), accendi);
  };
  dipingi();
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'NOTIFICHE SUL TELEFONO'), corpo);
}

// Calendario dei tornei FIPAV e AIBVC: l'app lo legge ogni giorno dai due siti ufficiali.
const ENTI = { fipav: 'FIPAV', aibvc: 'AIBVC' }, GENERI = { M: 'Maschile', F: 'Femminile', X: 'Misto' };
const RICHIEDIBILE = (x) => x && x.ente === 'fipav' && /^Campionato Italiano per societ/i.test(x.tipologia || '');
// Mutiners in gara: i tornei FIPAV e AIBVC di oggi e dei prossimi 14 giorni dove gioca qualcuno di MBA (SQL 95).
function schedaMutiners(capo = false) {
  const corpo = h('div', { class: 'lista' }, h('p', { class: 'muted' }, 'Cerco i Mutiners nei tornei…'));
  const box = h('section', { class: 'card mutiners' }, h('p', { class: 'hand' }, '🏐 MUTINERS IN GARA'), h('p', { class: 'muted' }, 'Tornei FIPAV e AIBVC di oggi e dei prossimi 14 giorni con iscritti di MBA.'), corpo);
  const oggi = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Rome' });
  const domani = new Date(Date.now() + 864e5).toLocaleDateString('sv-SE', { timeZone: 'Europe/Rome' });
  const nota = (d) => h('p', { class: 'muted piccolo' }, `Controllati ${d.controllati || 0} tornei su ${d.da_controllare || 0}${d.letto_il ? ` · aggiornato alle ${oraTorneo(d.letto_il)}` : ''}. I nomi compaiono quando l'ente pubblica la lista d'ingresso (la FIPAV di solito insieme al tabellone).`);
  const riga = (x) => {
    const inCorso = x.dal <= oggi && (x.al || x.dal) >= oggi;
    const quando = inCorso ? '🔴 In corso' : x.dal === domani ? 'Domani' : x.al && x.al !== x.dal ? `${giornoBreve(x.dal)} – ${giornoBreve(x.al)}` : giornoLungo(x.dal);
    const dentro = h('div', {});
    const segui = h('button', { class: inCorso ? 'btn piccolo' : 'btn vuoto piccolo', type: 'button', onclick: () => {
      if (dentro.childNodes.length) { dentro.replaceChildren(); segui.textContent = inCorso ? 'Segui in tempo reale' : 'Vedi lista e tabellone'; return; }
      dentro.replaceChildren(vistaLiveTorneo(x.ente, x.codice)); segui.textContent = 'Chiudi'; } }, inCorso ? 'Segui in tempo reale' : 'Vedi lista e tabellone');
    const nomi = (c) => h('p', {}, ...c.giocatori.flatMap((g, i) => [i ? ' e ' : null, (c.nostri || []).includes(g) ? h('b', { class: 'nostro' }, g) : g]));
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, quando), h('span', { class: 'targa mini' }, `${ENTI[x.ente] || x.ente}${x.genere && GENERI[x.genere] ? ' · ' + GENERI[x.genere] : ''}`)),
      h('p', {}, x.nome), h('p', { class: 'muted' }, [x.ente === 'aibvc' ? x.tipologia : x.sede, x.citta, x.provincia && x.provincia !== x.citta ? `(${x.provincia})` : null].filter(Boolean).join(' · ')),
      ...(x.coppie || []).map(nomi),
      ...(x.dalla_scuola || []).filter((r) => !(x.coppie || []).some((c) => (c.nostri || []).some((g) => g.toLowerCase() === r.nome.toLowerCase()))).map((r) => h('p', {}, h('b', { class: 'nostro' }, r.nome), r.compagno ? ` e ${r.compagno}` : '', h('span', { class: 'muted' }, ' · iscritto dalla scuola'))),
      segui, dentro);
  };
  if (capo) {
    const seg = h('input', { type: 'text', placeholder: 'Cognomi separati da virgola' });
    api.admin.testi().then((t) => { seg.value = t.mutiners_seguiti || ''; }).catch(() => {});
    const salvaSeg = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { salvaSeg.disabled = true;
      try { await api.admin.mutinersSeguiti(seg.value); toast('Salvato.'); } catch (e) { errore(e); } salvaSeg.disabled = false; } }, 'Salva');
    box.append(h('details', { class: 'fase' }, h('summary', {}, 'Notifiche a tutti: chi seguire'),
      h('p', { class: 'muted' }, 'Quando questi giocatori sono in campo in un torneo FIPAV o AIBVC, e quando finiscono una partita, arriva una notifica a tutti quelli che le hanno attive. Ogni Mutiner riceve comunque le sue notifiche personali.'),
      campo('Cognomi', seg), salvaSeg));
  }
  api.mutinersInGara().then((d) => {
    const t = (d && d.tornei) || [];
    corpo.replaceChildren(...(t.length ? t.map(riga) : [h('p', {}, 'Nei prossimi 14 giorni nessun Mutiner nelle liste già pubblicate.')]), nota(d || {}));
  }).catch((e) => { console.error(e); box.remove(); });
  return box;
}

function schedaCalendario(daResponsabile, possoChiedere = false) {
  const corpo = h('div', {});
  const apri = h('button', { class: 'btn vuoto', type: 'button' }, 'Vedi i tornei');
  corpo.append(h('p', { class: 'muted' }, possoChiedere ? 'Tutti i tornei in programma, aggiornati ogni giorno dai siti ufficiali. Per le tappe FIPAV del Campionato Italiano per società puoi chiedere alla scuola di iscriverti direttamente da qui.' : 'Tutti i tornei in programma, aggiornati ogni giorno dai siti ufficiali. L\'iscrizione si fa sul sito dell\'ente.'), apri);
  const carica = async () => {
    corpo.replaceChildren(h('p', { class: 'muted' }, 'Carico i tornei…'));
    let dati;
    try { dati = await api.calendario(); } catch (e) { console.error(e); corpo.replaceChildren(h('p', { class: 'muted' }, 'Il calendario non è ancora attivo.')); return; }
    const futuri = (dati && dati.tornei) || [], giocati = (dati && dati.passati) || [], lett = (dati && dati.letture) || {};
    let mie = [];
    if (possoChiedere) { try { mie = await api.mieRichiesteTornei(); } catch (e) { console.error(e); possoChiedere = false; } }
    let tipo = 'tutti';
    const boxRichiesta = (x) => {
      const box = h('div', { class: 'richiesta-torneo' });
      const disegna = () => {
        const r = mie.find((m) => m.codice === x.codice && m.stato !== 'annullata');
        if (r && r.stato === 'nuova') {
          const annulla = h('button', { class: 'link', type: 'button', onclick: async () => { annulla.disabled = true;
            try { await api.annullaRichiestaTorneo(r.id); mie = await api.mieRichiesteTornei(); toast('Richiesta annullata.'); disegna(); } catch (e) { errore(e); annulla.disabled = false; } } }, 'Annulla la richiesta');
          box.replaceChildren(h('p', {}, h('b', {}, '✅ Richiesta inviata alla scuola'), r.compagno ? ` · con ${r.compagno}` : ''), h('p', { class: 'muted' }, 'Davis ti iscrive e ti arriva un avviso quando è fatto.'), annulla);
          return;
        }
        if (r && r.stato === 'iscritta') { box.replaceChildren(...[h('p', {}, h('b', {}, '🎉 La scuola ti ha iscritto'), r.compagno ? ` · con ${r.compagno}` : ''), r.risposta ? h('p', { class: 'muted' }, r.risposta) : null].filter(Boolean)); return; }
        const chiedi = h('button', { class: 'btn piccolo', type: 'button' }, r && r.stato === 'rifiutata' ? 'Chiedi di nuovo l\'iscrizione' : 'Chiedi alla scuola di iscriverti');
        const prima = r && r.stato === 'rifiutata' ? h('p', { class: 'allerta' }, 'Iscrizione non possibile', r.risposta ? `: ${r.risposta}` : '.') : null;
        chiedi.addEventListener('click', () => {
          const compagno = h('input', { type: 'text', maxlength: 120, placeholder: 'Nome e cognome', value: (r && r.compagno) || '' });
          const nota = h('textarea', { rows: 2, maxlength: 500, placeholder: 'Facoltativo (es. cerco compagno)' });
          const invia = h('button', { class: 'btn', type: 'button' }, 'Invia la richiesta');
          const lascia = h('button', { class: 'link', type: 'button', onclick: disegna }, 'Lascia stare');
          invia.addEventListener('click', async () => {
            if (!compagno.value.trim() && !nota.value.trim()) { toast('Scrivi con chi giochi, oppure nelle note che cerchi un compagno.'); compagno.focus(); return; }
            invia.disabled = true;
            try { await api.richiediTorneo(x.codice, compagno.value.trim(), nota.value.trim()); mie = await api.mieRichiesteTornei(); toast('Richiesta inviata: arriva a Davis insieme alle altre.'); disegna(); }
            catch (e) { errore(e); invia.disabled = false; }
          });
          box.replaceChildren(...[prima, campo('Con chi giochi? (nome e cognome)', compagno), campo('Note per Davis', nota), invia, lascia].filter(Boolean));
          compagno.focus();
        });
        box.replaceChildren(...[prima, chiedi].filter(Boolean));
      };
      disegna();
      return box;
    };
    let quali = 'futuri'; let tutti = futuri;
    const regioni = [...new Set(tutti.map((x) => x.regione).filter(Boolean))].sort();
    const VICINE = ['Emilia Romagna', 'Lombardia'];
    let ente = 'tutti', genere = 'tutti', regione = regioni.some((r) => VICINE.includes(r)) ? 'vicine' : '', quanti = 30;
    const lista = h('div', { class: 'lista' }), conto = h('p', { class: 'muted' });
    let giornoDa = '', giornoA = '';
    const inDa = h('input', { type: 'date', 'aria-label': 'Dal giorno', onchange: (e) => { giornoDa = e.target.value; if (giornoA && giornoA < giornoDa) { giornoA = giornoDa; inA.value = giornoA; } quanti = 30; dipingi(); } });
    const inA = h('input', { type: 'date', 'aria-label': 'Al giorno', onchange: (e) => { giornoA = e.target.value; if (giornoDa && giornoDa > giornoA) { giornoDa = giornoA; inDa.value = giornoDa; } quanti = 30; dipingi(); } });
    const togliDate = h('button', { class: 'link', type: 'button', onclick: () => { giornoDa = giornoA = ''; inDa.value = inA.value = ''; quanti = 30; dipingi(); } }, 'Tutte le date');
    const scegliDate = h('div', { class: 'date-tornei' }, campo('Dal giorno', inDa), campo('Al giorno', inA), togliDate);
    const selReg = h('select', { 'aria-label': 'Regione', onchange: (e) => { regione = e.target.value; quanti = 30; dipingi(); } }, h('option', { value: 'vicine', selected: regione === 'vicine' }, 'Emilia Romagna e Lombardia'), h('option', { value: '' }, 'Tutte le regioni'), ...regioni.map((r) => h('option', { value: r, selected: r === regione }, r)));
    const mese = (iso) => new Date(iso + 'T12:00:00').toLocaleDateString('it-IT', { month: 'long', year: 'numeric' });
    const riga = (x) => {
      const quando = x.al && x.al !== x.dal ? `${giornoBreve(x.dal)} – ${giornoBreve(x.al)}` : giornoLungo(x.dal);
      const dove = [x.citta, x.provincia && x.provincia !== x.citta ? `(${x.provincia})` : null].filter(Boolean).join(' ');
      const extra = [x.quota != null ? `quota ${euro(x.quota)} a coppia` : null, x.coppie_max ? `${x.coppie_iscritte != null ? x.coppie_iscritte + ' su ' : ''}${x.coppie_max} coppie` : null,
        Number(x.montepremi) > 0 ? `montepremi ${euro(x.montepremi)}` : null, x.scadenza_iscrizioni ? `iscrizioni fino al ${dataOra(x.scadenza_iscrizioni)}` : null].filter(Boolean).join(' · ');
      const dentro = h('div', {});
      const live = quali !== 'giocati' && (x.ente === 'fipav' || x.ente === 'aibvc') ? h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { if (dentro.childNodes.length) dentro.replaceChildren(); else dentro.replaceChildren(vistaLiveTorneo(x.ente, x.codice)); } }, oggiIso() >= String(x.dal).slice(0, 10) ? '🔴 Live: tabellone e punteggi' : 'Lista d\'ingresso') : null;
      const risultati = live || (quali === 'giocati' && x.ha_risultati ? h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { if (dentro.childNodes.length) dentro.replaceChildren(); else dentro.replaceChildren(vistaRisultatiTorneo(x.ente, x.codice)); } }, 'Classifica e partite')
        : quali === 'giocati' ? h('p', { class: 'muted' }, 'Risultati non ancora pubblicati dall\'ente.') : null);
      const richiesta = possoChiedere && quali !== 'giocati' && RICHIEDIBILE(x) ? boxRichiesta(x) : null;
      return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, quando), h('span', { class: 'targa mini' }, `${ENTI[x.ente] || x.ente} · ${GENERI[x.genere] || ''}`)),
        h('p', {}, x.nome), h('p', { class: 'muted' }, [x.ente === 'aibvc' ? x.tipologia : x.sede, dove, x.regione].filter(Boolean).join(' · ')), extra ? h('p', { class: 'muted' }, extra) : null,
        /^https:\/\//.test(x.link || '') ? h('a', { class: 'link', href: x.link, target: '_blank', rel: 'noopener' }, quali === 'giocati' ? `Pagina ufficiale su ${x.ente === 'aibvc' ? 'aibvc.app' : 'federvolley.it'}` : x.ente === 'aibvc' ? 'Dettagli e iscrizione su aibvc.app' : 'Dettagli su federvolley.it') : null, richiesta, risultati, dentro);
    };
    const dipingi = () => {
      const fine = (x) => String(x.al || x.dal).slice(0, 10), inizio = (x) => String(x.dal).slice(0, 10);
      const scelti = tutti.filter((x) => (tipo === 'tutti' || RICHIEDIBILE(x)) && (ente === 'tutti' || x.ente === ente) && (genere === 'tutti' || x.genere === genere) && (!regione || (regione === 'vicine' ? VICINE.includes(x.regione) : x.regione === regione))
        && (!giornoDa || fine(x) >= giornoDa) && (!giornoA || inizio(x) <= giornoA));
      togliDate.hidden = !giornoDa && !giornoA;
      const periodo = giornoDa && giornoA ? (giornoDa === giornoA ? ` il ${data(giornoDa)}` : ` dal ${data(giornoDa)} al ${data(giornoA)}`) : giornoDa ? ` dal ${data(giornoDa)}` : giornoA ? ` fino al ${data(giornoA)}` : '';
      conto.textContent = scelti.length ? `${scelti.length} ${scelti.length === 1 ? 'torneo' : 'tornei'} ${quali === 'giocati' ? 'giocati' + (periodo || ' negli ultimi 2 mesi') : 'in programma' + periodo}.` : (quali === 'giocati' && giornoDa && giornoDa < dataISO(new Date(Date.now() - 60 * 864e5)) ? 'Nessun torneo: tra i giocati ci sono solo gli ultimi 2 mesi.' : 'Nessun torneo con questi filtri.');
      const pezzi = []; let ultimo = '';
      for (const x of scelti.slice(0, quanti)) { const m = mese(x.dal); if (m !== ultimo) { pezzi.push(h('p', { class: 'hand' }, m.toUpperCase())); ultimo = m; } pezzi.push(riga(x)); }
      if (scelti.length > quanti) pezzi.push(h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { quanti += 30; dipingi(); } }, `Mostra altri (${scelti.length - quanti})`));
      lista.replaceChildren(...pezzi);
    };
    const letto = (k) => lett[k] && lett[k].letto_il ? `${ENTI[k]} ${dataOra(lett[k].letto_il)}${lett[k].errore ? ' (ultima lettura non riuscita)' : ''}` : `${ENTI[k]} non ancora letto`;
    const aggiorna = daResponsabile ? h('button', { class: 'link', type: 'button', onclick: async () => { aggiorna.disabled = true;
      try { const r = await api.admin.aggiornaCalendario(); toast(r && r.saltata ? 'Già aggiornato da meno di 20 minuti.' : ['fipav', 'aibvc'].map((k) => `${ENTI[k]}: ${r && r[k] && r[k].errore ? 'non riuscito' : ((r && r[k] && r[k].letti) || 0) + ' tornei'}`).join(' · ')); await carica(); }
      catch (e) { errore(e); aggiorna.disabled = false; } } }, 'Aggiorna adesso') : null;
    const aggRis = daResponsabile ? h('button', { class: 'link', type: 'button', onclick: async () => { aggRis.disabled = true;
      try { const r = await api.admin.aggiornaRisultati(); toast(r && r.saltata ? 'Risultati letti da meno di 3 minuti.' : ['fipav', 'aibvc'].map((k) => `${ENTI[k]}: ${r && r[k] && r[k].errore ? 'non riuscito' : ((r && r[k] && r[k].letti) || 0) + ' tornei letti'}`).join(' · ')); await carica(); }
      catch (e) { errore(e); aggRis.disabled = false; } } }, 'Leggi adesso i risultati') : null;
    dipingi();
    corpo.replaceChildren(...[scelta({ futuri: 'In programma', giocati: 'Giocati: risultati' }, quali, (k) => { quali = k; tutti = k === 'giocati' ? giocati : futuri; quanti = 30; dipingi(); }, 'Quali tornei'),
      scelta({ tutti: 'Tutti', fipav: 'FIPAV', aibvc: 'AIBVC' }, ente, (k) => { ente = k; quanti = 30; dipingi(); }, 'Ente'),
      scelta({ tutti: 'Tutti', M: 'Maschile', F: 'Femminile' }, genere, (k) => { genere = k; quanti = 30; dipingi(); }, 'Genere'),
      possoChiedere ? scelta({ tutti: 'Tutti i tornei', societa: 'Iscrizione tramite la scuola' }, tipo, (k) => { tipo = k; quanti = 30; dipingi(); }, 'Tipo') : null, selReg, scegliDate, conto, lista,
      h('p', { class: 'muted' }, `Aggiornato: ${letto('fipav')}, ${letto('aibvc')}. Fonti: federvolley.it e aibvc.app. Classifiche e partite si leggono più volte al giorno.`), aggiorna, aggRis].filter(Boolean));
  };
  apri.addEventListener('click', carica);
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'CALENDARIO TORNEI FIPAV E AIBVC'), corpo);
}

// Promemoria automatici: cosa parte da solo ogni mattina.
const TIPI_PROMEMORIA = { rata: 'rate', certificato: 'certificato medico', rinnovo: 'rinnovo', pak_pochi: 'Pak 11 quasi finito', pak_scade: 'Pak 11 in scadenza', proposta: 'proposta in attesa', prova_domani: 'prova di domani', evento_domani: 'torneo o camp di domani' };
async function schedaPromemoria(zona) {
  let s;
  try { s = await api.admin.promemoriaStato(); } catch (e) { console.error(e); zona.replaceChildren(); return; }
  const dettagli = Object.entries(s.per_tipo || {}).map(([k, n]) => `${n} ${TIPI_PROMEMORIA[k] || k}`).join(', ');
  const manda = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { manda.disabled = true;
    try { const n = await api.admin.promemoriaAdesso(); toast(n ? `${n} ${n === 1 ? 'promemoria messo' : 'promemoria messi'} in coda.` : 'Oggi non c\'è nessun promemoria da mandare.'); await schedaPromemoria(zona); } catch (e) { errore(e); manda.disabled = false; } } }, 'Manda adesso i promemoria di oggi');
  zona.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PROMEMORIA AUTOMATICI'),
    h('p', { class: 'muted' }, 'Ogni mattina l\'app ricorda via email: rate in scadenza (7 e 3 giorni prima, e il giorno dopo), certificato medico (30 e 7 giorni prima), quadrimestre che finisce senza rinnovo, Pak 11 quasi finito o in scadenza, proposta senza risposta dopo 3 e 7 giorni, prova o torneo del giorno dopo. Ogni promemoria parte una volta sola e solo con le email accese.'),
    h('p', { class: s.programmato ? 'muted' : 'allerta' }, s.programmato ? 'Programmati ogni mattina.' : 'L\'orologio automatico non è attivo: per ora partono solo dal tasto qui sotto.'),
    h('p', { class: 'muted' }, Number(s.ultimi_7_giorni) ? `Negli ultimi 7 giorni: ${s.ultimi_7_giorni} (${dettagli}).` : 'Negli ultimi 7 giorni: nessuno.'), manda));
}

// Un foglio da aprire con Excel, Numbers o Google Fogli (File > Importa): colonne separate da punto e virgola, numeri e date all'italiana.
function scaricaFoglio(nomeFile, colonne, righe) {
  const val = (v, tipo) => {
    if (v == null || v === '') return '';
    if (typeof v === 'boolean') return v ? 'Sì' : 'No';
    if (tipo === 'euro' || typeof v === 'number') return String(Number(v).toFixed(tipo === 'euro' ? 2 : 0)).replace('.', ',');
    if (/^\d{4}-\d{2}-\d{2}$/.test(v)) return v.split('-').reverse().join('/');
    if (/^\d{4}-\d{2}-\d{2}T/.test(v)) { const d = new Date(v); return d.toLocaleDateString('it-IT') + ' ' + d.toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit' }); }
    return String(v);
  };
  const q = (s) => /[";\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  const testo = [colonne.map((c) => q(c[1])).join(';'), ...righe.map((r) => colonne.map(([k, , tipo]) => q(val(typeof k === 'function' ? k(r) : r[k], tipo))).join(';'))].join('\r\n');
  const a = h('a', { href: URL.createObjectURL(new Blob(['﻿' + testo], { type: 'text/csv;charset=utf-8' })), download: nomeFile });
  document.body.append(a); a.click(); a.remove();
  toast(`Scaricato ${nomeFile}: ${righe.length} righe.`);
}
const oggiIso = () => new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Rome' });

const COLONNE_ANAGRAFICA = [['cognome', 'Cognome'], ['nome', 'Nome'], ['sesso', 'Sesso'], ['nato_il', 'Data di nascita'], ['luogo_nascita', 'Luogo di nascita'], ['codice_fiscale', 'Codice fiscale'],
  ['email', 'Email'], ['cellulare', 'Cellulare'], ['indirizzo', 'Indirizzo'], ['cap', 'CAP'], ['comune', 'Comune'], ['provincia', 'Provincia'], ['sede', 'Sede'], [(r) => LIVELLI[r.livello] || r.livello, 'Livello'],
  ['gruppi', 'Gruppi'], ['attivo', 'Attivo'], ['abbonamento_fino_al', 'Abbonamento fino al'], ['certificato', 'Certificato'], ['certificato_scade_il', 'Certificato scade il'],
  ['tessera_asi', 'Tessera ASI'], ['tessera_asi_stagione', 'Stagione ASI'], ['tessera_scade_il', 'Tessera scade il'], ['fipav_matricola', 'Matricola FIPAV'], ['fipav_scade_il', 'FIPAV scade il'],
  ['genitore', 'Genitore'], ['genitore_cellulare', 'Cellulare genitore'], ['genitore_email', 'Email genitore'], ['taglia', 'Taglia'], ['club_series', 'Club Series'],
  ['prima_iscrizione_il', 'Prima iscrizione'], ['entrato_in_app', 'Entrato in app'], ['nota', 'Nota'], ['creato_il', 'Inserito il']];
const COLONNE_ABBONAMENTI = [['cognome', 'Cognome'], ['nome', 'Nome'], ['email', 'Email'], ['cellulare', 'Cellulare'], ['sede', 'Sede'], ['abbonamento', 'Abbonamento'], ['dal', 'Dal'], ['al', 'Al'],
  ['lezioni', 'Lezioni'], ['stato', 'Stato'], ['prezzo', 'Prezzo', 'euro'], ['a_rate', 'A rate'], ['rate', 'Rate'], ['rate_pagate', 'Rate pagate'], ['pagato', 'Pagato', 'euro'],
  ['da_pagare', 'Da pagare', 'euro'], ['prossima_scadenza', 'Prossima scadenza'], ['metodo', 'Metodo'], ['origine', 'Origine'], ['creato_il', 'Inserito il']];
const COLONNE_SALDI_PAL = [['cognome', 'Cognome'], ['nome', 'Nome'], ['email', 'Email'], ['cellulare', 'Cellulare'], ['abbonamento', 'Abbonamento APPpalestre'], ['dal', 'Dal'], ['al', 'Al'],
  ['totali', 'Lezioni totali'], ['usate', 'Già usate'], ['prenotate', 'Prenotate'], ['restanti', 'Da recuperare'], ['nell_app', 'Nell\'app'], ['al_giorno', 'Dati al']];
const STATI_PAG = { scaduta: 'Scaduta', in_riscossione: 'In riscossione', prevista: 'Prevista' };
const COLONNE_RICEVUTI = [['quando', 'Data'], ['cognome', 'Cognome'], ['nome', 'Nome'], ['tipo', 'Tipo'], ['descrizione', 'Descrizione'], ['sede', 'Sede'], ['importo', 'Importo', 'euro'], ['metodo', 'Metodo'], ['email', 'Email'], ['cellulare', 'Cellulare']];
const COLONNE_DA_INCASSARE = [['scadenza', 'Scadenza'], ['cognome', 'Cognome'], ['nome', 'Nome'], ['tipo', 'Tipo'], ['descrizione', 'Descrizione'], ['sede', 'Sede'], ['importo', 'Importo', 'euro'],
  [(r) => STATI_PAG[r.stato] || r.stato, 'Stato'], ['giorni_ritardo', 'Giorni di ritardo'], ['sospeso', 'Abbonamento sospeso'], ['email', 'Email'], ['cellulare', 'Cellulare']];

function schedaExportClienti() {
  const btn = (etichetta, fai) => { const b = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { b.disabled = true; try { await fai(); } catch (e) { errore(e); } b.disabled = false; } }, etichetta); return b; };
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'SCARICA IN UN FOGLIO'),
    h('p', { class: 'muted' }, 'Tutti i clienti, anche non attivi. Il file si apre con Excel o Numbers; su Google Fogli: File > Importa.'),
    h('div', { class: 'azione' },
      btn('Scarica anagrafica clienti', async () => scaricaFoglio(`anagrafica-clienti-${oggiIso()}.csv`, COLONNE_ANAGRAFICA, await api.admin.exportAnagrafica())),
      btn('Scarica abbonamenti', async () => scaricaFoglio(`abbonamenti-${oggiIso()}.csv`, COLONNE_ABBONAMENTI, await api.admin.exportAbbonamenti())),
      btn('Scarica lezioni e recuperi da APPpalestre', async () => scaricaFoglio(`lezioni-appalestre-${oggiIso()}.csv`, COLONNE_SALDI_PAL, await api.admin.exportSaldiAppalestre()))));
}

// Pagamenti: ricevuti nel periodo, rate scadute, in riscossione e previste. Tutto si scarica in un foglio.
const PERIODI_PAG = { mese: 'Questo mese', scorso: 'Mese scorso', tre: 'Ultimi 3 mesi', stagione: 'Da inizio stagione', anno: 'Quest\'anno' };
function periodoPag(k) {
  const o = new Date(oggiIso() + 'T12:00:00'), y = o.getFullYear(), m = o.getMonth();
  const iso = (d) => d.toLocaleDateString('sv-SE');
  if (k === 'scorso') return [iso(new Date(y, m - 1, 1)), iso(new Date(y, m, 0))];
  if (k === 'tre') return [iso(new Date(y, m - 2, 1)), oggiIso()];
  if (k === 'stagione') return [iso(new Date(m >= 8 ? y : y - 1, 8, 1)), oggiIso()];
  if (k === 'anno') return [iso(new Date(y, 0, 1)), oggiIso()];
  return [iso(new Date(y, m, 1)), oggiIso()];
}
async function adminPagamenti(box, periodo = 'mese', vista = 'scaduta') {
  const [dal, al] = periodoPag(periodo);
  const d = await api.admin.pagamenti(dal, al);
  const ricevuti = d.ricevuti || [], aperti = d.da_incassare || [];
  const somma = (l) => l.reduce((s, x) => s + Number(x.importo || 0), 0);
  const gruppi = { ricevuti, scaduta: aperti.filter((x) => x.stato === 'scaduta'), in_riscossione: aperti.filter((x) => x.stato === 'in_riscossione'), prevista: aperti.filter((x) => x.stato === 'prevista') };
  const nomiVista = { scaduta: 'Scadute', in_riscossione: 'In riscossione', prevista: 'Previste', ricevuti: 'Ricevuti' };
  let cerca = '', selezionabili = [];
  const lista = h('div', { class: 'lista' }), conto = h('p', { class: 'muted' });
  const ricarica = () => adminPagamenti(box, periodo, vista).catch(errore);
  // selezione multipla: rate e crediti da segnare pagati in un colpo
  const chiave = (x) => x.rata_id ? `r:${x.rata_id}` : x.credito_id ? `c:${x.credito_id}` : null;
  const selezionati = new Map();
  const barra = h('div', { class: 'barra-scelta' });
  const dipingiBarra = () => {
    if (!selezionati.size) { barra.replaceChildren(); return; }
    let come = 'contanti';
    const tot = [...selezionati.values()].reduce((t, x) => t + Number(x.importo || 0), 0);
    const vai = h('button', { class: 'btn piccolo', type: 'button', onclick: async () => {
      if (!confirm(`Segnare pagate ${selezionati.size} voci per ${euro(tot)} (${METODI_SEDE[come] || come})?`)) return;
      vai.disabled = true; let fatte = 0;
      for (const x of selezionati.values()) {
        try { if (x.rata_id) await api.admin.rataInSede(x.rata_id, come); else await api.admin.creditoSegna(x.credito_id, 'incassato', come); fatte++; }
        catch (e) { errore(new Error(`${x.cognome || ''} ${x.nome || ''}: ${e.message}`)); }
      }
      toast(`${fatte} ${fatte === 1 ? 'pagamento registrato' : 'pagamenti registrati'}.`); await ricarica(); } }, `Segna pagate (${selezionati.size} · ${euro(tot)})`);
    barra.replaceChildren(h('p', {}, h('b', {}, `${selezionati.size} ${selezionati.size === 1 ? 'selezionata' : 'selezionate'}`), ` · ${euro(tot)}`),
      scelta(METODI_SEDE, come, (k) => { come = k; }, 'Come hanno pagato'), h('div', { class: 'azione' }, vai,
        h('button', { class: 'link', type: 'button', onclick: () => { selezionati.clear(); dipingi(); } }, 'Togli la selezione')));
  };
  const riga = (x) => {
    const chi = `${x.cognome || ''} ${x.nome || ''}`.trim() || 'Senza nome';
    if (vista === 'ricevuti') return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, chi), h('b', { class: Number(x.importo) < 0 ? 'allerta' : null }, euro(x.importo))),
      h('p', { class: 'muted' }, [new Date(x.quando).toLocaleDateString('it-IT'), x.tipo, x.metodo].filter(Boolean).join(' · ')), h('p', {}, x.descrizione));
    const zona = h('div', { class: 'azione' });
    if (x.rata_id) {
      const segna = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { let come = 'contanti';
        const si = h('button', { class: 'btn', type: 'button', onclick: async () => { si.disabled = true; try { await api.admin.rataInSede(x.rata_id, come); toast(`Rata di ${chi} registrata.`); await ricarica(); } catch (e) { errore(e); si.disabled = false; } } }, `Conferma · ${euro(x.importo)}`);
        zona.replaceChildren(scelta(METODI_SEDE, come, (k) => { come = k; }, 'Come ha pagato'), si); } }, 'Segna pagata in sede');
      zona.append(segna);
    }
    if (x.credito_id) {
      const incassa = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { let come = 'contanti';
        const si = h('button', { class: 'btn', type: 'button', onclick: async () => { si.disabled = true; try { await api.admin.creditoSegna(x.credito_id, 'incassato', come); toast(`Incasso di ${chi} registrato.`); await ricarica(); } catch (e) { errore(e); si.disabled = false; } } }, `Conferma · ${euro(x.importo)}`);
        zona.replaceChildren(scelta(METODI_SEDE, come, (k) => { come = k; }, 'Come ha pagato'), si); } }, 'Segna incassato');
      const annulla = h('button', { class: 'link', type: 'button', onclick: async () => { if (!confirm(`Togliere questo importo di ${chi} da quelli da incassare? (es. non era dovuto o è già stato pagato fuori)`)) return;
        try { await api.admin.creditoSegna(x.credito_id, 'annullato'); toast('Tolto.'); await ricarica(); } catch (e) { errore(e); } } }, 'Non è da incassare');
      zona.append(incassa, annulla);
    }
    if (x.stato === 'scaduta') zona.append(waSollecito(x.cellulare, `Ciao ${x.nome || ''}, ti ricordo il pagamento di ${euro(x.importo)} per ${x.descrizione}${x.scadenza ? `, scaduto il ${giornoBreve(x.scadenza)}` : ''}. Puoi pagare dall'app MBA o in sede. Grazie!`, x.rata_id ? `rata:${x.rata_id}` : x.credito_id ? `credito:${x.credito_id}` : `altro:${(x.cognome || 'x').replace(/[^A-Za-z0-9]/g, '').slice(0, 30)}${String(x.scadenza || '').replace(/-/g, '')}`, 'Sollecita su WhatsApp'));
    const k = chiave(x);
    const spunta = k ? h('input', { type: 'checkbox', class: 'spunta-riga', 'aria-label': `Seleziona ${chi}`, checked: selezionati.has(k) ? true : null,
      onchange: (e) => { if (e.target.checked) selezionati.set(k, x); else selezionati.delete(k); dipingiBarra(); } }) : null;
    return h('div', { class: 'riga' + (k && selezionati.has(k) ? ' scelta-riga' : '') }, h('div', { class: 'row' }, h('label', { class: 'spunta-nome' }, spunta, h('b', {}, chi)), h('b', {}, euro(x.importo))),
      h('p', { class: x.stato === 'scaduta' ? 'allerta' : 'muted' }, [x.scadenza ? `${x.stato === 'scaduta' ? 'Scaduta il' : 'Entro il'} ${giornoBreve(x.scadenza)}` : null,
        x.giorni_ritardo > 0 ? `${x.giorni_ritardo} ${x.giorni_ritardo === 1 ? 'giorno' : 'giorni'} di ritardo` : null, x.stato === 'in_riscossione' ? 'pagamento in corso o ricevuta da verificare' : null, x.sospeso ? 'abbonamento sospeso' : null].filter(Boolean).join(' · ')),
      h('p', {}, `${x.tipo} · ${x.descrizione}`), zona);
  };
  const dipingi = () => {
    const q = cerca.trim().toLowerCase();
    const scelte = gruppi[vista].filter((x) => !q || `${x.cognome} ${x.nome} ${x.descrizione}`.toLowerCase().includes(q));
    conto.textContent = `${scelte.length} ${scelte.length === 1 ? 'voce' : 'voci'} · totale ${euro(somma(scelte))}`;
    const mostrate = scelte.slice(0, 80);
    selezionabili = mostrate.filter((x) => chiave(x));
    dipingiBarra();
    lista.replaceChildren(...(mostrate.length ? mostrate.map(riga) : [h('p', { class: 'muted' }, 'Niente qui.')]), scelte.length > 80 ? h('p', { class: 'muted' }, `Ne vedi 80 su ${scelte.length}: il foglio le ha tutte.`) : null);
  };
  dipingi();
  const tessera = (n, etichetta, k) => h('button', { class: 'numero-tasto' + (k === vista ? ' scelto' : ''), type: 'button', onclick: () => adminPagamenti(box, periodo, k).catch(errore) }, h('b', {}, euro(n)), h('span', {}, etichetta));
  box.replaceChildren(
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'PAGAMENTI'),
      h('select', { 'aria-label': 'Periodo dei ricevuti', onchange: (e) => adminPagamenti(box, e.target.value, vista).catch(errore) }, ...Object.entries(PERIODI_PAG).map(([k, l]) => h('option', { value: k, selected: k === periodo ? true : null }, l))),
      h('p', { class: 'muted' }, `Ricevuti dal ${giornoBreve(dal)} al ${giornoBreve(al)}. Le cifre da incassare sono sempre tutte, di qualsiasi periodo.`),
      h('div', { class: 'numeri' }, tessera(somma(ricevuti), `ricevuti (${ricevuti.length})`, 'ricevuti'), tessera(somma(gruppi.scaduta), `scaduti (${gruppi.scaduta.length})`, 'scaduta'),
        tessera(somma(gruppi.in_riscossione), `in riscossione (${gruppi.in_riscossione.length})`, 'in_riscossione'), tessera(somma(gruppi.prevista), `previsti (${gruppi.prevista.length})`, 'prevista')),
      d.abbonamenti_senza_pagamenti ? h('p', { class: 'muted' }, `${d.abbonamenti_senza_pagamenti} abbonamenti in corso non hanno pagamenti registrati (pagati prima del 2026 o fuori da APPpalestre).`) : null,
      h('div', { class: 'azione' },
        h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => vista === 'ricevuti' ? scaricaFoglio(`pagamenti-ricevuti-${dal}-${al}.csv`, COLONNE_RICEVUTI, ricevuti)
          : scaricaFoglio(`da-incassare-${oggiIso()}.csv`, COLONNE_DA_INCASSARE, aperti) }, vista === 'ricevuti' ? 'Scarica i ricevuti in un foglio' : 'Scarica tutto il da incassare in un foglio'))),
    h('section', { class: 'card' }, h('p', { class: 'hand' }, nomiVista[vista].toUpperCase()),
      h('p', { class: 'muted' }, 'Tocca i riquadri sopra per passare da ricevuti a scaduti, in riscossione e previsti.'),
      h('input', { type: 'search', placeholder: 'Cerca per nome', 'aria-label': 'Cerca per nome', oninput: (e) => { cerca = e.target.value; dipingi(); } }), conto,
      vista !== 'ricevuti' ? h('button', { class: 'link', type: 'button', onclick: () => { const tutte = selezionabili.every((x) => selezionati.has(chiave(x)));
        selezionabili.forEach((x) => { if (tutte) selezionati.delete(chiave(x)); else selezionati.set(chiave(x), x); }); dipingi(); } }, 'Seleziona / deseleziona tutte quelle in lista') : null,
      barra, lista));
}

const SCHEDE_ADMIN = { oggi: ['Oggi', adminOggi], solleciti: ['Solleciti', adminSolleciti], rinnovi: ['Rinnovi', adminRinnovi], promo: ['Promo', adminPromo], fipav: ['FIPAV', adminFipav], iscritti: ['Iscritti', adminIscritti], pagamenti: ['Pagamenti', adminPagamenti], nuovi: ['Nuovi', adminNuovi], lezioni: ['Lezioni', adminLezioni], gruppi: ['Gruppi', adminGruppi], eventi: ['Eventi', adminEventi], compensi: ['Compensi', adminCompensi], avvisi: ['Avvisi', adminAvvisi], squadra: ['Squadra', adminSquadra] };
let adminHaScheda = false;
// Il menu del responsabile: le sezioni di tutti i giorni sempre in vista, le altre dietro "Altro".
const PERMESSI = { tutte_le_cose_da_fare: 'Tutte le cose da fare', email_scadenze: 'Email delle scadenze' };
const PRINCIPALI_ADMIN = ['oggi', 'nuovi', 'lezioni', 'iscritti', 'rinnovi'];
function menuAdmin(voci, quale, apri) {
  const prim = Object.fromEntries(PRINCIPALI_ADMIN.filter((k) => voci[k]).map((k) => [k, voci[k]]));
  const altri = Object.fromEntries(Object.entries(voci).filter(([k]) => !prim[k]));
  const conti = Object.values(altri).map((l) => Number((String(l).match(/\((\d+)\)/) || [])[1] || 0)).reduce((a, b) => a + b, 0);
  const inAltri = !!altri[quale];
  const sotto = h('div', { class: 'menu-altro' }, scelta(altri, inAltri ? quale : null, (k) => apri(k), 'Altre sezioni'));
  sotto.hidden = !inAltri;
  const sopra = scelta({ ...prim, altro: `${conti ? `Altro (${conti})` : 'Altro'} ${inAltri ? '▴' : '▾'}` }, inAltri ? 'altro' : quale, (k) => {
    const b = [...sopra.querySelectorAll('button')].pop();
    if (k === 'altro') { sotto.hidden = !sotto.hidden; b.textContent = b.textContent.replace(/[▾▴]$/, sotto.hidden ? '▾' : '▴'); return; }
    sotto.hidden = true; b.textContent = b.textContent.replace(/▴$/, '▾'); apri(k);
  }, 'Sezioni');
  return h('nav', { 'aria-label': 'Sezioni', class: 'menu-admin' }, sopra, sotto);
}
// Sul computer: menu fisso a sinistra con tutte le sezioni (sul telefono resta il menu in alto).
const ICONE_ADMIN = { oggi: '☀', solleciti: '☏', nuovi: '✚', lezioni: '▦', iscritti: '◉', rinnovi: '↻', gruppi: '◎', pagamenti: '€', eventi: '★', fipav: '◆', promo: '%', compensi: '≡', avvisi: '✉', squadra: '☺' };
function menuLaterale(voci, quale, apri, nome) {
  const pulsanti = {};
  const segna = (k) => Object.entries(pulsanti).forEach(([kk, b]) => b.setAttribute('aria-current', kk === k ? 'page' : 'false'));
  const ordine = [...PRINCIPALI_ADMIN.filter((k) => voci[k]), ...Object.keys(voci).filter((k) => !PRINCIPALI_ADMIN.includes(k))];
  const voce = (k) => { const [, testo, n] = String(voci[k]).match(/^(.*?)(?: \((\d+)\))?$/) || [null, voci[k]];
    const b = h('button', { type: 'button', class: 'lat-voce', 'data-k': k }, h('span', { class: 'lat-icona', 'aria-hidden': 'true' }, ICONE_ADMIN[k] || '•'), h('span', { class: 'lat-testo' }, testo), n ? h('span', { class: 'lat-conto' }, n) : null);
    b.addEventListener('click', () => { segna(k); apri(k); window.scrollTo({ top: 0 }); }); pulsanti[k] = b; return b; };
  const nav = h('nav', { class: 'menu-laterale', 'aria-label': 'Sezioni (computer)' },
    h('div', { class: 'lat-marchio' }, h('img', { src: 'icons/icona_MBA_192.png', alt: '', width: 40, height: 40 }), h('div', {}, h('b', {}, 'Mutina Beach'), h('span', {}, 'Area responsabile'))),
    ...ordine.slice(0, PRINCIPALI_ADMIN.length).map(voce), h('p', { class: 'lat-gruppo' }, 'Altre sezioni'), ...ordine.slice(PRINCIPALI_ADMIN.length).map(voce));
  segna(quale);
  return nav;
}
async function vistaAdmin(quale = 'oggi', haScheda = false) {
  loggato = true;
  if (quale !== 'lezioni') document.body.classList.remove('largo');
  const box = h('div', { class: 'pagina' });
  let nuovi = 0;
  try { nuovi = (await api.admin.avvisi()).filter((a) => !a.letta_il).length; } catch (e) { console.error(e); }
  let daFare = 0, fipavNuove = 0;
  try { daFare = daFareNuovi(await api.admin.nuovi()); } catch (e) { console.error(e); }
  try { fipavNuove = (await api.admin.fipav()).filter((r) => r.stato === 'in_attesa').length; } catch (e) { console.error(e); }
  try { fipavNuove += (await api.admin.richiesteTornei()).filter((r) => r.stato === 'nuova').length; } catch (e) { console.error(e); }
  adminHaScheda = haScheda;
  let segreteria = false; try { segreteria = !!(await api.miaSquadra()).segreteria; } catch (e) { console.error(e); }
  if (segreteria && (quale === 'compensi' || quale === 'squadra')) quale = 'oggi';
  const voci = Object.fromEntries(Object.entries(SCHEDE_ADMIN).filter(([k]) => !(segreteria && (k === 'compensi' || k === 'squadra'))).map(([k, [l]]) => [k, k === 'avvisi' && nuovi ? `${l} (${nuovi})` : k === 'nuovi' && daFare ? `${l} (${daFare})` : k === 'fipav' && fipavNuove ? `${l} (${fipavNuove})` : l]));
  // Ogni sezione si carica in un riquadro suo: se tocchi un'altra sezione prima che finisca, quella vecchia non copre la nuova.
  let dentro = box, sezioneAttuale = null;
  const apri = async (k) => {
    if (sezioneAttuale && sezioneAttuale !== k) { const prima = sezioneAttuale; ricorda(() => { document.querySelectorAll('.lat-voce').forEach((b) => b.setAttribute('aria-current', b.dataset.k === prima ? 'page' : 'false')); return apri(prima); }); }
    sezioneAttuale = k;
    const qui = h('div', { class: 'pagina' }, h('p', { class: 'muted' }, 'Carico…'));
    dentro.replaceChildren(qui);
    const attuale = qui;
    try { await SCHEDE_ADMIN[k][1](qui); } catch (e) { if (qui === attuale) { errore(e); qui.replaceChildren(h('p', { class: 'muted' }, 'Pagina non caricata. Riprova tra poco.')); } }
  };
  mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, 'Area responsabile'), h('p', { class: 'sub' }, 'Rinnovi, lezioni, gruppi e tesseramenti')),
    avviso(), menuLaterale(voci, quale, apri), menuAdmin(voci, quale, apri), box,
    h('button', { class: 'link', type: 'button', onclick: async () => { ricorda(() => vistaAdmin(quale, haScheda)); document.body.classList.remove('largo'); let c = null; try { c = await api.mioCoach(); } catch (e) { console.error(e); } vistaCoach(c && c.nome, haScheda, true).catch(errore); } }, 'Vai all’area allenatori'),
    h('button', { class: 'link', type: 'button', onclick: async () => {
      if (!haScheda) { if (!confirm('Per vedere l\'area iscritto ti serve una scheda iscritto: la collego a quella con la tua email, o te ne creo una. Va bene?')) return;
        try { await api.creaMiaScheda(); } catch (e) { errore(e); return; } }
      ricorda(() => vistaAdmin(quale, haScheda)); document.body.classList.remove('largo'); vistaCasa(true); } }, 'Vai all\'area iscritto'));
  document.body.classList.add('area-admin');
  await apri(quale);
}

/* ---------------- profilo: taglia e Club Series ---------------- */
const TAGLIE = ['XS', 'S', 'M', 'L', 'XL', 'XXL'];
function campiProfilo(io) {
  let taglia = io.taglia || '', club = io.club_series;
  const salva = async (messaggio) => { try { await api.salvaProfilo(taglia, club); toast(messaggio); } catch (e) { errore(e); } };
  const sel = h('select', {}, h('option', { value: '' }, 'Non indicata'), ...TAGLIE.map((t) => h('option', { value: t, selected: taglia === t }, t)));
  sel.addEventListener('change', () => { taglia = sel.value; salva(taglia ? `Taglia canotta ${taglia} salvata.` : 'Taglia canotta tolta.'); });
  const pant = h('select', {}, h('option', { value: '' }, 'Non indicata'), ...TAGLIE.map((t) => h('option', { value: t, selected: io.taglia_pantaloncino === t }, t)));
  pant.addEventListener('change', async () => { try { await api.salvaPantaloncino(pant.value); toast(pant.value ? `Taglia pantaloncino ${pant.value} salvata.` : 'Taglia pantaloncino tolta.'); } catch (e) { errore(e); } });
  return [h('p', { class: 'etichetta' }, 'Le tue taglie per l\'abbigliamento MBA'), h('div', { class: 'due-campi' }, campo('Canotta', sel), campo('Pantaloncino', pant)),
    h('p', { class: 'etichetta' }, 'Vuoi giocare le Club Series con la scuola?'),
    scelta({ si: 'Sì', no: 'No' }, club === true ? 'si' : club === false ? 'no' : '', (k) => { club = k === 'si'; salva(club ? 'Segnato: vuoi giocare le Club Series.' : 'Segnato: non vuoi giocare le Club Series.'); }, 'Club Series')];
}

/* ---------------- area iscritto: tornei e camp ---------------- */
const CATEGORIE = { misto: 'Misto', maschile: 'Maschile', femminile: 'Femminile', libero: 'Libero' };
const quandoEvento = (e) => { const d = new Date(e.inizia); const giorno = d.toLocaleDateString('it-IT', { weekday: 'long', day: 'numeric', month: 'long' }); const ora = d.toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit' });
  return e.finisce && new Date(e.finisce).toDateString() !== d.toDateString() ? `Da ${giorno} a ${new Date(e.finisce).toLocaleDateString('it-IT', { weekday: 'long', day: 'numeric', month: 'long' })}` : `${giorno} · dalle ${ora}`; };
function schedeEventi(dati, io, ricarica) {
  if (!dati || !dati.eventi || !dati.eventi.length) return [];
  const fai = (b, azione, dopo) => async () => { b.disabled = true; try { const r = await azione(); toast(dopo(r)); await ricarica(); } catch (e) { errore(e); b.disabled = false; } };
  return dati.eventi.map((e) => {
    const torneo = e.tipo === 'torneo'; const m = e.mia; const zona = h('div', { class: 'azione' });
    const liberi = e.posti == null ? null : Math.max(0, e.posti - e.occupati);
    const base = () => {
      if (m) {
        const el = [h('p', { class: 'ok' }, m.lista_attesa ? 'Sei in lista d\'attesa: ti avvisiamo se si libera un posto.' : 'Sei iscritto.'),
          torneo ? h('p', { class: 'muted' }, m.compagno ? `In coppia con ${m.compagno}${m.ospite ? ' (iscritto da te)' : ''}.` : 'Cerchi compagno: ti abbiniamo noi.') : null];
        if (!m.lista_attesa) {
          if (Number(m.da_pagare) <= 0) el.push(h('p', { class: 'ok' }, 'Quota pagata.'));
          else if (m.ricevuta_inviata) el.push(h('p', { class: 'muted' }, 'Ricevuta inviata: la verifichiamo e confermiamo il posto.'));
          else if (inRegistrazione()) el.push(h('p', { class: 'ok' }, 'Se hai appena pagato, lo stiamo registrando: la pagina si aggiorna da sola.'));
          else el.push(h('p', { class: 'allerta' }, `Da pagare: ${euro(m.da_pagare)}. Il posto è confermato con il pagamento.`),
            (() => { const c = h('button', { class: 'btn', type: 'button' }, `Paga con carta · ${euro(m.da_pagare)}`); c.addEventListener('click', vaiAPagare(c, () => api.pagaEvento(e.id), ricarica));
              const nota = h('p', { class: 'ok', hidden: true });
              if (torneo) api.buonoEvento(Number(m.da_pagare)).then((b) => { const sc = Number(b && b.sconto) || 0; if (sc > 0) { const resto = Math.round((Number(m.da_pagare) - sc) * 100) / 100;
                c.textContent = `Paga con carta · ${euro(resto)}`; nota.hidden = false; nota.textContent = `🎁 Il tuo buono da ${euro(sc)} si scala pagando qui con la carta: paghi ${euro(resto)} invece di ${euro(m.da_pagare)}.`; } }).catch((er) => console.error(er));
              return h('div', {}, nota, c); })(),
            h('button', { class: 'btn vuoto', type: 'button', onclick: () => {
              const file = h('input', { type: 'file', accept: 'image/*,application/pdf' });
              const invia = h('button', { class: 'btn', type: 'button', onclick: async () => { const f = file.files && file.files[0];
                if (!f) { toast('Scegli la foto o il PDF della ricevuta.'); return; } if (f.size > 8 * 1024 * 1024) { toast('Il file è troppo grande: massimo 8 MB.'); return; }
                await fai(invia, () => api.ricevutaEvento(e.id, f), () => 'Ricevuta inviata.')(); } }, 'Invia la ricevuta');
              zona.replaceChildren(h('p', { class: 'muted' }, `Fai un bonifico di ${euro(m.da_pagare)} con questi dati (tocca per copiare):`), copiabile('Intestatario', dati.bonifico.intestatario), copiabile('IBAN', dati.bonifico.iban),
                copiabile('Causale', `${e.nome} - ${io.nome} ${io.cognome}`), campo('Foto o screenshot della ricevuta', file), invia, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro'));
            } }, `Pago con bonifico · ${euro(m.da_pagare)}`), h('p', { class: 'muted' }, 'Oppure paga in sede prima dell\'evento.'));
        }
        el.push(h('button', { class: 'link', type: 'button', onclick: () => { const si = h('button', { class: 'btn vuoto', type: 'button' }, 'Sì, mi ritiro');
          si.addEventListener('click', fai(si, () => api.ritiratiEvento(e.id), (n) => n > 0 ? `Ritiro fatto. Hai ${n === 1 ? 'un ingresso' : `${n} ingressi`} per il prossimo torneo.` : 'Ritiro fatto.'));
          zona.replaceChildren(h('p', {}, torneo ? 'Se avevi già pagato, la quota resta tua come ingresso per il prossimo torneo.' : 'Se avevi già pagato, per il rimborso scrivi alla segreteria.'), si, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Indietro')); } }, 'Non posso più venire'));
        return el.filter(Boolean);
      }
      if (!e.aperte) return [h('p', { class: 'muted' }, 'Iscrizioni chiuse.')];
      if (e.link) return [h('a', { class: 'btn', href: e.link, target: '_blank', rel: 'noopener' }, 'Iscriviti')];
      return [h('button', { class: 'btn', type: 'button', onclick: () => {
        let come = 'coppia'; const nome = h('input', { type: 'text', maxlength: 80, placeholder: 'Nome e cognome' }); const cell = h('input', { type: 'tel', inputmode: 'tel', placeholder: '333 1234567' }); const est = h('input', { type: 'checkbox' });
        const campoCell = campo('Cellulare del compagno', cell); campoCell.hidden = true;
        const coppia = h('div', { class: 'azione' }, campo('Il tuo compagno o la tua compagna', nome), h('label', { class: 'spunta' }, est, h('span', {}, 'Non è iscritto alla scuola: lo iscrivo io e pago anche la sua quota.')), campoCell);
        const conto = h('p', { class: 'muted' });
        const dip = () => { coppia.hidden = come !== 'coppia'; campoCell.hidden = !est.checked; const n = torneo && come === 'coppia' && est.checked ? 2 : 1;
          conto.textContent = liberi != null && liberi < n ? 'I posti sono finiti: entri in lista d\'attesa e non paghi nulla adesso.' : dati.ingressi > 0 && torneo ? `Hai un ingresso torneo da parte: lo usiamo per la tua quota.${n === 2 ? ` Resta da pagare ${euro(e.quota)} per il compagno.` : ''}` : `Quota: ${euro(Number(e.quota || 0) * n)}. Paghi con la carta qui nell'app, con bonifico o in sede.${torneo && buonoQui > 0 ? ` Con la carta in app il tuo buono scala ${euro(buonoQui)}.` : ''}`; };
        let buonoQui = 0; if (torneo) api.buonoEvento(Number(e.quota || 0)).then((b) => { buonoQui = Number(b && b.sconto) || 0; dip(); }).catch((er) => console.error(er));
        est.addEventListener('change', dip);
        const ok = h('button', { class: 'btn', type: 'button' }, 'Conferma l\'iscrizione');
        ok.addEventListener('click', async () => { const inCoppia = torneo && come === 'coppia';
          if (inCoppia && !nome.value.trim()) { toast('Scrivi il nome del compagno, oppure scegli "Cerco compagno".'); return; }
          if (inCoppia && est.checked && String(cell.value).replace(/\D/g, '').length < 8) { toast('Scrivi il cellulare del compagno.'); return; }
          await fai(ok, () => api.iscrivitiEvento(e.id, { compagno: inCoppia ? nome.value.trim() : null, cerco: torneo && !inCoppia, esterno: inCoppia && est.checked, cell: cell.value.trim() }),
            (r) => r && r.lista_attesa ? 'Sei in lista d\'attesa.' : r && r.con_ingresso ? 'Iscrizione fatta con il tuo ingresso torneo.' : 'Iscrizione fatta. Ora paga la quota per confermare il posto.')(); });
        zona.replaceChildren(...[torneo ? scelta({ coppia: 'Ho un compagno', solo: 'Cerco compagno' }, come, (k) => { come = k; dip(); }, 'Con chi giochi') : null, torneo ? coppia : null, conto, ok,
          h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(...base()) }, 'Annulla')].filter(Boolean));
        dip();
      } }, liberi === 0 ? 'Mettimi in lista d\'attesa' : 'Iscriviti')];
    };
    zona.append(...base());
    return h('section', { class: 'card' }, h('p', { class: 'hand' }, torneo ? 'TORNEO' : 'CAMP'), h('h2', {}, e.nome),
      h('p', {}, h('b', { class: 'capo' }, quandoEvento(e)), SEDI[e.sede_id] ? ` · ${SEDI[e.sede_id]}` : ''),
      h('p', { class: 'muted' }, [e.quota != null ? `${euro(e.quota)} a persona` : null, CATEGORIE[e.categoria] || null, liberi == null ? null : liberi === 0 ? 'posti finiti' : torneo ? `${Math.floor(liberi / 2)} ${Math.floor(liberi / 2) === 1 ? 'coppia libera' : 'coppie libere'}` : `${liberi} ${liberi === 1 ? 'posto libero' : 'posti liberi'}`].filter(Boolean).join(' · ')),
      e.descrizione ? h('p', {}, e.descrizione) : null,
      !m && dati.ingressi > 0 && torneo ? h('p', { class: 'ok' }, `Hai ${dati.ingressi === 1 ? 'un ingresso torneo' : `${dati.ingressi} ingressi torneo`} da parte.`) : null, zona);
  });
}

/* ---------------- area iscritto: Pak 11 ---------------- */
function schedaPak(pak, ricarica, offerta) {
  if (!pak) return null;
  const compra = () => { if (!offerta || !offerta.puo) return [];
    if (inRegistrazione()) return [h('p', { class: 'ok' }, 'Se hai appena pagato, lo stiamo registrando: la pagina si aggiorna da sola.')];
    const b = h('button', { class: 'btn', type: 'button' }, `Compra un nuovo Pak 11 · ${euro(offerta.prezzo)}`); b.addEventListener('click', vaiAPagare(b, () => api.pagaPak(), ricarica));
    return [h('p', { class: 'hand' }, 'NUOVO PAK 11'), h('p', { class: 'muted' }, `11 ingressi, da usare entro il ${data(offerta.fino_al)}. Si paga con carta; gli ingressi che hai ancora restano tuoi.`), conBuono(b, offerta.prezzo, 'Compra un nuovo Pak 11'), b]; };
  if (!pak.attivo) return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'IL TUO PAK 11'), h('p', { class: 'allerta' }, `Il tuo Pak 11 è scaduto il ${data(pak.scaduto_il)}.`),
    ...(compra().length ? compra() : [h('p', { class: 'muted' }, 'Per prenderne uno nuovo scrivi alla segreteria.')]));
  const fai = (b, azione, messaggio) => async () => { b.disabled = true; try { await azione(); toast(messaggio); await ricarica(); } catch (e) { errore(e); b.disabled = false; } };
  const quando = (x) => `${giornoLungo(x.giorno)} · ${x.inizia} – ${x.finisce}`;
  const dove = (x) => [x.campo, SEDI[x.sede_id], x.coach ? `con ${x.coach}` : null].filter(Boolean).join(' · ');
  const mie = pak.prenotazioni.map((x) => { const b = x.iniziata || x.annullata ? null : h('button', { class: 'link', type: 'button' }, 'Annulla la prenotazione');
    if (b) b.addEventListener('click', fai(b, () => api.annullaPak(x.gruppo_id, x.giorno), 'Prenotazione annullata: l\'ingresso torna tuo.'));
    return h('div', { class: 'riga' }, h('b', { class: 'capo' }, quando(x)), h('p', { class: 'muted' }, dove(x)), x.annullata ? h('p', { class: 'allerta' }, 'Annullata dalla scuola: l\'ingresso resta tuo.') : null, b); });
  let sede = 'tutte', quante = 8;
  const lista = h('div', { class: 'lista' });
  const sedi = [...new Set(pak.dove.map((x) => x.sede_id))];
  const dipingi = () => {
    const scelte = pak.dove.filter((x) => sede === 'tutte' || x.sede_id === sede);
    lista.replaceChildren(...scelte.slice(0, quante).map((x) => {
      const b = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Prenota');
      b.addEventListener('click', fai(b, () => api.prenotaPak(x.gruppo_id, x.giorno), 'Lezione prenotata.'));
      return h('div', { class: 'riga' }, h('b', { class: 'capo' }, quando(x)),
        h('p', { class: 'muted' }, [`${FORMULE[x.formula] || x.formula} ${LIVELLI[x.livello] || x.livello}`, dove(x), `${x.liberi} ${x.liberi === 1 ? 'posto libero' : 'posti liberi'}`].join(' · ')), b);
    }), ...(scelte.length > quante ? [h('button', { class: 'link', type: 'button', onclick: () => { quante += 8; dipingi(); } }, `Mostra altre (${scelte.length - quante})`)] : []),
    ...(scelte.length ? [] : [h('p', { class: 'muted' }, 'Nessun posto libero nei prossimi 14 giorni. Riguarda tra qualche giorno.')]));
  };
  dipingi();
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'IL TUO PAK 11'),
    h('h2', {}, `${pak.rimasti} ${pak.rimasti === 1 ? 'ingresso' : 'ingressi'} da prenotare`),
    h('p', { class: 'muted' }, `Su ${pak.totali}: ${pak.usati} ${pak.usati === 1 ? 'usato' : 'usati'}${pak.prenotati ? `, ${pak.prenotati} ${pak.prenotati === 1 ? 'prenotato' : 'prenotati'}` : ''}. ${pak.totali > 11 ? 'I primi scadono il' : 'Valgono fino al'} ${data(pak.scade_il)}.`),
    pak.da_caricare ? h('p', { class: 'allerta' }, 'Stiamo ancora riportando qui gli ingressi che hai già usato: il numero può cambiare.') : null,
    mie.length ? h('p', { class: 'hand' }, 'LEZIONI PRENOTATE') : null, mie.length ? h('div', { class: 'lista' }, ...mie) : null,
    mie.length ? h('p', { class: 'muted' }, 'Se non puoi venire, annulla prima che la lezione inizi.') : null,
    pak.senza_livello ? h('p', { class: 'allerta' }, 'Per prenotare serve il tuo livello: lo assegna il responsabile. Scrivi alla segreteria.') : null,
    !pak.senza_livello && pak.rimasti > 0 ? h('p', { class: 'hand' }, 'PRENOTA UNA LEZIONE') : null,
    !pak.senza_livello && pak.rimasti > 0 && sedi.length > 1 ? scelta({ tutte: 'Tutte', modena: 'Modena', mantova: 'Mantova' }, sede, (k) => { sede = k; quante = 8; dipingi(); }, 'Sede') : null,
    !pak.senza_livello && pak.rimasti > 0 ? lista : null,
    !pak.senza_livello && pak.rimasti <= 0 && !pak.prenotati && !(offerta && offerta.puo) ? h('p', { class: 'allerta' }, 'Hai finito gli ingressi. Per un nuovo Pak 11 scrivi alla segreteria.') : null,
    ...compra());
}

/* ---------------- area iscritto: allenamenti e recuperi ---------------- */
function schedeAllenamenti(area, ricarica) {
  if (!area) return [];
  const fai = (b, azione, messaggio) => async () => { b.disabled = true; try { await azione(); toast(messaggio); await ricarica(); } catch (e) { errore(e); b.disabled = false; } };
  const quando = (x) => `${giornoLungo(x.giorno)} · ${x.inizia} – ${x.finisce}`;
  const dove = (x) => [x.campo, SEDI[x.sede_id], x.coach ? `con ${x.coach}` : null].filter(Boolean).join(' · ');
  const rigaAllenamento = (x, prima = false) => {
    const zona = h('div', { class: 'azione' });
    if (x.annullata) zona.append(h('p', { class: 'allerta' }, 'Annullata dalla scuola.'));
    else if (x.recupero) {
      const grat = !!(area.gratuite && area.gratuite.has(`${x.codice}|${x.giorno}`));
      zona.append(h('span', { class: 'targa mini' }, grat ? 'Lezione gratuita' : 'Recupero'));
      if (!x.iniziata) { const b = h('button', { class: 'link', type: 'button' }, grat ? 'Annulla la lezione gratuita' : 'Annulla questo recupero'); b.addEventListener('click', fai(b, () => api.annullaRecupero(x.gruppo_id, x.giorno), grat ? 'Lezione annullata: la lezione gratuita torna tra i tuoi premi.' : 'Recupero annullato: lo puoi prenotare di nuovo.')); zona.append(b); }
    } else if (x.avvisato) {
      zona.append(h('p', { class: 'allerta' }, x.recuperata ? 'Hai avvisato che non ci sei. Recupero già prenotato.' : 'Hai avvisato che non ci sei.'));
      if (!x.iniziata && !x.recuperata) { const b = h('button', { class: 'link', type: 'button' }, 'Alla fine ci sono'); b.addEventListener('click', fai(b, () => api.ciSono(x.gruppo_id, x.giorno), 'Perfetto, ti aspettiamo.')); zona.append(b); }
    } else if (!x.iniziata) {
      const b = h('button', { class: prima ? 'btn' : 'btn vuoto piccolo', type: 'button' }, 'Non ci sono');
      b.addEventListener('click', fai(b, () => api.nonCiSono(x.gruppo_id, x.giorno), 'Segnato. Hai un recupero da usare.'));
      if (prima) zona.append(h('div', { class: 'ci-sono' }, h('span', { class: 'ci-sono-si' }, '✓ Ci sono'), b)); else zona.append(b);
    } else zona.append(h('p', { class: 'muted' }, 'In corso o già fatta.'));
    if (prima) return h('div', { class: 'prossima' }, h('p', { class: 'prossima-etichetta' }, 'LA TUA PROSSIMA LEZIONE'),
      h('p', { class: 'prossima-giorno capo' }, giornoLungo(x.giorno)), h('p', { class: 'prossima-ora' }, `ore ${x.inizia} – ${x.finisce}`), h('p', { class: 'prossima-dove' }, dove(x)), zona);
    return h('div', { class: 'riga' }, h('b', { class: 'capo' }, quando(x)), h('p', { class: 'muted' }, dove(x)), zona);
  };
  const [primaL, ...poi] = area.allenamenti;
  const allenamenti = area.allenamenti.length ? h('div', { class: 'pagina' }, rigaAllenamento(primaL, true),
    poi.length ? h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LE PROSSIME'), h('div', { class: 'lista' }, ...poi.map((x) => rigaAllenamento(x))),
      h('p', { class: 'muted' }, 'Se non puoi venire, avvisa prima che la lezione inizi: così puoi recuperarla.')) : null)
  : h('section', { class: 'card' }, h('p', { class: 'hand' }, 'I TUOI ALLENAMENTI'),
    area.allenamenti.length ? h('div', { class: 'lista' }, ...area.allenamenti.map((x) => rigaAllenamento(x)))
      : h('p', { class: 'muted' }, area.gruppi ? 'Nessuna lezione nei prossimi 14 giorni.' : 'Non sei ancora in un gruppo. Ti inserisce il responsabile appena il gruppo è definito.'),
    area.allenamenti.length ? h('p', { class: 'muted' }, 'Se non puoi venire, avvisa prima che la lezione inizi: così puoi recuperarla.') : null);

  const n = area.recuperi;
  let sede = 'tutte', quante = 8;
  const lista = h('div', { class: 'lista' });
  const sedi = [...new Set(area.dove_recuperare.map((x) => x.sede_id))];
  const dipingi = () => {
    const scelte = area.dove_recuperare.filter((x) => sede === 'tutte' || x.sede_id === sede);
    lista.replaceChildren(...scelte.slice(0, quante).map((x) => {
      const b = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Prenota');
      b.addEventListener('click', fai(b, () => api.prenotaRecupero(x.gruppo_id, x.giorno), 'Recupero prenotato.'));
      return h('div', { class: 'riga' }, h('b', { class: 'capo' }, quando(x)),
        h('p', { class: 'muted' }, [`${FORMULE[x.formula] || x.formula} ${LIVELLI[x.livello] || x.livello}`, dove(x), `${x.liberi} ${x.liberi === 1 ? 'posto libero' : 'posti liberi'}`].join(' · ')), b);
    }), ...(scelte.length > quante ? [h('button', { class: 'link', type: 'button', onclick: () => { quante += 8; dipingi(); } }, `Mostra altre (${scelte.length - quante})`)] : []),
    ...(scelte.length ? [] : [h('p', { class: 'muted' }, 'Nessun posto libero nei prossimi 14 giorni. Riguarda tra qualche giorno: i posti si liberano quando qualcuno avvisa.')]));
  };
  dipingi();
  const recuperi = h('section', { class: 'card' }, h('p', { class: 'hand' }, 'RECUPERI'),
    n ? h('h2', {}, `${n} ${n === 1 ? 'recupero' : 'recuperi'} da usare`) : null,
    h('p', { class: 'muted' }, n ? `${n === 1 ? 'Vale' : 'Valgono'} fino al ${data(area.scade_il)}. I recuperi dipendono dai posti liberi, non sono garantiti.` : 'Nessun recupero da usare. Quando avvisi in tempo che non ci sei, qui trovi dove recuperare la lezione.'),
    n && !area.abbonamento_attivo ? h('p', { class: 'allerta' }, 'Per recuperare serve un abbonamento attivo.') : null,
    n && area.abbonamento_attivo && sedi.length > 1 ? scelta({ tutte: 'Tutte', modena: 'Modena', mantova: 'Mantova' }, sede, (k) => { sede = k; quante = 8; dipingi(); }, 'Sede') : null,
    n && area.abbonamento_attivo ? lista : null);
  const code = h('div', {});
  api.codaPerMe().then((c) => {
    const pezzi = [];
    if (c.mie.length) pezzi.push(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'SEI IN CODA'),
      h('p', { class: 'muted' }, 'Se si libera un posto entri da solo, usando un tuo recupero, e ti arriva un avviso.'),
      h('div', { class: 'lista' }, ...c.mie.map((x) => {
        const b = h('button', { class: 'link', type: 'button' }, 'Esci dalla coda');
        b.addEventListener('click', fai(b, () => api.esciDallaCoda(x.gruppo_id, x.giorno), 'Sei uscito dalla coda.'));
        return h('div', { class: 'riga' }, h('b', { class: 'capo' }, quando(x)), h('p', { class: 'muted' }, [`${FORMULE[x.formula] || x.formula} ${LIVELLI[x.livello] || x.livello}`, SEDI[x.sede_id], `${x.posizione}° in coda`].filter(Boolean).join(' · ')), b);
      }))));
    if (c.piene.length && area.abbonamento_attivo) pezzi.push(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LEZIONI PIENE'),
      h('p', { class: 'muted' }, 'Qui non c\'è posto, ma puoi metterti in coda: se qualcuno avvisa che non viene, entra il primo della coda.'),
      h('div', { class: 'lista' }, ...c.piene.slice(0, 8).map((x) => {
        const b = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Mettimi in coda');
        b.addEventListener('click', fai(b, () => api.mettitiInCoda(x.gruppo_id, x.giorno), 'Sei in coda: ti avvisiamo se entri.'));
        return h('div', { class: 'riga' }, h('b', { class: 'capo' }, quando(x)),
          h('p', { class: 'muted' }, [`${FORMULE[x.formula] || x.formula} ${LIVELLI[x.livello] || x.livello}`, dove(x), x.in_coda ? `${x.in_coda} già in coda` : 'nessuno in coda'].join(' · ')), b);
      }))));
    code.replaceChildren(...pezzi);
  }).catch((e) => console.error(e));
  return [allenamenti, recuperi, code];
}

function schedaCertificato(c, ricarica) {
  if (!c) return null;
  const oggi = dataISO(new Date());
  const valido = c.valido_fino_al && c.valido_fino_al >= oggi;
  const zona = h('div', { class: 'azione' });
  const apri = h('button', { class: valido ? 'link' : 'btn', type: 'button' }, valido ? 'Carica un certificato nuovo' : 'Carica il certificato');
  apri.addEventListener('click', () => {
    let tipo = 'non_agonistico';
    const file = h('input', { type: 'file', accept: 'image/*,application/pdf' });
    const scade = h('input', { type: 'date', min: oggi });
    const letta = h('input', { type: 'checkbox' });
    const invia = h('button', { class: 'btn', type: 'button', onclick: async () => {
      const f = file.files && file.files[0];
      if (!f) { toast('Scegli la foto o il PDF del certificato.'); return; }
      if (f.size > 8 * 1024 * 1024) { toast('Il file è troppo grande: massimo 8 MB.'); return; }
      if (!scade.value) { toast('Scrivi la data di scadenza che leggi sul certificato.'); return; }
      if (!letta.checked) { toast('Per inviarlo serve confermare l\'informativa.'); return; }
      invia.disabled = true; invia.textContent = 'Invio in corso…';
      try { await api.caricaCertificato(f, tipo, scade.value); toast('Certificato inviato: vale da subito con la data che hai scritto.'); await ricarica(); }
      catch (e) { errore(e); invia.disabled = false; invia.textContent = 'Invia il certificato'; }
    } }, 'Invia il certificato');
    zona.replaceChildren(campo('Foto o PDF del certificato', file), scelta({ non_agonistico: 'Non agonistico', agonistico: 'Agonistico' }, tipo, (k) => { tipo = k; }, 'Tipo di certificato'),
      campo('Scade il', scade),
      h('label', { class: 'spunta' }, letta, h('span', {}, 'Ho letto l\'informativa: il certificato è un dato sulla salute. Lo conserva Mutina Beach Academy SSDaRL in un archivio privato, lo apre solo il responsabile per controllarne la validità e viene cancellato dopo 2 anni dalla scadenza.')),
      invia, h('button', { class: 'link', type: 'button', onclick: () => zona.replaceChildren(apri) }, 'Annulla'));
  });
  if (!c.in_verifica) zona.append(apri);
  return h('section', { class: 'card' }, h('p', { class: 'hand' }, 'CERTIFICATO MEDICO'),
    valido ? h('p', { class: 'ok' }, `Valido fino al ${data(c.valido_fino_al)}.`)
      : h('p', { class: 'allerta' }, c.valido_fino_al ? `Scaduto il ${data(c.valido_fino_al)}.` : 'Non abbiamo un tuo certificato valido.'),
    c.in_verifica ? h('p', { class: 'muted' }, 'Vale con la data che hai scritto. Il responsabile può controllarlo: se qualcosa non va, te lo dice qui.') : null,
    c.da_rifare ? h('p', { class: 'allerta' }, `Quello che hai inviato non va bene: ${c.da_rifare}`) : null, zona);
}

/* ---------------- avvio ---------------- */
const linkFaq = () => h('section', { class: 'card' }, h('p', { class: 'hand' }, 'DOMANDE FREQUENTI'), h('p', { class: 'muted' }, 'Orari, recuperi, prove, pagamenti, certificato: le risposte veloci.'), h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { history.replaceState(null, '', '#faq'); vistaFaq(); } }, 'Leggi le risposte'));
/* ---------------- aiuto a Davis: Oggi, Cose da fare, Sarò assente, Squadra, Domande frequenti ---------------- */
const ETICHETTE = ['Tornei', 'Club Series', 'Social', 'Eventi e camp', 'Amministrazione', 'Segreteria', 'Marketing', 'Altro'];
const STATI_PROGETTO = { idee: 'Idee', da_fare: 'Da fare', in_corso: 'In corso', fatto: 'Fatto' };
let compitiVista = (() => { try { return localStorage.getItem('mba-vista-compiti') || 'giorno'; } catch { return 'giorno'; } })();
const RIPETI = { no: 'Una volta', giornaliero: 'Ogni giorno', settimanale: 'Ogni settimana', mensile: 'Ogni mese' };
const giornoScadenza = (iso) => { const o = oggiIso(); if (!iso) return 'Senza scadenza'; if (iso === o) return 'Oggi';
  const dom = new Date(Date.now() + 864e5).toLocaleDateString('sv-SE', { timeZone: 'Europe/Rome' }); if (iso === dom) return 'Domani';
  return iso < o ? `In ritardo · era per ${giornoBreve(iso)}` : giornoLungo(iso); };

async function schedaCompiti(zona, { responsabile: capo = false, inCima = false } = {}) {
  let lista = [], squadra = [], filtro = 'mie', aperto = null, tema = '', responsabile = capo, giorno = oggiIso(), daTogliere = null, tutteVisibili = false,
    vista = compitiVista, soloImportanti = false, aggiornamentiAperti = new Set(), persona = '';
  const spostaG = (iso, n) => { const d = new Date(iso + 'T12:00:00'); d.setDate(d.getDate() + n); return d.toLocaleDateString('sv-SE'); };
  const giornoDi = (ts) => ts ? new Date(ts).toLocaleDateString('sv-SE', { timeZone: 'Europe/Rome' }) : null;
  const carica = async () => {
    let mia = null;
    [lista, squadra, mia] = await Promise.all([api.compiti(), squadra.length ? squadra : api.squadra().catch(() => []), capo ? null : api.miaSquadra().catch(() => null)]);
    if (!capo) responsabile = !!(mia && (mia.permessi || []).includes('tutte_le_cose_da_fare'));
    dipingi();
  };
  const fai = (b, azione, messaggio) => async () => { b.disabled = true; try { await azione(); if (messaggio) toast(messaggio); await carica(); } catch (e) { errore(e); b.disabled = false; } };
  const io = () => squadra.find((s) => s.io);
  const datiDi = (c) => ({ id: c.id, titolo: c.titolo, scade_il: c.scade_il, nota: c.nota || '', ripeti: c.ripeti, privato: !!c.privato, assegnato_a: c.assegnato_a, coinvolti: c.coinvolti || [], etichetta: c.etichetta || null, tipo: c.tipo || 'promemoria', importante: !!c.importante });
  const modulo = (c) => {
    const tit = h('input', { type: 'text', value: c ? c.titolo : '', placeholder: 'Es. ordinare i palloni nuovi', maxlength: '200' });
    const scad = h('input', { type: 'date', value: c ? (c.scade_il || '') : (vista === 'progetti' ? '' : giorno) });
    const nota = h('textarea', { rows: '3', placeholder: 'Istruzioni, link, testo del messaggio… (facoltativo)' }, c && c.nota ? c.nota : '');
    const scelti = c ? [c.assegnato_a, ...(c.coinvolti || [])].filter(Boolean) : (filtro === 'mie' && io() ? [io().id] : []);
    const chi = h('div', { class: 'gettoni', role: 'group', 'aria-label': 'Chi lo fa' }, ...squadra.filter((s) => s.attivo).map((s) => {
      const b = h('button', { type: 'button', class: 'gettone', 'aria-pressed': String(scelti.includes(s.id)) }, s.io ? 'Io' : s.nome.split(' ')[0]);
      b.addEventListener('click', () => { const k = scelti.indexOf(s.id); if (k >= 0) scelti.splice(k, 1); else scelti.push(s.id); b.setAttribute('aria-pressed', String(k < 0)); });
      return b; }));
    const tag = h('select', {}, h('option', { value: '' }, 'Nessuno'), ...ETICHETTE.map((t) => h('option', { value: t, selected: c && c.etichetta === t }, t)));
    const rip = h('select', {}, ...Object.entries(RIPETI).map(([k, l]) => h('option', { value: k, selected: (c ? c.ripeti : 'no') === k }, l)));
    const priv = h('input', { type: 'checkbox', checked: !!(c && c.privato) });
    const prog = h('input', { type: 'checkbox', checked: c ? c.tipo === 'progetto' : vista === 'progetti' });
    const imp = h('input', { type: 'checkbox', checked: !!(c && c.importante) });
    const salva = h('button', { class: 'btn', type: 'button' }, 'Salva');
    salva.addEventListener('click', fai(salva, async () => {
      if (!tit.value.trim()) throw new Error('Scrivi cosa c\'è da fare');
      await api.compitoSalva({ id: c ? c.id : null, titolo: tit.value.trim(), scade_il: scad.value || null, nota: nota.value.trim(), ripeti: rip.value, privato: priv.checked,
        assegnato_a: priv.checked || !responsabile ? (io() ? io().id : null) : (scelti[0] || null), coinvolti: priv.checked || !responsabile ? [] : scelti.slice(1), etichetta: tag.value || null,
        tipo: prog.checked ? 'progetto' : 'promemoria', importante: imp.checked });
      aperto = null;
    }, c ? 'Salvata.' : 'Aggiunta.'));
    return h('section', { class: 'card mz-modulo' }, h('h2', {}, c ? 'Modifica' : 'Nuova cosa da fare'), campo('Cosa c\'è da fare', tit), campo('Dettagli', nota),
      responsabile ? h('div', {}, h('p', { class: 'etichetta-campo' }, 'Per chi (tocca una o più persone; nessuna = tutta la squadra)'), chi) : null,
      h('label', { class: 'spunta-riga' }, prog, h('span', { class: 'mz-spunta-testo' }, 'È un progetto: sta nella bacheca, con stato, checklist e aggiornamenti')),
      h('label', { class: 'spunta-riga' }, imp, h('span', { class: 'mz-spunta-testo' }, '⭐ Importante')),
      campo(prog.checked ? 'Scadenza (facoltativa)' : 'Giorno (vuoto = quando puoi)', scad), campo('Si ripete', rip), campo('Argomento', tag),
      h('label', { class: 'spunta-riga' }, priv, h('span', { class: 'mz-spunta-testo' }, 'Solo per me: non lo vede nessun altro (es. impegni della Serie A)')),
      h('div', { class: 'mz-azioni' }, salva, h('button', { class: 'btn vuoto', type: 'button', onclick: () => { aperto = null; dipingi(); } }, 'Annulla')));
  };
  // Io / Gli altri (anche una persona sola) / Tutti
  const diChi = (c) => {
    if (filtro === 'tutte') return true;
    if (filtro !== 'squadra') return c.mio;
    if (!persona) return !c.mio;
    return c.assegnato_a === persona || (c.coinvolti || []).includes(persona);
  };
  const sceltaPersona = () => {
    if (filtro !== 'squadra') return null;
    const altri = squadra.filter((s) => s.attivo && !s.io).sort((a, b) => a.nome.localeCompare(b.nome, 'it'));
    if (!altri.length) return null;
    return h('div', { class: 'gettoni', role: 'group', 'aria-label': 'Quale persona' },
      ...[['', 'Tutti gli altri'], ...altri.map((x) => [x.id, x.nome.split(' ')[0]])].map(([k, l]) =>
        h('button', { type: 'button', class: 'gettone', 'aria-pressed': String(persona === k), onclick: () => { persona = k; aperto = null; tutteVisibili = false; dipingi(); } }, l)));
  };
  // le cose da fare del giorno scelto: quelle di quel giorno + (oggi) quelle in ritardo e quelle senza data
  const delGiorno = () => {
    const o = oggiIso(), out = [];
    for (const c of lista) {
      const chiOk = diChi(c);
      if (!chiOk || (tema && c.etichetta !== tema)) continue;
      if (c.tipo === 'progetto' && !c.scade_il) continue;   // i progetti senza data stanno nella bacheca
      const fattoG = giornoDi(c.fatto_il);
      if (c.scade_il === giorno) out.push({ c, fatto: !!c.fatto_il });
      else if (giorno === o && !c.fatto_il && c.scade_il && c.scade_il < o) out.push({ c, ritardo: true });
      else if (giorno === o && c.fatto_il && fattoG === o && c.scade_il && c.scade_il < o) out.push({ c, fatto: true });
      else if (giorno === o && !c.scade_il && (!c.fatto_il || fattoG === o)) out.push({ c, senzaData: true, fatto: !!c.fatto_il });
    }
    const ord = (x) => x.ritardo ? 0 : x.senzaData ? 2 : 1;
    return out.sort((a, b) => (!!a.fatto - !!b.fatto) || ord(a) - ord(b) || a.c.titolo.localeCompare(b.c.titolo, 'it'));
  };
  const voce = (x, inBacheca = false) => {
    const c = x.c, fatto = !!x.fatto;
    if (aperto === c.id) return modulo(c);
    const spunta = h('button', { class: fatto ? 'spunta-tonda fatta' : 'spunta-tonda', type: 'button', 'aria-label': fatto ? 'Segna da fare' : 'Segna fatta' }, fatto ? '✓' : '');
    spunta.addEventListener('click', fai(spunta, () => api.compitoFatto(c.id, !fatto), fatto ? 'Rimessa tra le cose da fare.' : c.ripeti !== 'no' ? 'Fatta. La prossima è già in lista.' : 'Fatta!'));
    const persone = [c.assegnato_nome, ...(c.coinvolti_nomi || [])].filter(Boolean).map((n) => n.split(' ')[0]);
    const targhe = [
      c.importante ? h('span', { class: 'targa mini stella' }, '⭐ importante') : null,
      c.tipo === 'progetto' && !inBacheca ? h('span', { class: 'targa mini vuota' }, `progetto · ${STATI_PROGETTO[c.stato] || ''}`) : null,
      inBacheca && c.scade_il ? h('span', { class: c.scade_il < oggiIso() && !fatto ? 'targa mini ritardo' : 'mz-meta' }, `entro ${giornoBreve(c.scade_il)}`) : null,
      x.ritardo ? h('span', { class: 'targa mini ritardo' }, `dal ${giornoBreve(c.scade_il)}`) : null,
      c.etichetta ? h('span', { class: 'targa mini' }, c.etichetta) : null,
      c.automatico ? h('span', { class: 'targa mini vuota' }, 'dall\'app') : null,
      c.ripeti !== 'no' ? h('span', { class: 'mz-meta' }, RIPETI[c.ripeti].toLowerCase()) : null,
      x.senzaData ? h('span', { class: 'mz-meta' }, 'quando puoi') : null,
      c.assegnato_a ? (persone.length > 1 || (persone.length && !c.mio) ? h('span', { class: 'mz-meta' }, '· ' + persone.join(', ')) : null) : h('span', { class: 'mz-meta' }, '· tutta la squadra'),
      c.privato ? h('span', { class: 'mz-meta' }, '· solo per te') : null].filter(Boolean);
    const puoi = responsabile || c.scritto_da_me, puoiTogliere = capo || c.scritto_da_me;
    const azioni = [];
    if (puoi && !fatto) {
      azioni.push(h('button', { class: 'link', type: 'button', onclick: () => { aperto = c.id; daTogliere = null; dipingi(); } }, 'Modifica'));
      if (c.ripeti === 'no') { const b = h('button', { class: 'link', type: 'button' }, 'Domani');
        b.addEventListener('click', fai(b, () => api.compitoSalva({ ...datiDi(c), scade_il: spostaG(giorno > oggiIso() ? giorno : oggiIso(), 1) }), 'Spostata a domani.')); azioni.push(b); }
    }
    if (puoiTogliere) { const b = h('button', { class: 'link mz-togli', type: 'button' }, daTogliere === c.id ? 'Tocca ancora per eliminare' : 'Elimina');
      b.addEventListener('click', () => { if (daTogliere !== c.id) { daTogliere = c.id; return dipingi(); } daTogliere = null; fai(b, () => api.compitoElimina(c.id), 'Eliminata.')(); }); azioni.push(b); }
    // checklist: ogni voce si spunta con un tocco; si possono aggiungere voci
    const voci = Array.isArray(c.checklist) ? c.checklist : [];
    const salvaVoci = async (nuove, el) => { if (el) el.disabled = true;
      try { c.checklist = await api.compitoChecklist(c.id, nuove); dipingi(); } catch (e) { errore(e); if (el) el.disabled = false; } };
    const fatteV = voci.filter((v) => v.f).length;
    const aggiungiV = h('button', { class: 'link', type: 'button' }, voci.length ? '+ voce' : '+ checklist');
    aggiungiV.addEventListener('click', () => {
      const t = h('input', { type: 'text', maxlength: 200, placeholder: 'Es. controllo iscrizioni' });
      const ok = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Aggiungi');
      const via = () => { if (!t.value.trim()) return; salvaVoci([...voci, { t: t.value.trim(), f: false }], ok); };
      ok.addEventListener('click', via); t.addEventListener('keydown', (ev) => { if (ev.key === 'Enter') { ev.preventDefault(); via(); } });
      aggiungiV.replaceWith(h('div', { class: 'row' }, t, ok)); t.focus(); });
    const listaV = voci.length ? h('div', { class: 'checklist' },
      h('div', { class: 'checklist-barra', 'aria-hidden': 'true' }, h('span', { style: `width:${Math.round(fatteV / voci.length * 100)}%` })),
      h('p', { class: 'mz-meta' }, `${fatteV} di ${voci.length} fatte`),
      ...voci.map((v, i) => { const cb = h('input', { type: 'checkbox', checked: !!v.f, 'aria-label': v.t });
        cb.addEventListener('change', () => salvaVoci(voci.map((x, j) => j === i ? { ...x, f: cb.checked } : x), cb));
        const x = puoi ? h('button', { class: 'link mz-togli', type: 'button', 'aria-label': `Togli ${v.t}` }, '×') : null;
        if (x) x.addEventListener('click', () => salvaVoci(voci.filter((_, j) => j !== i), x));
        return h('div', { class: v.f ? 'checklist-voce fatta' : 'checklist-voce' }, h('label', {}, cb, h('span', {}, v.t)), x); })) : null;
    if (!fatto) azioni.unshift(aggiungiV);
    let extraProgetto = null;
    if (c.tipo === 'progetto') {
      const ordine = Object.keys(STATI_PROGETTO), k = ordine.indexOf(c.stato);
      const sposta = (n) => { const b = h('button', { class: 'btn vuoto piccolo', type: 'button' }, n < 0 ? `◀ ${STATI_PROGETTO[ordine[k - 1]]}` : `${STATI_PROGETTO[ordine[k + 1]]} ▶`);
        b.addEventListener('click', fai(b, () => api.compitoStato(c.id, ordine[k + n]), `Spostato in "${STATI_PROGETTO[ordine[k + n]]}".`)); return b; };
      const agg = h('div', {});
      const apriAgg = async () => {
        let elenco = []; try { elenco = await api.aggiornamenti(c.id); } catch (e) { errore(e); }
        const t = h('input', { type: 'text', maxlength: 1000, placeholder: 'Es. ho chiamato lo sponsor' });
        const ok = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Aggiungi');
        const via = async () => { if (!t.value.trim()) return; ok.disabled = true; try { await api.aggiungiAggiornamento(c.id, t.value.trim()); c.aggiornamenti = Number(c.aggiornamenti || 0) + 1; await apriAgg(); } catch (e) { errore(e); ok.disabled = false; } };
        ok.addEventListener('click', via); t.addEventListener('keydown', (ev) => { if (ev.key === 'Enter') { ev.preventDefault(); via(); } });
        agg.replaceChildren(h('div', { class: 'row' }, t, ok), ...elenco.map((u) => h('div', { class: 'aggiornamento' }, h('span', { class: 'mz-meta' }, `${u.autore || ''} · ${dataOra(u.creato_il)}`), h('p', {}, u.testo))));
      };
      const vedi = h('button', { class: 'link', type: 'button' }, `Aggiornamenti${Number(c.aggiornamenti) ? ` (${c.aggiornamenti})` : ''}`);
      vedi.addEventListener('click', () => { if (aggiornamentiAperti.has(c.id)) { aggiornamentiAperti.delete(c.id); agg.replaceChildren(); } else { aggiornamentiAperti.add(c.id); apriAgg(); } });
      if (aggiornamentiAperti.has(c.id)) apriAgg();
      const stella = h('button', { class: 'link', type: 'button' }, c.importante ? 'Togli ⭐' : '⭐ Importante');
      stella.addEventListener('click', fai(stella, () => api.compitoSalva({ ...datiDi(c), importante: !c.importante }), null));
      extraProgetto = h('div', { class: 'progetto-extra' },
        inBacheca ? h('div', { class: 'row sposta-stato' }, k > 0 ? sposta(-1) : null, k < ordine.length - 1 ? sposta(1) : null) : null,
        h('div', { class: 'mz-azioni link-riga' }, vedi, puoi ? stella : null), agg);
    }
    return h('div', { class: fatto ? 'card mz fatto' : 'card mz' }, h('div', { class: 'compito-testa' }, spunta,
      h('div', {}, h('div', { class: 'mz-titolo' }, c.titolo), targhe.length ? h('div', { class: 'mz-targhe' }, ...targhe) : null, listaV,
        c.nota ? h('details', { open: String(c.nota).length < 160 }, h('summary', { class: 'mz-meta' }, 'Dettagli'), h('p', { class: 'mz-nota' }, c.nota)) : null,
        azioni.length ? h('div', { class: 'mz-azioni link-riga' }, ...azioni) : null, extraProgetto)));
  };
  // Bacheca dei progetti (al posto di Trello): colonne Idee, Da fare, In corso, Fatto
  const bacheca = () => {
    const passa = (c) => c.tipo === 'progetto' && diChi(c) && (!tema || c.etichetta === tema) && (!soloImportanti || c.importante);
    const progetti = lista.filter(passa);
    const ord = (a, b) => (!!b.importante - !!a.importante) || String(a.scade_il || '9999').localeCompare(String(b.scade_il || '9999')) || a.titolo.localeCompare(b.titolo, 'it');
    return Object.entries(STATI_PROGETTO).map(([k, nome]) => {
      const dentro = progetti.filter((c) => (c.stato || 'da_fare') === k).sort(ord);
      return piega({ titolo: `${nome.toUpperCase()} (${dentro.length})`, chiave: (window.innerWidth >= 1100 ? 'bacheca-pc-' : 'bacheca-') + k, aperta: window.innerWidth >= 1100 || (k !== 'fatto' && k !== 'idee'), classe: 'card colonna-progetti' },
        ...(dentro.length ? dentro.map((c) => voce({ c, fatto: !!c.fatto_il }, true)) : [h('p', { class: 'muted' }, k === 'fatto' ? 'Niente di fatto negli ultimi 30 giorni.' : 'Vuota.')]));
    });
  };
  const dipingi = () => {
    const o = oggiIso(), L = delGiorno(), aperte = L.filter((x) => !x.fatto).length, fatte = L.length - aperte;
    const temi = [...new Set(lista.map((c) => c.etichetta).filter(Boolean))];
    const voci = responsabile ? { mie: 'Io', squadra: 'Gli altri', tutte: 'Tutti' } : null;
    const nomeG = giorno === o ? 'Oggi' : giorno === spostaG(o, 1) ? 'Domani' : giorno === spostaG(o, -1) ? 'Ieri' : giornoLungo(giorno).split(' ')[0];
    const vai = (n) => () => { giorno = n === 0 ? o : spostaG(giorno, n); aperto = null; daTogliere = null; tutteVisibili = false; dipingi(); };
    const nProg = lista.filter((c) => c.tipo === 'progetto' && !c.fatto_il).length;
    const cambiaVista = scelta({ giorno: 'Giorno per giorno', progetti: `Progetti${nProg ? ` (${nProg})` : ''}` }, vista, (k) => {
      vista = k; compitiVista = k; try { localStorage.setItem('mba-vista-compiti', k); } catch { /* niente */ } aperto = null; dipingi(); }, 'Come vederle');
    if (vista === 'progetti') {
      zona.replaceChildren(h('div', { class: 'mansioni' },
        h('section', { class: 'card' }, h('p', { class: 'hand' }, 'COSE DA FARE'), cambiaVista,
          voci ? scelta(voci, filtro, (k) => { filtro = k; persona = ''; aperto = null; dipingi(); }, 'Di chi') : null, sceltaPersona(),
          temi.length > 1 ? h('select', { 'aria-label': 'Argomento', onchange: (e) => { tema = e.target.value; dipingi(); } }, h('option', { value: '' }, 'Tutti gli argomenti'), ...temi.map((t) => h('option', { value: t, selected: t === tema }, t))) : null,
          h('label', { class: 'spunta-riga' }, h('input', { type: 'checkbox', checked: soloImportanti, onchange: (e) => { soloImportanti = e.target.checked; dipingi(); } }), h('span', { class: 'mz-spunta-testo' }, 'Solo quelli ⭐ importanti')),
          h('p', { class: 'muted' }, 'I progetti grandi (come su Trello): li sposti da una colonna all\'altra, spunti la checklist e scrivi gli aggiornamenti. Le cose veloci restano in "Giorno per giorno".'),
          aperto === 'nuovo' ? null : h('button', { class: 'btn', type: 'button', onclick: () => { aperto = 'nuovo'; daTogliere = null; dipingi(); } }, '+ Nuovo progetto')),
        aperto === 'nuovo' ? modulo(null) : null,
        h('div', { class: 'bacheca-colonne' }, ...bacheca())));
      return;
    }
    zona.replaceChildren(h('div', { class: 'mansioni' },
      h('section', { class: 'card' }, h('p', { class: 'hand' }, 'COSE DA FARE'), cambiaVista,
        voci ? scelta(voci, filtro, (k) => { filtro = k; persona = ''; aperto = null; dipingi(); }, 'Di chi') : null, sceltaPersona(),
        temi.length > 1 ? h('select', { 'aria-label': 'Argomento', onchange: (e) => { tema = e.target.value; dipingi(); } }, h('option', { value: '' }, 'Tutti gli argomenti'), ...temi.map((t) => h('option', { value: t, selected: t === tema }, t))) : null,
        h('div', { class: 'giorni mz-giorno' }, h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Giorno prima', onclick: vai(-1) }, '‹'),
          h('div', { class: 'mz-quando' }, h('b', {}, nomeG.charAt(0).toUpperCase() + nomeG.slice(1)), h('span', { class: 'muted' }, giornoLungo(giorno)),
            giorno !== o ? h('button', { class: 'link', type: 'button', onclick: vai(0) }, 'Torna a oggi') : null),
          h('button', { class: 'btn vuoto piccolo', type: 'button', 'aria-label': 'Giorno dopo', onclick: vai(1) }, '›')),
        h('p', { class: aperte ? 'muted' : 'ok' }, aperte ? h('span', {}, h('b', {}, String(aperte)), ' da fare', fatte ? ` · ${fatte} ${fatte === 1 ? 'fatta' : 'fatte'}` : '') : (L.length ? `Tutto fatto ✓ · ${fatte} ${fatte === 1 ? 'fatta' : 'fatte'}` : 'Tutto fatto ✓')),
        aperto === 'nuovo' ? null : h('button', { class: 'btn', type: 'button', onclick: () => { aperto = 'nuovo'; daTogliere = null; dipingi(); } }, '+ Nuova cosa da fare')),
      aperto === 'nuovo' ? modulo(null) : null,
      ...(L.length ? (tutteVisibili || L.length <= 7 ? L : L.slice(0, 6)).map((x) => voce(x)) : [h('section', { class: 'card mz vuota' }, h('p', { class: 'muted' }, 'Niente da fare in questo giorno. 🏐'))]),
      !tutteVisibili && L.length > 7 ? h('button', { class: 'btn vuoto', type: 'button', onclick: () => { tutteVisibili = true; dipingi(); } }, `Mostra le altre ${L.length - 6}`) : null,
      h('p', { class: 'muted mz-nota-fondo' }, 'Quelle con un giorno, se restano da fare, compaiono anche nei giorni dopo come "in ritardo". Quelle che si ripetono tornano da sole. ' +
        (responsabile ? 'Ognuno riceve ogni mattina un\'email con le sue cose di oggi e di domani, e una subito quando gli affidi qualcosa.' : 'Ogni mattina ti arriva un\'email con le cose di oggi e di domani.'))));
  };
  zona.replaceChildren(h('p', { class: 'muted' }, 'Carico le cose da fare…'));
  try { await carica(); } catch (e) { console.error(e); zona.replaceChildren(); }
}

async function adminOggi(box) {
  const [d, mia, extra] = await Promise.all([api.oggi(), api.miaSquadra().catch(() => ({})), api.extraElenco().catch(() => [])]);
  const extraAttesa = extra.filter((e) => e.stato === 'in_attesa').length;
  if (extraAttesa) { d.voci = d.voci || []; d.voci.unshift({ tipo: 'extra', sezione: 'compensi', titolo: `${extraAttesa} ${extraAttesa === 1 ? 'extra da approvare' : 'extra da approvare'}`, testo: 'Gli allenatori hanno segnato delegato FIPAV, eventi o lezioni in più: scrivi quanto pagarli.' }); }
  const compiti = h('div', {}), assenze = h('div', {}), manca = h('div', {});
  const voci = (d.voci || []).filter((v) => v.tipo !== 'compiti_miei' && v.tipo !== 'compiti_squadra');
  const riep = h('button', { class: 'link', type: 'button' }, mia.riepilogo ? 'Non mandarmi più il riepilogo delle 7:30' : 'Mandami ogni mattina alle 7:30 questo riepilogo via email');
  riep.addEventListener('click', async () => { riep.disabled = true; try { await api.impostaRiepilogo(!mia.riepilogo); toast(mia.riepilogo ? 'Riepilogo spento.' : 'Riepilogo acceso: arriva ogni mattina alle 7:30.'); await adminOggi(box); } catch (e) { errore(e); riep.disabled = false; } });
  box.replaceChildren(manca, schedaChiusure(), schedaIngressiApp(), compiti, h('section', { class: 'card' }, h('p', { class: 'hand' }, 'OGGI TOCCA A TE'),
    h('p', { class: 'muted' }, giornoLungo(d.oggi)),
    voci.length ? h('div', { class: 'lista' }, ...voci.map((v) => {
      const dentro = [h('b', {}, `${v.urgente ? '❗ ' : ''}${v.titolo}`), v.testo ? h('p', { class: 'muted' }, v.testo) : null,
        v.sezione && v.sezione !== 'oggi' && SCHEDE_ADMIN[v.sezione] ? h('span', { class: 'link' }, `Apri ${SCHEDE_ADMIN[v.sezione][0]} ›`) : null];
      return v.sezione && v.sezione !== 'oggi' && SCHEDE_ADMIN[v.sezione] ? h('button', { type: 'button', class: v.urgente ? 'riga nuova cliccabile' : 'riga cliccabile', onclick: () => vaiASezione(v.sezione) }, ...dentro) : h('div', { class: v.urgente ? 'riga nuova' : 'riga' }, ...dentro);
    })) : h('p', {}, 'Niente che aspetti te. Il resto lo sta facendo l\'app. 🏐'),
    riep), assenze);
  await Promise.all([schedaCompiti(compiti, { responsabile: true }), schedaAssenze(assenze, { responsabile: true }),
    schedaPresenzeMancanti(manca, (giorno) => { lezioniGiornoDaAprire = giorno; adminVista = 'giorno'; vaiASezione('lezioni'); })]);
}

async function schedaAssenze(zona, { responsabile = false } = {}) {
  let elenco = [];
  try { elenco = await api.assenze(); } catch (e) { console.error(e); zona.replaceChildren(); return; }
  const oggi = oggiIso();
  const dal = h('input', { type: 'date', value: oggi, min: oggi }), al = h('input', { type: 'date', value: oggi, min: oggi });
  const motivo = h('input', { type: 'text', placeholder: 'Es. trasferta Serie A (facoltativo)', maxlength: '80' });
  dal.addEventListener('change', () => { al.min = dal.value; if (al.value < dal.value) al.value = dal.value; });
  const segna = h('button', { class: 'btn vuoto piccolo', type: 'button' }, 'Cerca chi mi sostituisce');
  segna.addEventListener('click', async () => { segna.disabled = true;
    try { const r = await api.segnaAssenza(dal.value, al.value, motivo.value.trim()); toast(r.lezioni ? `Fatto: ${r.lezioni} ${r.lezioni === 1 ? 'lezione' : 'lezioni'} da coprire, i colleghi hanno ricevuto la richiesta.` : 'Segnato. In quei giorni non hai lezioni da coprire.'); await schedaAssenze(zona, { responsabile }); }
    catch (e) { errore(e); segna.disabled = false; } });
  const righe = elenco.map((a) => { const b = h('button', { class: 'link', type: 'button' }, 'Annulla l\'assenza');
    b.addEventListener('click', async () => { if (!confirm('Annullare l\'assenza? Le richieste di sostituzione ancora aperte vengono ritirate.')) return; b.disabled = true; try { await api.annullaAssenza(a.id); toast('Assenza annullata.'); await schedaAssenze(zona, { responsabile }); } catch (e) { errore(e); b.disabled = false; } });
    return h('div', { class: 'riga' }, h('b', { class: 'capo' }, `${a.mia ? 'Tu' : a.coach} · dal ${giornoBreve(a.dal)} al ${giornoBreve(a.al)}`), a.motivo ? h('p', { class: 'muted' }, a.motivo) : null,
      h('p', { class: Number(a.da_coprire) ? 'allerta' : 'ok' }, Number(a.da_coprire) ? `${a.da_coprire} ${Number(a.da_coprire) === 1 ? 'lezione ancora da coprire' : 'lezioni ancora da coprire'}${Number(a.coperte) ? ` · ${a.coperte} coperte` : ''}` : Number(a.coperte) ? `Tutte coperte (${a.coperte})` : 'Nessuna lezione da coprire'),
      a.mia || responsabile ? b : null); });
  const scoperte = elenco.filter((a) => Number(a.da_coprire)).length;
  zona.replaceChildren(piega({ titolo: responsabile ? 'ASSENZE DEGLI ALLENATORI' : 'SARÒ ASSENTE', chiave: 'assenze-' + (responsabile ? 'r' : 'c'), aperta: false,
      nota: scoperte ? `${scoperte} da coprire` : elenco.length ? `${elenco.length} in programma` : null },
    h('p', { class: 'muted' }, 'Segna i giorni in cui non ci sei: l\'app chiede a tutti i colleghi chi tiene ogni tua lezione, con una sola email. Tu ricevi la conferma quando qualcuno accetta.'),
    righe.length ? h('div', { class: 'lista' }, ...righe) : null,
    h('div', { class: 'date-tornei' }, campo('Dal', dal), campo('Al', al)), campo('Motivo', motivo), segna));
}

async function adminSquadra(box) {
  const [persone, mia, domande] = await Promise.all([api.squadra(), api.miaSquadra().catch(() => ({})), api.faq().catch(() => [])]);
  let aperto = null;
  const ricarica = () => adminSquadra(box);
  const modulo = (p) => {
    const nome = h('input', { type: 'text', value: p ? p.nome : '' }), email = h('input', { type: 'email', value: p && p.email ? p.email : '', autocomplete: 'off' });
    const cosa = h('input', { type: 'text', value: p && p.cosa_fa ? p.cosa_fa : '', placeholder: 'Es. social, tornei ed eventi, segreteria' });
    const salva = h('button', { class: 'btn piccolo', type: 'button' }, p ? 'Salva' : 'Aggiungi');
    salva.addEventListener('click', async () => { salva.disabled = true; try { await api.collaboratoreSalva({ id: p ? p.id : null, nome: nome.value, email: email.value, cosa_fa: cosa.value, attivo: true }); toast('Salvato.'); await ricarica(); } catch (e) { errore(e); salva.disabled = false; } });
    const togli = p && !p.allenatore ? h('button', { class: 'link', type: 'button', onclick: async () => { if (!confirm(`Togliere ${p.nome} dalla squadra? Le sue cose da fare restano senza assegnatario.`)) return; try { await api.collaboratoreSalva({ ...p, attivo: false }); toast('Tolto dalla squadra.'); await ricarica(); } catch (e) { errore(e); } } }, 'Togli dalla squadra') : null;
    return h('div', { class: 'riga' }, campo('Nome', nome), campo('Email (per i promemoria)', email), campo('Cosa fa', cosa), h('div', { class: 'azione' }, salva, h('button', { class: 'link', type: 'button', onclick: () => { aperto = null; dipingi(); } }, 'Annulla'), togli));
  };
  const lista = h('div', { class: 'lista' });
  const dipingi = () => lista.replaceChildren(...persone.filter((p) => p.attivo).map((p) => {
    if (aperto === p.id) return modulo(p);
    const segr = !mia.segreteria && !p.allenatore && p.email ? h('button', { class: 'link', type: 'button', onclick: async () => {
      if (!confirm(p.segreteria ? `Togliere a ${p.nome} l'accesso da segreteria?` : `Dare a ${p.nome} l'accesso da segreteria? Vedrà iscritti, pagamenti, lezioni e avvisi come te, ma non i compensi.`)) return;
      try { await api.impostaSegreteria(p.email, !p.segreteria); toast(p.segreteria ? 'Accesso tolto.' : 'Fatto: alla prossima apertura dell\'app vede l\'area responsabile.'); await ricarica(); } catch (e) { errore(e); } } }, p.segreteria ? 'Togli segreteria' : 'Fai segreteria') : null;
    const permessi = !mia.segreteria && !p.io && !p.segreteria ? h('div', {}, h('p', { class: 'etichetta-campo' }, 'Cosa può fare in più'),
      h('div', { class: 'gettoni', role: 'group', 'aria-label': `Cosa può fare ${p.nome}` }, ...Object.entries(PERMESSI).map(([k, testo]) => {
        const ha = (p.permessi || []).includes(k);
        const b = h('button', { type: 'button', class: 'gettone', 'aria-pressed': String(ha) }, testo);
        b.addEventListener('click', async () => { b.disabled = true;
          const nuovi = ha ? (p.permessi || []).filter((x) => x !== k) : [...(p.permessi || []), k];
          if (!ha && k === 'email_scadenze' && !p.email) { toast('Prima aggiungi la sua email (Modifica).'); b.disabled = false; return; }
          try { await api.collaboratorePermessi(p.id, nuovi); p.permessi = nuovi; toast(ha ? 'Tolto.' : 'Fatto.'); dipingi(); } catch (e) { errore(e); b.disabled = false; } });
        return b; }))) : null;
    return h('div', { class: 'riga' }, h('div', { class: 'row' }, h('b', {}, p.nome), h('span', { class: 'targa mini' }, p.segreteria ? 'Segreteria' : p.cosa_fa || 'Squadra')),
      h('p', { class: p.email ? 'muted' : 'allerta' }, p.email ? `${p.email}${p.in_app ? ' · usa l\'app' : ' · non ha ancora aperto l\'app'}` : 'Manca l\'email: non riceve i promemoria'),
      permessi, h('div', { class: 'azione' }, h('button', { class: 'link', type: 'button', onclick: () => { aperto = p.id; dipingi(); } }, 'Modifica'), segr));
  }), aperto === 'nuovo' ? modulo(null) : h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { aperto = 'nuovo'; dipingi(); } }, '+ Aggiungi una persona'));
  dipingi();
  // domande frequenti
  let righeFaq = domande.map((x) => ({ ...x }));
  const zonaFaq = h('div', { class: 'lista' });
  const dipingiFaq = () => zonaFaq.replaceChildren(...righeFaq.map((x, i) => h('div', { class: 'riga' },
    campo(`Domanda ${i + 1}`, h('input', { type: 'text', value: x.d, oninput: (e) => { x.d = e.target.value; } })),
    campo('Risposta', h('textarea', { rows: '3', oninput: (e) => { x.r = e.target.value; } }, x.r)),
    h('button', { class: 'link', type: 'button', onclick: () => { righeFaq.splice(i, 1); dipingiFaq(); } }, 'Togli questa domanda'))),
    h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: () => { righeFaq.push({ d: '', r: '' }); dipingiFaq(); } }, '+ Aggiungi una domanda'));
  dipingiFaq();
  const salvaFaq = h('button', { class: 'btn piccolo', type: 'button' }, 'Salva le domande');
  salvaFaq.addEventListener('click', async () => { salvaFaq.disabled = true; try { await api.impostaFaq(righeFaq.map((x) => ({ d: x.d.trim(), r: x.r.trim() }))); toast('Domande salvate.'); } catch (e) { errore(e); } salvaFaq.disabled = false; });
  const link = `${location.origin}${location.pathname}#faq`;
  const copia = h('button', { class: 'btn vuoto piccolo', type: 'button', onclick: async () => { try { await navigator.clipboard.writeText(link); toast('Link copiato: incollalo su WhatsApp.'); } catch (e) { toast(link); } } }, 'Copia il link da mandare');
  box.replaceChildren(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LA SQUADRA'),
      h('p', { class: 'muted' }, 'Le persone a cui puoi affidare le cose da fare. Gli allenatori ci sono già. Con l\'email ricevono i promemoria anche se non usano l\'app.'),
      h('p', { class: 'muted' }, 'Sotto ogni persona scegli cosa può fare in più. "Tutte le cose da fare": le vede tutte (non quelle "solo per me"), le affida a chi vuole, le modifica e le spunta, come un project manager. "Email delle scadenze": ogni mattina le scadenze di tutti. "Segreteria": vede e fa tutto come te, tranne i compensi.'), lista),
    h('section', { class: 'card' }, h('p', { class: 'hand' }, 'DOMANDE FREQUENTI'),
      h('p', { class: 'muted' }, 'Una pagina con le risposte alle domande di tutti i giorni. Si apre senza entrare nell\'app: quando qualcuno chiede orari, recuperi o prove, mandi il link.'),
      copia, zonaFaq, salvaFaq));
}

async function vistaCollaboratore(haScheda) {
  const zona = h('div', {});
  mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, 'Le tue cose da fare'), h('p', { class: 'sub' }, 'Mutina Beach Academy')), avviso(), zona,
    haScheda ? h('button', { class: 'link', type: 'button', onclick: () => vistaCasa(true) }, 'Vai alla mia area iscritto') : null);
  document.body.classList.add('area-largo');
  await schedaCompiti(zona, { inCima: true });
}

function vistaFaq() {
  const corpo = h('div', { class: 'lista' }, h('p', { class: 'muted' }, 'Carico…'));
  mostra(h('div', { class: 'hero' }, marchio(), h('h1', {}, 'Domande frequenti'), h('p', { class: 'sub' }, 'Mutina Beach Academy')),
    h('section', { class: 'card' }, corpo),
    h('button', { class: 'btn vuoto', type: 'button', onclick: () => { history.replaceState(null, '', location.pathname); (async () => { (await api.sessione()) ? await vistaCasa() : vistaAccesso(); })().catch(errore); } }, 'Entra nell\'app'));
  api.faq().then((d) => corpo.replaceChildren(...(d.length ? d.map((x) => h('details', { class: 'faq' }, h('summary', {}, x.d), h('p', {}, x.r))) : [h('p', { class: 'muted' }, 'Nessuna domanda per ora.')])))
    .catch((e) => { console.error(e); corpo.replaceChildren(h('p', { class: 'muted' }, 'Pagina non disponibile in questo momento.')); });
}

async function schedaStoricoAppalestre(zona) {
  let d; try { d = await api.storicoAppalestre(); } catch (e) { console.error(e); return; }
  if (!d.length) return;
  const mesi = [...new Set(d.map((x) => x.mese.slice(0, 7)))].sort();
  const coach = [...new Set(d.map((x) => x.coach))];
  const nomeMese = (m) => new Date(m + '-15').toLocaleDateString('it-IT', { month: 'short' });
  const righe = coach.map((c) => { const suoi = d.filter((x) => x.coach === c); const tot = suoi.reduce((t, x) => t + x.lezioni, 0); const stima = suoi.every((x) => x.stima != null) ? suoi.reduce((t, x) => t + Number(x.stima), 0) : null;
    return h('tr', {}, h('td', {}, c), ...mesi.map((m) => h('td', {}, String((suoi.find((x) => x.mese.startsWith(m)) || {}).lezioni || ''))), h('td', {}, h('b', {}, String(tot))), h('td', {}, stima != null ? euro(stima) : '–')); });
  zona.append(h('section', { class: 'card' }, h('p', { class: 'hand' }, 'LEZIONI DA APPPALESTRE (STIMA)'),
    h('p', { class: 'muted' }, 'Lezioni tenute da giugno al 6 dicembre secondo APPpalestre, con l\'allenatore segnato lì. La stima usa il compenso a lezione impostato qui sopra: dove manca, resta vuota. Non tiene conto di sostituzioni non registrate in APPpalestre.'),
    h('div', { class: 'tabella-scorre' }, h('table', { class: 'tabella' }, h('thead', {}, h('tr', {}, h('th', {}, 'Allenatore'), ...mesi.map((m) => h('th', {}, nomeMese(m))), h('th', {}, 'Tot.'), h('th', {}, 'Stima'))), h('tbody', {}, ...righe)))));
}

(async () => {
  if (location.hash === '#faq') { vistaFaq(); return; }
  try { (await api.sessione()) ? await vistaCasa() : vistaAccesso(); }
  catch (e) { errore(e); vistaAccesso(); }
})();
})();

