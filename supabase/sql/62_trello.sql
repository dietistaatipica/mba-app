-- App MBA - 62. Le schede della bacheca Trello "MBA Planner" diventano "Cose da fare" nell'app (dopo il file 61).
-- Si puo' rieseguire: le schede gia' importate non si duplicano (chiave trello:...).
-- Persone: Mutina Beach Academy e davis krumins = Davis, Luca B9 = Biga, Claudio Rocco = Claudio, Massimiliano Guerra = Max, Lola = Lorena.

drop table if exists trello_carte; drop table if exists trello_persone;
create temp table trello_carte (chiave text, titolo text, nota text, scade_il date, etichetta text, persone text[]);
insert into trello_carte values
('trello:QU9OgcgR', 'Comunicazione su cambiamento qualificazioni alle finals', '☐ preparare e inviare comunicaz
✓ confronto su cosa scrivere
Da Trello (Da pianificare)
https://trello.com/c/QU9OgcgR', '2027-01-07'::date, 'Club Series', array['BIGA','DAVIS']::text[]),
('trello:FW8pGwk9', 'Sistemare linktree', 'Da Trello (Da pianificare)
https://trello.com/c/FW8pGwk9', '2027-01-07'::date, null, array['DAVIS']::text[]),
('trello:2nLzA6ko', 'Lanciare promo early bird rinnovo corsi (dal 24 gennaio)', 'Uscire con la promozione early bird per il rinnovo dei corsi che ripartono dal 24 gennaio 2027.
Scadenza: entro l''ultima settimana di corsi della stagione 2026, cioè entro lunedì 21 dicembre 2026.

Da definire: sconto/vantaggio early bird, durata della promo, canali (community WhatsApp, Instagram, a
Da Trello (Da fare)
https://trello.com/c/2nLzA6ko', '2026-12-21'::date, null, array['DAVIS']::text[]),
('trello:cga30p9x', 'Pubblicare video Ricky + Davis', 'Da Trello (Da fare)
https://trello.com/c/cga30p9x', '2026-11-23'::date, 'Social', array['LORENA','DAVIS']::text[]),
('trello:8qmDMT2z', 'Managing 1 tappa CS serie', '☐ distinte
☐ delagati
☐ coach
Da Trello (Da fare)
https://trello.com/c/8qmDMT2z', '2026-12-13'::date, 'Club Series', array['BIGA','DAVIS']::text[]),
('trello:RUokbEvj', 'Comunicazione Social CS Serie A/B', '☐ locandine concentramenti
☐ sollecito materiale social
☐ location dei team
☐ ranking team
☐ programmazione dirette
Da Trello (Da fare)
https://trello.com/c/RUokbEvj', '2026-12-09'::date, 'Club Series', array['LORENA','DAVIS']::text[]),
('trello:RbAFR163', 'Organizzazione Eventi e Camp per primavera/estate 2027', 'Da Trello (Backlog)
https://trello.com/c/RbAFR163', null::date, 'Eventi e camp', array[]::text[]),
('trello:abuxi1l5', 'Programmazione Tornei 2027', 'Da Trello (Backlog)
https://trello.com/c/abuxi1l5', '2026-12-18'::date, 'Tornei', array['BIGA','CLAUDIO','MAX','LORENA','DAVIS']::text[]),
('trello:yK9y08bL', 'Organizzazione tornei MBA 2027 Q1', '☐ incrociare calendario club series
☐ sentire Roberto
☐ sentire Cherry
Da Trello (Da pianificare)
https://trello.com/c/yK9y08bL', '2026-12-14'::date, 'Tornei', array['CLAUDIO','BIGA']::text[]),
('trello:obRXR95a', 'Managing 2 tappa CS promo', '☐ distinte
☐ delagati
☐ coach
Da Trello (Da pianificare)
https://trello.com/c/obRXR95a', '2027-01-24'::date, 'Club Series', array['BIGA']::text[]),
('trello:i3zUbjCA', 'Proposte per settimana 1-11/1', 'Da Trello (Da pianificare)
https://trello.com/c/i3zUbjCA', '2026-12-08'::date, 'Amministrazione', array['BIGA','MAX','DAVIS']::text[]),
('trello:E7PTdnHB', 'Pubblicare video torneo di natale 2', 'Da Trello (Da fare)
https://trello.com/c/E7PTdnHB', '2026-11-30'::date, 'Social', array['LORENA']::text[]),
('trello:HFGLN064', 'Gestione torneo di natale', '☐ controllo iscrizioni
☐ premi
☐ formula
Da Trello (Da fare)
https://trello.com/c/HFGLN064', null::date, 'Tornei', array['BIGA','DAVIS']::text[]),
('trello:qOJoasiY', 'Pubblicare foto e video coach', 'Da Trello (Da fare)
https://trello.com/c/qOJoasiY', '2026-12-02'::date, 'Social', array['LORENA']::text[]),
('trello:HdBipzF6', 'Prenota campo per coach', 'Da Trello (Da fare)
https://trello.com/c/HdBipzF6', '2026-12-11'::date, 'Altro', array['DAVIS']::text[]),
('trello:bBQgW2KU', 'Verifica ed eventuale modifica corsisti su gruppi whatsapp', 'Da Trello (In corso)
https://trello.com/c/bBQgW2KU', '2026-12-11'::date, 'Amministrazione', array['MAX','CLAUDIO','BIGA','DAVIS']::text[]),
('trello:T97dJVlx', 'Consegna panta e canotta MBA per Series dal fornitore', '☐ consegna effettuata
☐ organizza distribuzione per CS
☐ prepara file con nome-taglia
Da Trello (In corso)
https://trello.com/c/T97dJVlx', '2026-12-04'::date, 'Marketing', array['DAVIS']::text[]),
('trello:0RCJcHOi', 'Controllo prenotazioni app gruppo super8 del martedì delle 18:30', '☐ aggiungere prenotazioni fino alla terza sett di gennaio
☐ chiedere check ai ragazzi nel gruppo
☐ sistemare prenotazioni martedì 1/12
Da Trello (In corso)
https://trello.com/c/0RCJcHOi', '2026-12-08'::date, 'Segreteria', array['BIGA']::text[]),
('trello:5A0kW0Zp', 'Doppiare video Ricky + Davis', 'Da Trello (In corso)
https://trello.com/c/5A0kW0Zp', '2026-11-25'::date, 'Social', array['LORENA']::text[]),
('trello:m9zuCZPt', 'Comunication torneo di natale', '✓ rilancio post iscrizione
✓ girare video promo
☐ post con dettagli torneo
Da Trello (In corso)
https://trello.com/c/m9zuCZPt', '2026-12-18'::date, 'Social', array['LORENA']::text[]);

create temp table trello_persone (sigla text, collaboratore uuid);
insert into trello_persone select 'DAVIS', (select id from collaboratori where attivo and (lower(email) = 'mutinabeachacademy@gmail.com' or coach_id in (select id from coach where nome ilike 'davis%')) order by (lower(email) = 'mutinabeachacademy@gmail.com') desc nulls last limit 1);
insert into trello_persone select 'BIGA', (select id from collaboratori where attivo and coach_id in (select id from coach where nome ilike 'biga%' or cognome ilike 'bigarelli%') limit 1);
insert into trello_persone select 'CLAUDIO', (select id from collaboratori where attivo and coach_id in (select id from coach where nome ilike 'claudio%' or cognome ilike 'rocco%') limit 1);
insert into trello_persone select 'MAX', (select id from collaboratori where attivo and coach_id in (select id from coach where nome ilike 'max%' or cognome ilike 'guerra%') limit 1);
insert into trello_persone select 'LORENA', (select id from collaboratori where attivo and lower(email) = 'lorena@esempio.it' limit 1);

insert into compiti (chiave, titolo, nota, scade_il, etichetta, assegnato_a, coinvolti, creato_da)
select t.chiave, t.titolo, t.nota, t.scade_il, t.etichetta,
       (select p.collaboratore from unnest(t.persone) with ordinality u(s, n) join trello_persone p on p.sigla = u.s where p.collaboratore is not null order by u.n limit 1),
       coalesce((select array_agg(p.collaboratore order by u.n) from unnest(t.persone) with ordinality u(s, n) join trello_persone p on p.sigla = u.s
                 where p.collaboratore is not null and u.n > (select min(u2.n) from unnest(t.persone) with ordinality u2(s, n) join trello_persone p2 on p2.sigla = u2.s where p2.collaboratore is not null)), '{}'),
       (select t2.id from utenti t2 join auth.users u on u.id = t2.id where lower(u.email) = 'mutinabeachacademy@gmail.com' limit 1)
from trello_carte t
on conflict (chiave) do nothing;

select (select count(*) from compiti where chiave like 'trello:%') as importate,
       (select string_agg(sigla, ', ') from trello_persone where collaboratore is null) as persone_non_trovate;
