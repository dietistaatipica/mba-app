-- App MBA - Certificati medici senza controllo obbligatorio uno a uno. Si puo' rieseguire.
-- 1. I certificati portati da APPpalestre valgono con la data di APPpalestre: escono dall'elenco "da controllare".
--    Nessuna email agli iscritti per questo passaggio (l'avviso "certificato verificato" e' spento solo qui dentro).
-- 2. Da ora il certificato caricato dall'iscritto vale subito con la scadenza che scrive lui.
--    Il responsabile puo' comunque controllarlo: conferma (e corregge la data) oppure lo rimanda indietro.
begin;

alter table certificati disable trigger email_certificati;
update certificati set verificato_il = coalesce(caricato_il, now()), nota_responsabile = 'Data presa da APPpalestre'
where file_path like '%/appalestre/%' and verificato_il is null and rifiutato_il is null and scade_il is not null;
alter table certificati enable trigger email_certificati;

-- quelli gia' caricati dagli iscritti e in attesa: valgono da subito con la data scritta da loro
update certificati set scade_il = scade_dichiarata
where scade_il is null and scade_dichiarata is not null and verificato_il is null and rifiutato_il is null;

create or replace function carica_certificato(percorso text, tipo_certificato tipo_cert, scadenza date, informativa boolean) returns void
language plpgsql security definer set search_path = public as $$
declare io uuid := mio_iscritto_id(); chi iscritti%rowtype;
begin
  if io is null then raise exception 'Non trovo la tua scheda iscritto'; end if;
  if not coalesce(informativa, false) then raise exception 'Per caricare il certificato serve confermare di aver letto l''informativa'; end if;
  if percorso is null or split_part(percorso, '/', 1) <> auth.uid()::text then raise exception 'File non valido'; end if;
  if scadenza is null or scadenza < (now() at time zone 'Europe/Rome')::date then raise exception 'La data di scadenza deve essere futura'; end if;
  if scadenza > (now() at time zone 'Europe/Rome')::date + 400 then raise exception 'Un certificato vale al massimo un anno: controlla la data'; end if;
  delete from certificati where iscritto_id = io and file_path is not null and verificato_il is null;   -- un solo caricamento da controllare per volta
  -- vale subito con la data scritta dall'iscritto; il responsabile puo' controllarlo quando vuole
  insert into certificati (iscritto_id, tipo, scade_il, scade_dichiarata, file_path, informativa_letta_il)
  values (io, tipo_certificato, scadenza, scadenza, percorso, now());
  select * into chi from iscritti where id = io;
  insert into notifiche (per_ruolo, titolo, testo) values ('admin', 'Certificato caricato',
    format('%s %s ha caricato un certificato medico (scade il %s). Vale già: puoi controllarlo quando vuoi.', chi.cognome, chi.nome, to_char(scadenza, 'DD/MM/YYYY')));
end $$;
revoke execute on function carica_certificato(text, tipo_cert, date, boolean) from public, anon;
grant execute on function carica_certificato(text, tipo_cert, date, boolean) to authenticated;

commit;

select 'ok' as fatto,
  (select count(*) from certificati where file_path is not null and verificato_il is null and rifiutato_il is null) as ancora_da_controllare,
  (select count(*) from certificati where nota_responsabile = 'Data presa da APPpalestre') as presi_da_appalestre;
