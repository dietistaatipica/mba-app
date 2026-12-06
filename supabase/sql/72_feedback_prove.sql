-- 72. FEEDBACK DELL'ALLENATORE SULLA LEZIONE DI PROVA
-- Sotto chi fa la prova gratuita l'allenatore scrive un commento breve per il responsabile.
-- La persona che ha fatto la prova NON lo vede mai: la tabella non è leggibile dagli iscritti,
-- si legge e si scrive solo con le funzioni qui sotto, che controllano il ruolo (allenatore o responsabile).
-- Si può rieseguire senza danni.

create table if not exists commenti_prova (
  iscritto_id uuid not null references iscritti(id) on delete cascade,
  lezione_id uuid not null references lezioni(id) on delete cascade,
  testo text not null,
  scritto_da text,
  scritto_il timestamptz not null default now(),
  primary key (iscritto_id, lezione_id)
);
alter table commenti_prova enable row level security;
-- nessuna regola di lettura: solo le funzioni "security definer" qui sotto possono leggerla
revoke all on commenti_prova from anon, authenticated;

-- L'allenatore (o il responsabile) salva o cambia il commento sulla prova. Testo vuoto = commento tolto.
create or replace function commenta_prova(iscritto uuid, gruppo uuid, giorno_lezione date, testo_dato text) returns void
language plpgsql security definer set search_path = public as $$
declare lez uuid; chi text;
begin
  if ruolo_corrente() is distinct from 'admin' and ruolo_corrente() is distinct from 'coach' then
    raise exception 'Solo allenatori e responsabile';
  end if;
  select l.id into lez from lezioni l where l.gruppo_id = gruppo and l.giorno = giorno_lezione;
  if lez is null or not exists (select 1 from presenze p where p.lezione_id = lez and p.iscritto_id = iscritto and p.prova) then
    raise exception 'In questa lezione la persona non ha una prova';
  end if;
  if nullif(trim(testo_dato), '') is null then
    delete from commenti_prova where iscritto_id = iscritto and lezione_id = lez;
    return;
  end if;
  select coalesce(c.nome, 'Responsabile') into chi from utenti u left join coach c on c.utente_id = u.id where u.id = auth.uid();
  insert into commenti_prova (iscritto_id, lezione_id, testo, scritto_da)
  values (iscritto, lez, left(trim(testo_dato), 600), chi)
  on conflict (iscritto_id, lezione_id) do update set testo = excluded.testo, scritto_da = excluded.scritto_da, scritto_il = now();
end $$;

-- I commenti delle prove di una lezione (per l'allenatore che la apre).
create or replace function commenti_prove_lezione(gruppo uuid, giorno_lezione date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' and ruolo_corrente() is distinct from 'coach' then
    raise exception 'Solo allenatori e responsabile';
  end if;
  return coalesce((select jsonb_object_agg(c.iscritto_id, jsonb_build_object('testo', c.testo, 'da', c.scritto_da, 'il', c.scritto_il))
    from commenti_prova c join lezioni l on l.id = c.lezione_id
    where l.gruppo_id = gruppo and l.giorno = giorno_lezione), '{}'::jsonb);
end $$;

-- Tutti i commenti, per la sezione "Nuovi" del responsabile (l'ultimo per ogni persona).
create or replace function commenti_prove() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if ruolo_corrente() is distinct from 'admin' then raise exception 'Solo il responsabile'; end if;
  return coalesce((select jsonb_object_agg(x.iscritto_id, jsonb_build_object('testo', x.testo, 'da', x.scritto_da, 'il', x.scritto_il, 'giorno', x.giorno))
    from (select distinct on (c.iscritto_id) c.iscritto_id, c.testo, c.scritto_da, c.scritto_il, l.giorno
          from commenti_prova c join lezioni l on l.id = c.lezione_id
          order by c.iscritto_id, l.giorno desc, c.scritto_il desc) x), '{}'::jsonb);
end $$;

do $$
declare f text;
begin
  foreach f in array array['commenta_prova(uuid, uuid, date, text)', 'commenti_prove_lezione(uuid, date)', 'commenti_prove()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
