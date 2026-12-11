-- 82) Pausa natalizia come da calendario: dal 23 dicembre 2026 al 10 gennaio 2027.
-- Mancavano sabato 9 e domenica 10 gennaio (nel weekend non ci sono gruppi, quindi nessuna lezione viene tolta).
-- Si puo' rieseguire senza danni.
insert into chiusure (giorno, motivo)
select d::date, 'Pausa natalizia' from generate_series(date '2026-12-23', date '2027-01-10', interval '1 day') d
on conflict (giorno) do nothing;
