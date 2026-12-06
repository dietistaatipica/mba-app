-- 38: tra i rinnovi entrano anche i quadrimestrali che finiscono a dicembre 2026
-- (prima contava solo quelli che finiscono a gennaio o febbraio 2027).
create or replace view rinnovi as
select a.iscritto_id, i.cognome, i.nome, a.id as abbonamento_attuale, a.prodotto_id, a.sede_id,
       l.prezzo as prezzo_listino,
       p.id as promozione_id, p.nome as promozione, p.al as offerta_fino_al,
       greatest(0, round(l.prezzo - coalesce(p.sconto_euro, 0) - l.prezzo * coalesce(p.sconto_percento, 0) / 100)) as prezzo_early_bird,
       exists (select 1 from abbonamenti n where n.iscritto_id = a.iscritto_id and n.blocco_id = '2026-27-2') as gia_rinnovato
from abbonamenti a
join iscritti i on i.id = a.iscritto_id
join prodotti pr on pr.id = a.prodotto_id and pr.tipo = 'abbonamento' and pr.durata = 'quadrimestre'
join listino l on l.prodotto_id = a.prodotto_id and l.sede_id = a.sede_id
left join promozioni p on p.attiva and p.blocco_id = '2026-27-2' and now() between p.dal and p.al
where a.al between date '2026-12-01' and date '2027-02-28' and a.dal < date '2027-01-01';
alter view rinnovi set (security_invoker = true);

-- controllo: devono uscire 179 righe (176 + Di Marco, Carletti, Astudillo)
select sede_id, count(*) from rinnovi group by sede_id;
