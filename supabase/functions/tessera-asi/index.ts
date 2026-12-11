// Tesseramento ASI. La usa solo il responsabile, dall'app.
// Segreti necessari su Supabase: ASI_API_URL (l'indirizzo delle API, lo comunica ASI), ASI_USERNAME, ASI_PASSWORD.
// ASI non ha un ambiente di prova: "crea" fa una tessera VERA. Per questo crea solo se la creazione e' accesa nelle impostazioni,
// una persona alla volta, e sempre dopo aver controllato su ASI che la tessera non esista gia'.
// Azioni: "prova" (accesso + elenco discipline, sola lettura), "controlla" (cerca la tessera su ASI, sola lettura), "anteprima" (nessuna chiamata), "crea".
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

const base = () => (Deno.env.get("ASI_API_URL") ?? "").trim().replace(/\/+$/, "");
// deno-lint-ignore no-explicit-any
async function asi(percorso: string, opzioni: { metodo?: string; corpo?: unknown; jwt?: string } = {}): Promise<any> {
  const intest: Record<string, string> = { Accept: "application/json" };
  if (opzioni.corpo !== undefined) intest["Content-Type"] = "application/json";
  if (opzioni.jwt) { intest["Authorization"] = `Bearer ${opzioni.jwt}`; intest["x-access-token"] = opzioni.jwt; }
  const r = await fetch(base() + percorso, { method: opzioni.metodo ?? "GET", headers: intest, body: opzioni.corpo !== undefined ? JSON.stringify(opzioni.corpo) : undefined, signal: AbortSignal.timeout(20000) });
  const testo = await r.text();
  // deno-lint-ignore no-explicit-any
  let dati: any = null; try { dati = testo ? JSON.parse(testo) : null; } catch (_e) { dati = null; }
  if (!r.ok) throw new Error(`ASI ha risposto ${r.status}: ${String(dati?.message ?? dati?.error ?? testo).slice(0, 200)}`);
  return dati;
}
async function accedi(): Promise<string> {
  // deno-lint-ignore no-explicit-any
  let d: any;
  try { d = await asi("/login", { metodo: "POST", corpo: { username: Deno.env.get("ASI_USERNAME"), password: Deno.env.get("ASI_PASSWORD") } }); }
  catch (e) { throw new Error(`Accesso ad ASI non riuscito: controlla ASI_API_URL, ASI_USERNAME e ASI_PASSWORD (${e instanceof Error ? e.message.slice(0, 80) : "errore"})`); }
  // Il codice di accesso può arrivare con nomi diversi; nell'errore si dicono solo i NOMI dei campi e l'esito, mai il contenuto.
  const token = d?.JWT ?? d?.jwt ?? d?.token ?? d?.access_token ?? d?.data?.JWT ?? d?.data?.token;
  const negato = d?.auth === false || String(d?.auth) === "false";
  if (!token || negato) {
    const campi = d && typeof d === "object" ? Object.keys(d).join(", ") : typeof d;
    const msg = String(d?.message ?? d?.msg ?? d?.error ?? "").slice(0, 120);
    throw new Error(`ASI non ha accettato nome utente e password (esito: ${d?.auth ?? "?"}; campi nella risposta: ${campi || "nessuno"}${msg ? `; messaggio: ${msg}` : ""})`);
  }
  return String(token);
}
// deno-lint-ignore no-explicit-any
async function cercaTessera(jwt: string, dati: any): Promise<string | null> {
  const q = new URLSearchParams({ stagione: String(dati.stagione), cod_fisc: dati.corpo.codice_fiscale, codice_affiliato: dati.corpo.codice_affiliazione, limit: "5" });
  const r = await asi(`/tesseramento/tesserati?${q}`, { jwt });
  const righe = Array.isArray(r) ? r : Array.isArray(r?.data) ? r.data : [];
  // deno-lint-ignore no-explicit-any
  const sua = righe.find((x: any) => x?.cod_tessera && (!x.cod_fisc || String(x.cod_fisc).toUpperCase() === dati.corpo.codice_fiscale));
  return sua ? String(sua.cod_tessera) : null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const utente = createClient(url, req.headers.get("apikey") || "", { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false, autoRefreshToken: false } });
    const { data: { user } } = await utente.auth.getUser();
    if (!user) return json(req, { error: "Accesso scaduto: entra di nuovo." }, 401);
    const { azione, iscritto } = await req.json();
    if (!["prova", "elenchi", "controlla", "anteprima", "crea", "importa"].includes(azione)) return json(req, { error: "Richiesta non valida." }, 400);
    // Solo il responsabile: queste letture falliscono per chiunque altro.
    const { data: stato, error: e0 } = await utente.rpc("asi_stato");
    if (e0) return json(req, { error: /responsabile/i.test(e0.message) ? "Solo il responsabile può usare il tesseramento ASI." : `Va eseguito il file 25 su Supabase (${e0.message}).` }, 403);
    if (azione !== "anteprima" && (!base() || !Deno.env.get("ASI_USERNAME") || !Deno.env.get("ASI_PASSWORD"))) return json(req, { error: "Mancano i segreti ASI_API_URL, ASI_USERNAME o ASI_PASSWORD su Supabase." }, 500);

    if (azione === "prova") {
      const jwt = await accedi();
      const d = await asi("/tesseramento/discipline?name=beach", { jwt });
      // deno-lint-ignore no-explicit-any
      return json(req, { ok: true, discipline: (Array.isArray(d) ? d : []).slice(0, 20).map((x: any) => ({ id: x.id, disciplina: x.disciplina })) });
    }

    // Solo lettura: gli elenchi di ASI (qualifiche, tipi di tessera) per scegliere le impostazioni giuste.
    if (azione === "elenchi") {
      const jwt = await accedi();
      const prova = async (percorso: string) => { try { const d = await asi(percorso, { jwt }); return Array.isArray(d) ? d.slice(0, 40) : Array.isArray(d?.data) ? d.data.slice(0, 40) : d; } catch (e) { return { errore: e instanceof Error ? e.message.slice(0, 120) : "errore" }; } };
      // Dai tesserati della societa' si contano solo i valori dei campi di qualifica e tipo tessera (nessun dato personale esce di qui).
      const im = stato?.impostazioni ?? {};
      const conta: Record<string, Record<string, number>> = {};
      let chiavi: string[] = [];
      for (let pagina = 1; pagina <= 6; pagina++) {
        const q = new URLSearchParams({ stagione: String(im.stagione ?? ""), codice_affiliato: String(im.codice_affiliazione ?? ""), limit: "100", page: String(pagina) });
        let r: unknown; try { r = await asi(`/tesseramento/tesserati?${q}`, { jwt }); } catch (_e) { break; }
        // deno-lint-ignore no-explicit-any
        const righe: any[] = Array.isArray(r) ? r : Array.isArray((r as any)?.data) ? (r as any).data : [];
        if (!righe.length) break;
        if (!chiavi.length) chiavi = Object.keys(righe[0]);
        for (const x of righe) for (const [k, v] of Object.entries(x)) {
          if (!/qualif|tipo|tessera_tipo|categoria|ruolo/i.test(k) || /cod_tessera|codice_tessera/i.test(k)) continue;
          const val = typeof v === "object" ? JSON.stringify(v).slice(0, 80) : String(v).slice(0, 80);
          (conta[k] ??= {})[val] = (conta[k][val] ?? 0) + 1;
        }
        if (righe.length < 100) break;
      }
      return json(req, { campi: chiavi, valori: conta });
    }

    if (azione === "importa") {
      // Solo lettura su ASI: l'elenco dei tesserati della societa' per la stagione impostata.
      const im = stato?.impostazioni ?? {};
      if (!im.stagione || !im.codice_affiliazione) return json(req, { error: "Compila prima stagione e codice di affiliazione nelle impostazioni ASI." }, 409);
      const { db, errori } = await servizio(url);
      if (!db) return json(req, { error: `Il database rifiuta la chiave di servizio (${errori.join(" | ")}).` }, 500);
      const jwt = await accedi();
      // deno-lint-ignore no-explicit-any
      const tutte: any[] = []; const viste = new Set<string>();
      for (let pagina = 1; pagina <= 40; pagina++) {
        const q = new URLSearchParams({ stagione: String(im.stagione), codice_affiliato: String(im.codice_affiliazione), limit: "100", page: String(pagina) });
        const r = await asi(`/tesseramento/tesserati?${q}`, { jwt });
        const righe = Array.isArray(r) ? r : Array.isArray(r?.data) ? r.data : [];
        let nuove = 0;
        for (const x of righe) { const k = `${x?.cod_tessera}|${x?.cod_fisc}`; if (!viste.has(k)) { viste.add(k); tutte.push({ cod_tessera: x?.cod_tessera != null ? String(x.cod_tessera) : null, cod_fisc: x?.cod_fisc ?? null, nome: x?.nome ?? null, cognome: x?.cognome ?? null, data_emissione: x?.data_emissione ?? null }); nuove++; } }
        if (righe.length < 100 || nuove === 0) break;
      }
      const { data: esito, error: e2 } = await db.rpc("asi_importa", { righe: tutte, chi_e: user.id });
      if (e2) return json(req, { error: /asi_importa/.test(e2.message) ? "Va eseguito il file 34 su Supabase." : e2.message }, 500);
      return json(req, esito);
    }

    const { data: dati, error: e1 } = await utente.rpc("asi_dati_per", { iscritto });
    if (e1) return json(req, { error: e1.message }, 400);
    if (azione === "anteprima") return json(req, dati);
    if (!dati.corpo?.codice_fiscale) return json(req, { error: "Manca il codice fiscale: senza non si può cercare né creare la tessera." }, 409);
    if (!dati.stagione || !dati.corpo?.codice_affiliazione) return json(req, { error: "Compila prima stagione e codice di affiliazione nelle impostazioni ASI." }, 409);
    const { db, errori } = await servizio(url);
    if (!db) return json(req, { error: `Il database rifiuta la chiave di servizio (${errori.join(" | ")}).` }, 500);

    const jwt = await accedi();
    const trovata = await cercaTessera(jwt, dati);
    if (trovata) {
      await db.rpc("asi_salva", { iscritto, numero: trovata, come: "trovata su ASI", chi_e: user.id, nota: null });
      return json(req, { esito: "gia_tesserato", codice_tessera: trovata });
    }
    if (azione === "controlla") return json(req, { esito: "non_trovato" });

    // Da qui si crea una tessera vera.
    if (!stato?.attivo || !dati.attivo) return json(req, { error: "La creazione delle tessere è spenta: accendila nelle impostazioni ASI solo quando avete deciso di tesserare dall'app." }, 409);
    if (dati.gia) return json(req, { error: `Risulta già una tessera per questa stagione: ${dati.gia}.` }, 409);
    if ((dati.mancano ?? []).length) return json(req, { error: `Non si può creare: manca ${dati.mancano.join(", ")}.` }, 409);
    try {
      const r = await asi("/tesseramento", { metodo: "POST", corpo: dati.corpo, jwt });
      if (!r?.codice_tessera) throw new Error("ASI non ha restituito il numero di tessera: controlla sul portale ASI prima di riprovare");
      await db.rpc("asi_salva", { iscritto, numero: String(r.codice_tessera), come: "creata dall'app", chi_e: user.id, nota: null });
      return json(req, { esito: "creata", codice_tessera: String(r.codice_tessera) });
    } catch (e) {
      const motivo = e instanceof Error ? e.message : String(e);
      await db.rpc("asi_salva", { iscritto, numero: null, come: "creazione", chi_e: user.id, nota: motivo });
      return json(req, { error: `${motivo}. Prima di riprovare controlla sul portale ASI che la tessera non sia stata creata lo stesso.` }, 502);
    }
  } catch (e) {
    console.error(e);
    return json(req, { error: e instanceof Error ? e.message : String(e) }, 500);
  }
});
