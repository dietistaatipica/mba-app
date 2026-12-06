-- App MBA - Gli abbonamenti del 1° quadrimestre 2026/27 finiscono il 22 gennaio 2027 (ultimo giorno di corsi), non il 20.
-- Cosi' i recuperi si possono usare fino all'ultima lezione del quadrimestre. Si puo' rieseguire.
update abbonamenti a set al = date '2027-01-22'
from prodotti p
where p.id = a.prodotto_id and p.tipo = 'abbonamento' and p.durata = 'quadrimestre'
  and a.al = date '2027-01-20' and a.dal >= date '2026-09-01';

select 'ok' as fatto, (select count(*) from abbonamenti a join prodotti p on p.id = a.prodotto_id
  where p.tipo = 'abbonamento' and p.durata = 'quadrimestre' and a.al = date '2027-01-22') as quadrimestrali_al_22_gennaio;
