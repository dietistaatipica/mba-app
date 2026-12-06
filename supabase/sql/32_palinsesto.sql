-- 32 - Palinsesto della settimana e scheda completa di una lezione (come in APPpalestre). Solo per il responsabile.
-- Si puo' rilanciare senza danni.

-- La settimana: ogni lezione con posti, fissi, ospiti, chi ha avvisato e i problemi da guardare.
create or replace function settimana_lezioni(lunedi date, sede text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare inizio date := lunedi - (extract(isodow from lunedi)::int - 1);
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_agg(x.j order by x.giorno, x.inizia, x.codice) from (
    select d.giorno, g.inizia, g.codice, jsonb_build_object(
      'giorno', d.giorno, 'gruppo_id', g.id, 'codice', g.codice, 'sede_id', g.sede_id, 'campo', ca.nome,
      'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'),
      'formula', g.formula, 'livello', g.livello, 'posti', g.posti,
      'coach', coalesce((select c2.nome from coach c2 where c2.id = l.coach_effettivo_id), co.nome),
      'sostituto', l.coach_effettivo_id is not null and l.coach_effettivo_id is distinct from g.coach_id,
      'stato', coalesce(l.stato::text, 'prevista'), 'salvate_il', l.presenze_salvate_il,
      'chiusa', exists (select 1 from chiusure c where c.giorno = d.giorno),
      'fissi', (select count(*) from gruppi_iscritti gi where gi.gruppo_id = g.id and nel_gruppo_il(gi, d.giorno)),
      'recuperi', (select count(*) from presenze p where p.lezione_id = l.id and p.recupero and not coalesce(p.prova, false) and not coalesce(p.ingresso, false)),
      'prove', (select count(*) from presenze p where p.lezione_id = l.id and coalesce(p.prova, false)),
      'pak', (select count(*) from presenze p where p.lezione_id = l.id and coalesce(p.ingresso, false)),
      'avvisati', (select count(*) from presenze p where p.lezione_id = l.id and p.stato = 'annullato_da_iscritto'),
      'presenti', (select count(*) from presenze p where p.lezione_id = l.id and p.stato = 'presente'),
      'rate_scadute', (select count(distinct gi.iscritto_id) from gruppi_iscritti gi join abbonamenti ab on ab.iscritto_id = gi.iscritto_id
                       join rate r on r.abbonamento_id = ab.id
                       where gi.gruppo_id = g.id and nel_gruppo_il(gi, d.giorno) and r.stato <> 'pagata' and r.scade_il < d.giorno),
      'certificati', (select count(*) from gruppi_iscritti gi where gi.gruppo_id = g.id and nel_gruppo_il(gi, d.giorno)
                      and not exists (select 1 from certificati c where c.iscritto_id = gi.iscritto_id and c.scade_il >= d.giorno))) as j
    from generate_series(inizio, inizio + 6, interval '1 day') as d0(t)
    cross join lateral (select d0.t::date as giorno) d
    join gruppi g on g.attivo and g.giorno = extract(isodow from d.giorno)::int and (sede is null or g.sede_id = sede)
    left join campi ca on ca.id = g.campo_id
    left join coach co on co.id = g.coach_id
    left join lezioni l on l.gruppo_id = g.id and l.giorno = d.giorno
    where exists (select 1 from blocchi b where d.giorno between b.inizia_il and b.finisce_il)
  ) x), '[]'::jsonb);
end $$;
revoke execute on function settimana_lezioni(date, text) from public, anon;
grant execute on function settimana_lezioni(date, text) to authenticated;

-- Tutto su una lezione: per ogni persona chi e', come e' entrata, quando ha prenotato o avvisato, abbonamento, rate, certificato, tessere, presenze.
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
        'altri_gruppi', (select string_agg(g2.codice, ', ' order by g2.codice) from gruppi_iscritti gi2 join gruppi g2 on g2.id = gi2.gruppo_id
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
revoke execute on function dettaglio_lezione(uuid, date) from public, anon;
grant execute on function dettaglio_lezione(uuid, date) to authenticated;
