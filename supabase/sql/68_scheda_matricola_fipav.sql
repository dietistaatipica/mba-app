-- App MBA - La scheda dell'iscritto (area responsabile) mostra anche matricola FIPAV e scadenza del tesseramento FIPAV.
-- Aggiunge i due campi a scheda_iscritto() senza riscriverla tutta. Si puo' rieseguire.
do $$
declare def text := pg_get_functiondef('public.scheda_iscritto(uuid)'::regprocedure);
begin
  if position('fipav_matricola' in def) = 0 then
    execute replace(def, '''tessera_scade_il'', i.tessera_scade_il,',
      '''tessera_scade_il'', i.tessera_scade_il, ''fipav_matricola'', i.fipav_matricola, ''fipav_scade_il'', i.fipav_scade_il,');
  end if;
end $$;

select 'ok' as fatto, position('fipav_matricola' in pg_get_functiondef('public.scheda_iscritto(uuid)'::regprocedure)) > 0 as scheda_con_matricola;
