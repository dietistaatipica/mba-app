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


Deno.serve(async (_req) => {
  const inizio = Date.now();
  const url = Deno.env.get("SUPABASE_URL")!;
  const { db, errori } = await servizio(url);
  if (!db) return new Response(JSON.stringify({ errore: errori.join("; ") }), { status: 500, headers: { "Content-Type": "application/json" } });
  const { data: lista, error } = await db.rpc("mutiners_da_leggere", { quanti: 60 });
  if (error) return new Response(JSON.stringify({ errore: error.message }), { status: 500, headers: { "Content-Type": "application/json" } });
  let letti = 0, trovati = 0;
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
      await new Promise((ok) => setTimeout(ok, 300));
    } catch (e) {
      await db.rpc("mutiners_salva", { ente_dato: t.ente, codice_dato: t.codice, lista: [], problema: e instanceof Error ? e.message : String(e) });
    }
  }
  return new Response(JSON.stringify({ letti, coppie_con_mutiners: trovati }), { headers: { "Content-Type": "application/json" } });
});
