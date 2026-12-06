-- 41: le sigle dei gruppi (G32, U01...) spariscono anche da email, avvisi e notifiche.
-- Al loro posto: "corso Standard Skill delle 18:30" (con il giorno dove serve). Dopo il 40. Si puo' rilanciare.
-- In fondo: la cartella per i PDF ufficiali delle tessere ASI, che ogni iscritto scarica dall'app.

create or replace function nome_gruppo(gruppo uuid, con_giorno boolean default false) returns text
language sql stable security definer set search_path = public as $$
  select 'corso ' || case g.formula::text when 'standard' then 'Standard' when 'under' then 'Under' when 'my6' then 'My6' when 'super8' then 'Super8' else g.formula::text end
      || ' ' || case g.livello::text when 'easy_beach' then 'Easy Beach' when 'first' then 'First' when 'skill' then 'Skill' when 'game' then 'Game'
                                   when 'competition' then 'Competition' when 'competition_plus' then 'Competition+' else coalesce(g.livello::text, '') end
      || case when con_giorno then ' del ' || (array['lunedì','martedì','mercoledì','giovedì','venerdì','sabato','domenica'])[g.giorno] else '' end
      || ' delle ' || to_char(g.inizia, 'HH24:MI')
      || case when g.sede_id <> 'modena' then ' (' || initcap(g.sede_id) || ')' else '' end
  from gruppi g where g.id = gruppo
$$;
grant execute on function nome_gruppo(uuid, boolean) to authenticated;

-- annulla_lezione (da 11_annulli_sostituzioni_compensi.sql)
create or replace function annulla_lezione(gruppo uuid, giorno_lezione date, motivo text) returns void
language plpgsql security definer set search_path = public as $$
declare g gruppi%rowtype; lez uuid; blocco text; oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if not coalesce(puo_gestire_lezione(gruppo, giorno_lezione), false) then raise exception 'Puoi annullare solo le lezioni dei tuoi gruppi'; end if;
  if nullif(trim(motivo), '') is null then raise exception 'Scrivi il motivo'; end if;
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' gia'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if ruolo_corrente() = 'coach' and giorno_lezione < oggi - 7 then raise exception 'Sono passati piu'' di 7 giorni: chiedi al responsabile'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'svolta') then raise exception 'Le presenze di questa lezione sono gia'' state salvate'; end if;
  update lezioni set stato = 'annullata', motivo_annullamento = trim(motivo) where id = lez;
  delete from presenze where lezione_id = lez and recupero;                       -- chi recuperava qui riprende il recupero
  insert into presenze (lezione_id, iscritto_id, stato)
  select lez, gi.iscritto_id, 'annullato_da_scuola'::stato_presenza from gruppi_iscritti gi where gi.gruppo_id = gruppo and not gi.bozza
  on conflict (lezione_id, iscritto_id) do nothing;                                -- chi aveva gia' avvisato tiene il suo
  update sostituzioni set stato = 'annullata' where lezione_id = lez and stato in ('richiesta', 'accettata');
  if ruolo_corrente() = 'coach' then
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Lezione annullata',
      format('%s ha annullato il %s di %s: %s', (select nome from coach where id = mio_coach_id()), nome_gruppo(g.id), to_char(giorno_lezione, 'DD/MM'), trim(motivo)));
  end if;
end $$;

-- accetta_sostituzione (da 11_annulli_sostituzioni_compensi.sql)
create or replace function accetta_sostituzione(richiesta uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := mio_coach_id(); s sostituzioni%rowtype; l lezioni%rowtype; g gruppi%rowtype;
begin
  if me is null then raise exception 'Solo un allenatore puo'' accettare una sostituzione'; end if;
  select * into s from sostituzioni where id = richiesta for update;
  if s.id is null or s.stato <> 'richiesta' then raise exception 'Questa richiesta non e'' piu'' aperta'; end if;
  if s.chiesta_da = me then raise exception 'Non puoi sostituire te stesso'; end if;
  select * into l from lezioni where id = s.lezione_id; select * into g from gruppi where id = l.gruppo_id;
  if inizio_lezione(l.giorno, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  if exists (select 1 from gruppi g2 where g2.coach_id = me and g2.attivo and g2.giorno = g.giorno and g2.id <> g.id and g2.inizia < g.finisce and g.inizia < g2.finisce
             and not exists (select 1 from lezioni l2 where l2.gruppo_id = g2.id and l2.giorno = l.giorno and (l2.stato = 'annullata' or l2.coach_effettivo_id is distinct from null))) then
    raise exception 'A quell''ora hai gia'' un tuo gruppo';
  end if;
  update sostituzioni set stato = 'accettata', accettata_da = me where id = richiesta;
  update lezioni set coach_effettivo_id = me where id = l.id;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Sostituzione accettata',
    format('%s sostituisce %s nel %s di %s alle %s', (select nome from coach where id = me), (select nome from coach where id = s.chiesta_da),
           nome_gruppo(g.id), to_char(l.giorno, 'DD/MM'), to_char(g.inizia, 'HH24:MI')));
end $$;

-- ritira_sostituzione (da 11_annulli_sostituzioni_compensi.sql)
create or replace function ritira_sostituzione(richiesta uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := mio_coach_id(); s sostituzioni%rowtype; l lezioni%rowtype; g gruppi%rowtype;
begin
  select * into s from sostituzioni where id = richiesta for update;
  if s.id is null or s.stato not in ('richiesta', 'accettata') then raise exception 'Richiesta non trovata'; end if;
  if ruolo_corrente() is distinct from 'admin' and s.chiesta_da is distinct from me then raise exception 'Puoi ritirare solo le tue richieste'; end if;
  select * into l from lezioni where id = s.lezione_id; select * into g from gruppi where id = l.gruppo_id;
  if inizio_lezione(l.giorno, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  update sostituzioni set stato = 'annullata' where id = richiesta;
  update lezioni set coach_effettivo_id = null where id = l.id;
  if s.stato = 'accettata' then
    insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Sostituzione ritirata',
      format('%s tiene di nuovo il %s di %s', (select nome from coach where id = s.chiesta_da), nome_gruppo(g.id), to_char(l.giorno, 'DD/MM')));
  end if;
end $$;

-- calcola_proposta (da 29_risposte_davis.sql)
create or replace function calcola_proposta(gruppi_scelti uuid[], prodotto text, dal_giorno date default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; pr prodotti%rowtype; g1 gruppi%rowtype; n int := coalesce(array_length(gruppi_scelti, 1), 0);
        inizio date := dal_giorno; fine date; b blocchi%rowtype; rimaste int; da_listino numeric; conto numeric; avvisi text[] := '{}'; minimo int; soglia numeric; x record; blocco_vendita text;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile prepara le proposte'; end if;
  select * into pr from prodotti where id = prodotto and tipo = 'abbonamento' and in_vendita;
  if pr.id is null then raise exception 'Scegli un corso in vendita'; end if;
  if n = 0 or gruppi_scelti[1] is null then raise exception 'Scegli il gruppo'; end if;
  if n <> pr.frequenza then raise exception 'Per questo corso servono % gruppi', pr.frequenza; end if;
  if n = 2 and gruppi_scelti[1] = gruppi_scelti[2] then raise exception 'Scegli due gruppi diversi'; end if;
  if exists (select 1 from unnest(gruppi_scelti) q where not exists (select 1 from gruppi g where g.id = q and g.attivo)) then raise exception 'Gruppo non trovato'; end if;
  select * into g1 from gruppi where id = gruppi_scelti[1];
  select l.prezzo into da_listino from listino l where l.prodotto_id = prodotto and l.sede_id = g1.sede_id;
  if da_listino is null then raise exception 'Questo corso non e'' in listino per quella sede'; end if;
  if inizio is null then
    select min(d::date) into inizio from generate_series(oggi + 1, oggi + 200, interval '1 day') d
      join gruppi g on g.id = any (gruppi_scelti) and extract(isodow from d)::int = g.giorno
    where not exists (select 1 from chiusure c where c.giorno = d::date) and exists (select 1 from blocchi k where d::date between k.inizia_il and k.finisce_il);
  end if;
  if inizio is null then raise exception 'Non ci sono lezioni in calendario'; end if;
  select * into b from blocchi where finisce_il >= inizio order by inizia_il limit 1;
  if b.id is null then raise exception 'Dopo quella data non ci sono corsi in calendario'; end if;
  fine := case when pr.durata = 'stagione' then (select max(finisce_il) from blocchi) else b.finisce_il end;
  select count(*) into rimaste from generate_series(inizio, fine, interval '1 day') d
    join gruppi g on g.id = any (gruppi_scelti) and extract(isodow from d)::int = g.giorno
  where not exists (select 1 from chiusure c where c.giorno = d::date) and exists (select 1 from blocchi k where d::date between k.inizia_il and k.finisce_il);
  rimaste := least(rimaste, pr.lezioni);
  conto := round(da_listino * rimaste / pr.lezioni);
  select valore into minimo from impostazioni where chiave = 'min_lezioni_quadrimestre';
  select valore into soglia from impostazioni where chiave = 'soglia_solo_unica';
  if pr.durata = 'stagione' and oggi > ultimo_giorno_stagionale(oggi) then
    blocco_vendita := format('Lo stagionale si vende solo fino al %s: dopo, solo quadrimestrali e altri pacchetti.', to_char(ultimo_giorno_stagionale(oggi), 'DD/MM/YYYY'));
  elsif pr.durata = 'quadrimestre' and rimaste < coalesce(minimo, 4) then
    blocco_vendita := format('Restano solo %s lezioni: un quadrimestrale con meno di %s lezioni non si vende. Fallo partire dal prossimo quadrimestre.', rimaste, coalesce(minimo, 4));
  end if;
  if blocco_vendita is not null then avvisi := avvisi || blocco_vendita; end if;
  for x in select nome_gruppo(g.id) as codice, g.formula, g.sede_id, posti_formula(g.formula, g.posti) as posti, occupati(g.id, inizio) as dentro from gruppi g where g.id = any (gruppi_scelti) loop
    if x.formula <> pr.formula and not (pr.formula = 'under' and x.formula = 'standard') then avvisi := avvisi || format('Il %s e'' un gruppo %s, ma il corso scelto e'' %s.', x.codice, x.formula, pr.formula); end if;
    if x.dentro >= x.posti then avvisi := avvisi || format('Il %s e'' gia'' pieno (%s su %s).', x.codice, x.dentro, x.posti); end if;
    if x.sede_id <> g1.sede_id then avvisi := avvisi || 'I due gruppi sono in sedi diverse: il prezzo e'' quello della sede del primo.'; end if;
  end loop;
  return jsonb_build_object('dal', inizio, 'al', fine, 'sede_id', g1.sede_id, 'lezioni_rimaste', rimaste, 'lezioni_totali', pr.lezioni, 'listino', da_listino, 'prezzo', conto,
    'tessera', (select l.prezzo from listino l where l.prodotto_id = 'tessera' and l.sede_id = g1.sede_id), 'solo_unica', conto < coalesce(soglia, 200),
    'non_vendibile', blocco_vendita, 'avvisi', to_jsonb(avvisi));
end $$;

-- salva_gruppo (da 19_gruppi_chiusure_profilo.sql)
create or replace function salva_gruppo(gruppo uuid, codice_nuovo text, sede text, campo_nome text, giorno_nuovo int, inizia_nuova time, finisce_nuova time,
  formula_nuova formula, livello_nuovo livello, posti_nuovi int, allenatore uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare prima gruppi%rowtype; campo uuid; chi uuid := gruppo; sigla text := upper(nullif(trim(codice_nuovo), '')); avvisi text[] := '{}'; tolte text[] := '{}'; x record; dentro int;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile modifica i gruppi'; end if;
  if sigla is null then sigla := 'G' || upper(substr(md5(random()::text), 1, 6)); end if;   -- sigla interna, non si vede
  if not exists (select 1 from sedi where id = sede) then raise exception 'Scegli la sede'; end if;
  if giorno_nuovo is null or giorno_nuovo not between 1 and 7 then raise exception 'Scegli il giorno'; end if;
  if inizia_nuova is null or finisce_nuova is null or finisce_nuova <= inizia_nuova then raise exception 'L''orario di fine deve essere dopo quello di inizio'; end if;
  if formula_nuova is null or livello_nuovo is null then raise exception 'Scegli formula e livello'; end if;
  if posti_nuovi is null or posti_nuovi not between 1 and 30 then raise exception 'I posti vanno da 1 a 30'; end if;
  if exists (select 1 from gruppi g where upper(g.codice) = sigla and g.id is distinct from gruppo) then raise exception 'Il codice % e'' gia'' di un altro gruppo (anche chiuso)', sigla; end if;
  if nullif(trim(campo_nome), '') is not null then
    select c.id into campo from campi c where c.sede_id = sede and c.nome = trim(campo_nome);
    if campo is null then raise exception 'Quel campo non esiste in questa sede'; end if;
  end if;
  if allenatore is not null and not exists (select 1 from coach c where c.id = allenatore and c.attivo) then raise exception 'Allenatore non trovato'; end if;
  if gruppo is null then
    insert into gruppi (codice, sede_id, campo_id, coach_id, giorno, inizia, finisce, formula, livello, posti)
    values (sigla, sede, campo, allenatore, giorno_nuovo, inizia_nuova, finisce_nuova, formula_nuova, livello_nuovo, posti_nuovi) returning id into chi;
  else
    select * into prima from gruppi where id = gruppo;
    if prima.id is null then raise exception 'Gruppo non trovato'; end if;
    if prima.giorno <> giorno_nuovo then
      tolte := sgombera_lezioni(array(select l.id from lezioni l where l.gruppo_id = gruppo and inizio_lezione(l.giorno, prima.inizia) > now()));
    end if;
    update gruppi set codice = sigla, sede_id = sede, campo_id = campo, coach_id = allenatore, giorno = giorno_nuovo, inizia = inizia_nuova, finisce = finisce_nuova,
      formula = formula_nuova, livello = livello_nuovo, posti = posti_nuovi where id = gruppo;
  end if;
  for x in select nome_gruppo(g.id) as codice from gruppi g where g.attivo and g.id <> chi and campo is not null and g.campo_id = campo and g.giorno = giorno_nuovo and g.inizia < finisce_nuova and g.finisce > inizia_nuova loop
    avvisi := avvisi || format('Alla stessa ora sullo stesso campo c''e'' gia'' il %s.', x.codice);
  end loop;
  for x in select nome_gruppo(g.id) as codice from gruppi g where g.attivo and g.id <> chi and allenatore is not null and g.coach_id = allenatore and g.giorno = giorno_nuovo and g.inizia < finisce_nuova and g.finisce > inizia_nuova loop
    avvisi := avvisi || format('Alla stessa ora l''allenatore ha gia'' il %s.', x.codice);
  end loop;
  select count(*) into dentro from gruppi_iscritti gi where gi.gruppo_id = chi and not gi.bozza;
  if dentro > posti_formula(formula_nuova, posti_nuovi::smallint) then avvisi := avvisi || format('Gli iscritti sono %s, piu'' dei posti (%s).', dentro, posti_formula(formula_nuova, posti_nuovi::smallint)); end if;
  if posti_nuovi > posti_formula(formula_nuova, posti_nuovi::smallint) then avvisi := avvisi || format('Per la formula %s i posti contano fino a %s.', formula_nuova, posti_formula(formula_nuova, posti_nuovi::smallint)); end if;
  if prima.id is not null and prima.giorno <> giorno_nuovo and dentro > 0 then avvisi := avvisi || format('Hai cambiato giorno: avvisa i %s iscritti del gruppo.', dentro); end if;
  return jsonb_build_object('id', chi, 'avvisi', to_jsonb(avvisi), 'tolte', to_jsonb(tolte));
end $$;

-- email_su_lezioni (da 20_email.sql)
create or replace function email_su_lezioni() returns trigger
language plpgsql security definer set search_path = public as $$
declare g record; r record; oggi date := (now() at time zone 'Europe/Rome')::date; quando text;
begin
  if not email_attive() or new.giorno < oggi or new.stato is not distinct from old.stato then return null; end if;
  if not (new.stato = 'annullata' or (old.stato = 'annullata' and new.stato = 'prevista')) then return null; end if;
  select gr.id, nome_gruppo(gr.id) as codice, to_char(gr.inizia, 'HH24:MI') as ora, co.nome as coach, co.email as coach_email into g from gruppi gr left join coach co on co.id = gr.coach_id where gr.id = new.gruppo_id;
  quando := data_it(new.giorno) || ' alle ' || g.ora;
  for r in select i.nome, i.email, false as recupero, false as pak, false as prova from gruppi_iscritti gi join iscritti i on i.id = gi.iscritto_id where gi.gruppo_id = new.gruppo_id and nel_gruppo_il(gi, new.giorno)
           union all
           select i.nome, i.email, p.recupero, p.ingresso, p.prova from presenze p join iscritti i on i.id = p.iscritto_id where p.lezione_id = new.id and p.stato = 'prenotato' and (p.recupero or p.ingresso or p.prova) loop
    if new.stato = 'annullata' then
      perform accoda_email(r.email, r.nome, 'Lezione annullata: ' || quando,
        format(E'Ciao %s,\nla lezione di %s è annullata%s.\n%s', r.nome, quando, case when nullif(trim(coalesce(new.motivo_annullamento, '')), '') is not null then ' (' || trim(new.motivo_annullamento) || ')' else '' end,
          case when r.prova then 'Ti fissiamo un altro giorno per la prova e ti avvisiamo.' when r.pak then 'Il tuo ingresso resta tuo: prenota un''altra lezione dall''app.'
               when r.recupero then 'Il tuo recupero torna da usare: prenotane un altro dall''app.' else 'Hai un recupero in più: lo prenoti dall''app, dove c''è posto.' end), 'lezione_annullata');
    elsif not (r.recupero or r.pak or r.prova) then
      perform accoda_email(r.email, r.nome, 'La lezione si fa: ' || quando, format(E'Ciao %s,\ncontrordine: la lezione di %s si fa regolarmente. Ci vediamo in campo.', r.nome, quando), 'lezione_ripristinata');
    end if;
  end loop;
  if new.stato = 'annullata' and ruolo_corrente() = 'admin' then
    perform accoda_email(g.coach_email, g.coach, 'Lezione annullata: ' || g.codice || ' di ' || quando, format(E'Ciao %s,\nil responsabile ha annullato la lezione del %s di %s. Gli iscritti sono stati avvisati.', g.coach, g.codice, quando), 'lezione_annullata_coach');
  end if;
  return null;
end $$;

-- email_su_proposte (da 20_email.sql)
create or replace function email_su_proposte() returns trigger
language plpgsql security definer set search_path = public as $$
declare i iscritti%rowtype; r record; saluto text;
begin
  if not email_attive() then return null; end if;
  select * into i from iscritti where id = new.iscritto_id;
  saluto := 'Ciao ' || i.nome || E',\n';
  if new.prova_lezione_id is not null and new.prova_lezione_id is distinct from old.prova_lezione_id and new.stato = 'prova_fissata' then
    select l.giorno, nome_gruppo(g.id) as codice, to_char(g.inizia, 'HH24:MI') as ora, ca.nome as campo, s.nome as sede, co.nome as coach, co.email as coach_email into r
    from lezioni l join gruppi g on g.id = l.gruppo_id left join campi ca on ca.id = g.campo_id join sedi s on s.id = g.sede_id left join coach co on co.id = g.coach_id where l.id = new.prova_lezione_id;
    perform accoda_email(i.email, i.nome, 'La tua prova gratuita: ' || data_it(r.giorno) || ' alle ' || r.ora,
      saluto || format(E'la tua prova gratuita è fissata per %s alle %s, %s.%s\nPer la prova non paghi nulla. Se non puoi venire, scrivi alla segreteria.',
        data_it(r.giorno), r.ora, concat_ws(', ', r.campo, r.sede), case when r.coach is not null then E'\nTi aspetta ' || r.coach || '.' else '' end), 'prova_fissata');
    perform accoda_email(r.coach_email, r.coach, 'Una persona in prova nel ' || r.codice || ' di ' || data_it(r.giorno),
      format(E'Ciao %s,\n%s alle %s nel %s viene in prova %s %s.%s\nLa trovi nell''elenco della lezione con l''etichetta "Prova gratuita".', r.coach, data_it(r.giorno), r.ora, r.codice, i.nome, i.cognome,
        case when new.esperienza is not null then E'\nHa scritto: ' || new.esperienza || '.' else '' end), 'prova_coach');
  end if;
  if old.stato = 'prova_fissata' and new.stato = 'prova_richiesta' and new.prova_lezione_id is null then
    perform accoda_email(i.email, i.nome, 'La tua prova va spostata', saluto || E'la lezione della tua prova gratuita non si farà. Ti fissiamo un altro giorno e ti avvisiamo qui.', 'prova_da_rifissare');
  end if;
  if new.inviata_il is not null and new.inviata_il is distinct from old.inviata_il and new.stato = 'proposta_inviata' then
    perform accoda_email(i.email, i.nome, 'La tua proposta di corso è pronta',
      saluto || format(E'abbiamo scelto il corso giusto per te: %s.\nSono %s lezioni, da %s. Totale: %s €%s.\nApri l''app per vedere i dettagli e confermare il posto.',
        (select string_agg((array['lunedì','martedì','mercoledì','giovedì','venerdì','sabato','domenica'])[g.giorno] || ' alle ' || to_char(g.inizia, 'HH24:MI'), ' e ' order by g.giorno) from gruppi g where g.id in (new.gruppo_id, new.gruppo2_id)),
        new.lezioni_rimaste, data_it(new.dal), trim(to_char(new.prezzo + coalesce(new.tessera, 0), 'FM999990')), case when coalesce(new.tessera, 0) > 0 then ', tessera compresa' else '' end), 'proposta');
  end if;
  if new.stato = 'acquistata' and old.stato is distinct from 'acquistata' then
    perform accoda_email(i.email, i.nome, 'Iscrizione confermata alla Mutina Beach Academy',
      saluto || format(E'abbiamo registrato il tuo pagamento: sei dei nostri.\nIl tuo corso parte %s. Nell''app trovi i tuoi allenamenti, i recuperi e il certificato medico da caricare.', data_it(new.dal)), 'iscrizione');
  end if;
  return null;
end $$;

-- email_su_sostituzioni (da 20_email.sql)
create or replace function email_su_sostituzioni() returns trigger
language plpgsql security definer set search_path = public as $$
declare d record; r record;
begin
  if not email_attive() then return null; end if;
  select l.giorno, nome_gruppo(g.id) as codice, to_char(g.inizia, 'HH24:MI') as ora, s.nome as sede, c1.nome as chi, c1.email as chi_email, c2.nome as sostituto into d
  from lezioni l join gruppi g on g.id = l.gruppo_id join sedi s on s.id = g.sede_id join coach c1 on c1.id = new.chiesta_da left join coach c2 on c2.id = new.accettata_da where l.id = new.lezione_id;
  if tg_op = 'INSERT' and new.stato = 'richiesta' then
    for r in select c.nome, c.email from coach c where c.attivo and c.email is not null and c.id <> new.chiesta_da loop
      perform accoda_email(r.email, r.nome, d.chi || ' cerca una sostituzione: ' || data_it(d.giorno) || ' alle ' || d.ora,
        format(E'Ciao %s,\n%s non può tenere il %s di %s alle %s (%s).\nSe puoi, apri l''app e tocca "Accetto, la tengo io": il compenso della lezione è tuo.', r.nome, d.chi, d.codice, data_it(d.giorno), d.ora, d.sede), 'sostituzione_chiesta');
    end loop;
  elsif tg_op = 'UPDATE' and new.stato = 'accettata' and old.stato is distinct from 'accettata' then
    perform accoda_email(d.chi_email, d.chi, d.sostituto || ' ti sostituisce ' || data_it(d.giorno),
      format(E'Ciao %s,\n%s tiene al posto tuo il %s di %s alle %s. Sei a posto.', d.chi, d.sostituto, d.codice, data_it(d.giorno), d.ora), 'sostituzione_accettata');
  end if;
  return null;
end $$;

-- gratuita_metti (da 36_gratuita_nuovi.sql)
create or replace function gratuita_metti(credito uuid, gruppo uuid, giorno_lezione date) returns void
language plpgsql security definer set search_path = public as $$
declare c crediti%rowtype; g gruppi%rowtype; lez uuid; blocco text; oggi date := (now() at time zone 'Europe/Rome')::date; i iscritti%rowtype;
begin
  select * into c from crediti where id = credito for update;
  if c.id is null or c.tipo <> 'lezione_gratuita' then raise exception 'Lezione gratuita non trovata'; end if;
  if c.usato_il is not null then raise exception 'Questa lezione gratuita e'' gia'' stata usata'; end if;
  if c.scade_il is not null and c.scade_il < oggi then raise exception 'Questa lezione gratuita e'' scaduta'; end if;
  perform pg_advisory_xact_lock(hashtext(gruppo::text || giorno_lezione::text));
  select * into g from gruppi where id = gruppo and attivo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  if exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = gruppo and gi.iscritto_id = c.iscritto_id and nel_gruppo_il(gi, giorno_lezione)) then raise exception 'In questo gruppo c''e'' gia'''; end if;
  if extract(isodow from giorno_lezione)::int <> g.giorno then raise exception 'Il gruppo non si allena in quel giorno'; end if;
  if exists (select 1 from chiusure where giorno = giorno_lezione) then raise exception 'In quel giorno la scuola e'' chiusa'; end if;
  select id into blocco from blocchi b where giorno_lezione between b.inizia_il and b.finisce_il order by b.inizia_il limit 1;
  if blocco is null then raise exception 'Quel giorno e'' fuori dal calendario dei corsi'; end if;
  if inizio_lezione(giorno_lezione, g.inizia) <= now() then raise exception 'La lezione e'' gia'' iniziata'; end if;
  if posti_formula(g.formula, g.posti) - occupati(gruppo, giorno_lezione) <= 0 then raise exception 'Non c''e'' piu'' posto in questa lezione'; end if;
  insert into lezioni (gruppo_id, giorno, blocco_id) values (gruppo, giorno_lezione, blocco)
  on conflict (gruppo_id, giorno) do update set blocco_id = coalesce(lezioni.blocco_id, excluded.blocco_id) returning id into lez;
  if exists (select 1 from lezioni where id = lez and stato = 'annullata') then raise exception 'Questa lezione e'' stata annullata'; end if;
  insert into presenze (lezione_id, iscritto_id, stato, recupero, credito_id) values (lez, c.iscritto_id, 'prenotato', true, credito);
  update crediti set usato_il = now(), riferimento = format('Lezione del %2$s, %1$s', nome_gruppo(g.id), to_char(giorno_lezione, 'DD/MM/YYYY')) where id = credito;
  select * into i from iscritti where id = c.iscritto_id;
  begin
    perform accoda_email(i.email, i.nome, 'La tua lezione gratuita: ' || to_char(giorno_lezione, 'DD/MM') || ' alle ' || to_char(g.inizia, 'HH24:MI'),
      format(E'Ciao %s,\n\nla tua lezione gratuita è prenotata:\n%s, dalle %s alle %s\n%s%s%s\n\n'
        || E'Se non puoi più venire, avvisa la segreteria su WhatsApp così liberiamo il posto.\n\n'
        || E'La trovi anche nell''app: https://app.mutinabeachacademy.it\n\nA presto in campo!\nMutina Beach Academy',
        i.nome,
        (array['Lunedì','Martedì','Mercoledì','Giovedì','Venerdì','Sabato','Domenica'])[extract(isodow from giorno_lezione)::int] || ' ' || to_char(giorno_lezione, 'DD/MM/YYYY'),
        to_char(g.inizia, 'HH24:MI'), to_char(g.finisce, 'HH24:MI'),
        case g.sede_id when 'modena' then 'Mutina Beach, via Cassiani 163, Modena' when 'mantova' then 'Sede di Mantova' else g.sede_id end,
        coalesce(' · ' || (select ca.nome from campi ca where ca.id = g.campo_id), ''),
        coalesce(E'\nAllenatore: ' || (select co.nome from coach co where co.id = g.coach_id), '')),
      'lezione_gratuita', true);
  exception when undefined_function then null;
  end;
exception when unique_violation then raise exception 'C''e'' gia'' una prenotazione in questa lezione';
end $$;

-- dettaglio_lezione (da 32_palinsesto.sql)
create or replace function dettaglio_lezione(gruppo uuid, giorno_lezione date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g gruppi%rowtype; l lezioni%rowtype; b blocchi%rowtype;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select * into g from gruppi where id = gruppo;
  if g.id is null then raise exception 'Gruppo non trovato'; end if;
  select * into l from lezioni where gruppo_id = gruppo and giorno = giorno_lezione;
  select * into b from blocchi where giorno_lezione between inizia_il and finisce_il order by inizia_il limit 1;
  return jsonb_build_object(
    'codice', g.codice, 'giorno', giorno_lezione, 'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
    'formula', g.formula, 'livello', g.livello, 'posti', g.posti, 'sede_id', g.sede_id,
    'coach', (select nome from coach where id = g.coach_id),
    'sostituto', (select nome from coach where id = l.coach_effettivo_id and l.coach_effettivo_id is distinct from g.coach_id),
    'stato', coalesce(l.stato::text, 'prevista'), 'motivo', l.motivo_annullamento, 'salvate_il', l.presenze_salvate_il,
    'blocco', b.id, 'blocco_dal', b.inizia_il, 'blocco_al', b.finisce_il,
    'persone', coalesce((select jsonb_agg(jsonb_build_object(
        'id', i.id, 'nome', i.nome, 'cognome', i.cognome, 'livello', i.livello, 'cellulare', i.cellulare, 'email', i.email,
        'nato_il', i.nato_il, 'genitore', i.genitore_nome, 'genitore_cellulare', i.genitore_cellulare,
        'tipo', case when coalesce(p.prova, false) then 'prova' when coalesce(p.ingresso, false) then 'pak' when chi.ospite then 'recupero' else 'fisso' end,
        'nel_gruppo_dal', chi.dal,
        'presenza', p.stato, 'aggiornato_il', p.aggiornato_il,
        'altri_gruppi', (select string_agg(nome_gruppo(g2.id, true), ', ' order by g2.giorno, g2.inizia) from gruppi_iscritti gi2 join gruppi g2 on g2.id = gi2.gruppo_id
                         where gi2.iscritto_id = i.id and gi2.gruppo_id <> g.id and g2.attivo and nel_gruppo_il(gi2, giorno_lezione)),
        'abbonamento', (select jsonb_build_object('prodotto_id', ab.prodotto_id, 'dal', ab.dal, 'al', ab.al, 'sospeso', ab.sospeso, 'a_rate', ab.a_rate,
                          'da_pagare', (select coalesce(sum(r.importo), 0) from rate r where r.abbonamento_id = ab.id and r.stato <> 'pagata'),
                          'scadute', (select count(*) from rate r where r.abbonamento_id = ab.id and r.stato <> 'pagata' and r.scade_il < giorno_lezione),
                          'prossima', (select min(r.scade_il) from rate r where r.abbonamento_id = ab.id and r.stato <> 'pagata'))
                        from abbonamenti ab where ab.iscritto_id = i.id and giorno_lezione between ab.dal and ab.al order by ab.al desc limit 1),
        'certificato_al', (select max(c.scade_il) from certificati c where c.iscritto_id = i.id),
        'tessera_al', i.tessera_scade_il, 'tessera_asi', i.tessera_asi_numero,
        'presenti_blocco', (select count(*) from presenze p2 join lezioni l2 on l2.id = p2.lezione_id
                            where p2.iscritto_id = i.id and p2.stato = 'presente' and l2.giorno between b.inizia_il and least(b.finisce_il, giorno_lezione)),
        'assenti_blocco', (select count(*) from presenze p2 join lezioni l2 on l2.id = p2.lezione_id
                           where p2.iscritto_id = i.id and p2.stato in ('assente', 'annullato_da_iscritto') and l2.giorno between b.inizia_il and least(b.finisce_il, giorno_lezione)),
        'recuperi_da_usare', (select count(*) from recuperi_da_usare(i.id)))
        order by chi.ospite, i.cognome, i.nome)
      from (select gi.iscritto_id, false as ospite, coalesce(gi.confermato_il::date, (select ab.dal from abbonamenti ab where ab.id = gi.abbonamento_id)) as dal
            from gruppi_iscritti gi where gi.gruppo_id = g.id and nel_gruppo_il(gi, giorno_lezione)
            union all
            select pr.iscritto_id, true, null from presenze pr where pr.lezione_id = l.id and (pr.recupero or pr.prova or pr.ingresso)) chi
      join iscritti i on i.id = chi.iscritto_id
      left join presenze p on p.lezione_id = l.id and p.iscritto_id = i.id), '[]'::jsonb));
end $$;

-- =========== TESSERE ASI IN PDF: cartella privata "tessere-asi", un file per tessera chiamato <numero>.pdf
insert into storage.buckets (id, name, public) values ('tessere-asi', 'tessere-asi', false) on conflict (id) do nothing;

drop policy if exists "tessera asi: la propria" on storage.objects;
create policy "tessera asi: la propria" on storage.objects for select to authenticated
  using (bucket_id = 'tessere-asi' and (ruolo_corrente() = 'admin'
         or name = (select tessera_asi_numero from iscritti where utente_id = auth.uid() limit 1) || '.pdf'));
drop policy if exists "tessera asi: il responsabile carica" on storage.objects;
create policy "tessera asi: il responsabile carica" on storage.objects for insert to authenticated
  with check (bucket_id = 'tessere-asi' and ruolo_corrente() = 'admin');
drop policy if exists "tessera asi: il responsabile sostituisce" on storage.objects;
create policy "tessera asi: il responsabile sostituisce" on storage.objects for update to authenticated
  using (bucket_id = 'tessere-asi' and ruolo_corrente() = 'admin');

-- la scheda dell'iscritto sa se c'e' il PDF ufficiale
create or replace function mia_tessera_asi() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when i.tessera_asi_numero is null then null else jsonb_build_object(
    'nome', i.nome, 'cognome', i.cognome, 'codice_fiscale', upper(i.codice_fiscale), 'nato_il', i.nato_il, 'luogo_nascita', i.luogo_nascita,
    'numero', i.tessera_asi_numero,
    'stagione', case when i.tessera_asi_stagione ~ '^[0-9]{4}$' then i.tessera_asi_stagione || '/' || right((i.tessera_asi_stagione::int + 1)::text, 2) else i.tessera_asi_stagione end,
    'emessa_il', (i.tessera_asi_il at time zone 'Europe/Rome')::date,
    'valida_fino', case when i.tessera_asi_stagione ~ '^[0-9]{4}$' then make_date(i.tessera_asi_stagione::int + 1, 8, 31) end,
    'tipo', coalesce(i.tessera_asi_tipo, 'B'), 'qualifica', coalesce(i.tessera_asi_qualifica, 'Atleta'),
    'disciplina', 'Beach volley', 'settore', 'Settore Beach Volley',
    'societa', 'Mutina Beach Academy SSDaRL', 'codice_affiliato', coalesce(asi_valore('asi_codice_affiliazione'), 'EMI-MO0283'),
    'pdf', exists (select 1 from storage.objects o where o.bucket_id = 'tessere-asi' and o.name = i.tessera_asi_numero || '.pdf')) end
  from iscritti i where i.id = mio_iscritto_id()
$$;

-- controllo: un esempio di nome al posto della sigla
select codice as sigla_interna, nome_gruppo(id, true) as come_si_legge from gruppi where attivo order by giorno, inizia limit 5;
