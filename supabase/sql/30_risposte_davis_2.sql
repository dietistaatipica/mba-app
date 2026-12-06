-- 30 - Seconde risposte di Davis (2 dicembre sera). Si puo' rilanciare senza danni.

-- G32 (lunedi' 21:30-23:00, Babolin) e' lo "Skill M": APPpalestre lo segnava First, la griglia Skill.
update gruppi set livello = 'skill' where codice = 'G32' and livello <> 'skill';

-- Rossini si allena nello Skill M di Babolin delle 21:30 (G32).
insert into gruppi_iscritti (gruppo_id, iscritto_id)
select g.id, i.id
from gruppi g join iscritti i on lower(i.cognome) = 'rossini' and lower(i.nome) = 'giovanni'
where g.codice = 'G32'
  and not exists (select 1 from gruppi_iscritti x where x.gruppo_id = g.id and x.iscritto_id = i.id);

-- Ansaloni: l'abbonamento scade il 24 gennaio 2027.
update abbonamenti a set al = date '2027-01-24', da_verificare = null
from iscritti i
where i.id = a.iscritto_id and lower(i.cognome) = 'ansaloni' and a.al > date '2027-01-24' and a.da_verificare is not null;

-- Menziani: Pak 11 comprato il 21 settembre (la data era gia' quella).
update abbonamenti a set dal = date '2026-09-21', da_verificare = null
from iscritti i, prodotti p
where i.id = a.iscritto_id and p.id = a.prodotto_id and p.tipo = 'pak11' and lower(i.cognome) = 'menziani' and a.da_verificare is not null;

-- U01: lo allena Davis (in alternativa Grandi, cioe' Simone: si cambia dal menu del gruppo).
update gruppi set coach_id = (select id from coach where nome = 'Davis' limit 1)
where codice = 'U01' and coach_id is null;

-- Chi e' in piu' gruppi di livello diverso: vale sempre il livello piu' alto.
update iscritti i set livello = x.alto
from (select gi.iscritto_id, max(g.livello) alto, count(distinct g.livello) n
      from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id
      where g.livello <> 'easy_beach'
      group by gi.iscritto_id) x
where x.iscritto_id = i.id and x.n > 1 and i.livello is distinct from x.alto;

-- Perta e Veroni (G16 e G32, ora entrambi Skill) e Rossini: Skill.
update iscritti set livello = 'skill'
where livello is null and (lower(cognome), lower(nome)) in (('perta', 'simone'), ('veroni', 'matteo'), ('rossini', 'giovanni'));

-- Controllo
select 'G32' cosa, (select livello::text || ', ' || count(gi.*) || ' iscritti' from gruppi g left join gruppi_iscritti gi on gi.gruppo_id = g.id where g.codice = 'G32' group by g.livello) dettaglio
union all select 'U01', (select coalesce(c.nome, 'senza allenatore') from gruppi g left join coach c on c.id = g.coach_id where g.codice = 'U01')
union all select 'Ansaloni', (select string_agg(a.al::text, ', ') from abbonamenti a join iscritti i on i.id = a.iscritto_id where lower(i.cognome) = 'ansaloni')
union all select 'ancora da verificare', (select count(*)::text from abbonamenti where da_verificare is not null)
union all select 'livelli doppi rimasti', (select count(*)::text from (select gi.iscritto_id from gruppi_iscritti gi join gruppi g on g.id = gi.gruppo_id join iscritti i on i.id = gi.iscritto_id
   where g.livello <> 'easy_beach' group by gi.iscritto_id, i.livello having count(distinct g.livello) > 1 and i.livello is distinct from max(g.livello)) z);
