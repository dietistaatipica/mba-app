-- App MBA - Strumenti del responsabile (dopo i file 1-5)

-- Rinnovo pagato in sede (bonifico, Satispay, contanti, POS): crea l'abbonamento del secondo quadrimestre
-- e lo segna come pagato, in un colpo solo. Lo puo' usare solo il responsabile.
create or replace function rinnova_in_sede(abbonamento uuid, come metodo_pag, importo_pagato numeric default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare a abbonamenti%rowtype; listino_ora numeric; promo promozioni%rowtype; prezzo_finale numeric; nuovo uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile puo'' registrare un pagamento in sede'; end if;
  if come in ('sepa', 'carta') then raise exception 'Carta e addebito sul conto si pagano dall''app, non in sede'; end if;
  select * into a from abbonamenti where id = abbonamento;
  if a.id is null then raise exception 'Abbonamento non trovato'; end if;
  if exists (select 1 from abbonamenti n where n.iscritto_id = a.iscritto_id and n.blocco_id = '2026-27-2') then
    raise exception 'Questa persona ha gia'' rinnovato';
  end if;
  select l.prezzo into listino_ora from listino l where l.prodotto_id = a.prodotto_id and l.sede_id = a.sede_id;
  select * into promo from promozioni p
    where p.attiva and p.blocco_id = '2026-27-2' and now() between p.dal and p.al order by p.dal desc limit 1;
  prezzo_finale := coalesce(importo_pagato,
    greatest(0, round(listino_ora - coalesce(promo.sconto_euro, 0) - listino_ora * coalesce(promo.sconto_percento, 0) / 100)));
  if prezzo_finale is null or prezzo_finale < 0 then raise exception 'Importo non valido'; end if;

  insert into abbonamenti (iscritto_id, prodotto_id, sede_id, blocco_id, dal, al, prezzo, metodo, promozione_id, a_rate, origine)
  values (a.iscritto_id, a.prodotto_id, a.sede_id, '2026-27-2', date '2027-01-25', date '2027-05-17', prezzo_finale, come, promo.id, false, 'rinnovo in sede')
  returning id into nuovo;
  insert into rate (abbonamento_id, numero, importo, stato, pagata_il, metodo)
  values (nuovo, 1, prezzo_finale, 'pagata', now(), come);
  return nuovo;
end $$;
revoke execute on function rinnova_in_sede(uuid, metodo_pag, numeric) from public;
grant execute on function rinnova_in_sede(uuid, metodo_pag, numeric) to authenticated;

-- Annulla un rinnovo registrato per sbaglio. Solo quelli segnati in sede: i pagamenti fatti in app non si toccano da qui.
create or replace function annulla_rinnovo_in_sede(rinnovo uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile puo'' annullare un rinnovo'; end if;
  if exists (select 1 from rate r where r.abbonamento_id = rinnovo and r.riferimento_pagamento is not null) then
    raise exception 'Questo rinnovo e'' stato pagato in app: non si annulla da qui';
  end if;
  delete from abbonamenti where id = rinnovo and blocco_id = '2026-27-2' and origine = 'rinnovo in sede';
  if not found then raise exception 'Rinnovo in sede non trovato'; end if;
end $$;
revoke execute on function annulla_rinnovo_in_sede(uuid) from public;
grant execute on function annulla_rinnovo_in_sede(uuid) to authenticated;

-- Una sola promozione accesa per volta sullo stesso blocco: due insieme raddoppierebbero le righe dei rinnovi.
create or replace function una_promo_per_volta() returns trigger
language plpgsql as $$
begin
  if new.attiva and exists (select 1 from promozioni p where p.id <> new.id and p.attiva and p.blocco_id = new.blocco_id
                            and p.dal < new.al and new.dal < p.al) then
    raise exception 'C''e'' gia'' una promozione accesa in quelle date: spegnila o cambia le date';
  end if;
  return new;
end $$;
create trigger promozioni_una_per_volta before insert or update on promozioni
for each row execute function una_promo_per_volta();
