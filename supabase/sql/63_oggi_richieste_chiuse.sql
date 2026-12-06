-- App MBA - 63. "Oggi tocca a te": le richieste chiuse non contano più.
-- Prima, se chiudevi una richiesta ("Chiudi la richiesta"), restava lo stesso tra le "prove da fissare"
-- (e tra le prove da valutare / "ne parliamo"), sia nella scheda Oggi sia nell'email del mattino.
-- Ora queste tre voci contano solo le richieste ancora aperte. Si può rieseguire senza danni.

create or replace function oggi_dati(per_utente uuid) returns jsonb
language plpgsql stable security definer set search_path = public, auth as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; voci jsonb := '[]'::jsonb; n int; x numeric; elenco text;
  me uuid; em text := (select lower(email) from auth.users where id = per_utente);
  segr boolean := coalesce((select segreteria from utenti where id = per_utente), false);
  aggiungi_voce text;
begin
  select k.id into me from collaboratori k where k.attivo and ((k.coach_id is not null and k.coach_id = (select id from coach where utente_id = per_utente)) or lower(k.email) = em) limit 1;

  -- compiti miei: scaduti o in scadenza oggi
  select count(*), string_agg(c.titolo || case when c.scade_il < oggi then ' (dal ' || to_char(c.scade_il, 'DD/MM') || ')' else '' end, ' · ' order by c.scade_il) into n, elenco
  from compiti c where c.fatto_il is null and c.scade_il <= oggi and (c.assegnato_a = me or me = any(c.coinvolti) or (c.assegnato_a is null and c.creato_da = per_utente)) and (not c.privato or c.creato_da = per_utente);
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'compiti_miei', 'titolo', case when n = 1 then '1 cosa da fare oggi' else n || ' cose da fare oggi' end, 'testo', elenco, 'quanti', n, 'sezione', 'oggi', 'urgente', true); end if;
  -- compiti della squadra in ritardo
  select count(*), string_agg(coalesce(k.nome, 'squadra') || ': ' || c.titolo, ' · ' order by c.scade_il) into n, elenco
  from compiti c left join collaboratori k on k.id = c.assegnato_a where c.fatto_il is null and c.scade_il < oggi and not c.privato and c.assegnato_a is distinct from me and not (me = any(c.coinvolti)) and c.assegnato_a is not null;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'compiti_squadra', 'titolo', case when n = 1 then '1 compito della squadra in ritardo' else n || ' compiti della squadra in ritardo' end, 'testo', elenco, 'quanti', n, 'sezione', 'oggi', 'urgente', false); end if;

  -- prove da valutare, proposte "ne parliamo", richieste di prova da fissare
  select count(*) into n from proposte p where p.chiusa_il is null and stato_proposta_ora(p) = 'in_valutazione';
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'prove', 'titolo', case when n = 1 then '1 prova da valutare' else n || ' prove da valutare' end, 'testo', 'Livello, gruppo e proposta da mandare.', 'quanti', n, 'sezione', 'nuovi', 'urgente', true); end if;
  select count(*) into n from proposte p where p.chiusa_il is null and p.stato = 'ne_parliamo';
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'ne_parliamo', 'titolo', case when n = 1 then '1 persona vuole parlarne' else n || ' persone vogliono parlarne' end, 'testo', 'Hanno toccato "Ne parliamo" sulla proposta: aspettano una chiamata o un messaggio.', 'quanti', n, 'sezione', 'nuovi', 'urgente', true); end if;
  select count(*) into n from proposte p where p.chiusa_il is null and p.stato = 'prova_richiesta';
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'prove_richieste', 'titolo', case when n = 1 then '1 prova da fissare' else n || ' prove da fissare' end, 'testo', 'Hanno chiesto la lezione di prova.', 'quanti', n, 'sezione', 'nuovi', 'urgente', true); end if;

  -- tessere FIPAV e certificati da controllare
  select count(*) into n from richieste_fipav where stato = 'in_attesa';
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'fipav', 'titolo', case when n = 1 then '1 richiesta FIPAV' else n || ' richieste FIPAV' end, 'testo', 'Pagamento o ricevuta da controllare.', 'quanti', n, 'sezione', 'fipav', 'urgente', false); end if;
  select count(*) into n from certificati c where c.file_path is not null and c.verificato_il is null and c.rifiutato_il is null;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'certificati_da_vedere', 'titolo', case when n = 1 then '1 certificato da controllare' else n || ' certificati da controllare' end, 'testo', 'Caricati dagli iscritti: leggi la scadenza e conferma.', 'quanti', n, 'sezione', 'iscritti', 'urgente', false); end if;

  -- sostituzioni ancora senza nessuno nei prossimi 3 giorni
  select count(*), string_agg(nome_gruppo(l.gruppo_id) || ' ' || to_char(l.giorno, 'DD/MM'), ' · ') into n, elenco
  from sostituzioni s join lezioni l on l.id = s.lezione_id where s.stato = 'richiesta' and l.giorno between oggi and oggi + 3;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'sostituzioni', 'titolo', case when n = 1 then '1 lezione senza allenatore' else n || ' lezioni senza allenatore' end, 'testo', elenco, 'quanti', n, 'sezione', 'avvisi', 'urgente', true); end if;

  -- presenze non segnate negli ultimi 3 giorni
  select count(*), string_agg(case when q.rn <= 5 then q.nome end, ' · ') || case when count(*) > 5 then ' e altre ' || (count(*) - 5) else '' end into n, elenco
  from (select nome_gruppo(g.id) || ' ' || to_char(d.giorno, 'DD/MM') as nome, row_number() over (order by d.giorno desc, g.inizia) as rn
  from gruppi g cross join lateral (select generate_series(oggi - 3, oggi - 1, interval '1 day')::date as giorno) d
  where g.attivo and extract(isodow from d.giorno)::int = g.giorno
    and exists (select 1 from blocchi b where d.giorno between b.inizia_il and b.finisce_il) and not exists (select 1 from chiusure z where z.giorno = d.giorno)
    and exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = g.id and not gi.bozza)
    and not exists (select 1 from lezioni l where l.gruppo_id = g.id and l.giorno = d.giorno and (l.stato in ('svolta', 'annullata')
                    or exists (select 1 from presenze p where p.lezione_id = l.id and p.stato in ('presente', 'assente'))))) q;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'presenze', 'titolo', case when n = 1 then '1 lezione senza presenze' else n || ' lezioni senza presenze' end, 'testo', elenco, 'quanti', n, 'sezione', 'lezioni', 'urgente', false); end if;

  -- soldi: rate scadute da piu' di 15 giorni (non per la segreteria? si': gestisce i pagamenti)
  select count(*), coalesce(sum(r.importo), 0) into n, x from rate r join abbonamenti a on a.id = r.abbonamento_id
  where r.stato <> 'pagata' and r.scade_il < oggi - 15 and r.scade_il >= oggi - 120;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'rate', 'titolo', case when n = 1 then '1 rata scaduta da più di 15 giorni' else n || ' rate scadute da più di 15 giorni' end, 'testo', replace(to_char(x, 'FM999990.00'), '.', ',') || ' euro da incassare. Le email di sollecito partono da sole.', 'quanti', n, 'sezione', 'pagamenti', 'urgente', false); end if;

  -- rinnovi che finiscono entro 14 giorni
  select count(*) into n from rinnovi v join abbonamenti a on a.id = v.abbonamento_attuale where not v.gia_rinnovato and a.al between oggi and oggi + 14;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'rinnovi', 'titolo', case when n = 1 then '1 abbonamento finisce entro 2 settimane' else n || ' abbonamenti finiscono entro 2 settimane' end, 'testo', 'Non ancora rinnovati.', 'quanti', n, 'sezione', 'rinnovi', 'urgente', false); end if;

  -- certificati scaduti di chi si allena
  select count(*) into n from iscritti i
  where exists (select 1 from abbonamenti a where a.iscritto_id = i.id and oggi between a.dal and a.al and not a.sospeso)
    and coalesce((select max(c.scade_il) from certificati c where c.iscritto_id = i.id), oggi - 1) < oggi;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'certificati_scaduti', 'titolo', case when n = 1 then '1 iscritto con certificato scaduto o mancante' else n || ' iscritti con certificato scaduto o mancante' end, 'testo', 'L''app li avvisa da sola; in campo vanno ricordati.', 'quanti', n, 'sezione', 'iscritti', 'urgente', false); end if;

  -- gruppi pieni e quasi vuoti
  select count(*) filter (where q.n >= g.posti), count(*) filter (where q.n <= 3), string_agg(case when q.n <= 3 then nome_gruppo(g.id, true) end, ' · ')
  into n, x, elenco from gruppi g cross join lateral (select count(*)::int as n from gruppi_iscritti gi where gi.gruppo_id = g.id and not gi.bozza) q where g.attivo;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'gruppi_pieni', 'titolo', case when n = 1 then '1 gruppo pieno' else n || ' gruppi pieni' end, 'testo', 'Chi chiede di entrare va messo in un altro gruppo o in lista.', 'quanti', n, 'sezione', 'gruppi', 'urgente', false); end if;
  if x > 0 then voci := voci || jsonb_build_object('tipo', 'gruppi_vuoti', 'titolo', case when x = 1 then '1 gruppo con 3 persone o meno' else x::int || ' gruppi con 3 persone o meno' end, 'testo', elenco, 'quanti', x::int, 'sezione', 'gruppi', 'urgente', false); end if;

  -- avvisi non letti
  select count(*) into n from notifiche where per_ruolo = 'admin' and letta_il is null;
  if n > 0 then voci := voci || jsonb_build_object('tipo', 'avvisi', 'titolo', case when n = 1 then '1 avviso da leggere' else n || ' avvisi da leggere' end, 'testo', null, 'quanti', n, 'sezione', 'avvisi', 'urgente', false); end if;

  return jsonb_build_object('oggi', oggi, 'voci', (select coalesce(jsonb_agg(v order by (v->>'urgente')::boolean desc), '[]'::jsonb) from jsonb_array_elements(voci) v));
end $$;
revoke execute on function oggi_dati(uuid) from public, anon, authenticated;
