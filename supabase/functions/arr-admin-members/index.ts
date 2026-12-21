import { createClient } from "https://esm.sh/@supabase/supabase-js@2.120.1";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY")!;
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const SITE_URL = "https://basti8766.github.io/aerzte-red-redriver/";
// Platzhalter-Adresse für Konten ohne E-Mail (es wird nie eine Mail dorthin geschickt)
const NOMAIL_DOMAIN = "nomail.aerzte-red-river.de";
const LINK_HOURS = { invite: 24 * 7, reset: 24 } as const;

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
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors(origin), "Content-Type": "application/json" },
  });
}

function cleanText(value: unknown, max: number) {
  if (typeof value !== "string") return null;
  const text = value.trim();
  return text ? text.slice(0, max) : null;
}
function cleanUsername(value: unknown) {
  if (typeof value !== "string") return null;
  const u = value.trim().toLowerCase();
  return /^[a-z0-9._-]{3,30}$/.test(u) ? u : null;
}
const isNoMail = (email?: string | null) => !email || email.toLowerCase().endsWith("@" + NOMAIL_DOMAIN);

function b64url(bytes: Uint8Array) {
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
async function sha256(text: string) {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(origin) });
  if (req.method !== "POST") return reply(origin, { error: "Methode nicht erlaubt." }, 405);

  const authorization = req.headers.get("authorization");
  if (!authorization?.startsWith("Bearer ")) return reply(origin, { error: "Anmeldung erforderlich." }, 401);
  const token = authorization.slice("Bearer ".length).trim();

  const callerClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
  const { data: authData, error: authError } = await callerClient.auth.getUser(token);
  if (authError || !authData.user) return reply(origin, { error: "Anmeldung abgelaufen. Bitte erneut anmelden." }, 401);
  const me = authData.user.id;

  const can = async (perm: string) => {
    const { data, error } = await callerClient.rpc("arr_can", { p: perm });
    return !error && data === true;
  };
  const [canView, canEdit, canInvite, canRanks, canRoles, canLinks, canDelete] = await Promise.all([
    can("users_view"), can("users_edit"), can("invite"), can("assign_ranks"), can("assign_roles"), can("password_links"), can("users_delete"),
  ]);
  if (!canView && !canInvite && !canEdit && !canLinks && !canDelete) return reply(origin, { error: "Dir fehlt das Recht „Benutzerübersicht sehen“." }, 403);
  const { data: callerRank, error: rankError } = await callerClient.rpc("arr_rank_of", { p_user: me });
  if (rankError || typeof callerRank !== "number") return reply(origin, { error: "Dein Rang konnte nicht geprüft werden." }, 403);

  const admin = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Einmal-Link erzeugen (alte, unbenutzte Links des Benutzers werden ungültig)
  async function makeLink(userId: string, kind: "invite" | "reset") {
    const raw = b64url(crypto.getRandomValues(new Uint8Array(32)));
    const expires = new Date(Date.now() + LINK_HOURS[kind] * 3600e3).toISOString();
    await admin.from("arr_access_links").delete().eq("user_id", userId).is("used_at", null);
    const { error } = await admin.from("arr_access_links").insert({ user_id: userId, kind, token_hash: await sha256(raw), expires_at: expires, created_by: me });
    if (error) throw error;
    return { link: `${SITE_URL}#link=${raw}`, expires_at: expires, kind };
  }
  async function usernameTaken(u: string, exceptId?: string) {
    const { data } = await admin.from("arr_profiles").select("id").eq("username", u).limit(5);
    return (data || []).some((x) => x.id !== exceptId);
  }
  async function targetRank(userId: string) {
    const { data, error } = await callerClient.rpc("arr_rank_of", { p_user: userId });
    return error ? 1e9 : (data as number);
  }

  try {
    const body = await req.json();

    if (body.action === "list") {
      if (!canView) return reply(origin, { error: "Dir fehlt das Recht „Benutzerübersicht sehen“." }, 403);
      const [{ data: profiles, error: profilesError }, { data: details, error: detailsError }, { data: roles, error: rolesError }, { data: links }] = await Promise.all([
        admin.from("arr_profiles").select("id,display_name,username,discord_name,rank_id,status,is_owner,created_at,timeout_until"),
        admin.from("arr_member_admin_details").select("user_id,service_number,birthday,requested_department"),
        admin.from("arr_member_roles").select("user_id,role_id"),
        admin.from("arr_access_links").select("user_id,kind,expires_at").is("used_at", null),
      ]);
      if (profilesError || detailsError || rolesError) throw profilesError || detailsError || rolesError;
      const detailsByUser = new Map((details || []).map((x) => [x.user_id, x]));
      const emails = new Map<string, string | null>();
      await Promise.all((profiles || []).map(async (p) => {
        const { data } = await admin.auth.admin.getUserById(p.id);
        emails.set(p.id, isNoMail(data?.user?.email) ? null : data!.user!.email!);
      }));
      const members = (profiles || []).map((p) => {
        const l = (links || []).find((x) => x.user_id === p.id);
        return {
          ...p,
          ...(detailsByUser.get(p.id) || {}),
          email: emails.get(p.id) ?? null,
          open_link: l ? { kind: l.kind, expires_at: l.expires_at } : null,
          role_ids: (roles || []).filter((x) => x.user_id === p.id).map((x) => x.role_id),
        };
      });
      return reply(origin, { members });
    }

    if (body.action === "invite") {
      if (!canInvite) return reply(origin, { error: "Dir fehlt das Recht „Benutzer anlegen“." }, 403);
      const displayName = cleanText(body.display_name, 60);
      const username = cleanUsername(body.username);
      const emailIn = cleanText(body.email, 254)?.toLowerCase() || null;
      if (!displayName) return reply(origin, { error: "Bitte einen Charakternamen angeben." }, 400);
      if (!username) return reply(origin, { error: "Der Benutzername muss 3–30 Zeichen haben: Kleinbuchstaben, Zahlen, Punkt, Bindestrich oder Unterstrich." }, 400);
      if (emailIn && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(emailIn)) return reply(origin, { error: "Bitte eine gültige E-Mail-Adresse eingeben." }, 400);
      if (await usernameTaken(username)) return reply(origin, { error: "Dieser Benutzername ist schon vergeben." }, 400);

      let rankId: string | null = cleanText(body.rank_id, 64);
      const { data: def } = await admin.from("arr_ranks").select("id").eq("is_default", true).maybeSingle();
      if (rankId && !canRanks && def?.id !== rankId) return reply(origin, { error: "Ohne „Ränge zuweisen“ kannst du nur mit dem Standardrang anlegen." }, 403);
      if (!rankId) rankId = def?.id ?? null;
      if (rankId) {
        const { data: rank, error: rankErr } = await admin.from("arr_ranks").select("number").eq("id", rankId).maybeSingle();
        if (rankErr || !rank) return reply(origin, { error: "Der ausgewählte Rang wurde nicht gefunden." }, 400);
        if (rank.number >= callerRank) return reply(origin, { error: "Du kannst nur einen Rang unter deinem eigenen vergeben." }, 403);
      }
      const roleIds: string[] = Array.isArray(body.role_ids) ? body.role_ids.filter((x: unknown) => typeof x === "string").slice(0, 30) : [];
      if (roleIds.length) {
        if (!canRoles) return reply(origin, { error: "Dir fehlt das Recht „Rollen zuweisen“." }, 403);
        const { data: myPerms } = await callerClient.rpc("arr_perms_of", { p_user: me });
        const { data: roleRows } = await admin.from("arr_roles").select("id,name,perms").in("id", roleIds);
        const mine = new Set<string>(Array.isArray(myPerms) ? myPerms : []);
        const tooMuch = (roleRows || []).filter((r) => !(r.perms || []).every((x: string) => mine.has(x)));
        if (callerRank < 1000 && tooMuch.length) return reply(origin, { error: "Diese Rolle hat Rechte, die du selbst nicht hast: " + tooMuch.map((r) => r.name).join(", ") }, 403);
      }
      const serviceNumber = cleanText(body.service_number, 8);
      if (serviceNumber && !/^\d{1,8}$/.test(serviceNumber)) return reply(origin, { error: "Die Dienstnummer darf nur aus 1 bis 8 Ziffern bestehen." }, 400);
      const birthday = cleanText(body.birthday, 10);
      if (birthday && !/^\d{4}-\d{2}-\d{2}$/.test(birthday)) return reply(origin, { error: "Bitte ein gültiges Geburtsdatum eingeben." }, 400);
      const department = cleanText(body.requested_department, 80);

      const email = emailIn || `${crypto.randomUUID()}@${NOMAIL_DOMAIN}`;
      const { data: created, error: createError } = await admin.auth.admin.createUser({
        email, email_confirm: true, password: b64url(crypto.getRandomValues(new Uint8Array(24))) + "aA1!",
        user_metadata: { display_name: displayName },
      });
      if (createError || !created.user) {
        const msg = /already|registered|exists/i.test(createError?.message || "") ? "Diese E-Mail-Adresse wird schon verwendet." : (createError?.message || "Konto konnte nicht angelegt werden.");
        return reply(origin, { error: msg }, 400);
      }
      const uid = created.user.id;
      const undo = async () => { await admin.auth.admin.deleteUser(uid); };
      const { error: profileError } = await admin.from("arr_profiles").insert({ id: uid, display_name: displayName, username, status: "invited", is_owner: false, rank_id: rankId });
      if (profileError) { await undo(); throw profileError; }
      const { error: detailsError } = await admin.from("arr_member_admin_details").upsert({
        user_id: uid, service_number: serviceNumber, birthday, requested_department: department, updated_at: new Date().toISOString(),
      }, { onConflict: "user_id" });
      if (detailsError) { await undo(); throw detailsError; }
      if (roleIds.length) await admin.from("arr_member_roles").insert(roleIds.map((r) => ({ user_id: uid, role_id: r, assigned_by: me })));
      const link = await makeLink(uid, "invite");
      await admin.from("arr_log").insert({ actor: me, action: "hat einen Benutzer angelegt:", target: uid, detail: "@" + username });
      return reply(origin, { user_id: uid, ...link });
    }

    if (body.action === "link") {
      const userId = cleanText(body.user_id, 64);
      const { data: target } = await admin.from("arr_profiles").select("id,status,is_owner,display_name").eq("id", userId || "").maybeSingle();
      if (!target) return reply(origin, { error: "Benutzer wurde nicht gefunden." }, 404);
      if (target.status === "invited") {
        if (!canInvite) return reply(origin, { error: "Dir fehlt das Recht „Benutzer anlegen“." }, 403);
        const link = await makeLink(target.id, "invite");
        await admin.from("arr_log").insert({ actor: me, action: "hat einen neuen Einladungslink erstellt für", target: target.id });
        return reply(origin, link);
      }
      if (!canLinks) return reply(origin, { error: "Dir fehlt das Recht „Passwort-Links erstellen“." }, 403);
      if (target.status !== "active") return reply(origin, { error: "Für dieses Konto kann kein Link erstellt werden." }, 400);
      if (target.id === me) return reply(origin, { error: "Dein eigenes Passwort änderst du unter Einstellungen." }, 400);
      if (target.is_owner || (await targetRank(target.id)) >= callerRank) return reply(origin, { error: "Du kannst nur für Benutzer unter deinem Rang einen Link erstellen." }, 403);
      const link = await makeLink(target.id, "reset");
      await admin.from("arr_log").insert({ actor: me, action: "hat einen Passwort-Link erstellt für", target: target.id });
      return reply(origin, link);
    }

    if (body.action === "delete") {
      if (!canDelete) return reply(origin, { error: "Dir fehlt das Recht „Benutzer endgültig löschen“." }, 403);
      const userId = cleanText(body.user_id, 64);
      const { data: target } = await admin.from("arr_profiles").select("id,status,is_owner,display_name,username").eq("id", userId || "").maybeSingle();
      if (!target) return reply(origin, { error: "Benutzer wurde nicht gefunden." }, 404);
      if (target.is_owner || target.id === me) return reply(origin, { error: "Dieses Konto kann nicht gelöscht werden." }, 403);
      if (target.status !== "blocked") return reply(origin, { error: "Nur archivierte Benutzer können endgültig gelöscht werden." }, 400);
      if ((await targetRank(target.id)) >= callerRank) return reply(origin, { error: "Du kannst nur Benutzer unter deinem eigenen Rang löschen." }, 403);
      const { error: delErr } = await admin.from("arr_profiles").delete().eq("id", target.id);
      if (delErr) throw delErr;
      // Anmeldekonto nur löschen, wenn es nirgendwo sonst benutzt wird (z. B. Squad Hub)
      const { data: usedElsewhere, error: useErr } = await admin.rpc("arr_auth_user_used_elsewhere", { p_user: target.id });
      let loginDeleted = false;
      if (!useErr && usedElsewhere === false) {
        const { error: authDelErr } = await admin.auth.admin.deleteUser(target.id);
        loginDeleted = !authDelErr;
      }
      await admin.from("arr_log").insert({ actor: me, action: "hat einen Benutzer endgültig gelöscht:", target: null, detail: target.display_name + (target.username ? " (@" + target.username + ")" : "") });
      return reply(origin, { deleted: true, login_deleted: loginDeleted });
    }

    if (body.action === "update-details") {
      if (!canEdit) return reply(origin, { error: "Dir fehlt das Recht „Benutzerdaten bearbeiten“." }, 403);
      const userId = cleanText(body.user_id, 64);
      const displayName = cleanText(body.display_name, 60);
      if (!userId || !displayName) return reply(origin, { error: "Benutzer und Charaktername werden benötigt." }, 400);
      const { data: target, error: targetError } = await admin.from("arr_profiles").select("id,is_owner,rank_id,username").eq("id", userId).maybeSingle();
      if (targetError || !target) return reply(origin, { error: "Benutzer wurde nicht gefunden." }, 404);
      if (target.is_owner || target.id === me) return reply(origin, { error: "Dieses Konto kann hier nicht bearbeitet werden." }, 403);
      if ((await targetRank(target.id)) >= callerRank) return reply(origin, { error: "Du kannst nur Benutzer unter deinem eigenen Rang bearbeiten." }, 403);

      const patch: Record<string, unknown> = { display_name: displayName, updated_at: new Date().toISOString() };
      if (body.username !== undefined) {
        const username = cleanUsername(body.username);
        if (!username) return reply(origin, { error: "Der Benutzername muss 3–30 Zeichen haben: Kleinbuchstaben, Zahlen, Punkt, Bindestrich oder Unterstrich." }, 400);
        if (await usernameTaken(username, userId)) return reply(origin, { error: "Dieser Benutzername ist schon vergeben." }, 400);
        patch.username = username;
      }
      if (body.email !== undefined) {
        const emailIn = cleanText(body.email, 254)?.toLowerCase() || null;
        if (emailIn && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(emailIn)) return reply(origin, { error: "Bitte eine gültige E-Mail-Adresse eingeben." }, 400);
        const { data: cur } = await admin.auth.admin.getUserById(userId);
        const curMail = isNoMail(cur?.user?.email) ? null : cur!.user!.email!.toLowerCase();
        if (emailIn !== curMail) {
          const { error: mailErr } = await admin.auth.admin.updateUserById(userId, { email: emailIn || `${crypto.randomUUID()}@${NOMAIL_DOMAIN}`, email_confirm: true });
          if (mailErr) return reply(origin, { error: /already|registered|exists/i.test(mailErr.message) ? "Diese E-Mail-Adresse wird schon verwendet." : mailErr.message }, 400);
        }
      }
      const serviceNumber = cleanText(body.service_number, 8);
      if (serviceNumber && !/^\d{1,8}$/.test(serviceNumber)) return reply(origin, { error: "Die Dienstnummer darf nur aus 1 bis 8 Ziffern bestehen." }, 400);
      const birthday = cleanText(body.birthday, 10);
      if (birthday && !/^\d{4}-\d{2}-\d{2}$/.test(birthday)) return reply(origin, { error: "Bitte ein gültiges Geburtsdatum eingeben." }, 400);
      const department = cleanText(body.requested_department, 80);

      const { error: profileError } = await admin.from("arr_profiles").update(patch).eq("id", userId);
      if (profileError) throw profileError;
      const { error: detailsError } = await admin.from("arr_member_admin_details").upsert({
        user_id: userId, service_number: serviceNumber, birthday, requested_department: department, updated_at: new Date().toISOString(),
      }, { onConflict: "user_id" });
      if (detailsError) throw detailsError;
      return reply(origin, { user_id: userId });
    }

    return reply(origin, { error: "Unbekannte Aktion." }, 400);
  } catch (error) {
    console.error("arr-admin-members:", error);
    return reply(origin, { error: error instanceof Error ? error.message : "Interner Fehler." }, 500);
  }
});
