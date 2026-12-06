-- 34 - Carica in un colpo le tessere ASI gia' fatte (da APPpalestre o dal portale ASI).
-- La funzione tessera-asi legge da ASI l'elenco dei tesserati della societa' per la stagione impostata e lo passa qui:
-- ogni tessera viene abbinata all'iscritto con lo stesso codice fiscale. Non crea nulla su ASI. Si puo' rilanciare.

create or replace function asi_importa(righe jsonb, chi_e uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare x jsonb; cf text; num text; em date; s text := asi_valore('asi_stagione'); id_i uuid; prima text;
        nuove int := 0; uguali int := 0; cambiate int := 0; fuori jsonb := '[]'::jsonb;
begin
  for x in select * from jsonb_array_elements(coalesce(righe, '[]'::jsonb)) loop
    cf := upper(trim(coalesce(x ->> 'cod_fisc', '')));
    num := nullif(trim(coalesce(x ->> 'cod_tessera', '')), '');
    if cf = '' or num is null then continue; end if;
    begin em := left(x ->> 'data_emissione', 10)::date; exception when others then em := null; end;
    select id, tessera_asi_numero into id_i, prima from iscritti where upper(trim(coalesce(codice_fiscale, ''))) = cf order by utente_id is null, id limit 1;
    if id_i is null then
      fuori := fuori || jsonb_build_object('nome', trim(concat_ws(' ', x ->> 'cognome', x ->> 'nome')), 'cod_fisc', cf, 'cod_tessera', num);
      continue;
    end if;
    if prima is not distinct from num and (select tessera_asi_stagione from iscritti where id = id_i) is not distinct from s then uguali := uguali + 1; continue; end if;
    if prima is null then nuove := nuove + 1; else cambiate := cambiate + 1; end if;
    update iscritti set tessera_asi_numero = num, tessera_asi_stagione = s, tessera_asi_il = coalesce(em::timestamptz, now()) where id = id_i;
    insert into asi_registro (iscritto_id, chi, azione, esito, codice_tessera, dettaglio)
    values (id_i, chi_e, 'caricata da ASI', 'ok', num, case when prima is not null then 'prima: ' || prima end);
  end loop;
  return jsonb_build_object('lette', jsonb_array_length(coalesce(righe, '[]'::jsonb)), 'nuove', nuove, 'cambiate', cambiate, 'gia_presenti', uguali,
    'non_trovate', fuori,
    'senza_tessera', (select count(*) from iscritti i where i.tessera_scade_il >= (now() at time zone 'Europe/Rome')::date
                      and (i.tessera_asi_numero is null or i.tessera_asi_stagione is distinct from s)));
end $$;
revoke execute on function asi_importa(jsonb, uuid) from public, anon, authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then grant execute on function asi_importa(jsonb, uuid) to service_role; end if; end $$;
