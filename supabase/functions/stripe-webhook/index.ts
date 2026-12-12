// Riceve le notifiche di Stripe e registra i pagamenti: rinnovo, tessera FIPAV, iscrizione di un nuovo, quota di torneo/camp, Pak 11. Va pubblicata SENZA verifica JWT (la chiama Stripe, non un utente).
// Segreti richiesti: STRIPE_WEBHOOK_SECRET.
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
const hex = (buf: ArrayBuffer) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");

async function firmaValida(corpo: string, intestazione: string | null, segreto: string) {
  if (!intestazione) return false;
  const parti = Object.fromEntries(intestazione.split(",").map((x) => x.split("=") as [string, string]));
  if (!parti.t || !parti.v1) return false;
  if (Math.abs(Date.now() / 1000 - Number(parti.t)) > 300) return false;       // vecchia di oltre 5 minuti
  const chiave = await crypto.subtle.importKey("raw", new TextEncoder().encode(segreto), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const attesa = hex(await crypto.subtle.sign("HMAC", chiave, new TextEncoder().encode(`${parti.t}.${corpo}`)));
  if (attesa.length !== parti.v1.length) return false;
  let diff = 0;
  for (let i = 0; i < attesa.length; i++) diff |= attesa.charCodeAt(i) ^ parti.v1.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req) => {
  const corpo = await req.text();
  if (!(await firmaValida(corpo, req.headers.get("stripe-signature"), Deno.env.get("STRIPE_WEBHOOK_SECRET") ?? ""))) {
    return new Response("firma non valida", { status: 400 });
  }
  const evento = JSON.parse(corpo);
  const s = evento.data?.object;
  const m = s?.metadata ?? {};
  if (!["rinnovo", "rata", "fipav", "proposta", "evento", "pak11"].includes(m.tipo)) return new Response("ignorato", { status: 200 });

  const { db, errori } = await servizio(Deno.env.get("SUPABASE_URL")!);
  if (!db) { console.error("Chiave di servizio", errori); return new Response(`chiave di servizio rifiutata: ${errori.join(" | ")}`, { status: 500 }); }

  if (m.tipo === "proposta" || m.tipo === "evento" || m.tipo === "pak11") {
    // Si registra solo a pagamento riuscito. Il lavoro lo fa il database, che non registra due volte lo stesso pagamento.
    const riuscito = (evento.type === "checkout.session.completed" && s.payment_status === "paid") || evento.type === "checkout.session.async_payment_succeeded";
    if (!riuscito) return new Response("in attesa del pagamento", { status: 200 });
    const pagatoCarta = s.amount_total != null ? Number(s.amount_total) / 100 : Number(m.prezzo);
    // Nella nuova iscrizione il database confronta il prezzo della proposta: si somma il buono scalato.
    const pagato = m.tipo === "proposta" ? Math.round((pagatoCarta + Number(m.buono_sconto || 0)) * 100) / 100 : pagatoCarta;
    const come = m.metodo === "sepa" ? "sepa" : "carta";
    const chiamata = m.tipo === "proposta" ? db.rpc(m.a_rate === "si" ? "acquisto_online_rate" : "acquisto_online", { proposta: m.proposta_id, come, riferimento: s.id, pagato })
      : m.tipo === "evento" ? db.rpc("evento_pagato_online", { evento: m.evento_id, iscritto: m.iscritto_id, come, riferimento: s.id, pagato })
      : db.rpc("pak_pagato_online", { iscritto: m.iscritto_id, come, riferimento: s.id, pagato });
    const { data: esito, error: errore } = await chiamata;
    if (errore) { console.error(errore); return new Response(`errore db: ${errore.message}`, { status: 500 }); }
    // I buoni scalati dalla quota (es. il buono di benvenuto sul torneo) risultano usati.
    if (m.buoni) {
      const { error: e4 } = await db.rpc("buoni_usati", { quali: String(m.buoni).split(","), pagamento: s.id });
      if (e4) console.error(e4);
    }
    return new Response(String(esito ?? "ok"), { status: 200 });
  }

  if (m.tipo === "rata") {
    // Una rata pagata dall'app: con la carta e' pagata subito, con l'addebito sul conto solo all'incasso.
    const esito = evento.type === "checkout.session.async_payment_failed" ? "respinta"
      : (evento.type === "checkout.session.async_payment_succeeded" || s.payment_status === "paid") ? "pagata" : "in_corso";
    const { data: detto, error: errore } = await db.rpc("rata_incassata", { rata: m.rata_id, come: m.metodo === "sepa" ? "sepa" : "carta", riferimento: s.id, esito });
    if (errore) { console.error(errore); return new Response(`errore db: ${errore.message}`, { status: 500 }); }
    return new Response(String(detto ?? "ok"), { status: 200 });
  }

  if (m.tipo === "fipav") {
    // Con la carta e' pagato subito; con l'addebito SEPA diventa pagato solo all'incasso.
    const base = { iscritto_id: m.iscritto_id, stagione: "2026/27", metodo: m.metodo, importo: Number(m.prezzo), riferimento_pagamento: s.id };
    let errore = null;
    if (evento.type === "checkout.session.completed") {
      ({ error: errore } = await db.from("richieste_fipav").upsert(
        { ...base, pagata: s.payment_status === "paid", stato: "in_attesa", nota_responsabile: s.payment_status === "paid" ? null : "addebito SEPA in corso" },
        { onConflict: "iscritto_id,stagione" }));
    } else if (evento.type === "checkout.session.async_payment_succeeded") {
      ({ error: errore } = await db.from("richieste_fipav").update({ pagata: true, nota_responsabile: null }).eq("riferimento_pagamento", s.id));
    } else if (evento.type === "checkout.session.async_payment_failed") {
      ({ error: errore } = await db.from("richieste_fipav").update({ pagata: false, stato: "da_integrare", nota_responsabile: "Addebito sul conto respinto: riprova o paga con bonifico." }).eq("riferimento_pagamento", s.id));
    }
    if (errore) { console.error(errore); return new Response("errore db", { status: 500 }); }
    return new Response("ok", { status: 200 });
  }

  const { data: rata } = await db.from("rate").select("id,abbonamento_id,stato").eq("riferimento_pagamento", s.id).maybeSingle();

  // 1) Pagina di pagamento completata: con la carta e' gia' pagato, con l'addebito SEPA l'incasso arriva dopo qualche giorno.
  if (evento.type === "checkout.session.completed" && !rata) {
    const pagato = s.payment_status === "paid";
    const { data: abb, error } = await db.from("abbonamenti").insert({
      iscritto_id: m.iscritto_id, prodotto_id: m.prodotto_id, sede_id: m.sede_id, blocco_id: m.blocco_id,
      dal: "2027-01-25", al: "2027-05-17", prezzo: m.a_rate === "si" ? Number(m.totale) : Number(m.listino_pagato || m.prezzo), metodo: m.metodo,
      promozione_id: m.promozione_id || null, a_rate: m.a_rate === "si",
    }).select("id").single();
    if (error) { console.error(error); return new Response("errore db", { status: 500 }); }
    const { error: e2 } = await db.from("rate").insert({
      abbonamento_id: abb.id, numero: 1, importo: Number(m.prezzo), metodo: m.metodo, riferimento_pagamento: s.id,
      stato: pagato ? "pagata" : "da_pagare", pagata_il: pagato ? new Date().toISOString() : null,
    });
    if (e2) { console.error(e2); return new Response("errore db", { status: 500 }); }
    // A rate: le altre rate, con le scadenze del piano, le scrive il database.
    if (m.a_rate === "si") {
      const { error: e3 } = await db.rpc("crea_rate_restanti", { abbonamento: abb.id });
      if (e3) { console.error(e3); return new Response(`errore db: ${e3.message}`, { status: 500 }); }
    }
    // I buoni in euro scalati da questo pagamento risultano usati.
    if (m.buoni) {
      const { error: e4 } = await db.rpc("buoni_usati", { quali: String(m.buoni).split(","), pagamento: s.id });
      if (e4) console.error(e4);
    }
  }
  // 2) Addebito SEPA andato a buon fine.
  if (evento.type === "checkout.session.async_payment_succeeded" && rata) {
    await db.from("rate").update({ stato: "pagata", pagata_il: new Date().toISOString() }).eq("id", rata.id);
    await db.from("abbonamenti").update({ sospeso: false }).eq("id", rata.abbonamento_id);
  }
  // 3) Addebito SEPA respinto: il rinnovo resta, ma sospeso, e il responsabile lo vede.
  if (evento.type === "checkout.session.async_payment_failed" && rata) {
    await db.from("rate").update({ stato: "scaduta" }).eq("id", rata.id);
    await db.from("abbonamenti").update({ sospeso: true, da_verificare: "addebito SEPA respinto" }).eq("id", rata.abbonamento_id);
  }
  return new Response("ok", { status: 200 });
});
