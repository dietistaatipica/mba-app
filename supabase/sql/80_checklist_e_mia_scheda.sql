-- 80. CHECKLIST SPUNTABILI, "LA MIA SCHEDA" PER IL RESPONSABILE
-- 1) Le cose da fare hanno una checklist: voci da spuntare (le schede di Trello con ☐/✓ diventano voci vere).
-- 2) Il responsabile senza scheda iscritto può crearsela (o collegare quella che ha già con la sua email),
--    così vede l'area iscritto come la vedono gli altri.
-- Si può rieseguire senza danni.

alter table compiti add column if not exists checklist jsonb not null default '[]'::jsonb;

-- Una volta sola: dalle note (☐ da fare, ✓/✔ fatto) nascono le voci; la nota tiene il resto, senza le righe tecniche di Trello.
update compiti c set checklist = x.voci, nota = nullif(x.resto, '')
from (
  select c2.id,
    coalesce((select jsonb_agg(jsonb_build_object('t', trim(regexp_replace(l, '^\s*(☐|✓|✔|-\s*\[[ xX]\]|-|•)\s*', '')),
                                                   'f', l ~ '^\s*(✓|✔|-\s*\[[xX]\])') order by n)
              from regexp_split_to_table(c2.nota, E'\n') with ordinality as t(l, n)
              where l ~ '^\s*(☐|✓|✔|-\s*\[[ xX]\]|-|•)\s*\S'), '[]'::jsonb) as voci,
    trim(coalesce((select string_agg(l, E'\n' order by n)
              from regexp_split_to_table(c2.nota, E'\n') with ordinality as t(l, n)
              where not l ~ '^\s*(☐|✓|✔|-\s*\[[ xX]\]|-|•)\s*\S' and trim(l) <> '' and trim(l) !~ '^Da Trello' and trim(l) !~ '^https?://(www\.)?trello\.com'), '')) as resto
  from compiti c2
  where c2.checklist = '[]'::jsonb and c2.nota ~ '(☐|✓|✔|\[[ xX]\]|(^|\n)\s*[-•]\s)'
) x
where c.id = x.id and jsonb_array_length(x.voci) > 0;

-- Le righe tecniche di Trello ("Da Trello (…)" e il link) non servono più: via dalle note.
update compiti set nota = nullif(trim(regexp_replace(regexp_replace(nota, '(^|\n)\s*Da Trello \([^)]*\)\s*', E'\n', 'g'), '(^|\n)\s*https?://(www\.)?trello\.com/\S*\s*', E'\n', 'g')), '')
where nota ~ '(Da Trello \(|trello\.com/)';

create or replace function compiti_lista() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; me uuid := mio_collaboratore_id();
begin
  if auth.uid() is null or (ruolo_corrente() is distinct from 'admin' and ruolo_corrente() is distinct from 'coach' and me is null) then raise exception 'Area riservata alla squadra'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'titolo', c.titolo, 'nota', c.nota, 'scade_il', c.scade_il, 'assegnato_a', c.assegnato_a,
      'assegnato_nome', k.nome, 'privato', c.privato, 'ripeti', c.ripeti, 'fatto_il', c.fatto_il, 'creato_il', c.creato_il,
      'mio', c.assegnato_a = me or me = any(c.coinvolti) or (c.assegnato_a is null and c.creato_da = auth.uid()), 'scritto_da_me', c.creato_da = auth.uid(),
      'coinvolti', c.coinvolti, 'coinvolti_nomi', (select coalesce(jsonb_agg(x.nome order by x.nome), '[]'::jsonb) from collaboratori x where x.id = any(c.coinvolti)),
      'etichetta', c.etichetta, 'in_ritardo', c.fatto_il is null and c.scade_il < oggi, 'automatico', c.chiave is not null and c.chiave not like 'trello:%', 'da_trello', c.chiave like 'trello:%', 'checklist', coalesce(c.checklist, '[]'::jsonb))
      order by (c.fatto_il is not null), c.scade_il nulls last, c.creato_il)
    from compiti c left join collaboratori k on k.id = c.assegnato_a
    where compito_visibile(c) and (c.fatto_il is null or c.fatto_il > now() - interval '14 days')), '[]'::jsonb);
end $$;

-- Spunta o cambia le voci della checklist. Può chi può spuntare la cosa da fare.
create or replace function compito_checklist(compito uuid, voci jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c compiti%rowtype; pulite jsonb;
begin
  select * into c from compiti where id = compito;
  if c.id is null or not compito_visibile(c) then raise exception 'Cosa da fare non trovata'; end if;
  if not (ruolo_corrente() = 'admin' or ha_permesso('tutte_le_cose_da_fare') or c.creato_da = auth.uid()
          or c.assegnato_a = mio_collaboratore_id() or mio_collaboratore_id() = any(c.coinvolti) or c.assegnato_a is null) then
    raise exception 'Non puoi cambiare questa checklist';
  end if;
  if jsonb_typeof(coalesce(voci, '[]'::jsonb)) <> 'array' then raise exception 'Checklist non valida'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('t', left(trim(v ->> 't'), 200), 'f', coalesce((v ->> 'f')::boolean, false)) order by n), '[]'::jsonb) into pulite
  from jsonb_array_elements(coalesce(voci, '[]'::jsonb)) with ordinality as x(v, n)
  where nullif(trim(v ->> 't'), '') is not null;
  if jsonb_array_length(pulite) > 60 then raise exception 'Troppe voci'; end if;
  update compiti set checklist = pulite where id = compito;
  return pulite;
end $$;

-- Il responsabile senza scheda iscritto: collega quella con la sua email, oppure ne crea una.
create or replace function crea_mia_scheda() returns uuid
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); mail text; nome_k text; s uuid;
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  if io is not null then return io; end if;
  select lower(email) into mail from auth.users where id = auth.uid();
  select i.id into s from iscritti i where i.utente_id is null and lower(i.email) = mail order by i.creato_il limit 1;
  if s is not null then update iscritti set utente_id = auth.uid() where id = s; return s; end if;
  select k.nome into nome_k from collaboratori k where k.id = mio_collaboratore_id();
  insert into iscritti (utente_id, nome, cognome, email, sede_id)
  values (auth.uid(), coalesce(split_part(nome_k, ' ', 1), 'Responsabile'), coalesce(nullif(substr(nome_k, length(split_part(nome_k, ' ', 1)) + 2), ''), 'MBA'), mail, 'modena')
  returning id into s;
  return s;
end $$;

do $$ declare f text; begin
  foreach f in array array['compiti_lista()', 'compito_checklist(uuid, jsonb)', 'crea_mia_scheda()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
