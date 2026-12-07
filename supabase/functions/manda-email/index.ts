// Spedisce con Brevo (pubblicata in automatico da GitHub al merge) le email che il database ha messo in coda.
// Segreto necessario: BREVO_API_KEY (chiave API di Brevo, quella che inizia con "xkeysib-").
// Si pubblica con la verifica JWT spenta: la chiama il database. Non riceve dati: lavora solo sulla coda, quindi chiamarla da fuori non fa danni.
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

const pulito = (t: string) => t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
// Il testo arriva dal database già in ordine: titoli di sezione in MAIUSCOLO (es. "❗ IN RITARDO"),
// voci che iniziano con "• " o "❗ ", dettagli sotto che iniziano con "– ". Qui diventano un elenco leggibile.
const titolo = (r: string) => /^[^\p{L}\d]*[A-ZÀÈÉÌÒÙ0-9][A-ZÀÈÉÌÒÙ0-9 '’\/+&-]{2,}$/u.test(r) && !/[a-zà-ù]/.test(r);
const righe = (testo: string) => testo.split("\n").map((r) => r.trim()).filter(Boolean).map((r) => {
  if (titolo(r)) return `<p style="margin:22px 0 8px;padding-bottom:4px;border-bottom:2px solid #f9db8f;font-size:13px;font-weight:bold;letter-spacing:.06em">${pulito(r)}</p>`;
  if (/^[•❗]/.test(r)) return `<p style="margin:10px 0 2px;font-weight:bold">${pulito(r)}</p>`;
  if (/^[–-] /.test(r)) return `<p style="margin:0 0 2px 20px;font-size:15px;color:#55587a">${pulito(r)}</p>`;
  return `<p style="margin:0 0 12px">${pulito(r)}</p>`;
}).join("");
const pagina = (testo: string, app: string) => `<!doctype html><html lang="it"><body style="margin:0;background:#f4f1e6;font-family:Arial,Helvetica,sans-serif;color:#343755">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f4f1e6"><tr><td align="center" style="padding:24px 12px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:520px;background:#ffffff;border-radius:16px">
<tr><td style="background:#343755;border-radius:16px 16px 0 0;padding:18px 24px;color:#fef18c;font-size:18px;font-weight:bold">Mutina Beach Academy</td></tr>
<tr><td style="padding:24px;font-size:16px;line-height:1.5">${righe(testo)}
<p style="margin:20px 0 4px"><a href="${pulito(app)}" style="display:inline-block;background:#fef18c;color:#343755;text-decoration:none;font-weight:bold;padding:12px 22px;border-radius:24px">Apri l'app</a></p></td></tr>
<tr><td style="padding:14px 24px 20px;font-size:12px;color:#6b6e85;border-top:1px solid #ecebe4">Ricevi questa email perché sei iscritto o collabori con Mutina Beach Academy SSDaRL. Per qualsiasi cosa rispondi a questo messaggio.</td></tr>
</table></td></tr></table></body></html>`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  try {
    const chiaveBrevo = (Deno.env.get("BREVO_API_KEY") ?? "").trim();
    if (!chiaveBrevo) return json(req, { error: "Manca il segreto BREVO_API_KEY su Supabase." }, 500);
    const { db, errori } = await servizio(Deno.env.get("SUPABASE_URL")!);
    if (!db) { console.error("Chiave di servizio", errori); return json(req, { error: `Il database rifiuta la chiave di servizio (${errori.join(" | ")}).` }, 500); }

    const { data: righe } = await db.from("testi").select("chiave,valore").in("chiave", ["email_mittente", "email_nome", "email_risposte", "app_url"]);
    // deno-lint-ignore no-explicit-any
    const t: Record<string, string> = Object.fromEntries((righe ?? []).map((x: any) => [x.chiave, x.valore]));
    const mittente = { email: t.email_mittente || "app@mutinabeachacademy.it", name: t.email_nome || "Mutina Beach Academy" };
    const app = t.app_url || "https://app.mutinabeachacademy.it";

    const { data: coda, error: e1 } = await db.rpc("email_prendi", { quante: 20 });
    if (e1) { console.error(e1); return json(req, { error: `Non riesco a leggere la coda: ${e1.message}` }, 500); }
    let inviate = 0; const problemi: string[] = [];
    for (const m of coda ?? []) {
      let problema: string | null = null;
      try {
        const corpo: Record<string, unknown> = { sender: mittente, to: [m.nome ? { email: m.a, name: m.nome } : { email: m.a }], subject: m.oggetto,
          htmlContent: pagina(m.testo, app), textContent: `${m.testo}\n\nApri l'app: ${app}`, tags: [m.tipo || "app"] };
        if (t.email_risposte) corpo.replyTo = { email: t.email_risposte, name: mittente.name };
        const r = await fetch("https://api.brevo.com/v3/smtp/email", { method: "POST",
          headers: { "api-key": chiaveBrevo, "Content-Type": "application/json", "Accept": "application/json" }, body: JSON.stringify(corpo) });
        if (!r.ok) { let d = ""; try { d = (await r.json())?.message ?? ""; } catch (_e) { /* risposta non leggibile */ } problema = `Brevo ${r.status}${d ? ": " + d : ""}`; }
      } catch (e) { problema = `Invio non riuscito: ${e instanceof Error ? e.message : String(e)}`; }
      await db.rpc("email_fatta", { quale: m.id, problema });
      if (problema) problemi.push(problema); else inviate++;
    }
    if (problemi.length) console.error("Email non spedite", problemi);
    return json(req, { inviate, fallite: problemi.length, problema: problemi[0] ?? null });
  } catch (e) {
    console.error(e);
    return json(req, { error: `Errore imprevisto: ${e instanceof Error ? e.message : String(e)}` }, 500);
  }
});
