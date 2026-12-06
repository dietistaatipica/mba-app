-- 44: due correzioni.
-- 1) Il premio di Luca (compensi del mese) dava errore "dal is ambiguous".
-- 2) Le tessere ASI sono state caricate dentro la cartella "tessere-asi-2026-27": l'app ora le trova anche li'.

create or replace function compensi_del_mese(mese date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id(); dal date := date_trunc('month', mese)::date; al date := (date_trunc('month', mese) + interval '1 month')::date;
        incassi numeric;
begin
  if r is null or r not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  select coalesce(sum(t.importo), 0) into incassi from rate t
  where t.abbonamento_id in (select ab.id from abbonamenti ab join prodotti pd on pd.id = ab.prodotto_id where pd.tipo in ('abbonamento', 'pak11'))   -- solo corsi
    and t.stato = 'pagata' and (t.pagata_il at time zone 'Europe/Rome')::date >= dal and (t.pagata_il at time zone 'Europe/Rome')::date < al;
  return coalesce((select jsonb_agg(y.j || jsonb_build_object('voci', y.voci || y.auto, 'importo_voci', y.importo_voci + coalesce((select sum((a ->> 'importo')::numeric) from jsonb_array_elements(y.auto) a), 0)) order by y.nome)
  from (select x.*, coalesce((select jsonb_agg(v) from (
          select jsonb_build_object('id', null, 'automatica', true, 'giorno', al - 1, 'importo', round(incassi * x.pct / 100, 2),
                 'descrizione', format('Premio %s%% sugli incassi dei corsi del mese (%s euro)', replace(rtrim(rtrim(x.pct::text, '0'), '.'), '.', ','), replace(to_char(incassi, 'FM999999990.00'), '.', ','))) as v
          where x.pct is not null and x.pct > 0 and extract(month from dal) <> 8
          union all
          select jsonb_build_object('id', null, 'automatica', true, 'giorno', al - 1, 'importo', x.forfait * x.giorni_singoli,
                 'descrizione', format('Forfait %s euro per %s %s con un solo allenamento', replace(to_char(x.forfait, 'FM9990.00'), '.', ','), x.giorni_singoli, case when x.giorni_singoli = 1 then 'giornata' else 'giornate' end))
          where x.forfait is not null and x.forfait > 0 and x.giorni_singoli > 0) z), '[]'::jsonb) as auto
    from (
    select c.nome, c.premio_incassi_pct as pct, c.forfait_giorno_singolo as forfait,
      (select count(*) from (select l.giorno from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al
                             and coalesce(l.coach_effettivo_id, g.coach_id) = c.id group by l.giorno having count(*) = 1) s) as giorni_singoli,
      coalesce((select sum(v.importo) from voci_compenso v where v.coach_id = c.id and v.giorno >= dal and v.giorno < al), 0) as importo_voci,
      coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'giorno', v.giorno, 'importo', v.importo, 'descrizione', v.descrizione) order by v.giorno)
                from voci_compenso v where v.coach_id = c.id and v.giorno >= dal and v.giorno < al), '[]'::jsonb) as voci,
      jsonb_build_object('coach_id', c.id, 'nome', c.nome,
      'compenso_ora', (select cc.a_lezione from compensi_coach cc where cc.coach_id = c.id and cc.valido_dal <= least(al - 1, (now() at time zone 'Europe/Rome')::date) order by cc.valido_dal desc limit 1),
      'lezioni', (select count(*) from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id),
      'sostituzioni', (select count(*) from lezioni l where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and l.coach_effettivo_id = c.id),
      'senza_compenso', (select count(*) from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id
                         and not exists (select 1 from compensi_coach cc where cc.coach_id = c.id and cc.valido_dal <= l.giorno)),
      'importo_lezioni', coalesce((select sum((select cc.a_lezione from compensi_coach cc where cc.coach_id = c.id and cc.valido_dal <= l.giorno order by cc.valido_dal desc limit 1))
                          from lezioni l join gruppi g on g.id = l.gruppo_id where l.stato = 'svolta' and l.giorno >= dal and l.giorno < al and coalesce(l.coach_effettivo_id, g.coach_id) = c.id), 0)) as j
    from coach c where c.attivo and (r = 'admin' or c.id = me)) x) y), '[]'::jsonb);
end $$;
revoke execute on function compensi_del_mese(date) from public, anon;
grant execute on function compensi_del_mese(date) to authenticated;

create or replace function mia_tessera_asi() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when i.tessera_asi_numero is null then null else jsonb_build_object(
    'nome', i.nome, 'cognome', i.cognome, 'codice_fiscale', upper(i.codice_fiscale), 'nato_il', i.nato_il, 'luogo_nascita', i.luogo_nascita,
    'numero', i.tessera_asi_numero,
    'stagione', case when i.tessera_asi_stagione ~ '^[0-9]{4}$' then i.tessera_asi_stagione || '/' || right((i.tessera_asi_stagione::int + 1)::text, 2) else i.tessera_asi_stagione end,
    'emessa_il', (i.tessera_asi_il at time zone 'Europe/Rome')::date,
    'valida_fino', case when i.tessera_asi_stagione ~ '^[0-9]{4}$' then make_date(i.tessera_asi_stagione::int + 1, 8, 31) end,
    'tipo', coalesce(i.tessera_asi_tipo, 'B'), 'qualifica', coalesce(i.tessera_asi_qualifica, 'Atleta'),
    'disciplina', 'Beach volley', 'settore', 'Settore Beach Volley',
    'societa', 'Mutina Beach Academy SSDaRL', 'codice_affiliato', coalesce(asi_valore('asi_codice_affiliazione'), 'EMI-MO0283'),
    'pdf', coalesce((select o.name from storage.objects o where o.bucket_id = 'tessere-asi'
                     and (o.name = i.tessera_asi_numero || '.pdf' or o.name like '%/' || i.tessera_asi_numero || '.pdf') order by o.created_at desc limit 1), null)) end
  from iscritti i where i.id = mio_iscritto_id()
$$;

drop policy if exists "tessera asi: la propria" on storage.objects;
create policy "tessera asi: la propria" on storage.objects for select to authenticated
  using (bucket_id = 'tessere-asi' and (ruolo_corrente() = 'admin'
         or exists (select 1 from iscritti i where i.utente_id = auth.uid() and i.tessera_asi_numero is not null
                    and (name = i.tessera_asi_numero || '.pdf' or name like '%/' || i.tessera_asi_numero || '.pdf'))));

-- controllo: quante tessere trovano il loro PDF
select count(*) as tessere_con_pdf from iscritti i where exists (select 1 from storage.objects o where o.bucket_id = 'tessere-asi' and o.name like '%' || i.tessera_asi_numero || '.pdf');
