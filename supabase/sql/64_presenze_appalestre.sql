-- App MBA - Presenze portate da APPpalestre (21 settembre - 30 novembre 2026). Si puo' rieseguire.
-- Le disdette portate da APPpalestre restano nello storico, ma danno un recupero solo se APPpalestre lo dava ancora:
-- le altre sono segnate "recupero_chiuso" (recupero gia' usato o non dovuto).
-- I dati veri (nomi e presenze) sono nel file 65_presenze_appalestre_dati, tenuto fuori dal repository.

alter table presenze add column if not exists recupero_chiuso boolean not null default false;   -- disdetta che non da' (piu') un recupero

create or replace function recuperi_da_usare(iscritto uuid, per_il date default null) returns table (lezione_id uuid, formula formula, livello livello, scade_il date)
language sql stable security definer set search_path = public as $$
  select l.id, g.formula, g.livello, b.finisce_il
  from presenze p join lezioni l on l.id = p.lezione_id join gruppi g on g.id = l.gruppo_id join blocchi b on b.id = l.blocco_id
  where p.iscritto_id = iscritto and p.stato in ('annullato_da_iscritto', 'annullato_da_scuola') and not p.recupero and not p.recupero_chiuso
    and b.finisce_il >= coalesce(per_il, (now() at time zone 'Europe/Rome')::date)
    and not exists (select 1 from presenze r where r.iscritto_id = iscritto and r.recupero and r.recupero_di = l.id)
    and not p.prova and not p.ingresso
    and not (pak_attivo(iscritto, l.giorno) is not null and not exists (
      select 1 from abbonamenti a2 join prodotti p2 on p2.id = a2.prodotto_id
      where a2.iscritto_id = iscritto and p2.tipo = 'abbonamento' and l.giorno between a2.dal and a2.al))
  order by l.giorno
$$;
revoke execute on function recuperi_da_usare(uuid, date) from public;

select 'ok' as fatto, (select count(*) from presenze where recupero_chiuso) as disdette_chiuse;
