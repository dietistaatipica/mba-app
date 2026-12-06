-- 43: correzione. Il rimborso su Stripe andava, ma l'app non riusciva a segnarlo (un nome di variabile uguale a una colonna).

create or replace function segna_rimborso(tipo text, id_richiesta uuid, rimborso text, motivo text default null) returns void
language plpgsql security definer set search_path = public as $$
declare r richieste_fipav%rowtype; chi_e text;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  select * into r from richieste_fipav where id = id_richiesta;
  if r.id is null then return; end if;
  select i.cognome || ' ' || i.nome into chi_e from iscritti i where i.id = r.iscritto_id;
  insert into rimborsi (tipo, iscritto_id, chi, importo, riferimento_pagamento, rimborso_stripe, fatto_da, motivo)
  values ('fipav', r.iscritto_id, chi_e, r.importo, r.riferimento_pagamento, rimborso, auth.uid(), nullif(trim(coalesce(motivo, '')), ''));
  delete from richieste_fipav where id = r.id;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Rimborso FIPAV fatto', format('%s: rimborsati %s euro sulla carta.', chi_e, r.importo));
end $$;
revoke execute on function segna_rimborso(text, uuid, text, text) from public, anon;
grant execute on function segna_rimborso(text, uuid, text, text) to authenticated;
