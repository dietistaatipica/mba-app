-- 47: LISTINO DEL 2° BLOCCO 2026/27 (25 gennaio - 17 maggio 2027): +3%, early bird fino al 10 gennaio 2027
-- (8 euro in meno sui monosettimanali, 12 sui bisettimanali). Dopo il 46. Si puo' rilanciare.
-- I prezzi nuovi valgono per tutto cio' che si compra per il 2° blocco: rinnovi (in app e in sede, unica e a rate)
-- e iscrizioni dei nuovi che entrano dal 25 gennaio. Chi entra ora nel 1° blocco paga ancora il listino vecchio.
-- Gli stagionali non cambiano. Il bimestre estivo 2027 si carica quando si apre la vendita.

create table if not exists listino_blocco (
  prodotto_id text references prodotti(id),
  sede_id text references sedi(id),
  blocco_id text references blocchi(id),
  prezzo numeric(8,2) not null,
  prezzo_early_bird numeric(8,2),
  primary key (prodotto_id, sede_id, blocco_id)
);
alter table listino_blocco enable row level security;
drop policy if exists "listino blocco: lo leggono tutti" on listino_blocco;
create policy "listino blocco: lo leggono tutti" on listino_blocco for select to authenticated using (true);
drop policy if exists "listino blocco: lo cambia il responsabile" on listino_blocco;
create policy "listino blocco: lo cambia il responsabile" on listino_blocco for all to authenticated using (ruolo_corrente() = 'admin') with check (ruolo_corrente() = 'admin');

insert into listino_blocco (prodotto_id, sede_id, blocco_id, prezzo, prezzo_early_bird)
select v.prodotto, v.sede, '2026-27-2', v.prezzo, v.eb from (values
  ('standard-1-quadrimestre', 'modena', 285, 277),
  ('under-1-quadrimestre', 'modena', 220, 212),
  ('my6-1-quadrimestre', 'modena', 340, 332),
  ('super8-1-quadrimestre', 'modena', 310, 302),
  ('standard-2-quadrimestre', 'modena', 540, 528),
  ('under-2-quadrimestre', 'modena', 410, 398),
  ('my6-2-quadrimestre', 'modena', 660, 648),
  ('super8-2-quadrimestre', 'modena', 605, 593),
  ('standard-1-quadrimestre', 'mantova', 270, 262),
  ('under-1-quadrimestre', 'mantova', 210, 202),
  ('my6-1-quadrimestre', 'mantova', 325, 317),
  ('super8-1-quadrimestre', 'mantova', 295, 287),
  ('standard-2-quadrimestre', 'mantova', 525, 513),
  ('under-2-quadrimestre', 'mantova', 410, 398),
  ('my6-2-quadrimestre', 'mantova', 640, 628),
  ('super8-2-quadrimestre', 'mantova', 565, 553)
) v(prodotto, sede, prezzo, eb)
where exists (select 1 from prodotti p where p.id = v.prodotto)
on conflict (prodotto_id, sede_id, blocco_id) do update set prezzo = excluded.prezzo, prezzo_early_bird = excluded.prezzo_early_bird;

-- Il prezzo di un corso in un blocco: quello del blocco se c'e', altrimenti il listino di sempre.
create or replace function prezzo_di(prodotto text, sede text, blocco text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select lb.prezzo from listino_blocco lb where lb.prodotto_id = prodotto and lb.sede_id = sede and lb.blocco_id = blocco),
                  (select l.prezzo from listino l where l.prodotto_id = prodotto and l.sede_id = sede limit 1))
$$;
create or replace function early_bird_di(prodotto text, sede text, blocco text) returns numeric
language sql stable security definer set search_path = public as $$
  select lb.prezzo_early_bird from listino_blocco lb where lb.prodotto_id = prodotto and lb.sede_id = sede and lb.blocco_id = blocco
$$;
grant execute on function prezzo_di(text, text, text) to authenticated;
grant execute on function early_bird_di(text, text, text) to authenticated;

-- =========== RINNOVI: prezzo nuovo e early bird del listino
create or replace view rinnovi as
select a.iscritto_id, i.cognome, i.nome, a.id as abbonamento_attuale, prodotto_rinnovo(a.prodotto_id) as prodotto_id, a.sede_id,
       prezzo_di(prodotto_rinnovo(a.prodotto_id), a.sede_id, '2026-27-2')::numeric(8,2) as prezzo_listino,
       p.id as promozione_id, p.nome as promozione, p.al as offerta_fino_al,
       case when p.id is null then prezzo_di(prodotto_rinnovo(a.prodotto_id), a.sede_id, '2026-27-2')
            else coalesce(early_bird_di(prodotto_rinnovo(a.prodotto_id), a.sede_id, '2026-27-2'),
                 greatest(0, round(l.prezzo - coalesce(p.sconto_euro, 0) - l.prezzo * coalesce(p.sconto_percento, 0) / 100))) end::numeric as prezzo_early_bird,
       exists (select 1 from abbonamenti n where n.iscritto_id = a.iscritto_id and n.blocco_id = '2026-27-2') as gia_rinnovato,
       early_bird_di(prodotto_rinnovo(a.prodotto_id), a.sede_id, '2026-27-2') as early_bird_listino
from abbonamenti a
join iscritti i on i.id = a.iscritto_id
join prodotti pr on pr.id = a.prodotto_id and pr.tipo = 'abbonamento' and pr.durata in ('quadrimestre', 'bimestre')
join listino l on l.prodotto_id = prodotto_rinnovo(a.prodotto_id) and l.sede_id = a.sede_id
left join promozioni p on p.attiva and p.blocco_id = '2026-27-2' and now() between p.dal and p.al
where a.al between date '2026-12-01' and date '2027-02-28' and a.dal < date '2027-01-01'
  and (pr.durata = 'quadrimestre' or not exists (         -- chi ha anche un quadrimestrale in scadenza compare una volta sola
       select 1 from abbonamenti q join prodotti qp on qp.id = q.prodotto_id and qp.tipo = 'abbonamento' and qp.durata = 'quadrimestre'
       where q.iscritto_id = a.iscritto_id and q.al between date '2026-12-01' and date '2027-02-28' and q.dal < date '2027-01-01'));
alter view rinnovi set (security_invoker = true);

-- rinnova_in_sede (da 39_risposte_davis_3_tessere_asi.sql)
create or replace function rinnova_in_sede(abbonamento uuid, come metodo_pag, importo_pagato numeric default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare a abbonamenti%rowtype; listino_ora numeric; promo promozioni%rowtype; prezzo_finale numeric; nuovo uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile puo'' registrare un pagamento in sede'; end if;
  if come in ('sepa', 'carta') then raise exception 'Carta e addebito sul conto si pagano dall''app, non in sede'; end if;
  select * into a from abbonamenti where id = abbonamento;
  a.prodotto_id := prodotto_rinnovo(a.prodotto_id);  -- un bimestrale si rinnova con il quadrimestrale
  if a.id is null then raise exception 'Abbonamento non trovato'; end if;
  if exists (select 1 from abbonamenti n where n.iscritto_id = a.iscritto_id and n.blocco_id = '2026-27-2') then
    raise exception 'Questa persona ha gia'' rinnovato';
  end if;
  listino_ora := prezzo_di(a.prodotto_id, a.sede_id, '2026-27-2');
  select * into promo from promozioni p
    where p.attiva and p.blocco_id = '2026-27-2' and now() between p.dal and p.al order by p.dal desc limit 1;
  prezzo_finale := coalesce(importo_pagato, case when promo.id is null then listino_ora
    else coalesce(early_bird_di(a.prodotto_id, a.sede_id, '2026-27-2'), greatest(0, round(listino_ora - coalesce(promo.sconto_euro, 0) - listino_ora * coalesce(promo.sconto_percento, 0) / 100))) end);
  if prezzo_finale is null or prezzo_finale < 0 then raise exception 'Importo non valido'; end if;

  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, blocco_id, dal, al, prezzo, metodo, promozione_id, a_rate, origine)
  values (a.iscritto_id, a.prodotto_id, a.sede_id, '2026-27-2', date '2027-01-25', date '2027-05-17', prezzo_finale, come, promo.id, false, 'rinnovo in sede')
  returning id into nuovo;
  insert into rate (abbonamento_id, numero, importo, stato, pagata_il, metodo)
  values (nuovo, 1, prezzo_finale, 'pagata', now(), come);
  return nuovo;
end $$;
-- piano_rate (da 21_rate_codici_premi.sql)
create or replace function piano_rate(prodotto text, sede text, come metodo_pag, blocco text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pr prodotti%rowtype; da_listino numeric; soglia numeric; pct numeric; totale numeric; oggi date := (now() at time zone 'Europe/Rome')::date; righe jsonb;
begin
  select * into pr from prodotti where id = prodotto;
  da_listino := prezzo_di(prodotto, sede, blocco);
  if pr.id is null or da_listino is null then return jsonb_build_object('possibile', false, 'motivo', 'Corso non trovato in listino'); end if;
  select valore into soglia from impostazioni where chiave = 'soglia_solo_unica';
  if coalesce(pr.rate, 1) < 2 or pr.ripartizione_rate is null then return jsonb_build_object('possibile', false, 'motivo', 'Per questo corso non sono previste rate'); end if;
  if da_listino < coalesce(soglia, 200) then return jsonb_build_object('possibile', false, 'motivo', format('Sotto i %s euro si paga in un''unica soluzione', coalesce(soglia, 200)::int)); end if;
  select valore into pct from impostazioni where chiave = case when come = 'sepa' then 'maggiorazione_rate_sepa' else 'maggiorazione_rate_carta' end;
  pct := coalesce(pct, 6);
  totale := round(da_listino * (1 + pct / 100), 2);
  select jsonb_agg(jsonb_build_object('numero', n, 'importo', round(totale * pr.ripartizione_rate[n] / 100, 2),
           'scade_il', case when n = 1 then null else greatest(coalesce((select s.scade_il from scadenze_rate s where s.blocco_id = blocco and s.durata = pr.durata::text and s.numero = n), oggi + 30 * (n - 1)), oggi) end) order by n)
    into righe from generate_series(1, pr.rate) n;
  return jsonb_build_object('possibile', true, 'listino', da_listino, 'maggiorazione', pct, 'totale', totale, 'rate', righe);
end $$;
-- calcola_proposta (da 41_niente_sigle_tessere_pdf.sql)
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
  if not exists (select 1 from listino l where l.prodotto_id = prodotto and l.sede_id = g1.sede_id) then raise exception 'Questo corso non e'' in listino per quella sede'; end if;
  if inizio is null then
    select min(d::date) into inizio from generate_series(oggi + 1, oggi + 200, interval '1 day') d
      join gruppi g on g.id = any (gruppi_scelti) and extract(isodow from d)::int = g.giorno
    where not exists (select 1 from chiusure c where c.giorno = d::date) and exists (select 1 from blocchi k where d::date between k.inizia_il and k.finisce_il);
  end if;
  if inizio is null then raise exception 'Non ci sono lezioni in calendario'; end if;
  select * into b from blocchi where finisce_il >= inizio order by inizia_il limit 1;
  if b.id is null then raise exception 'Dopo quella data non ci sono corsi in calendario'; end if;
  fine := case when pr.durata = 'stagione' then (select max(finisce_il) from blocchi) else b.finisce_il end;
  da_listino := prezzo_di(prodotto, g1.sede_id, b.id);   -- il prezzo del blocco in cui si entra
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
-- piano_rate_proposta_calc (da 29_risposte_davis.sql)
create or replace function piano_rate_proposta_calc(proposta uuid, come metodo_pag) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare p proposte%rowtype; pr prodotti%rowtype; soglia numeric; pct numeric; da_listino numeric; oggi date := (now() at time zone 'Europe/Rome')::date;
        n int; k int; blocco text; quote numeric[] := '{}'; date_k date[] := '{}'; sconto numeric; totale numeric; righe jsonb := '[]'::jsonb; oggi_tot numeric := 0; numero int := 1; tolto numeric;
begin
  select * into p from proposte where id = proposta;
  if p.id is null or p.prezzo is null or p.prodotto_id is null then return jsonb_build_object('possibile', false, 'motivo', 'Non c''è ancora una proposta'); end if;
  select * into pr from prodotti where id = p.prodotto_id;
  n := coalesce(pr.rate, 1);
  if n < 2 or pr.ripartizione_rate is null then return jsonb_build_object('possibile', false, 'motivo', 'Per questo corso non sono previste rate'); end if;
  select valore into soglia from impostazioni where chiave = 'soglia_solo_unica';
  if p.prezzo < coalesce(soglia, 200) then return jsonb_build_object('possibile', false, 'motivo', format('Sotto i %s euro si paga in un''unica soluzione', coalesce(soglia, 200)::int)); end if;
  da_listino := prezzo_di(p.prodotto_id, p.sede_id, (select k.id from blocchi k where coalesce(p.dal, oggi) <= k.finisce_il order by k.inizia_il limit 1));
  da_listino := greatest(coalesce(da_listino, p.prezzo), p.prezzo);
  select valore into pct from impostazioni where chiave = case when come = 'sepa' then 'maggiorazione_rate_sepa' else 'maggiorazione_rate_carta' end;
  pct := coalesce(pct, 6);
  totale := round(p.prezzo * (1 + pct / 100), 2);
  select b.id into blocco from blocchi b where b.finisce_il >= coalesce(p.dal, oggi) order by b.inizia_il limit 1;
  -- Lo stagionale segue le scadenze del primo quadrimestre della stagione.
  if pr.durata = 'stagione' then
    select b.id into blocco from blocchi b where fine_stagione(b.inizia_il) = fine_stagione(coalesce(p.dal, oggi)) order by b.inizia_il limit 1;
  end if;
  -- Le quote del listino, poi lo sconto tolto dall'ultima (e se non basta, dalla penultima).
  for k in 1..n loop
    quote := quote || round(da_listino * (1 + pct / 100) * pr.ripartizione_rate[k] / 100, 2);
    date_k := date_k || case when k = 1 then oggi else coalesce((select s.scade_il from scadenze_rate s where s.blocco_id = blocco and s.durata = pr.durata::text and s.numero = k), oggi + 30 * (k - 1)) end;
  end loop;
  sconto := (select sum(q) from unnest(quote) q) - totale;
  k := n;
  while sconto > 0 and k >= 1 loop
    tolto := least(sconto, quote[k]); quote[k] := quote[k] - tolto; sconto := sconto - tolto; k := k - 1;
  end loop;
  -- Rate gia' scadute: si pagano oggi con la prima.
  for k in 1..n loop
    if k = 1 or date_k[k] <= oggi then oggi_tot := oggi_tot + quote[k]; end if;
  end loop;
  righe := jsonb_build_array(jsonb_build_object('numero', 1, 'importo', oggi_tot, 'scade_il', null));
  for k in 2..n loop
    if date_k[k] > oggi and quote[k] > 0 then
      numero := numero + 1;
      righe := righe || jsonb_build_object('numero', numero, 'importo', quote[k], 'scade_il', date_k[k]);
    end if;
  end loop;
  if numero < 2 then return jsonb_build_object('possibile', false, 'motivo', 'Con le lezioni che restano rimarrebbe una sola rata: si paga in un''unica soluzione'); end if;
  return jsonb_build_object('possibile', true, 'corso', p.prezzo, 'maggiorazione', pct, 'totale', totale, 'tessera', coalesce(p.tessera, 0),
    'oggi', oggi_tot + coalesce(p.tessera, 0), 'rate', righe);
end $$;

-- =========== L'EARLY BIRD: da adesso al 10 gennaio 2027 alle 23:59 (si spegne o si cambia da Promo)
update promozioni set attiva = false where blocco_id = '2026-27-2' and attiva and nome <> 'Early bird 2° blocco';
insert into promozioni (nome, blocco_id, dal, al, sconto_euro, attiva)
select 'Early bird 2° blocco', '2026-27-2', now(), timestamptz '2027-01-10 23:59:59 Europe/Rome', 8, true
where not exists (select 1 from promozioni where nome = 'Early bird 2° blocco');

-- controllo: qualche prezzo come lo vede l'app
select prodotto_id, sede_id, prezzo_listino as nuovo, prezzo_early_bird as early_bird, count(*) as persone
from rinnovi group by 1, 2, 3, 4 order by 2 desc, 1;
