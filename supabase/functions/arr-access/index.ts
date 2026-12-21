// Öffentliche Funktion für den Zugang zum Portal (ohne Anmeldung aufrufbar):
// • login:        Anmeldung mit Benutzername + Passwort → gibt die Sitzung zurück
// • check:        prüft einen Einladungs- / Passwort-Link
// • set_password: setzt mit einem gültigen Link das Passwort (und schaltet eingeladene Konten frei)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.120.1";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY")!;
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const allowedOrigins = new Set([
  "https://basti8766.github.io",
  "http://localhost:8000",
  "http://127.0.0.1:8000",
]);
function cors(origin: string | null) {
  const safeOrigin = origin && allowedOrigins.has(origin) ? origin : "https://basti8766.github.io";
  return {
    "Access-Control-Allow-Origin": safeOrigin,
    "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Max-Age": "86400",
    "Vary": "Origin",
  };
}
function reply(origin: string | null, body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors(origin), "Content-Type": "application/json" } });
}
async function sha256(text: string) {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
const BAD_LINK = "Dieser Link ist ungültig, abgelaufen oder wurde schon benutzt. Bitte die Leitung um einen neuen Link.";

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(origin) });
  if (req.method !== "POST") return reply(origin, { error: "Methode nicht erlaubt." }, 405);

  const admin = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });

  async function findLink(token: unknown) {
    if (typeof token !== "string" || token.length < 20 || token.length > 100) return null;
    const { data } = await admin.from("arr_access_links").select("id,user_id,kind,expires_at,used_at").eq("token_hash", await sha256(token)).maybeSingle();
    if (!data || data.used_at || new Date(data.expires_at) < new Date()) return null;
    const { data: prof } = await admin.from("arr_profiles").select("id,display_name,username,status").eq("id", data.user_id).maybeSingle();
    if (!prof || prof.status === "blocked") return null;
    if (data.kind === "invite" && prof.status !== "invited") return null;
    return { link: data, prof };
  }

  try {
    const body = await req.json();

    if (body.action === "login") {
      const login = typeof body.login === "string" ? body.login.trim().toLowerCase() : "";
      const password = typeof body.password === "string" ? body.password : "";
      const wrong = () => reply(origin, { error: "Benutzername oder Passwort ist falsch." }, 400);
      if (!login || !password || login.length > 254 || password.length > 200) return wrong();
      let email = login;
      if (!login.includes("@")) {
        const { data: prof } = await admin.from("arr_profiles").select("id").eq("username", login).maybeSingle();
        if (!prof) return wrong();
        const { data: u } = await admin.auth.admin.getUserById(prof.id);
        if (!u?.user?.email) return wrong();
        email = u.user.email;
      }
      const anon = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
      const { data, error } = await anon.auth.signInWithPassword({ email, password });
      if (error || !data.session) return /rate|too many/i.test(error?.message || "") ? reply(origin, { error: "Zu viele Versuche. Bitte warte kurz." }, 429) : wrong();
      return reply(origin, { access_token: data.session.access_token, refresh_token: data.session.refresh_token });
    }

    if (body.action === "check") {
      const found = await findLink(body.token);
      if (!found) return reply(origin, { error: BAD_LINK }, 400);
      return reply(origin, { kind: found.link.kind, display_name: found.prof.display_name, username: found.prof.username, expires_at: found.link.expires_at });
    }

    if (body.action === "set_password") {
      const password = typeof body.password === "string" ? body.password : "";
      if (password.length < 8 || password.length > 72) return reply(origin, { error: "Das Passwort muss 8 bis 72 Zeichen lang sein." }, 400);
      const found = await findLink(body.token);
      if (!found) return reply(origin, { error: BAD_LINK }, 400);
      // Link zuerst als benutzt markieren (nur einmal verwendbar)
      const { data: claimed } = await admin.from("arr_access_links").update({ used_at: new Date().toISOString() }).eq("id", found.link.id).is("used_at", null).select("id");
      if (!claimed?.length) return reply(origin, { error: BAD_LINK }, 400);
      const { data: u, error: upErr } = await admin.auth.admin.updateUserById(found.prof.id, { password });
      if (upErr || !u?.user) {
        await admin.from("arr_access_links").update({ used_at: null }).eq("id", found.link.id);
        return reply(origin, { error: upErr?.message || "Passwort konnte nicht gesetzt werden." }, 400);
      }
      if (found.link.kind === "invite") {
        await admin.from("arr_profiles").update({ status: "active" }).eq("id", found.prof.id).eq("status", "invited");
        await admin.from("arr_log").insert({ actor: found.prof.id, action: "hat den Zugang aktiviert", target: null });
      } else {
        await admin.from("arr_log").insert({ actor: found.prof.id, action: "hat ein neues Passwort gesetzt", target: null });
      }
      return reply(origin, { email: u.user.email, username: found.prof.username });
    }

    return reply(origin, { error: "Unbekannte Aktion." }, 400);
  } catch (error) {
    console.error("arr-access:", error);
    return reply(origin, { error: "Interner Fehler. Bitte später erneut versuchen." }, 500);
  }
});
