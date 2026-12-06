// Lista d'ingresso, gironi, tabellone e punteggi di un torneo FIPAV o AIBVC in tempo reale, letti dalle fonti ufficiali:
// AIBVC dall'API pubblica di aibvc.app (iscrizioni e partite), FIPAV dai file pubblici di federvolley.it (myvolley).
// Ogni torneo resta in memoria 45 secondi, cosi' anche con tanta gente collegata i siti degli enti vengono letti poco.
// Verifica JWT spenta. Riceve { ente: "fipav" | "aibvc", codice } con i codici del calendario dell'app.

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const risposta = (dati: unknown, stato = 200) => new Response(JSON.stringify(dati), { status: stato, headers: { ...CORS, "Content-Type": "application/json" } });
const CHI_SIAMO = "MutinaBeachAcademy-app/1.0 (tornei in tempo reale; mutinabeachacademy@gmail.com)";
// deno-lint-ignore no-explicit-any
type Riga = Record<string, any>;
// deno-lint-ignore no-explicit-any
const leggi = async (u: string): Promise<any> => {
  const r = await fetch(u, { headers: { "User-Agent": CHI_SIAMO, Accept: "application/json" }, signal: AbortSignal.timeout(12000) });
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`${new URL(u).host} ha risposto ${r.status}`);
  return await r.json();
};
const testo = (v: unknown) => typeof v === "string" && v.trim() ? v.trim() : null;
const numero = (v: unknown) => { const n = Number(v); return v === null || v === undefined || v === "" || isNaN(n) ? null : n; };
const punti = (v: unknown): number[] => Array.isArray(v) ? v.map(numero).filter((n): n is number => n !== null) : [];
const titolo = (s: unknown) => typeof s === "string" && s.trim() ? s.trim().toLowerCase().replace(/(^|[\s'])\p{L}/gu, (m) => m.toUpperCase()) : "";
// vince 0 = la prima coppia, 1 = la seconda
const chiVince = (a: number[], b: number[]): number | null => {
  let x = 0, y = 0; a.forEach((v, k) => { if (b[k] === undefined) return; if (v > b[k]) x++; else if (b[k] > v) y++; });
  return x > y ? 0 : y > x ? 1 : null;
};
const giornoIt = (iso: unknown) => { if (typeof iso !== "string" || !iso) return null; const d = new Date(iso); return isNaN(d.getTime()) ? iso : d.toLocaleDateString("sv-SE", { timeZone: "Europe/Rome" }); };

type Squadra = { n: number; giocatori: string[]; coppia: string; punti: number | null; club: string | null; ingresso: string | null };
type Partita = { turno: number; numero: number | null; a: number | string | null; b: number | string | null; data: string | null; ora: string | null; campo: string | null; set: number[][]; vince: number | null; in_campo: boolean };
type Turno = { n: number; nome: string; girone: string | null; fase: string | null; classifica: number[] | null };

// Classifica di un girone calcolata dalle partite giocate: vittorie, poi differenza set, poi differenza punti.
function classificaGirone(partite: Partita[]): number[] {
  const t = new Map<number, { v: number; s: number; p: number }>();
  for (const m of partite) {
    if (typeof m.a !== "number" || typeof m.b !== "number") continue;
    for (const x of [m.a, m.b]) if (!t.has(x)) t.set(x, { v: 0, s: 0, p: 0 });
    if (m.vince === null) continue;
    const A = t.get(m.a)!, B = t.get(m.b)!;
    (m.vince === 0 ? A : B).v++;
    for (const [x, y] of m.set) { A.p += x - y; B.p += y - x; if (x > y) { A.s++; B.s--; } else if (y > x) { B.s++; A.s--; } }
  }
  return [...t.entries()].sort((x, y) => y[1].v - x[1].v || y[1].s - x[1].s || y[1].p - x[1].p).map(([n]) => n);
}
const girone = (nome: string) => { const m = nome.match(/(?:pool|girone|gruppo|group)\s*([A-Z0-9]{1,2})\b/i); return m ? m[1].toUpperCase() : null; };

// "V#37" -> "Vincente gara 37", "P#37" -> "Perdente gara 37", "1A" -> "1ª girone A"
const segnaposto = (v: unknown) => {
  const t = testo(v); if (!t) return null;
  let m = t.match(/^([VW])#?(\d+)$/i); if (m) return `Vincente gara ${m[2]}`;
  m = t.match(/^([PL])#?(\d+)$/i); if (m) return `Perdente gara ${m[2]}`;
  m = t.match(/^(\d)([A-Z])$/); if (m) return `${m[1]}ª girone ${m[2]}`;
  return t;
};
// ---------------------------------------------------------------- AIBVC
async function aibvc(id: string) {
  const d = (await leggi(`https://api.aibvc.app/api/tournaments/${id}`))?.data;
  if (!d) return null;
  const squadre: Squadra[] = [], perId = new Map<string, number>(), perNome = new Map<string, number>();
  const iscr = (Array.isArray(d.registrations) ? d.registrations : []).filter((r: Riga) => !r.cancelled);
  iscr.sort((x: Riga, y: Riga) => (numero(x.couple?.entryList?.position) ?? 999) - (numero(y.couple?.entryList?.position) ?? 999));
  for (const r of iscr as Riga[]) {
    const c = r.couple ?? {};
    const g = ((c.players ?? []) as Riga[]).map((p) => [testo(p.name) ?? testo(p.user?.firstName), testo(p.surname) ?? testo(p.user?.lastName)].filter(Boolean).join(" ")).filter(Boolean);
    const el = c.entryList ?? {};
    const ingresso = r.isWildCard ? "WILDCARD" : el.waitlisted ? "RESERVE" : el.qualified === false ? "QUALIFICATION" : "MAIN_DRAW";
    const n = squadre.length;
    squadre.push({ n, giocatori: g, coppia: testo(c.name) ?? g.map((x) => x.split(" ").slice(-1)[0]).join("/"), punti: numero(c.entryPoints?.total), club: null, ingresso });
    for (const k of [c._id, c.id, r._id, r.id]) if (typeof k === "string") perId.set(k, n);
    if (testo(c.name)) perNome.set(c.name.trim().toLowerCase(), n);
  }
  const turni: Turno[] = [], partite: Partita[] = [];
  const mp = (await leggi(`https://api.aibvc.app/api/tournaments/${id}/matches`).catch(() => null))?.data?.matchesByPhase ?? {};
  const chi = (coppia: Riga | null, segnaposto: unknown): number | string | null => {
    if (coppia) { for (const k of [coppia._id, coppia.id]) if (typeof k === "string" && perId.has(k)) return perId.get(k)!; const nm = testo(coppia.name); if (nm && perNome.has(nm.toLowerCase())) return perNome.get(nm.toLowerCase())!; if (nm) return nm; }
    return testo(segnaposto);
  };
  const perGirone = new Map<string, number>();
  for (const [fase, lista] of Object.entries(mp)) {
    const g = girone(fase);
    const nuovo = !(g && perGirone.has(g));
    const t = nuovo ? turni.length : perGirone.get(g!)!;
    const ms = ((Array.isArray(lista) ? lista : []) as Riga[]).sort((x, y) => (numero(x.timeOrder) ?? 0) - (numero(y.timeOrder) ?? 0));
    for (const x of ms) {
      const sa = punti(x.officialScoreA ?? x.userScoreA), sb = punti(x.officialScoreB ?? x.userScoreB);
      const set = sa.map((v, k) => [v, sb[k] ?? 0]).filter(([v, w]) => v + w > 0);
      const finita = /complet|finish|played|closed|ended/i.test(String(x.status ?? "")) || (set.length > 0 && !/live|progress/i.test(String(x.status ?? "")));
      partite.push({ turno: t, numero: numero(x.matchId ?? x.number), a: chi(x.coupleA, segnaposto(x.placeholderTeamA)), b: chi(x.coupleB, segnaposto(x.placeholderTeamB)),
        data: giornoIt(x.date), ora: testo(x.time) && x.time !== "00:00" ? x.time : null, campo: /^(n\/?a|-|0)?$/i.test(String(x.court ?? "").trim()) ? null : String(x.court).trim(), set, vince: finita && set.length ? chiVince(sa, sb) : null, in_campo: /live|progress/i.test(String(x.status ?? "")) });
    }
    if (nuovo) { turni.push({ n: t, nome: g ? "Girone" : fase, girone: g, fase: /qualif/i.test(fase) ? "QUALIFICATION" : "MAIN_DRAW", classifica: null }); if (g) perGirone.set(g, t); }
  }
  for (const t of turni) if (t.girone) t.classifica = classificaGirone(partite.filter((p) => p.turno === t.n));
  const stato = String(d.status ?? "");
  return {
    torneo: { nome: testo(d.name), dal: giornoIt(d.startDate), al: giornoIt(d.endDate), citta: testo(d.city), quota: numero(d.entryFee), montepremi: numero(d.prizeMoney?.total ?? d.prizeMoney), livello: testo(d.level) },
    fase: /progress|live|ongoing/i.test(stato) ? "IN_PROGRESS" : /complet|finish|closed|ended/i.test(stato) ? "COMPLETED" : /regist|open/i.test(stato) ? "REGISTRATION_OPEN" : stato.toUpperCase() || null,
    squadre, turni, partite, link: `https://aibvc.app/tournament/${id}`,
  };
}

// ---------------------------------------------------------------- FIPAV
async function fipav(codice: string) {
  // "2026/BVLF12318" -> 2026/BVL/F/12318/calendario.json
  const m = codice.match(/^(\d{4})\/BVL([A-Z])(\d{3,7})$/);
  if (!m) return null;
  const cal = (await leggi(`https://media.myvolley.net/public/json/${m[1]}/BVL/${m[2]}/${m[3]}/calendario.json`))?.data;
  if (!cal) return null;
  const squadre: Squadra[] = [], perTitolo = new Map<string, number>();
  const chi = (t: Riga | null): number | string | null => {
    const grezzo = testo(t?.title); if (!grezzo) return null;
    if (/^bye\b/i.test(grezzo)) return "Bye";
    const pl = (t?.players ?? []) as Riga[];
    if (!pl.length && !testo(t?.nome_societa)) return titolo(grezzo);
    if (!perTitolo.has(grezzo)) {
      const g = pl.map((p) => titolo([testo(p.firstname), testo(p.surname)].filter(Boolean).join(" ")) || titolo(p.name)).filter(Boolean);
      const cognomi = pl.map((p) => titolo(testo(p.surname))).filter(Boolean);
      perTitolo.set(grezzo, squadre.length);
      const club = testo(t?.nome_societa);
      squadre.push({ n: squadre.length, giocatori: g, coppia: cognomi.length === 2 ? cognomi.join("/") : titolo(grezzo), punti: null, club: club && !/^\(\d/.test(club) ? titolo(club) : null, ingresso: "MAIN_DRAW" });
    }
    return perTitolo.get(grezzo)!;
  };
  const turni: Turno[] = [], partite: Partita[] = [], perFase = new Map<string, number>();
  let ora_live = false;
  for (const x of ((cal.matches ?? []) as Riga[])) {
    const qual = x.fase?.season_type && x.fase.season_type !== "Main draw";
    const nome = testo(x.fase_label) ?? testo(x.fase?.descrizione) ?? testo(x.day) ?? "Partite";
    const chiave = `${qual ? "Q·" : ""}${nome}`;
    if (!perFase.has(chiave)) { perFase.set(chiave, turni.length); const g = girone(nome); turni.push({ n: turni.length, nome: g ? "Girone" : nome, girone: g, fase: qual ? "QUALIFICATION" : "MAIN_DRAW", classifica: null }); }
    const t = perFase.get(chiave)!;
    const sa = punti(x.pt_a), sb = punti(x.pt_b);
    const set = sa.map((v, k) => [v, sb[k] ?? 0]).filter(([v, w]) => v + w > 0);
    const live = x.is_live === true || x.is_live === 1 || x.is_live === "1";
    if (live) ora_live = true;
    const w1 = numero(x["team1-setwin"]), w2 = numero(x["team2-setwin"]);
    partite.push({ turno: t, numero: numero(x.ng), a: chi(x.team1), b: chi(x.team2), data: testo(x.date), ora: testo(x.time) && x.time !== "00.00" ? String(x.time).replace(".", ":") : null,
      campo: testo(x.bvl?.campo?.name), set, vince: x.played ? (w1 !== null && w2 !== null && w1 !== w2 ? (w1 > w2 ? 0 : 1) : chiVince(sa, sb)) : null, in_campo: live });
  }
  for (const t of turni) if (t.girone) t.classifica = classificaGirone(partite.filter((p) => p.turno === t.n));
  const oggi = new Date().toLocaleDateString("sv-SE", { timeZone: "Europe/Rome" });
  const dal = testo(cal.data_inizio_iso)?.slice(0, 10) ?? null, al = testo(cal.data_fine_iso)?.slice(0, 10) ?? dal;
  const tutteGiocate = partite.length > 0 && partite.every((p) => p.vince !== null || p.a === "Bye" || p.b === "Bye");
  return {
    torneo: { nome: testo(cal.title), dal, al, citta: titolo(cal.comune), quota: null, montepremi: numero(cal.montepremi_valore), livello: testo(cal.tipologia) },
    fase: tutteGiocate && (al ?? oggi) <= oggi ? "COMPLETED" : ora_live || (dal && dal <= oggi && (al ?? dal) >= oggi) ? "IN_PROGRESS" : partite.length ? "DRAW_PUBLISHED" : "SCHEDULED",
    squadre, turni, partite, link: `https://www.federvolley.it/beach-volley`,
    nota: squadre.length ? null : "La FIPAV pubblica le coppie solo quando esce il tabellone.",
  };
}

type Voce = { quando: number; dati: unknown };
const memoria = new Map<string, Voce>();
const DURATA = 45_000;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  let corpo: { ente?: string; codice?: string } = {};
  try { corpo = await req.json(); } catch (_e) { return risposta({ errore: "Richiesta non valida" }, 400); }
  const ente = String(corpo.ente ?? ""), codice = String(corpo.codice ?? "");
  if (!(ente === "aibvc" && /^[a-f0-9]{24}$/.test(codice)) && !(ente === "fipav" && /^\d{4}\/BVL[A-Z]\d{3,7}$/.test(codice))) return risposta({ errore: "Torneo non riconosciuto" }, 400);
  const chiave = `${ente}:${codice}`, adesso = Date.now(), vecchio = memoria.get(chiave);
  const fonte = ente === "aibvc" ? "aibvc.app" : "federvolley.it";
  if (vecchio && adesso - vecchio.quando < DURATA) return risposta({ ...(vecchio.dati as object), letto_il: new Date(vecchio.quando).toISOString(), fonte });
  try {
    const dati = ente === "aibvc" ? await aibvc(codice) : await fipav(codice);
    if (!dati) return risposta({ errore: "Per questo torneo l'ente non ha ancora pubblicato lista d'ingresso e tabellone" }, 404);
    memoria.set(chiave, { quando: adesso, dati });
    if (memoria.size > 400) memoria.delete(memoria.keys().next().value!);
    return risposta({ ...dati, letto_il: new Date(adesso).toISOString(), fonte });
  } catch (e) {
    if (vecchio) return risposta({ ...(vecchio.dati as object), letto_il: new Date(vecchio.quando).toISOString(), fonte, vecchio: true });
    return risposta({ errore: "Dati in tempo reale non disponibili adesso: riprova tra poco", dettaglio: e instanceof Error ? e.message : String(e) }, 502);
  }
});
