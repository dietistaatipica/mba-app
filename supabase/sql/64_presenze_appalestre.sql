-- App MBA - Presenze portate da APPpalestre (21 settembre - 30 novembre 2026). Si puo' rieseguire.
-- Le disdette portate da APPpalestre restano nello storico, ma danno un recupero solo se APPpalestre lo dava ancora:
-- le altre sono segnate "recupero_chiuso" (recupero gia' usato o non dovuto).
-- I dati veri (nomi e presenze) sono nel file 65_presenze_appalestre_dati, tenuto fuori dal repository.

alter table presenze add column if not exists recupero_chiuso boolean not null default false;   -- disdetta che non da' (piu') un recupero

-- Regola dei recuperi (Davis, 6/12/2026): si recupera finche' si ha un abbonamento attivo nella stagione in corso.
-- Chi ha lo stagionale recupera fino all'ultima settimana dei corsi (maggio); chi rinnova il quadrimestre
-- usa nel secondo i recuperi del primo. Scadenza = fine dell'ultimo abbonamento, al massimo la fine della stagione.
create or replace function recuperi_da_usare(iscritto uuid, per_il date default null) returns table (lezione_id uuid, formula formula, livello livello, scade_il date)
language sql stable security definer set search_path = public as $$
  select l.id, g.formula, g.livello,
         least(st.fine, (select max(a.al) from abbonamenti a join prodotti pr on pr.id = a.prodotto_id
                         where a.iscritto_id = iscritto and pr.tipo = 'abbonamento' and not a.sospeso and a.al >= l.giorno and a.dal <= st.fine))
  from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id
  cross join lateral (select max(b.finisce_il) as fine from blocchi b where left(b.id, 7) = left(l.blocco_id, 7)) st
  where p.iscritto_id = iscritto and p.stato in ('annullato_da_iscritto', 'annullato_da_scuola') and not p.recupero and not p.recupero_chiuso
    and l.blocco_id is not null
    and coalesce(per_il, (now() at time zone 'Europe/Rome')::date) <= st.fine
    and exists (select 1 from abbonamenti a join prodotti pr on pr.id = a.prodotto_id
                where a.iscritto_id = iscritto and pr.tipo = 'abbonamento' and not a.sospeso
                  and coalesce(per_il, (now() at time zone 'Europe/Rome')::date) between a.dal and a.al)
    and not exists (select 1 from presenze r where r.iscritto_id = iscritto and r.recupero and r.recupero_di = l.id)
    and not p.prova and not p.ingresso
    and not (pak_attivo(iscritto, l.giorno) is not null and not exists (
      select 1 from abbonamenti a2 join prodotti p2 on p2.id = a2.prodotto_id
      where a2.iscritto_id = iscritto and p2.tipo = 'abbonamento' and l.giorno between a2.dal and a2.al))
  order by l.giorno
$$;
revoke execute on function recuperi_da_usare(uuid, date) from public;

-- La risposta nelle domande frequenti, con la regola nuova.
update testi set valore = replace(valore, 'Dipendono dai posti liberi e valgono fino alla fine del quadrimestre.',
  'Dipendono dai posti liberi e valgono finché hai un abbonamento attivo nella stagione, al massimo fino all''ultima settimana dei corsi (maggio). Se rinnovi il quadrimestre, i recuperi del primo li usi anche nel secondo.')
where chiave = 'faq';

select 'ok' as fatto, (select count(*) from presenze where recupero_chiuso) as disdette_chiuse;
