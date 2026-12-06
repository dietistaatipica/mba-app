// Iscrizioni al Torneo di Natale dentro l'app, da due strade:
// 1) Tally (modulo PR9BPV) manda ogni nuova iscrizione appena arriva;
// 2) lo sheet Google collegato al modulo manda tutte le sue righe ogni 10 minuti (script nello sheet), cosi' entrano
//    anche le righe aggiunte o corrette a mano. Lo sheet deve mandare la chiave SHEET_TOKEN salvata nei segreti di Supabase.
// Si pubblica con la verifica JWT spenta. La stessa coppia non entra mai due volte.
// Facoltativo: se su Supabase c'e' il segreto TALLY_SECRET, la richiesta deve avere la firma di Tally fatta con quello stesso segreto.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const MODULI = ["PR9BPV"];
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

async function firmaValida(corpo: string, firma: string | null): Promise<boolean> {
  const segreto = Deno.env.get("TALLY_SECRET");
  if (!segreto) return true;
  if (!firma) return false;
  const chiave = await crypto.subtle.importKey("raw", new TextEncoder().encode(segreto), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const firmato = new Uint8Array(await crypto.subtle.sign("HMAC", chiave, new TextEncoder().encode(corpo)));
  return btoa(String.fromCharCode(...firmato)) === firma.trim();
}

// deno-lint-ignore no-explicit-any
const testo = (campo: any): string => {
  if (!campo) return "";
  const v = campo.value;
  if (Array.isArray(v)) {
    // scelta multipla: Tally manda gli id delle opzioni, il testo sta in options
    // deno-lint-ignore no-explicit-any
    const opz = Array.isArray(campo.options) ? campo.options : [];
    // deno-lint-ignore no-explicit-any
    return v.map((x: any) => typeof x === "string" ? (opz.find((o: any) => o.id === x)?.text ?? x) : "allegato").join(", ");
  }
  return v == null ? "" : String(v).trim();
};

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("ok");
  try {
    const corpo = await req.text();
    const ev = JSON.parse(corpo);
    if (ev?.fonte === "sheet") {
      const atteso = Deno.env.get("SHEET_TOKEN");
      if (!atteso || ev.token !== atteso) return new Response("chiave dello sheet non valida", { status: 401 });
      const { db, errori } = await servizio(Deno.env.get("SUPABASE_URL")!);
      if (!db) return new Response(`database: ${errori.join(" | ")}`, { status: 500 });
      const conta: Record<string, number> = {};
      // deno-lint-ignore no-explicit-any
      for (const r of (Array.isArray(ev.righe) ? ev.righe : []).slice(0, 300) as any[]) {
        const { data, error } = await db.rpc("torneo_da_tally", { r });
        const k = error ? `errore: ${error.message.slice(0, 60)}` : String(data);
        conta[k] = (conta[k] ?? 0) + 1;
      }
      return new Response(JSON.stringify(conta), { headers: { "Content-Type": "application/json" } });
    }
    if (!(await firmaValida(corpo, req.headers.get("tally-signature")))) return new Response("firma non valida", { status: 401 });
    const d = ev?.data ?? {};
    if (ev?.eventType !== "FORM_RESPONSE" || !MODULI.includes(String(d.formId))) return new Response("ignorata");
    // deno-lint-ignore no-explicit-any
    const campi: any[] = Array.isArray(d.fields) ? d.fields : [];
    const per = (inizio: string) => testo(campi.find((c) => String(c.label ?? "").trim().startsWith(inizio)));
    const riga = {
      form: d.formId, id: d.responseId || d.submissionId, quando: d.createdAt || ev.createdAt,
      coppia: per("Nome della coppia"), livello: per("Livello della coppia"),
      lei_nome: per("Giocatrice: nome"), lei_tel: per("Giocatrice: numero"), lei_tessera: per("Giocatrice: sei tesserata"),
      lui_nome: per("Giocatore: nome"), lui_tel: per("Giocatore: numero"), lui_tessera: per("Giocatore: sei tesserato"),
      fazione: per("Siete team"), pizzata: per("Quante persone"), intolleranze: per("Hai/avete"),
      importo: per("Importo versato"), metodo: per("Modalità di pagamento"),
    };
    if (!riga.id || !riga.lei_nome || !riga.lui_nome) return new Response("risposta incompleta", { status: 400 });
    const { db, errori } = await servizio(Deno.env.get("SUPABASE_URL")!);
    if (!db) return new Response(`database: ${errori.join(" | ")}`, { status: 500 });
    const { data, error } = await db.rpc("torneo_da_tally", { r: riga });
    if (error) return new Response(/torneo_da_tally/.test(error.message) ? "Va eseguito il file 37 su Supabase." : error.message, { status: 500 });
    return new Response(String(data));
  } catch (e) {
    console.error(e);
    return new Response(e instanceof Error ? e.message : String(e), { status: 500 });
  }
});
