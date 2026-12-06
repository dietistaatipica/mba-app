-- 31 - Incassi del mese per la commercialista: ogni soldo entrato, con chi ha pagato, cosa, come e quando.
-- Si puo' rilanciare senza danni.

create or replace function incassi_del_mese(mese date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare da timestamptz; a timestamptz;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  da := (date_trunc('month', mese)::date)::timestamp at time zone 'Europe/Rome';
  a := ((date_trunc('month', mese) + interval '1 month')::date)::timestamp at time zone 'Europe/Rome';
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.quando, x.cognome, x.nome) from (
    -- rate e pagamenti dei corsi (anche il pagamento in unica soluzione e' una rata, la n. 1)
    select r.pagata_il as quando, 'Corso' as tipo,
      case when p.tipo = 'pak11' then 'Pak 11'
           else case p.formula::text when 'my6' then 'My6' when 'super8' then 'Super8' else initcap(p.formula::text) end
                || case p.frequenza when 1 then ' · 1 volta a settimana' when 2 then ' · 2 volte a settimana' else '' end
                || coalesce(' · ' || p.durata::text, '') end
        || ' · ' || to_char(ab.dal, 'DD/MM/YYYY') || '-' || to_char(ab.al, 'DD/MM/YYYY')
        || case when (select count(*) from rate z where z.abbonamento_id = ab.id) > 1
                then ' · rata ' || r.numero || ' di ' || (select count(*) from rate z where z.abbonamento_id = ab.id) else '' end as descrizione,
      ab.sede_id as sede, r.importo, r.metodo::text as metodo, r.riferimento_pagamento as riferimento,
      i.cognome, i.nome, i.codice_fiscale, i.nato_il, concat_ws(' ', i.via, i.civico) as indirizzo, i.cap, i.comune, i.provincia, i.email,
      i.genitore_nome
    from rate r join abbonamenti ab on ab.id = r.abbonamento_id join prodotti p on p.id = ab.prodotto_id join iscritti i on i.id = ab.iscritto_id
    where r.stato = 'pagata' and r.pagata_il >= da and r.pagata_il < a
    union all
    -- quota associativa pagata con l'iscrizione
    select pr.acquistata_il, 'Quota associativa', 'Tessera associativa stagione ' || extract(year from fine_stagione(pr.acquistata_il::date)) - 1 || '/' || extract(year from fine_stagione(pr.acquistata_il::date)),
      pr.sede_id, pr.tessera, pr.metodo::text, pr.riferimento_pagamento,
      i.cognome, i.nome, i.codice_fiscale, i.nato_il, concat_ws(' ', i.via, i.civico), i.cap, i.comune, i.provincia, i.email, i.genitore_nome
    from proposte pr join iscritti i on i.id = pr.iscritto_id
    where pr.stato = 'acquistata' and coalesce(pr.tessera, 0) > 0 and pr.acquistata_il >= da and pr.acquistata_il < a
    union all
    -- tornei e camp (una quota a persona; chi non e' iscritto alla scuola compare col nome scritto)
    select ie.pagata_il, initcap(e.tipo::text), e.nome || ' · ' || to_char(e.inizia at time zone 'Europe/Rome', 'DD/MM/YYYY'),
      e.sede_id, e.quota, ie.metodo::text, ie.riferimento_pagamento,
      coalesce(i.cognome, ie.nome_esterno), i.nome, i.codice_fiscale, i.nato_il, concat_ws(' ', i.via, i.civico), i.cap, i.comune, i.provincia, i.email, i.genitore_nome
    from iscrizioni_evento ie join eventi e on e.id = ie.evento_id left join iscritti i on i.id = ie.iscritto_id
    where ie.pagata and coalesce(e.quota, 0) > 0 and ie.pagata_il >= da and ie.pagata_il < a
    union all
    -- tesseramento FIPAV (pagato in app, o col bonifico confermato dal responsabile)
    select coalesce(f.gestita_il, f.creata_il), 'Tesseramento FIPAV', 'Tesseramento FIPAV ' || f.stagione,
      i.sede_id, f.importo, f.metodo::text, f.riferimento_pagamento,
      i.cognome, i.nome, i.codice_fiscale, i.nato_il, concat_ws(' ', i.via, i.civico), i.cap, i.comune, i.provincia, i.email, i.genitore_nome
    from richieste_fipav f join iscritti i on i.id = f.iscritto_id
    where (f.pagata or f.stato = 'confermata') and coalesce(f.gestita_il, f.creata_il) >= da and coalesce(f.gestita_il, f.creata_il) < a
  ) x), '[]'::jsonb);
end $$;
revoke execute on function incassi_del_mese(date) from public, anon;
grant execute on function incassi_del_mese(date) to authenticated;
