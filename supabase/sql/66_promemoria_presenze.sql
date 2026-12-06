-- App MBA - Promemoria presenze agli allenatori (dopo il file 64). Si puo' rieseguire.
-- Ogni mattina alle 7:00 UTC (le 8 d'inverno, le 9 d'estate in Italia) ogni allenatore che ha lezioni
-- senza presenze salvate negli ultimi 7 giorni riceve un'email, che arriva anche come notifica sul telefono
-- se le notifiche sono accese. Al massimo un promemoria al giorno per allenatore.

-- Le lezioni passate (da ieri fino a 7 giorni fa) che aspettano ancora le presenze, con chi le deve segnare.
create or replace function lezioni_senza_presenze(fino_a date default null)
returns table (coach_id uuid, gruppo_id uuid, giorno date, inizia time)
language sql stable security definer set search_path = public as $$
  with ieri as (select coalesce(fino_a, (now() at time zone 'Europe/Rome')::date - 1) as ultimo)
  select coalesce(l.coach_effettivo_id, g.coach_id), g.id, d::date, g.inizia
  from ieri cross join generate_series(ieri.ultimo - 6, ieri.ultimo, interval '1 day') d
  join gruppi g on g.attivo and g.giorno = extract(isodow from d)::int
  left join lezioni l on l.gruppo_id = g.id and l.giorno = d::date
  where d::date >= date '2026-12-07'   -- fino al 6 dicembre le presenze si segnavano ancora su APPpalestre
    and not exists (select 1 from chiusure c where c.giorno = d::date)
    and exists (select 1 from blocchi b where d::date between b.inizia_il and b.finisce_il)
    and coalesce(l.stato::text, 'prevista') <> 'annullata'
    and l.presenze_salvate_il is null
    and (exists (select 1 from gruppi_iscritti gi where gi.gruppo_id = g.id and nel_gruppo_il(gi, d::date))
         or exists (select 1 from presenze p where p.lezione_id = l.id))
    -- l'allenatore del gruppo segnato "Sarò assente" senza sostituto: il promemoria non va a lui
    and not (l.coach_effettivo_id is null and exists (select 1 from assenze_coach a where a.coach_id = g.coach_id and d::date between a.dal and a.al))
$$;
revoke execute on function lezioni_senza_presenze(date) from public, anon, authenticated;

create or replace function manda_promemoria_presenze() returns int
language plpgsql security definer set search_path = public as $$
declare oggi date := (now() at time zone 'Europe/Rome')::date; r record; n int := 0;
begin
  for r in
    select c.id, c.nome, c.email, count(*) as quante,
           string_agg('- ' || initcap(data_it(x.giorno)) || ', ' || to_char(x.inizia, 'HH24:MI') || ': ' || nome_gruppo(x.gruppo_id), E'\n' order by x.giorno, x.inizia) as elenco
    from lezioni_senza_presenze() x join coach c on c.id = x.coach_id
    where c.attivo and c.email is not null
    group by c.id, c.nome, c.email
  loop
    if promemoria_uno('presenze', r.id::text || ':' || oggi, r.email, r.nome,
        case when r.quante = 1 then 'Ricordati di segnare le presenze' else 'Ricordati di segnare le presenze (' || r.quante || ' lezioni)' end,
        format(E'Ciao %s,\nmancano ancora le presenze di %s:\n%s\nLe segni dall''app, in pochi secondi: https://app.mutinabeachacademy.it\nServono per i recuperi, i Pak 11 e i compensi. Grazie!',
               r.nome, case when r.quante = 1 then 'questa lezione' else 'queste lezioni' end, r.elenco)) then n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke execute on function manda_promemoria_presenze() from public, anon, authenticated;

-- Per l'app: le lezioni (gia' finite) in cui io allenatore devo ancora segnare le presenze. Le mostra in cima, in rosso.
create or replace function mie_lezioni_senza_presenze() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me uuid := mio_coach_id(); oggi date := (now() at time zone 'Europe/Rome')::date;
begin
  if me is null then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('gruppo_id', g.id, 'codice', g.codice, 'giorno', x.giorno,
      'inizia', to_char(g.inizia, 'HH24:MI'), 'finisce', to_char(g.finisce, 'HH24:MI'), 'formula', g.formula, 'livello', g.livello, 'sede_id', g.sede_id)
      order by x.giorno, g.inizia)
    from lezioni_senza_presenze(oggi) x join gruppi g on g.id = x.gruppo_id
    where x.coach_id = me and inizio_lezione(x.giorno, g.finisce) <= now()), '[]'::jsonb);
end $$;
revoke execute on function mie_lezioni_senza_presenze() from public, anon;
grant execute on function mie_lezioni_senza_presenze() to authenticated;

-- L'orologio: ogni mattina alle 7:00 UTC.
do $$ begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'mba-presenze';
  perform cron.schedule('mba-presenze', '0 7 * * *', 'select public.manda_promemoria_presenze()');
exception when others then raise notice 'Orologio non attivato (%)', sqlerrm;
end $$;

select 'ok' as fatto, (select count(*) from cron.job where jobname = 'mba-presenze') as orologio;
