// Cerca i Mutiners nei tornei FIPAV e AIBVC di oggi e dei prossimi 14 giorni: legge le liste d'ingresso dalla funzione torneo-live
// (che le prende dai siti ufficiali e le tiene in memoria) e salva le coppie con iscritti di MBA. Verifica JWT spenta.
// La sveglia il database ogni 15 minuti; ogni volta legge un po' di tornei, prima quelli di oggi e domani.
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


// Notifiche dei tornei in corso: al Mutiner la sua prossima gara e l'ultimo risultato; per i Mutiners seguiti da tutti
// (Davis e Bigarelli) "in campo ora" e risultato a chiunque abbia le notifiche. Una volta sola per chiave (avvisi_mandati).
// deno-lint-ignore no-explicit-any
async function avvisi(db: any, t: { ente: string; codice: string }, d: any, seguiti: string[]): Promise<number> {
  // deno-lint-ignore no-explicit-any
  const sq: any[] = d.squadre ?? [], partite: any[] = d.partite ?? [];
  const torneo = d.torneo?.nome ?? "torneo";
  const nome = (x: unknown) => typeof x === "number" ? (sq[x]?.coppia || (sq[x]?.giocatori ?? []).join(" / ")) : String(x ?? "da definire");
  // deno-lint-ignore no-explicit-any
  const ordine = (p: any) => `${p.data ?? "9999"} ${p.ora ?? "99:99"} ${String(p.numero ?? 99999).padStart(6, "0")}`;
  // deno-lint-ignore no-explicit-any
  const id = (p: any) => p.numero != null ? `g${p.numero}` : `i${partite.indexOf(p)}`;
  const personali: unknown[] = [], tutti: unknown[] = [];
  sq.forEach((s, k) => {
    const giocatori: string[] = s.giocatori ?? [];
    if (!giocatori.length) return;
    const mie = partite.filter((p) => p.a === k || p.b === k).sort((x, y) => ordine(x).localeCompare(ordine(y)));
    // deno-lint-ignore no-explicit-any
    const contro = (p: any) => nome(p.a === k ? p.b : p.a);
    // deno-lint-ignore no-explicit-any
    const punti = (p: any) => (p.set ?? []).map(([x, y]: number[]) => p.a === k ? `${x}-${y}` : `${y}-${x}`).join(" ");
    const ultima = mie.filter((p) => p.vince != null && (p.set ?? []).length).at(-1);
    const prossima = mie.find((p) => p.vince == null && p.a !== "Bye" && p.b !== "Bye" && typeof p.a === "number" && typeof p.b === "number");
    const base = `${t.ente}:${t.codice}:${k}`;
    const vinta = ultima ? (ultima.a === k) === (ultima.vince === 0) : false;
    if (ultima) personali.push({ giocatori, chiave: `${base}:r:${id(ultima)}`, titolo: vinta ? "Partita vinta! 🏐" : "Partita finita", testo: `${vinta ? "Vinta" : "Persa"} ${punti(ultima)} contro ${contro(ultima)} · ${torneo}` });
    if (prossima && (prossima.ora || prossima.campo || prossima.in_campo)) personali.push({ giocatori, chiave: `${base}:p:${id(prossima)}`, titolo: "La tua prossima partita",
      testo: [prossima.numero != null ? `Gara ${prossima.numero}` : null, prossima.ora ? `ore ${prossima.ora}` : null, prossima.campo ? `campo ${prossima.campo}` : null].filter(Boolean).join(" · ") + ` contro ${contro(prossima)} · ${torneo}` });
    if (seguiti.some((c) => giocatori.some((g) => g.toLowerCase().includes(c)))) {
      const chi = s.coppia || giocatori.join(" / ");
      const live = mie.find((p) => p.in_campo);
      if (live) tutti.push({ chiave: `tutti:${base}:live:${id(live)}`, titolo: "🔴 Mutiners in campo", testo: `${chi} contro ${contro(live)}${live.campo ? ` · campo ${live.campo}` : ""} · ${torneo}. Seguili nell'app, in Tornei.` });
      if (ultima) tutti.push({ chiave: `tutti:${base}:r:${id(ultima)}`, titolo: vinta ? "Vittoria Mutiners! 🏐" : "Risultato Mutiners", testo: `${chi}: ${vinta ? "vinta" : "persa"} ${punti(ultima)} contro ${contro(ultima)} · ${torneo}` });
    }
  });
  let n = 0;
  if (personali.length) { const { data } = await db.rpc("mutiners_avvisa", { avvisi: personali }); n += Number(data) || 0; }
  if (tutti.length) { const { data } = await db.rpc("avvisa_tutti", { avvisi: tutti }); n += Number(data) || 0; }
  return n;
}

Deno.serve(async (_req) => {
  const inizio = Date.now();
  const url = Deno.env.get("SUPABASE_URL")!;
  const { db, errori } = await servizio(url);
  if (!db) return new Response(JSON.stringify({ errore: errori.join("; ") }), { status: 500, headers: { "Content-Type": "application/json" } });
  const { data: lista, error } = await db.rpc("mutiners_da_leggere", { quanti: 60 });
  if (error) return new Response(JSON.stringify({ errore: error.message }), { status: 500, headers: { "Content-Type": "application/json" } });
  let letti = 0, trovati = 0, avvisi_mandati = 0;
  const { data: seguitiDb } = await db.rpc("mutiners_seguiti");
  const seguiti = ((seguitiDb ?? []) as string[]).filter(Boolean);
  for (const t of (lista ?? []) as { ente: string; codice: string }[]) {
    if (Date.now() - inizio > 90_000) break;
    try {
      const r = await fetch(`${url}/functions/v1/torneo-live`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ ente: t.ente, codice: t.codice }), signal: AbortSignal.timeout(20000) });
      if (r.status === 404 || r.status === 400) { await db.rpc("mutiners_salva", { ente_dato: t.ente, codice_dato: t.codice, lista: [] }); letti++; continue; }
      const d = await r.json();
      if (!r.ok || d.errore) { await db.rpc("mutiners_salva", { ente_dato: t.ente, codice_dato: t.codice, lista: [], problema: String(d.errore ?? r.status) }); continue; }
      const coppie = ((d.squadre ?? []) as { coppia?: string; giocatori?: string[] }[]).filter((s) => (s.giocatori ?? []).length).map((s) => ({ coppia: s.coppia ?? "", giocatori: s.giocatori }));
      const { data: n } = await db.rpc("mutiners_salva", { ente_dato: t.ente, codice_dato: t.codice, lista: coppie });
      letti++; trovati += Number(n) || 0;
      if (d.fase === "IN_PROGRESS") avvisi_mandati += await avvisi(db, t, d, seguiti);
      await new Promise((ok) => setTimeout(ok, 300));
    } catch (e) {
      await db.rpc("mutiners_salva", { ente_dato: t.ente, codice_dato: t.codice, lista: [], problema: e instanceof Error ? e.message : String(e) });
    }
  }
  return new Response(JSON.stringify({ letti, coppie_con_mutiners: trovati, avvisi_mandati }), { headers: { "Content-Type": "application/json" } });
});
