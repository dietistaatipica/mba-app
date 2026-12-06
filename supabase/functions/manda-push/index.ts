// Spedisce le notifiche sul telefono (Web Push) che il database ha messo in coda.
// Non servono segreti: la coppia di chiavi delle notifiche la crea questa funzione la prima volta e la tiene nel database, dove la legge solo il server.
// Si pubblica con la verifica JWT spenta: la chiama il database. Con { "azione": "chiave" } restituisce solo la chiave pubblica, che serve all'app.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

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

const cors = (req: Request) => ({
  "Access-Control-Allow-Origin": req.headers.get("origin") || "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-supabase-api-version",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});
const json = (req: Request, body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors(req), "Content-Type": "application/json" } });

const enc = new TextEncoder();
const b64u = (buf: ArrayBuffer | Uint8Array) => btoa(String.fromCharCode(...new Uint8Array(buf as ArrayBuffer))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const deb64u = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4)), (c) => c.charCodeAt(0));
const unisci = (...parti: Uint8Array[]) => { const tutto = new Uint8Array(parti.reduce((n, p) => n + p.length, 0)); let k = 0; for (const p of parti) { tutto.set(p, k); k += p.length; } return tutto; };
const hkdf = async (sale: Uint8Array, materiale: Uint8Array, info: Uint8Array, lunghezza: number) => {
  const k = await crypto.subtle.importKey("raw", materiale, "HKDF", false, ["deriveBits"]);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: "HKDF", hash: "SHA-256", salt: sale, info }, k, lunghezza * 8));
};
// Cifra il messaggio per un telefono (RFC 8291, "aes128gcm").
export async function cifra(testo: string, p256dh: string, auth: string): Promise<Uint8Array> {
  const delTelefono = deb64u(p256dh), segretoAuth = deb64u(auth);
  const mia = await crypto.subtle.generateKey({ name: "ECDH", namedCurve: "P-256" }, true, ["deriveBits"]) as CryptoKeyPair;
  const miaPubblica = new Uint8Array(await crypto.subtle.exportKey("raw", mia.publicKey));
  const chiaveTelefono = await crypto.subtle.importKey("raw", delTelefono, { name: "ECDH", namedCurve: "P-256" }, false, []);
  const comune = new Uint8Array(await crypto.subtle.deriveBits({ name: "ECDH", public: chiaveTelefono }, mia.privateKey, 256));
  const ikm = await hkdf(segretoAuth, comune, unisci(enc.encode("WebPush: info\0"), delTelefono, miaPubblica), 32);
  const sale = crypto.getRandomValues(new Uint8Array(16));
  const cek = await hkdf(sale, ikm, enc.encode("Content-Encoding: aes128gcm\0"), 16);
  const nonce = await hkdf(sale, ikm, enc.encode("Content-Encoding: nonce\0"), 12);
  const chiave = await crypto.subtle.importKey("raw", cek, "AES-GCM", false, ["encrypt"]);
  const cifrato = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv: nonce }, chiave, unisci(enc.encode(testo), new Uint8Array([2]))));
  const testa = new Uint8Array(21); testa.set(sale, 0); new DataView(testa.buffer).setUint32(16, 4096); testa[20] = 65;
  return unisci(testa, miaPubblica, cifrato);
}
// La firma che dice al servizio di notifiche chi siamo (VAPID).
// deno-lint-ignore no-explicit-any
export async function firmaVapid(endpoint: string, chiavi: { pubblica: string; privata: any }): Promise<string> {
  const testa = b64u(enc.encode(JSON.stringify({ typ: "JWT", alg: "ES256" })));
  const corpo = b64u(enc.encode(JSON.stringify({ aud: new URL(endpoint).origin, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: "mailto:mutinabeachacademy@gmail.com" })));
  const k = await crypto.subtle.importKey("jwk", chiavi.privata, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const firma = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, k, enc.encode(`${testa}.${corpo}`));
  return `vapid t=${testa}.${corpo}.${b64u(firma)}, k=${chiavi.pubblica}`;
}
// deno-lint-ignore no-explicit-any
async function chiaviNotifiche(db: any): Promise<{ pubblica: string; privata: any }> {
  const { data: ci, error } = await db.rpc("push_chiavi_leggi");
  if (error) throw new Error(`Va eseguito il file 27 su Supabase (${error.message})`);
  if (ci?.pubblica) return ci;
  const nuova = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]) as CryptoKeyPair;
  const pubblica = b64u(await crypto.subtle.exportKey("raw", nuova.publicKey)), privata = await crypto.subtle.exportKey("jwk", nuova.privateKey);
  const { data: salvata, error: e2 } = await db.rpc("push_chiavi_salva", { pubblica_data: pubblica, privata_data: privata });
  if (e2) throw new Error(e2.message);
  return salvata;   // se due chiamate arrivano insieme, vale la prima salvata
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  try {
    const { db, errori } = await servizio(Deno.env.get("SUPABASE_URL")!);
    if (!db) return json(req, { error: `Il database rifiuta la chiave di servizio (${errori.join(" | ")}).` }, 500);
    let azione = ""; try { azione = (await req.json())?.azione ?? ""; } catch (_e) { /* nessun corpo */ }
    const chiavi = await chiaviNotifiche(db);
    if (azione === "chiave") return json(req, { pubblica: chiavi.pubblica });
    const { data: coda, error } = await db.rpc("push_prendi", { quante: 60 });
    if (error) return json(req, { error: error.message }, 500);
    let spedite = 0, scadute = 0; const problemi: string[] = [];
    for (const m of (coda ?? [])) {
      try {
        const corpo = await cifra(JSON.stringify({ titolo: m.titolo, testo: m.testo ?? "" }), m.p256dh, m.auth);
        const r = await fetch(m.endpoint, { method: "POST", headers: { Authorization: await firmaVapid(m.endpoint, chiavi), "Content-Encoding": "aes128gcm", "Content-Type": "application/octet-stream", TTL: "86400", Urgency: "normal" }, body: corpo, signal: AbortSignal.timeout(10000) });
        if (r.status === 404 || r.status === 410) { scadute++; await db.rpc("push_scaduta", { endpoint_dato: m.endpoint }); }
        else if (r.status >= 200 && r.status < 300) spedite++;
        else problemi.push(`${new URL(m.endpoint).host}: ${r.status} ${(await r.text()).slice(0, 80)}`);
      } catch (e) { problemi.push(e instanceof Error ? e.message.slice(0, 100) : "errore"); }
    }
    if (problemi.length) console.error("notifiche non partite", problemi);
    return json(req, { spedite, scadute, problemi: problemi.slice(0, 5) });
  } catch (e) {
    console.error(e);
    return json(req, { error: e instanceof Error ? e.message : String(e) }, 500);
  }
});
