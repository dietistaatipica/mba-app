-- 40: tessera ASI visibile e scaricabile dall'iscritto, premio di Luca solo sugli incassi dei corsi,
-- stagione ASI scrivibile come 26/27. Dopo il file 39. Si puo' rilanciare.

alter table iscritti add column if not exists tessera_asi_tipo text;
alter table iscritti add column if not exists tessera_asi_qualifica text;

-- =========== 1. LA MIA TESSERA ASI (solo la propria)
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
    'societa', 'Mutina Beach Academy SSDaRL', 'codice_affiliato', coalesce(asi_valore('asi_codice_affiliazione'), 'EMI-MO0283')) end
  from iscritti i where i.id = mio_iscritto_id()
$$;
revoke execute on function mia_tessera_asi() from public, anon;
grant execute on function mia_tessera_asi() to authenticated;

-- =========== 2. PREMIO DI LUCA: solo incassi dei corsi (quadrimestrali, stagionali, Pak 11)
create or replace function compensi_del_mese(mese date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r ruolo := ruolo_corrente(); me uuid := mio_coach_id(); dal date := date_trunc('month', mese)::date; al date := (date_trunc('month', mese) + interval '1 month')::date;
        incassi numeric;
begin
  if r is null or r not in ('coach', 'admin') then raise exception 'Area riservata ad allenatori e responsabile'; end if;
  select coalesce(sum(t.importo), 0) into incassi from rate t
  join abbonamenti a on a.id = t.abbonamento_id join prodotti p on p.id = a.prodotto_id and p.tipo in ('abbonamento', 'pak11')   -- solo corsi
  where t.stato = 'pagata' and (t.pagata_il at time zone 'Europe/Rome')::date >= dal and (t.pagata_il at time zone 'Europe/Rome')::date < al;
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

-- =========== 3. STAGIONE ASI: accetta 26/27
create or replace function asi_imposta(attivo boolean, codice text, disciplina text, tipo text, qualifica text, stagione text) returns void
language plpgsql security definer set search_path = public as $$
declare c text := nullif(trim(coalesce(codice, '')), ''); d text := nullif(trim(coalesce(disciplina, '')), ''); t text := nullif(trim(coalesce(tipo, '')), ''); q text := nullif(trim(coalesce(qualifica, '')), ''); s text := nullif(trim(coalesce(stagione, '')), '');
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  -- "26/27" o "2026/27" diventano 2026: ASI chiama la stagione 2026/27 con l'anno in cui comincia
  if s ~ '^[0-9]{2}/[0-9]{2}$' then s := '20' || left(s, 2); elsif s ~ '^[0-9]{4}/[0-9]{2,4}$' then s := left(s, 4); end if;
  if t is not null and t not in ('C1', 'C', 'B', 'A', 'S', 'C1_GOLD', 'Calcio', 'LKR', 'KM', 'VOLONTARIO', 'CALCIO_TORNEI', 'K', 'VOLONTARIO_SPORT') then raise exception 'Tipo di tessera non valido'; end if;
  if q is not null and q not in ('A', 'D', 'S', 'T', 'U', 'V') then raise exception 'Qualifica non valida'; end if;
  if d is not null and d !~ '^[0-9]+$' then raise exception 'La disciplina e'' un numero: lo trovi con "Prova il collegamento"'; end if;
  if s is not null and s !~ '^[0-9]{4}$' then raise exception 'Scrivi la stagione come 2026/27 (o 2026)'; end if;
  if coalesce(attivo, false) and (c is null or d is null or t is null or q is null or s is null) then raise exception 'Per accendere la creazione delle tessere vanno compilati tutti i campi'; end if;
  insert into testi (chiave, valore) values ('asi_attivo', case when coalesce(attivo, false) then 'si' else 'no' end), ('asi_codice_affiliazione', coalesce(c, '')), ('asi_disciplina_id', coalesce(d, '')),
    ('asi_tipo_tessera', coalesce(t, '')), ('asi_qualifica', coalesce(q, '')), ('asi_stagione', coalesce(s, ''))
  on conflict (chiave) do update set valore = excluded.valore;
  insert into asi_registro (chi, azione, esito, dettaglio) values (auth.uid(), 'impostazioni', case when coalesce(attivo, false) then 'creazione ACCESA' else 'creazione spenta' end, format('affiliazione %s, disciplina %s, tessera %s, qualifica %s, stagione %s', c, d, t, q, s));
end $$;
revoke execute on function asi_imposta(boolean, text, text, text, text, text) from public, anon;
grant execute on function asi_imposta(boolean, text, text, text, text, text) to authenticated;
update testi set valore = '2026' where chiave = 'asi_stagione' and valore in ('26/27', '2026/27', '2026/2027');

-- controllo
select count(*) filter (where tessera_asi_numero is not null) as con_tessera_asi from iscritti;
