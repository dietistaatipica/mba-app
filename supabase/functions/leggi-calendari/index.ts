// Legge ogni giorno i calendari pubblici dei tornei FIPAV e AIBVC e li salva nel database dell'app.
// Fonti: i file pubblici che alimentano federvolley.it (Beach Volley - Eventi) e aibvc.app (Tornei).
// Si salvano solo i dati del torneo (nome, luogo, date, quota): mai nomi, email o telefoni di organizzatori e delegati.
// Si pubblica con la verifica JWT spenta: la chiama il database. Non riceve dati e non legge piu' di una volta ogni 20 minuti.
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

const CHI_SIAMO = "MutinaBeachAcademy-app/1.0 (calendario tornei; mutinabeachacademy@gmail.com)";
// deno-lint-ignore no-explicit-any
const leggi = async (u: string): Promise<any> => {
  const r = await fetch(u, { headers: { "User-Agent": CHI_SIAMO, Accept: "application/json" }, signal: AbortSignal.timeout(15000) });
  if (!r.ok) throw new Error(`${new URL(u).host} ha risposto ${r.status}`);
  return await r.json();
};
const titolo = (s: unknown) => typeof s === "string" && s.trim() ? s.trim().toLowerCase().replace(/-/g, " ").replace(/(^|[\s'])\p{L}/gu, (m) => m.toUpperCase()) : null;
const giornoIt = (iso: unknown) => { if (typeof iso !== "string" || !iso) return null; const d = new Date(iso); return isNaN(d.getTime()) ? null : d.toLocaleDateString("sv-SE", { timeZone: "Europe/Rome" }); };
const numero = (v: unknown) => { const n = Number(v); return v === null || v === undefined || v === "" || isNaN(n) ? null : n; };

// Lo stesso torneo puo' comparire in piu' pagine: ne teniamo uno solo.
// deno-lint-ignore no-explicit-any
const senzaDoppioni = (righe: any[]): any[] => [...new Map(righe.map((r) => [r.codice, r])).values()];
// Circuiti AIBVC: tutti quelli pubblicati, non solo l'AIBVC Tour.
const CIRCUITI: Record<string, string> = { aibvc_tour: "AIBVC Tour", cnt: "CNT" };
const circuito = (tipo: unknown, livello: unknown, eta: unknown) => {
  const t = typeof tipo === "string" && tipo ? (CIRCUITI[tipo] ?? tipo.replace(/_/g, " ").toUpperCase()) : "AIBVC";
  const e = typeof eta === "string" && eta && eta !== "open" ? ` ${eta.replace(/_/g, " ")}` : "";
  return `${t} ${livello ?? ""}`.trim() + e;
};

// deno-lint-ignore no-explicit-any
async function fipav(oggi: string): Promise<any[]> {
  const BASE = "https://media.myvolley.net/public/json/";
  const indice = await leggi(BASE + "index.json");
  // deno-lint-ignore no-explicit-any
  const stagioni = (indice?.seasons ?? []).filter((s: any) => String(s?.a ?? "") >= oggi && (!Array.isArray(s?.discipline) || s.discipline.includes("beach_volley"))).slice(-3);
  // deno-lint-ignore no-explicit-any
  const righe: any[] = [];
  for (const s of stagioni) {
    const st = await leggi(`${BASE}${s.season}/discipline.json`);
    // deno-lint-ignore no-explicit-any
    // Tutte le pagine della stagione (nel 2026 sono 39), a gruppi di 8 per non pesare sul sito della federazione.
    // deno-lint-ignore no-explicit-any
    let pagine: any[] = [st];
    if (Array.isArray(st?.pages)) {
      pagine = [];
      const elenco = st.pages.slice(0, 150);
      // deno-lint-ignore no-explicit-any
      for (let i = 0; i < elenco.length; i += 8) pagine.push(...await Promise.all(elenco.slice(i, i + 8).map((p: any) => leggi(BASE + p.path_discipline))));
    }
    for (const pag of pagine) {
      for (const serie of Object.values(pag?.beach_volley?.serie ?? {})) {
        // deno-lint-ignore no-explicit-any
        for (const perGenere of Object.values(serie as Record<string, any>)) {
          for (const c of (perGenere?.codici ?? [])) {
            const dal = c.data_inizio_iso || null;
            if (!c.codice || !dal || String(c.data_fine_iso || dal) < oggi) continue;
            righe.push({ codice: `${s.season}/${c.codice}`, nome: c.tipologia || c.nome, tipologia: c.tipologia || null, genere: c.CASESS === "F" ? "F" : c.CASESS === "M" ? "M" : "X",
              regione: titolo(c.regione), provincia: titolo(c.provincia), citta: titolo(c.comune), sede: typeof c.club === "string" && c.club.trim() ? c.club.trim() : null, dal, al: c.data_fine_iso || dal,
              montepremi: numero(c.montepremi_valore), al_coperto: c.outdoor === "0" ? true : c.outdoor === "1" ? false : null,
              link: `https://www.federvolley.it/campionati/beach-volley/eventi#${s.season}/${c.codice}` });
          }
        }
      }
    }
  }
  return senzaDoppioni(righe);
}

// deno-lint-ignore no-explicit-any
async function aibvc(): Promise<any[]> {
  // deno-lint-ignore no-explicit-any
  const righe: any[] = [];
  for (let p = 1; p <= 20; p++) {
    const d = await leggi(`https://api.aibvc.app/api/tournaments?upcoming=true&page=${p}&limit=24`);
    for (const t of (d?.data ?? [])) {
      if (!t?._id || !t?.name || t.hiddenFromList || t.adminOnly) continue;
      const iscritte = [t.registrationCount, t.registeredCouplesCount, t.couplesCount, t.registrationsCount, Array.isArray(t.registeredCouples) ? t.registeredCouples.length : t.registeredCouples].map(numero).find((n) => n !== null) ?? null;
      righe.push({ codice: String(t._id), nome: t.name, tipologia: circuito(t.tourType, t.level, t.ageCategory), genere: t.gender === "femminile" ? "F" : t.gender === "maschile" ? "M" : "X",
        regione: titolo(t.region), citta: titolo(t.city), sede: t.venue?.name ?? null, dal: giornoIt(t.startDate), al: giornoIt(t.endDate) ?? giornoIt(t.startDate),
        scadenza_iscrizioni: t.registrationDeadline ?? null, quota: numero(t.entryFee), montepremi: numero(t.prizeMoney), coppie_iscritte: iscritte, coppie_max: numero(t.maxCouples),
        stato: t.status ?? null, link: `https://aibvc.app/tournament/${t._id}` });
    }
    if (!(d?.pagination?.pages > p)) break;
  }
  return senzaDoppioni(righe);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  try {
    const { db, errori } = await servizio(Deno.env.get("SUPABASE_URL")!);
    if (!db) { console.error("Chiave di servizio", errori); return json(req, { error: `Il database rifiuta la chiave di servizio (${errori.join(" | ")}).` }, 500); }
    const { data: letture, error: e0 } = await db.from("letture_calendario").select("ente,provato_il");
    if (e0) return json(req, { error: `Manca la tabella del calendario: va eseguito il file 22 su Supabase (${e0.message}).` }, 500);
    // deno-lint-ignore no-explicit-any
    const recenti = (letture ?? []).filter((l: any) => l.provato_il && Date.now() - new Date(l.provato_il).getTime() < 20 * 60 * 1000);
    if (recenti.length >= 2) return json(req, { saltata: true, motivo: "Calendario letto meno di 20 minuti fa." });
    const oggi = new Date().toLocaleDateString("sv-SE", { timeZone: "Europe/Rome" });
    const esito: Record<string, unknown> = {};
    for (const [ente, fonte] of [["fipav", () => fipav(oggi)], ["aibvc", () => aibvc()]] as const) {
      try {
        const righe = await fonte();
        const { data, error } = await db.rpc("calendario_salva", { ente_dato: ente, righe, problema: null });
        if (error) throw new Error(error.message);
        esito[ente] = { letti: righe.length, salvati: data };
      } catch (e) {
        const motivo = (e instanceof Error ? e.message : String(e)).slice(0, 300);
        console.error(ente, motivo);
        await db.rpc("calendario_salva", { ente_dato: ente, righe: [], problema: motivo });
        esito[ente] = { errore: motivo };
      }
    }
    return json(req, esito);
  } catch (e) {
    console.error(e);
    return json(req, { error: `Errore imprevisto: ${e instanceof Error ? e.message : String(e)}` }, 500);
  }
});
