-- 76. EMAIL DEL MATTINO PIÙ ORDINATE
-- Le email automatiche ora sono divise in sezioni con un titolo (IN RITARDO, OGGI, DOMANI, NUOVI E PROVE, AVVISI...)
-- e ogni cosa è su una riga sua, con i dettagli sotto ("– ..."), invece che tutto attaccato con i puntini.
-- Vale per: "Le tue cose da fare", "Oggi tocca a te" (responsabile) e "Le scadenze della squadra".
-- Si può rieseguire senza danni.

-- I dettagli di una cosa da fare, una riga per punto, sotto il titolo (senza la riga tecnica "Da Trello (...)").
create or replace function righe_nota(nota text) returns text
language sql immutable as $$
  select coalesce(string_agg(E'\n   – ' || regexp_replace(trim(l), '^[☐☑✔-]\s*', ''), '' order by n), '')
  from regexp_split_to_table(coalesce(nota, ''), E'\n') with ordinality as t(l, n)
  where trim(l) <> '' and trim(l) !~ '^Da Trello' and trim(l) !~ '^https?://(www\.)?trello\.com'
$$;

create or replace function giro_del_mattino() returns jsonb
language plpgsql security definer set search_path = public, auth as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; r record; d jsonb; q record; testo text; n_compiti int := 0; n_riep int := 0; n_sol int := 0; n_chiama int := 0;
  davis uuid := (select id from collaboratori where lower(email) = 'mutinabeachacademy@gmail.com' limit 1);
begin
  -- a) a ogni persona della squadra: le sue cose da fare scadute, di oggi e di domani
  for r in select k.id, k.nome, k.email, count(*) as quante,
             string_agg('• ' || c.titolo || ' (era per ' || to_char(c.scade_il, 'DD/MM') || ')' || righe_nota(c.nota), E'\n' order by c.scade_il) filter (where c.scade_il < oggi) as ritardo,
             string_agg('• ' || c.titolo || righe_nota(c.nota), E'\n' order by c.titolo) filter (where c.scade_il = oggi) as adesso,
             string_agg('• ' || c.titolo || righe_nota(c.nota), E'\n' order by c.titolo) filter (where c.scade_il = oggi + 1) as domani
           from compiti c join collaboratori k on (k.id = c.assegnato_a or k.id = any(c.coinvolti))
           where k.attivo and k.email is not null and c.fatto_il is null and c.scade_il <= oggi + 1 and (not c.privato or c.creato_da = (select u.id from auth.users u where lower(u.email) = lower(k.email)))
           group by k.id, k.nome, k.email loop
    if promemoria_uno('compiti', r.id || ':' || oggi, r.email, split_part(r.nome, ' ', 1), 'Le tue cose da fare: ' || r.quante,
        format(E'Ciao %s,\necco le tue cose da fare.\n%s%s%s\nQuando ne fai una, spuntala nell''app alla voce "Cose da fare".', split_part(r.nome, ' ', 1),
          case when r.ritardo is not null then E'\n❗ IN RITARDO\n' || r.ritardo || E'\n' else '' end,
          case when r.adesso is not null then E'\n👉 OGGI\n' || r.adesso || E'\n' else '' end,
          case when r.domani is not null then E'\n📅 DOMANI\n' || r.domani || E'\n' else '' end)) then n_compiti := n_compiti + 1; end if;
  end loop;

  -- b) solleciti delle rate: secondo avviso dopo 7 giorni; dopo 14 giorni diventa una cosa da fare per Davis (telefonata)
  for r in select ra.id, ra.numero, ra.importo, ra.scade_il, (oggi - ra.scade_il) as passati, i.email, i.nome, i.cognome, i.cellulare, (select count(*) from rate t where t.abbonamento_id = a.id) as di
      from rate ra join abbonamenti a on a.id = ra.abbonamento_id join iscritti i on i.id = a.iscritto_id
      where a.a_rate and ra.stato <> 'pagata' and ra.riferimento_pagamento is null and ra.scade_il is not null and (oggi - ra.scade_il) in (7, 14) loop
    if r.passati = 7 then
      if promemoria_uno('rata', r.id || ':-7', r.email, r.nome, format('Secondo avviso: rata %s di %s non pagata', r.numero, r.di),
          format(E'Ciao %s,\nla rata %s di %s del tuo corso (%s euro), scaduta %s, risulta ancora da pagare.\nPuoi pagarla dall''app, alla voce "Le tue rate", oppure in sede. Se hai già pagato, scrivici: sistemiamo noi.',
            r.nome, r.numero, r.di, replace(to_char(r.importo, 'FM999990.00'), '.', ','), data_it(r.scade_il))) then n_sol := n_sol + 1; end if;
    else
      insert into compiti (titolo, nota, scade_il, assegnato_a, chiave)
      values (format('Chiamare %s %s: rata non pagata', r.nome, r.cognome),
              format('Rata %s di %s, %s euro, scaduta %s. Due email di sollecito già partite.%s', r.numero, r.di, replace(to_char(r.importo, 'FM999990.00'), '.', ','), data_it(r.scade_il), coalesce(' Cellulare ' || r.cellulare || '.', '')),
              oggi, davis, 'rata:' || r.id) on conflict (chiave) do nothing;
      if found then n_chiama := n_chiama + 1; end if;
    end if;
  end loop;

  -- c) "Oggi tocca a te" a chi lo vuole (dopo aver creato i compiti automatici)
  for r in select u.id, lower(u.email) as email, coalesce(i.nome, k.nome, 'Davis') as nome
           from riepilogo_mattino m join utenti t on t.id = m.utente_id and t.ruolo = 'admin' join auth.users u on u.id = m.utente_id
           left join iscritti i on i.utente_id = u.id left join coach k on k.utente_id = u.id loop
    d := oggi_dati(r.id); testo := '';
    for q in select coalesce(s.titolo, '📌 ALTRO') as sez, string_agg(
                 case when (x.v->>'urgente')::boolean then '❗ ' else '• ' end || (x.v->>'titolo')
                 || coalesce((select string_agg(E'\n   – ' || trim(p), '' order by k) from unnest(string_to_array(nullif(trim(x.v->>'testo'), ''), ' · ')) with ordinality as t(p, k)), ''),
                 E'\n' order by (x.v->>'urgente')::boolean desc, x.k) as righe
             from jsonb_array_elements(d->'voci') with ordinality as x(v, k)
             left join (values ('oggi', 1, '👉 DA FARE OGGI'), ('nuovi', 2, '🙋 NUOVI E PROVE'), ('avvisi', 3, '🔔 AVVISI'), ('lezioni', 4, '🏐 LEZIONI'),
                          ('pagamenti', 5, '💶 PAGAMENTI'), ('rinnovi', 6, '🔁 RINNOVI'), ('iscritti', 7, '👥 ISCRITTI'), ('fipav', 8, '🏆 FIPAV'), ('gruppi', 9, '📋 GRUPPI'))
                  as s(chiave, ordine, titolo) on s.chiave = coalesce(x.v->>'sezione', 'oggi')
             group by s.titolo, s.ordine order by coalesce(s.ordine, 99) loop
      testo := testo || E'\n' || q.sez || E'\n' || q.righe || E'\n';
    end loop;
    if testo <> '' and promemoria_uno('riepilogo', r.id || ':' || oggi, r.email, split_part(r.nome, ' ', 1), 'Oggi tocca a te: ' || jsonb_array_length(d->'voci') || case when jsonb_array_length(d->'voci') = 1 then ' cosa' else ' cose' end,
        format(E'Buongiorno %s,\necco cosa ti aspetta oggi, in ordine.\n%s\nApri l''app, sezione "Oggi": da lì arrivi a ogni cosa con un tocco.\nTutto il resto lo sta facendo l''app.', split_part(r.nome, ' ', 1), testo)) then n_riep := n_riep + 1; end if;
  end loop;
  return jsonb_build_object('compiti', n_compiti, 'riepiloghi', n_riep, 'solleciti', n_sol, 'da_chiamare', n_chiama);
end $$;
revoke execute on function giro_del_mattino() from public, anon, authenticated;

-- Ogni mattina, a chi ha "email_scadenze": le scadenze di tutta la squadra.
create or replace function manda_scadenze_squadra() returns int
language plpgsql security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; k record; ritardo text; adesso text; presto text; n int := 0;
begin
  select string_agg('• ' || c.titolo || ' (era per ' || to_char(c.scade_il, 'DD/MM') || E')\n   – ' || coalesce(p.nome, 'tutta la squadra'), E'\n' order by c.scade_il) into ritardo
  from compiti c left join collaboratori p on p.id = c.assegnato_a where c.fatto_il is null and not c.privato and c.scade_il < oggi;
  select string_agg('• ' || c.titolo || E'\n   – ' || coalesce(p.nome, 'tutta la squadra'), E'\n' order by c.titolo) into adesso
  from compiti c left join collaboratori p on p.id = c.assegnato_a where c.fatto_il is null and not c.privato and c.scade_il = oggi;
  select string_agg('• ' || to_char(c.scade_il, 'DD/MM') || ' · ' || c.titolo || E'\n   – ' || coalesce(p.nome, 'tutta la squadra'), E'\n' order by c.scade_il, c.titolo) into presto
  from compiti c left join collaboratori p on p.id = c.assegnato_a where c.fatto_il is null and not c.privato and c.scade_il between oggi + 1 and oggi + 7;
  if ritardo is null and adesso is null and presto is null then return 0; end if;
  for k in select id, nome, email from collaboratori where attivo and email is not null and 'email_scadenze' = any(permessi) loop
    if promemoria_uno('scadenze', k.id || ':' || oggi, k.email, split_part(k.nome, ' ', 1), 'Le scadenze della squadra',
        format(E'Ciao %s,\necco le scadenze di tutta la squadra MBA, con chi le deve fare.\n%s%s%s\nLe trovi tutte nell''app, alla voce "Cose da fare" → "Tutte".',
          split_part(k.nome, ' ', 1),
          case when ritardo is not null then E'\n❗ IN RITARDO\n' || ritardo || E'\n' else '' end,
          case when adesso is not null then E'\n👉 OGGI\n' || adesso || E'\n' else '' end,
          case when presto is not null then E'\n📅 PROSSIMI 7 GIORNI\n' || presto || E'\n' else '' end)) then n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke execute on function manda_scadenze_squadra() from public, anon, authenticated;
