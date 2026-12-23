// ÄRR Portal – verschickt Push-Mitteilungen für neue Benachrichtigungen.
// Wird nur von der Datenbank (Trigger arr_push_on_notify) mit geheimem Header aufgerufen.
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
let cfg: Record<string, string> | null = null;
const json = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ ok: true });
  if (!cfg) {
    const { data, error } = await sb.rpc("arr_push_config");
    if (error || !data?.arr_push_secret || !data?.arr_vapid_private) return json({ error: "config" }, 500);
    cfg = data as Record<string, string>;
    webpush.setVapidDetails("https://basti8766.github.io/aerzte-red-redriver/", cfg.arr_vapid_public, cfg.arr_vapid_private);
  }
  if (req.headers.get("x-arr-secret") !== cfg.arr_push_secret) return json({ error: "forbidden" }, 403);
  const body = await req.json().catch(() => ({}));
  const ids = Array.isArray(body?.ids) ? body.ids.slice(0, 500) : [];
  if (!ids.length) return json({ sent: 0 });
  const { data: rows, error } = await sb.rpc("arr_push_targets", { p_ids: ids });
  if (error) return json({ error: error.message }, 500);
  const dead: string[] = [];
  let sent = 0;
  await Promise.all((rows ?? []).map(async (r: any) => {
    try {
      await webpush.sendNotification(
        { endpoint: r.endpoint, keys: { p256dh: r.p256dh, auth: r.auth } },
        JSON.stringify({ title: r.title, body: r.body, link: r.link || "", tag: r.nid, kind: r.kind }),
        { TTL: 6 * 3600, urgency: "high" },
      );
      sent++;
    } catch (e: any) {
      if (e?.statusCode === 404 || e?.statusCode === 410) dead.push(r.sub_id);
      else console.error("push failed", e?.statusCode, e?.body ?? String(e));
    }
  }));
  if (dead.length) await sb.rpc("arr_push_drop", { p_ids: dead });
  return json({ sent, dropped: dead.length });
});

