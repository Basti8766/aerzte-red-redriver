// ÄRR Portal – erstellt eine Excel-Datensicherung aller Portal-Inhalte und legt sie im privaten Speicher „arr-backups“ ab.
// Aufruf: wöchentlich per Datenbank-Zeitplan (geheimer Header) oder per Knopf in der Verwaltung (Recht „Sicherungen herunterladen“).
import * as XLSX from "npm:xlsx@0.18.5";
import { createClient } from "npm:@supabase/supabase-js@2";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const sb = createClient(URL_, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-arr-secret", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...cors, "Content-Type": "application/json" } });
const KEEP = 8;
const KIND: Record<string, string> = { contact: "Kontakte", partner: "Kooperationen", applicant: "Bewerbungen", resignation: "Kündigungen", pharma_stock: "Pharmazie Bestand", pharma_sale: "Pharmazie Verkauf", pharma_cash: "Kassenbuch", pharma_collect: "Sammelliste", horse: "Pferde", carriage: "Kutschen", weapon: "Waffen", price: "Preisliste", recipe: "Rezepte", notice: "Wichtige Hinweise" };
const USERCOLS = new Set(["user_id", "created_by", "updated_by", "author_id", "by_id", "target", "actor", "assigned_by", "decided_by"]);
const berlin = (v: string) => { const d = new Date(v); if (isNaN(+d)) return v; return d.toLocaleString("de-DE", { timeZone: "Europe/Berlin", day: "2-digit", month: "2-digit", year: "numeric", hour: "2-digit", minute: "2-digit" }); };
const cell = (v: unknown): unknown => {
  if (v === null || v === undefined) return "";
  if (Array.isArray(v)) return v.some((x) => typeof x === "object") ? JSON.stringify(v).slice(0, 32000) : v.join(", ");
  if (typeof v === "object") return JSON.stringify(v).slice(0, 32000);
  if (typeof v === "string" && /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(v)) return berlin(v);
  if (typeof v === "string") return v.slice(0, 32000);
  return v;
};

async function build(): Promise<{ bytes: Uint8Array; counts: [string, number][] }> {
  const { data, error } = await sb.rpc("arr_backup_data");
  if (error || !data) throw new Error(error?.message || "Keine Daten");
  const d = data as Record<string, any[]>;
  const names: Record<string, string> = Object.fromEntries((d["Mitglieder"] || []).map((p) => [p.id, p.display_name]));
  const ranks: Record<string, string> = Object.fromEntries((d["Ränge"] || []).map((x) => [x.id, x.name]));
  const roles: Record<string, string> = Object.fromEntries((d["Rollen"] || []).map((x) => [x.id, x.name]));
  const wb = XLSX.utils.book_new();
  const counts: [string, number][] = [];
  const add = (title: string, rows: any[], cols?: string[]) => {
    const keys = cols || [...new Set(rows.flatMap((r) => Object.keys(r)))];
    const hdr: string[] = [];
    keys.forEach((k) => { hdr.push(k); if (USERCOLS.has(k)) hdr.push(k + " (Name)"); if (k === "rank_id") hdr.push("Rang (Name)"); if (k === "role_id") hdr.push("Rolle (Name)"); });
    const aoa: unknown[][] = [rows.length ? hdr : ["(keine Einträge)"]];
    rows.forEach((r) => { const line: unknown[] = []; keys.forEach((k) => { line.push(cell(r[k])); if (USERCOLS.has(k)) line.push(r[k] ? names[r[k]] || "" : ""); if (k === "rank_id") line.push(ranks[r[k]] || ""); if (k === "role_id") line.push(roles[r[k]] || ""); }); aoa.push(line); });
    const ws = XLSX.utils.aoa_to_sheet(aoa);
    ws["!cols"] = hdr.map((h, i) => ({ wch: Math.min(60, Math.max(10, String(h).length + 2, ...aoa.slice(1, 150).map((l) => String(l[i] ?? "").length + 2))) }));
    ws["!autofilter"] = rows.length ? { ref: XLSX.utils.encode_range({ s: { r: 0, c: 0 }, e: { r: rows.length, c: hdr.length - 1 } }) } : undefined;
    XLSX.utils.book_append_sheet(wb, ws, title.slice(0, 31));
    counts.push([title, rows.length]);
  };
  const order = ["Mitglieder", "Mitglieder-Details", "Ränge", "Rollen", "Rollen-Zuweisung", "Abmeldungen", "Dienstzeiten", "Städte", "Termine", "Termin-Serien", "Zusagen", "Beiträge", "Antworten", "Umfragen", "Medikamente", "Lehrbuch-Kapitel", "Lehrbuch-Einträge", "Zuständigkeiten"];
  const overview = XLSX.utils.aoa_to_sheet([["Ärzte Red River – Datensicherung"], ["Stand: " + berlin(new Date().toISOString()) + " Uhr (deutsche Zeit)"], ["Nicht enthalten: Anmelde-Daten/Passwörter und E-Mails, Zugangslinks, Push-Abos, persönliche Notizzettel, Benachrichtigungen."], []]);
  XLSX.utils.book_append_sheet(wb, overview, "Übersicht");
  order.forEach((k) => add(k, d[k] || []));
  const recs = d["Datensätze"] || [];
  Object.entries(KIND).forEach(([kind, lab]) => {
    const rows = recs.filter((r) => r.kind === kind);
    if (!rows.length) return;
    const dk = [...new Set(rows.flatMap((r) => Object.keys(r.data || {})))];
    add(lab, rows.map((r) => ({ id: r.id, sort: r.sort, ...(r.data || {}), created_at: r.created_at, created_by: r.created_by, updated_at: r.updated_at, updated_by: r.updated_by })), ["id", "sort", ...dk, "created_at", "created_by", "updated_at", "updated_by"]);
  });
  ["Inventuren", "Verwarnungen", "Personalakte", "Blacklist", "Wochenrückblicke", "Einstellungen", "Protokoll"].forEach((k) => add(k, d[k] || []));
  add("Rohdaten Datensätze", recs.map((r) => ({ ...r, data: JSON.stringify(r.data) })));
  XLSX.utils.sheet_add_aoa(overview, [["Tabellenblatt", "Einträge"], ...counts], { origin: "A5" });
  overview["!cols"] = [{ wch: 30 }, { wch: 12 }];
  const out = XLSX.write(wb, { type: "array", bookType: "xlsx" }) as ArrayBuffer;
  return { bytes: new Uint8Array(out), counts };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Nur POST" }, 405);
  let actor: string | null = null;
  const sec = req.headers.get("x-arr-secret");
  if (sec) {
    const { data } = await sb.rpc("arr_push_config");
    if (!data || sec !== (data as any).arr_push_secret) return json({ error: "forbidden" }, 403);
  } else {
    const auth = req.headers.get("Authorization") || "";
    if (!auth.startsWith("Bearer ")) return json({ error: "Nicht angemeldet." }, 401);
    const uc = createClient(URL_, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
    const { data: u } = await uc.auth.getUser();
    if (!u?.user) return json({ error: "Nicht angemeldet." }, 401);
    const { data: ok } = await uc.rpc("arr_can", { p: "backup_view" });
    if (!ok) return json({ error: "Dir fehlt das Recht „Sicherungen herunterladen“." }, 403);
    actor = u.user.id;
  }
  try {
    const { bytes, counts } = await build();
    const stamp = new Date().toLocaleString("sv-SE", { timeZone: "Europe/Berlin" }).replace(/[: ]/g, (m) => (m === " " ? "_" : "")).slice(0, 15);
    const name = `ARR_Datenbank_Backup_${stamp}.xlsx`;
    const { error: upErr } = await sb.storage.from("arr-backups").upload(name, bytes, { contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", upsert: true });
    if (upErr) throw new Error(upErr.message);
    const { data: list } = await sb.storage.from("arr-backups").list("", { limit: 100, sortBy: { column: "name", order: "desc" } });
    const old = (list || []).filter((f) => f.name.endsWith(".xlsx")).slice(KEEP).map((f) => f.name);
    if (old.length) await sb.storage.from("arr-backups").remove(old);
    await sb.rpc("arr_backup_log", { p_user: actor, p_name: name });
    return json({ name, size: bytes.length, sheets: counts.length, removed: old.length });
  } catch (e) {
    console.error(e);
    return json({ error: String((e as Error)?.message || e) }, 500);
  }
});
