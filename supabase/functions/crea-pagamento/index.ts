// Crea la pagina di pagamento Stripe: rinnovo, tessera FIPAV, iscrizione di un nuovo (proposta), quota di torneo/camp, Pak 11. Il prezzo si calcola qui sul server, mai sul telefono.
// Segreti richiesti: STRIPE_SECRET_KEY, APP_URL (indirizzo pubblico dell'app). SUPABASE_URL e chiavi li fornisce Supabase.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

// Le chiavi del progetto: prima quelle nuove (SUPABASE_SECRET_KEYS / SUPABASE_PUBLISHABLE_KEYS), poi quelle vecchie.
const chiave = (nuova: string, vecchia: string): string => {
  try {
    const j = JSON.parse(Deno.env.get(nuova) ?? "{}");
    const v = j.default ?? Object.values(j)[0];
    if (typeof v === "string" && v) return v;
  } catch (_e) { /* si passa a quella vecchia */ }
  return Deno.env.get(vecchia) ?? "";
};
// La chiave di servizio (quella che scrive nel database): si provano tutte quelle fornite da Supabase, nuove e vecchie,
// e si tiene la prima che il database accetta davvero. Se nessuna va, "errori" dice perche' (mai la chiave, solo il tipo).
const tipoChiave = (k: string) => k.startsWith("sb_secret_") ? "chiave nuova" : k.startsWith("eyJ") ? "chiave vecchia" : "chiave sconosciuta";
const chiaviServizio = (): string[] => {
  const trovate: string[] = [];
  const raccogli = (v: unknown) => {
    if (typeof v === "string") { if (v.startsWith("sb_secret_") || v.startsWith("eyJ")) trovate.push(v); }
    else if (v && typeof v === "object") for (const x of Object.values(v as Record<string, unknown>)) raccogli(x);
  };
  try { raccogli(JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "null")); } catch (_e) { /* formato inatteso */ }
  raccogli(Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "");
  return [...new Set(trovate)];
};
// deno-lint-ignore no-explicit-any
async function servizio(url: string): Promise<{ db: any; errori: string[] }> {
  const errori: string[] = [];
  const chiavi = chiaviServizio();
  if (!chiavi.length) errori.push("Supabase non ha fornito nessuna chiave di servizio alla funzione");
  for (const k of chiavi) {
    try {
      const db = createClient(url, k, { auth: { persistSession: false, autoRefreshToken: false } });
      const { error } = await db.from("sedi").select("id").limit(1);
      if (!error) return { db, errori };
      errori.push(`${tipoChiave(k)}: ${error.message}`);
    } catch (e) { errori.push(`${tipoChiave(k)}: ${e instanceof Error ? e.message : String(e)}`); }
  }
  return { db: null, errori };
}
// APP_URL puo' contenere piu' indirizzi separati da virgola (es. quello provvisorio e quello definitivo).
// Si usa quello da cui arriva la richiesta, cosi' l'app funziona da entrambi e il ritorno dopo il pagamento e' giusto.
const INDIRIZZI = (Deno.env.get("APP_URL") ?? "").split(",").map((x) => x.trim().replace(/\/+$/, "")).filter(Boolean);
const appDi = (req: Request) => {
  const origine = (req.headers.get("origin") ?? "").trim().replace(/\/+$/, "");
  return INDIRIZZI.includes(origine) ? origine : (INDIRIZZI[0] ?? "");
};
const cors = (req: Request) => ({
  "Access-Control-Allow-Origin": req.headers.get("origin") || "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-supabase-api-version",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});
const json = (req: Request, body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors(req), "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    // Si legge con l'accesso della persona: vede solo i propri dati, come nell'app.
    const utente = createClient(url, req.headers.get("apikey") || chiave("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY"), {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: { user } } = await utente.auth.getUser();
    if (!user) return json(req, { error: "Accesso scaduto: entra di nuovo." }, 401);

    const { tipo = "rinnovo", abbonamento, metodo, evento, a_rate = false, rata } = await req.json();
    if (!["rinnovo", "rata", "fipav", "proposta", "evento", "pak11"].includes(tipo)) return json(req, { error: "Richiesta non valida." }, 400);
    if (!["sepa", "carta"].includes(metodo)) return json(req, { error: "Metodo di pagamento non valido." }, 400);
    // L'addebito sul conto c'e' solo per i rinnovi e le rate; tutto il resto si paga con carta.
    if (["fipav", "proposta", "evento", "pak11"].includes(tipo) && metodo !== "carta") return json(req, { error: "Questo pagamento si fa con la carta." }, 400);

    const admin = utente;
    const { data: io, error: erroreIo } = await admin.from("iscritti").select("id,nome,cognome,email,sede_id").eq("utente_id", user.id).maybeSingle();
    if (erroreIo) { console.error(erroreIo); return json(req, { error: `Non riesco a leggere la tua scheda: ${erroreIo.message}` }, 500); }
    if (!io) return json(req, { error: `Nessuna scheda iscritto collegata all'accesso ${user.email ?? ""}. Ricarica l'app e riprova.` }, 403);
    // Il pagamento verra' registrato dalla funzione stripe-webhook con la chiave di servizio: meglio scoprire ora se non funziona.
    const prova = await servizio(url);
    if (!prova.db) { console.error("Chiave di servizio", prova.errori); return json(req, { error: `Il database rifiuta la chiave di servizio (${prova.errori.join(" | ")}). Il pagamento non parte finche' non e' sistemata.` }, 500); }

    let prezzo = 0, descrizione = "";
    let meta: Record<string, string> = { tipo, iscritto_id: io.id, metodo };

    if (tipo === "fipav") {
      const { data: gia } = await admin.from("richieste_fipav").select("stato,pagata")
        .eq("iscritto_id", io.id).eq("stagione", "2026/27").maybeSingle();
      if (gia && (gia.stato === "confermata" || gia.pagata)) return json(req, { error: "Hai già una richiesta FIPAV pagata o confermata." }, 409);
      const { data: l } = await admin.from("listino").select("prezzo")
        .eq("prodotto_id", "tessera-fipav").eq("sede_id", io.sede_id ?? "modena").maybeSingle();
      prezzo = Number(l?.prezzo ?? 0);
      descrizione = "Tesseramento FIPAV 2026/27";
    } else if (tipo === "proposta") {
      const { data: pr, error: e1 } = await utente.rpc("mia_proposta");
      if (e1) { console.error(e1); return json(req, { error: `Non riesco a leggere la proposta: ${e1.message}` }, 500); }
      if (!pr || !pr.proposta || !["proposta_inviata", "ne_parliamo"].includes(pr.stato)) return json(req, { error: "Non c'è una proposta da pagare." }, 409);
      prezzo = Number(pr.proposta.totale);
      descrizione = `Iscrizione ai corsi Mutina Beach Academy (${pr.proposta.prodotto_id}${Number(pr.proposta.tessera) > 0 ? " + tessera associativa" : ""})`;
      meta = { ...meta, proposta_id: pr.id };
      if (a_rate) {
        // A rate: oggi si pagano la prima rata e la tessera; le altre rate le scrive il database dopo il pagamento.
        const { data: piano, error: e2 } = await utente.rpc("piano_rate_proposta", { proposta: pr.id, come: "carta" });
        if (e2) { console.error(e2); return json(req, { error: `Non riesco a calcolare le rate: ${e2.message}` }, 500); }
        if (!piano?.possibile) return json(req, { error: piano?.motivo ?? "Per questo corso non sono previste rate." }, 409);
        prezzo = Number(piano.oggi);
        descrizione += ` - prima rata di ${piano.rate.length}`;
        meta = { ...meta, a_rate: "si" };
      }
    } else if (tipo === "evento") {
      const { data: ev, error: e1 } = await utente.rpc("eventi_aperti");
      if (e1) { console.error(e1); return json(req, { error: `Non riesco a leggere gli eventi: ${e1.message}` }, 500); }
      // deno-lint-ignore no-explicit-any
      const e = (ev?.eventi ?? []).find((x: any) => x.id === evento);
      if (!e || !e.mia) return json(req, { error: "Non risulti iscritto a questo evento." }, 404);
      if (e.mia.lista_attesa) return json(req, { error: "Sei in lista d'attesa: si paga quando si libera un posto." }, 409);
      prezzo = Number(e.mia.da_pagare);
      if (!(prezzo > 0)) return json(req, { error: "La quota risulta già pagata." }, 409);
      descrizione = `${e.nome} - quota di iscrizione`;
      meta = { ...meta, evento_id: e.id };
      // Il buono di benvenuto (5 euro) si scala anche dalla quota del torneo, se non e' gia' stato usato.
      if (e.tipo === "torneo") {
        const { data: buoni } = await utente.rpc("buoni_scalabili_evento", { prezzo });
        if (buoni && Number(buoni.sconto) > 0 && Array.isArray(buoni.ids) && buoni.ids.length) {
          prezzo = Math.round((prezzo - Number(buoni.sconto)) * 100) / 100;
          descrizione += ` - buono di ${Number(buoni.sconto)} euro già scalato`;
          meta = { ...meta, buoni: buoni.ids.join(",") };
        }
      }
    } else if (tipo === "pak11") {
      const { data: o, error: e1 } = await utente.rpc("pak_offerta");
      if (e1) { console.error(e1); return json(req, { error: `Non riesco a leggere il Pak 11: ${e1.message}` }, 500); }
      if (!o || !o.puo) return json(req, { error: "Hai ancora ingressi da usare: il nuovo Pak 11 si compra quando ne restano 2 o meno." }, 409);
      prezzo = Number(o.prezzo);
      descrizione = "Pak 11 (11 ingressi)";
      meta = { ...meta, prodotto_id: o.prodotto_id, sede_id: o.sede_id };
    } else if (tipo === "rata") {
      const { data: mie, error: e1 } = await utente.rpc("mie_rate");
      if (e1) { console.error(e1); return json(req, { error: `Non riesco a leggere le tue rate: ${e1.message}` }, 500); }
      // deno-lint-ignore no-explicit-any
      const r = (Array.isArray(mie) ? mie : []).find((x: any) => x.id === rata);
      if (!r) return json(req, { error: "Rata non trovata, o già pagata." }, 404);
      if (r.in_corso) return json(req, { error: "Per questa rata c'è già un addebito sul conto in corso." }, 409);
      prezzo = Number(r.importo);
      descrizione = `Rata ${r.numero} di ${r.di} (${r.prodotto_id})`;
      meta = { ...meta, rata_id: r.id };
    } else {
      const { data: r } = await admin.from("rinnovi").select("*")
        .eq("iscritto_id", io.id).eq("abbonamento_attuale", abbonamento).maybeSingle();
      if (!r) return json(req, { error: "Rinnovo non trovato." }, 404);
      if (r.gia_rinnovato) return json(req, { error: "Hai già rinnovato il secondo quadrimestre." }, 409);
      if (a_rate) {
        // A rate: listino con la maggiorazione, niente early bird e niente sconto IBAN. Qui si paga la prima rata.
        const { data: piano, error: e1 } = await utente.rpc("piano_rate_rinnovo", { abbonamento, come: metodo });
        if (e1) { console.error(e1); return json(req, { error: `Non riesco a calcolare le rate: ${e1.message}` }, 500); }
        if (!piano?.possibile) return json(req, { error: piano?.motivo ?? "Per questo corso non sono previste rate." }, 409);
        prezzo = Number(piano.rate[0].importo);
        descrizione = `Rinnovo 2° quadrimestre 2026/27 - rata 1 di ${piano.rate.length} (${r.prodotto_id}, ${r.sede_id})`;
        meta = { ...meta, prodotto_id: r.prodotto_id, sede_id: r.sede_id, promozione_id: "", blocco_id: "2026-27-2", a_rate: "si", totale: String(piano.totale) };
      } else {
        // Uno sconto solo: early bird se attivo, altrimenti lo sconto IBAN.
        prezzo = Number(r.prezzo_listino);
        if (r.promozione_id) prezzo = Number(r.prezzo_early_bird);
        else if (metodo === "sepa") {
          const { data: s } = await admin.from("impostazioni").select("valore").eq("chiave", "sconto_iban").maybeSingle();
          prezzo -= Number(s?.valore ?? 0);
        }
        descrizione = `Rinnovo 2° quadrimestre 2026/27 (${r.prodotto_id}, ${r.sede_id})`;
        meta = { ...meta, prodotto_id: r.prodotto_id, sede_id: r.sede_id, promozione_id: r.promozione_id ?? "", blocco_id: "2026-27-2" };
        // I buoni in euro che la persona ha nel portafoglio si scalano da soli (se il file 22 non c'e' ancora, si va avanti senza).
        const { data: buoni } = await utente.rpc("buoni_scalabili", { prezzo });
        if (buoni && Number(buoni.sconto) > 0 && Array.isArray(buoni.ids) && buoni.ids.length) {
          prezzo = Math.round((prezzo - Number(buoni.sconto)) * 100) / 100;
          descrizione += ` - buono di ${Number(buoni.sconto)} euro già scalato`;
          meta = { ...meta, buoni: buoni.ids.join(","), listino_pagato: String(prezzo + Number(buoni.sconto)) };
        }
      }
    }
    // Nuova iscrizione (in unica soluzione) e Pak 11: anche qui i buoni in euro si scalano da soli.
    if ((tipo === "proposta" && !a_rate) || tipo === "pak11") {
      const { data: buoni } = await utente.rpc("buoni_scalabili", { prezzo });
      if (buoni && Number(buoni.sconto) > 0 && Array.isArray(buoni.ids) && buoni.ids.length) {
        prezzo = Math.round((prezzo - Number(buoni.sconto)) * 100) / 100;
        descrizione += ` - buono di ${Number(buoni.sconto)} euro già scalato`;
        meta = { ...meta, buoni: buoni.ids.join(","), buono_sconto: String(Number(buoni.sconto)) };
      }
    }
    if (!(prezzo > 0)) return json(req, { error: "Prezzo non valido: scrivi alla segreteria." }, 500);
    meta.prezzo = String(prezzo);

    const app = appDi(req);
    if (!app || !Deno.env.get("STRIPE_SECRET_KEY")) { console.error("Mancano i segreti APP_URL o STRIPE_SECRET_KEY"); return json(req, { error: "Pagamenti non ancora configurati: scrivi alla segreteria." }, 500); }
    const p = new URLSearchParams();
    p.set("mode", "payment");
    // Dal 30/09/2026 Stripe non accetta piu' "payment_method_types": si usa "allowed_payment_method_types".
    p.set("allowed_payment_method_types[0]", metodo === "sepa" ? "sepa_debit" : "card");
    p.set("line_items[0][quantity]", "1");
    p.set("line_items[0][price_data][currency]", "eur");
    p.set("line_items[0][price_data][unit_amount]", String(Math.round(prezzo * 100)));
    p.set("line_items[0][price_data][product_data][name]", descrizione);
    if (io.email) p.set("customer_email", io.email);
    p.set("client_reference_id", io.id);
    p.set("success_url", `${app}#pagato`);
    p.set("cancel_url", `${app}#annullato`);
    for (const [k, v] of Object.entries(meta)) p.set(`metadata[${k}]`, v);

    const risposta = await fetch("https://api.stripe.com/v1/checkout/sessions", {
      method: "POST",
      headers: { Authorization: `Bearer ${Deno.env.get("STRIPE_SECRET_KEY")}`, "Content-Type": "application/x-www-form-urlencoded" },
      body: p,
    });
    const sessione = await risposta.json();
    if (!risposta.ok) { console.error("Stripe", sessione); return json(req, { error: `Stripe ha rifiutato: ${sessione?.error?.message ?? "motivo non indicato"}` }, 502); }
    return json(req, { url: sessione.url });
  } catch (e) {
    console.error(e);
    return json(req, { error: `Errore imprevisto: ${e instanceof Error ? e.message : String(e)}` }, 500);
  }
});
