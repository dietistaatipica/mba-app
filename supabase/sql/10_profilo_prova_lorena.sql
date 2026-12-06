-- App MBA - Profilo iscritto di prova per Lorena (si puo' rieseguire). In fondo c'e' come toglierlo.
with nuova as (
  insert into iscritti (nome, cognome, email, sede_id, livello, nota)
  select 'Lorena', 'Nania', 'lorena@esempio.it', 'modena', 'competition', 'PROFILO DI PROVA'
  where not exists (select 1 from iscritti where lower(email) = 'lorena@esempio.it')
  returning id
), abb as (
  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, dal, al, lezioni_totali, prezzo, origine)
  select id, 'standard-1-quadrimestre', 'modena', date '2026-09-21', date '2027-01-22', 15, 0, 'PROVA' from nuova
  returning iscritto_id
)
insert into gruppi_iscritti (gruppo_id, iscritto_id)
select (select id from gruppi where codice = 'G23'), iscritto_id from abb;

select i.nome, i.cognome, i.email, g.codice as gruppo
from iscritti i join gruppi_iscritti gi on gi.iscritto_id = i.id join gruppi g on g.id = gi.gruppo_id
where i.nota = 'PROFILO DI PROVA';

-- Per togliere il profilo di prova, quando non serve piu':
-- delete from iscritti where nota = 'PROFILO DI PROVA';
