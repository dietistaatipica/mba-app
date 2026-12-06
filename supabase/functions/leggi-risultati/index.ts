// Legge i risultati dei tornei FIPAV e AIBVC gia' giocati (classifica finale e partite) e li salva nel database dell'app.
// Fonti: i file pubblici di federvolley.it (myvolley) e di aibvc.app. Si salvano solo nomi delle coppie e punteggi, come li pubblicano gli enti.
// La sveglia il database ogni 15 minuti: ogni volta legge un po' di tornei, cosi' non pesa sui siti degli enti. Verifica JWT spenta.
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

const CHI_SIAMO = "MutinaBeachAcademy-app/1.0 (risultati tornei; mutinabeachacademy@gmail.com)";
// deno-lint-ignore no-explicit-any
const leggi = async (u: string): Promise<any> => {
  const r = await fetch(u, { headers: { "User-Agent": CHI_SIAMO, Accept: "application/json" }, signal: AbortSignal.timeout(15000) });
  if (!r.ok) throw new Error(`${new URL(u).host} ha risposto ${r.status}`);
  return await r.json();
};
const titolo = (s: unknown) => typeof s === "string" && s.trim() ? s.trim().toLowerCase().replace(/-/g, " ").replace(/(^|[\s'])\p{L}/gu, (m) => m.toUpperCase()) : null;
const giornoIt = (iso: unknown) => { if (typeof iso !== "string" || !iso) return null; const d = new Date(iso); return isNaN(d.getTime()) ? null : d.toLocaleDateString("sv-SE", { timeZone: "Europe/Rome" }); };
const numero = (v: unknown) => { const n = Number(v); return v === null || v === undefined || v === "" || isNaN(n) ? null : n; };
const testo = (v: unknown) => typeof v === "string" && v.trim() ? v.trim() : null;

const STORICO_DAL = "2025-01-01";                 // lo storico dei piazzamenti parte da qui
const GIOVANILI = /under|\bu ?1[0-9]\b|\bu ?2[0-3]\b|giovanil|minivolley|scuol|young/i;   // i tornei dei ragazzi non si leggono
const PARTITE_GIORNI = 90;                       // partita per partita solo per i tornei recenti
const giorniFa = (n: number) => new Date(Date.now() - n * 864e5).toLocaleDateString("sv-SE", { timeZone: "Europe/Rome" });
const inizio = Date.now();
const tempoFinito = () => Date.now() - inizio > 100_000;

// deno-lint-ignore no-explicit-any
type Riga = Record<string, any>;

// Vince chi ha vinto piu' set.
const chiVince = (a: number[], b: number[], dichiarato?: unknown): number | null => {
  const d = numero(dichiarato); if (d === 1 || d === 2) return d;
  let x = 0, y = 0; a.forEach((v, k) => { if (b[k] === undefined) return; if (v > b[k]) x++; else if (b[k] > v) y++; });
  return x > y ? 1 : y > x ? 2 : null;
};
const punti = (v: unknown): number[] => Array.isArray(v) ? v.map(numero).filter((n): n is number => n !== null) : [];

// ---------------------------------------------------------------- AIBVC
// I giocatori stanno dentro le iscrizioni: raccolgo chiunque abbia nome e cognome, e ogni coppia con i suoi giocatori.
function nomiAibvc(iscrizioni: unknown) {
  const giocatori = new Map<string, string>(), coppie = new Map<string, string[]>();
  const nomeDi = (p: Riga) => [testo(p.name), testo(p.surname)].filter(Boolean).join(" ");
  const ids = (o: Riga) => [o._id, o.id, typeof o.user === "string" ? o.user : o.user?._id, o.user?.id, o.player, o.playerId].filter((x) => typeof x === "string") as string[];
  const giro = (o: unknown): string[] => {
    if (Array.isArray(o)) return o.flatMap(giro);
    if (!o || typeof o !== "object") return [];
    const r = o as Riga;
    if (testo(r.name) && testo(r.surname)) { const n = nomeDi(r); ids(r).forEach((i) => giocatori.set(i, n)); return [n]; }
    let trovati: string[] = [];
    for (const [k, v] of Object.entries(r)) if (v && typeof v === "object" && k !== "coach") trovati = trovati.concat(giro(v));
    if (Array.isArray(r.players) && trovati.length) ids(r).forEach((i) => coppie.set(i, [...new Set(trovati)].slice(0, 2)));
    return trovati;
  };
  giro(iscrizioni);
  return { giocatori, coppie };
}

async function torneoAibvc(t: Riga, oggi: string) {
  const d = (await leggi(`https://api.aibvc.app/api/tournaments/${t._id}`))?.data ?? {};
  const { giocatori, coppie } = nomiAibvc(d.registrations);
  const classifica = (Array.isArray(d.finalRanking) ? d.finalRanking : []).map((f: Riga) => {
    const nomi = coppie.get(f.teamId) ?? (Array.isArray(f.players) ? f.players.map((p: unknown) => giocatori.get(typeof p === "string" ? p : (p as Riga)?._id ?? "")).filter(Boolean) : []);
    return { posizione: numero(f.position), coppia: testo(f.teamName) ?? nomi.join(" / "), giocatori: nomi, punti: numero(f.points), eliminato: testo(f.eliminatedIn) };
  }).filter((x: Riga) => x.coppia);
  const dal = giornoIt(d.startDate ?? t.startDate);
  // deno-lint-ignore no-explicit-any
  let partite: any[] = [];
  if (dal && dal >= giorniFa(PARTITE_GIORNI) && classifica.length) {
    const m = (await leggi(`https://api.aibvc.app/api/tournaments/${t._id}/matches`).catch(() => null))?.data?.matchesByPhase ?? {};
    let n = 0;
    Object.entries(m).forEach(([fase, lista], k) => {
      for (const x of (Array.isArray(lista) ? lista : []) as Riga[]) {
        const a = testo(x.coupleA?.name) ?? testo(x.placeholderTeamA), b = testo(x.coupleB?.name) ?? testo(x.placeholderTeamB);
        if (!a || !b) continue;
        const sa = punti(x.officialScoreA ?? x.userScoreA), sb = punti(x.officialScoreB ?? x.userScoreB);
        partite.push({ n: ++n, fase, ordine_fase: k, coppia_a: a, coppia_b: b, set_a: sa, set_b: sb, vince: sa.length ? chiVince(sa, sb) : null,
          campo: testo(String(x.court ?? "")), quando: [testo(x.date) ? giornoIt(x.date) : null, testo(x.time)].filter(Boolean).join(" ") || null });
      }
    });
    if (partite.length > 400) partite = partite.slice(0, 400);
  }
  return { torneo: rigaAibvc(d._id ? d : t), classifica, partite, oggi };
}
const rigaAibvc = (t: Riga) => ({
  codice: String(t._id), nome: testo(t.name), tipologia: `${t.tourType === "aibvc_tour" ? "AIBVC Tour" : t.tourType === "cnt" ? "CNT" : "AIBVC"} ${t.level ?? ""}`.trim(),
  livello: testo(t.level), genere: t.gender === "femminile" ? "F" : t.gender === "maschile" ? "M" : "X", regione: titolo(t.region), citta: titolo(t.city),
  dal: giornoIt(t.startDate), al: giornoIt(t.endDate) ?? giornoIt(t.startDate), link: `https://aibvc.app/tournament/${t._id}` });

// deno-lint-ignore no-explicit-any
async function aibvc(db: any, stato: Riga, oggi: string) {
  let pagina = stato.finito ? 1 : Math.max(1, stato.pagina ?? 1), finito = !!stato.finito, letti = 0;
  for (let giro = 0; giro < 4 && !tempoFinito(); giro++) {
    const elenco = await leggi(`https://api.aibvc.app/api/tournaments?upcoming=false&status=completed&page=${pagina}&limit=30`);
    const tutti = ((elenco?.data ?? []) as Riga[]).filter((t) => t?._id && !t.hiddenFromList && !t.adminOnly);
    const utili = tutti.filter((t) => (giornoIt(t.startDate) ?? "") >= STORICO_DAL && (giornoIt(t.endDate) ?? giornoIt(t.startDate) ?? "") < oggi
      && !GIOVANILI.test(`${t.ageCategory && t.ageCategory !== "open" ? t.ageCategory : ""} ${t.name ?? ""}`));
    const { data: gia } = await db.rpc("risultati_gia_letti", { ente_dato: "aibvc", codici: utili.map((t) => String(t._id)) });
    const daFare = utili.filter((t) => !(gia ?? []).includes(String(t._id)) && numero(t.finalRankingCount) !== 0);
    let fatti = 0;
    for (let i = 0; i < daFare.length && !tempoFinito() && letti < 24; i += 4) {
      const pezzo = daFare.slice(i, i + 4);
      const esiti = await Promise.allSettled(pezzo.map((t) => torneoAibvc(t, oggi)));
      for (const [k, e] of esiti.entries()) {
        const t = pezzo[k];
        if (e.status === "rejected") console.error("aibvc", t._id, String(e.reason).slice(0, 200));
        const r = e.status === "fulfilled" ? e.value : { torneo: rigaAibvc(t), classifica: [], partite: [] };
        const { error } = await db.rpc("risultati_salva", { ente_dato: "aibvc", codice_dato: String(t._id), torneo: r.torneo, classifica: r.classifica, partite: r.partite });
        if (error) throw new Error(error.message);
        letti++; fatti++;
      }
    }
    if (finito || fatti < daFare.length) break;           // a regime basta la prima pagina (i tornei nuovi stanno in cima); se manca tempo si riprende da qui
    const fine = tutti.length < 30 || tutti.every((t) => (giornoIt(t.startDate) ?? "") < STORICO_DAL);
    if (fine) { finito = true; pagina = 1; break; }
    pagina++;
  }
  await db.rpc("risultati_segna", { ente_dato: "aibvc", pagina_data: pagina, finito_dato: finito, elenco_dato: null, quanti_dato: letti, problema: null });
  return { letti, pagina, finito };
}

// ---------------------------------------------------------------- FIPAV
const BASE = "https://media.myvolley.net/public/json/";

// Una volta al giorno: tutti i tornei gia' giocati delle stagioni dal 2025 vanno in coda.
// deno-lint-ignore no-explicit-any
async function codaFipav(db: any, oggi: string) {
  const indice = await leggi(BASE + "index.json");
  const stagioni = ((indice?.seasons ?? []) as Riga[]).filter((s) => String(s?.a ?? "") >= STORICO_DAL && (!Array.isArray(s?.discipline) || s.discipline.includes("beach_volley")));
  const righe: Riga[] = [];
  for (const s of stagioni) {
    const st = await leggi(`${BASE}${s.season}/discipline.json`);
    let pagine: Riga[] = [st];
    if (Array.isArray(st?.pages)) {
      pagine = [];
      const elenco = st.pages.slice(0, 150);
      for (let i = 0; i < elenco.length; i += 8) pagine.push(...await Promise.all(elenco.slice(i, i + 8).map((p: Riga) => leggi(BASE + p.path_discipline))));
    }
    for (const pag of pagine) for (const serie of Object.values(pag?.beach_volley?.serie ?? {})) for (const perGenere of Object.values(serie as Riga)) {
      for (const c of ((perGenere as Riga)?.codici ?? []) as Riga[]) {
        const dal = c.data_inizio_iso || null, al = c.data_fine_iso || dal;
        if (!c.codice || !dal || dal < STORICO_DAL || String(al) >= oggi || typeof c.path !== "string") continue;
        if (GIOVANILI.test(`${c.tipologia ?? ""} ${c.nome ?? ""}`)) continue;
        righe.push({ codice: `${s.season}/${c.codice}`, nome: testo(c.nome) ?? testo(c.tipologia), tipologia: testo(c.tipologia), genere: c.CASESS === "F" ? "F" : c.CASESS === "M" ? "M" : "X",
          regione: titolo(c.regione), citta: titolo(c.comune), dal, al, fonte: c.path, link: `https://www.federvolley.it/campionati/beach-volley/eventi#${s.season}/${c.codice}` });
      }
    }
  }
  const unici = [...new Map(righe.map((r) => [r.codice, r])).values()];
  let messi = 0;
  for (let i = 0; i < unici.length; i += 400) {
    const { data, error } = await db.rpc("risultati_coda", { ente_dato: "fipav", righe: unici.slice(i, i + 400) });
    if (error) throw new Error(error.message);
    messi += data ?? 0;
  }
  return unici.length;
}

// Classifica e partite di un torneo FIPAV: i piazzamenti si leggono dalle partite del tabellone (chi vince / chi perde finisce in quella posizione).
function torneoFipav(cal: Riga, recente: boolean) {
  const partite: Riga[] = [], posto = new Map<string, number>(), nomi = new Map<string, string[]>(), fasi: string[] = [];
  const coppia = (t: Riga) => {
    const grezzo = testo(t?.title); if (!grezzo || /^bye\b/i.test(grezzo)) return null;
    const g = ((t.players ?? []) as Riga[]).map((p) => titolo([testo(p.firstname), testo(p.surname)].filter(Boolean).join(" ")) || titolo(p.name) || "").filter(Boolean);
    // "Carucci / Preti" come su AIBVC; senza giocatori resta il nome della coppia, solo con le maiuscole giuste
    const cognomi = ((t.players ?? []) as Riga[]).map((p) => titolo(testo(p.surname))).filter(Boolean);
    const c = cognomi.length === 2 ? [...cognomi].sort().join("/") : grezzo.split(/\s+-\s+/).map((x) => titolo(x)).join(" - ");
    if (g.length && !nomi.has(c)) nomi.set(c, g);
    return c;
  };
  for (const m of ((cal?.matches ?? []) as Riga[])) {
    const a = coppia(m.team1), b = coppia(m.team2);
    const fase = [m.fase?.season_type && m.fase.season_type !== "Main draw" ? m.fase.season_type : null, testo(m.fase?.descrizione) ?? testo(m.day)].filter(Boolean).join(" · ") || "Partite";
    if (!fasi.includes(fase)) fasi.push(fase);
    const sa = punti(m.pt_a), sb = punti(m.pt_b);
    const vince = m.played ? chiVince(sa, sb, numero(m["team1-setwin"]) !== null && numero(m["team2-setwin"]) !== null ? (Number(m["team1-setwin"]) > Number(m["team2-setwin"]) ? 1 : Number(m["team2-setwin"]) > Number(m["team1-setwin"]) ? 2 : null) : null) : null;
    const principale = !m.fase?.season_type || m.fase.season_type === "Main draw";
    if (principale && vince && a && b) {
      const [chiV, chiP] = vince === 1 ? [a, b] : [b, a];
      const pv = numero(m.bvl?.winner_position), pp = numero(m.bvl?.loser_position);
      if (pv) posto.set(chiV, Math.min(posto.get(chiV) ?? 999, pv));
      if (pp) posto.set(chiP, Math.min(posto.get(chiP) ?? 999, pp));
    }
    if (recente && a && b) partite.push({ n: numero(m.id) ?? partite.length + 1, fase, ordine_fase: fasi.indexOf(fase), coppia_a: a, coppia_b: b, set_a: sa, set_b: sb, vince,
      campo: testo(m.bvl?.campo?.name), quando: [testo(m.date), testo(m.time) && m.time !== "00.00" ? m.time : null].filter(Boolean).join(" ") || null });
  }
  const classifica = [...posto.entries()].map(([c, p]) => ({ posizione: p, coppia: c, giocatori: nomi.get(c) ?? [] }));
  return { classifica, partite: partite.slice(0, 400) };
}

// deno-lint-ignore no-explicit-any
async function fipav(db: any, stato: Riga, oggi: string) {
  let inCoda: number | null = null;
  if (!stato.elenco_il || stato.elenco_il < oggi) {
    inCoda = await codaFipav(db, oggi);
    await db.rpc("risultati_segna", { ente_dato: "fipav", pagina_data: null, finito_dato: null, elenco_dato: oggi, quanti_dato: null, problema: null });
  }
  const { data: daLeggere, error } = await db.rpc("risultati_da_leggere", { ente_dato: "fipav", quanti: 30 });
  if (error) throw new Error(error.message);
  let letti = 0;
  const lista = (daLeggere ?? []) as Riga[];
  for (let i = 0; i < lista.length && !tempoFinito(); i += 6) {
    const pezzo = lista.slice(i, i + 6);
    const esiti = await Promise.allSettled(pezzo.map((t) => t.fonte ? leggi(BASE + t.fonte) : Promise.reject(new Error("senza file"))));
    for (const [k, e] of esiti.entries()) {
      const t = pezzo[k];
      const r = e.status === "fulfilled" ? torneoFipav(e.value, String(t.dal) >= giorniFa(PARTITE_GIORNI)) : { classifica: [], partite: [] };
      const { error: e2 } = await db.rpc("risultati_salva", { ente_dato: "fipav", codice_dato: t.codice, torneo: null, classifica: r.classifica, partite: r.partite });
      if (e2) throw new Error(e2.message);
      letti++;
    }
  }
  await db.rpc("risultati_segna", { ente_dato: "fipav", pagina_data: null, finito_dato: null, elenco_dato: null, quanti_dato: letti, problema: null });
  return { letti, in_coda: inCoda };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  try {
    const { db, errori } = await servizio(Deno.env.get("SUPABASE_URL")!);
    if (!db) { console.error("Chiave di servizio", errori); return json(req, { error: `Il database rifiuta la chiave di servizio (${errori.join(" | ")}).` }, 500); }
    const { data: stati, error: e0 } = await db.from("letture_risultati").select("ente,pagina,finito,elenco_il,provato_il");
    if (e0) return json(req, { error: `Manca la tabella dei risultati: va eseguito il file 49 su Supabase (${e0.message}).` }, 500);
    const recenti = ((stati ?? []) as Riga[]).filter((l) => l.provato_il && Date.now() - new Date(l.provato_il).getTime() < 3 * 60 * 1000);
    if (recenti.length >= 2) return json(req, { saltata: true, motivo: "Risultati letti meno di 3 minuti fa." });
    const oggi = new Date().toLocaleDateString("sv-SE", { timeZone: "Europe/Rome" });
    const esito: Record<string, unknown> = {};
    for (const [ente, fonte] of [["aibvc", aibvc], ["fipav", fipav]] as const) {
      const stato = ((stati ?? []) as Riga[]).find((s) => s.ente === ente) ?? {};
      try { esito[ente] = await fonte(db, stato, oggi); }
      catch (e) {
        const motivo = (e instanceof Error ? e.message : String(e)).slice(0, 300);
        console.error(ente, motivo);
        await db.rpc("risultati_segna", { ente_dato: ente, pagina_data: null, finito_dato: null, elenco_dato: null, quanti_dato: null, problema: motivo });
        esito[ente] = { errore: motivo };
      }
    }
    return json(req, esito);
  } catch (e) {
    console.error(e);
    return json(req, { error: `Errore imprevisto: ${e instanceof Error ? e.message : String(e)}` }, 500);
  }
});
