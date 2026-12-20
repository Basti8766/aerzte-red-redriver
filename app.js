(() => {
  'use strict';
  const $ = (s, root = document) => root.querySelector(s);
  const $$ = (s, root = document) => [...root.querySelectorAll(s)];
  const preview = new URLSearchParams(location.search).has('preview');
  const cfg = window.APP_CONFIG || {};
  const configured = !!(cfg.supabaseUrl && cfg.supabasePublishableKey && !cfg.supabasePublishableKey.includes('PASTE_'));
  const db = !preview && configured && window.supabase
    ? window.supabase.createClient(cfg.supabaseUrl, cfg.supabasePublishableKey, { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true } })
    : null;
  const redirectUrl = cfg.redirectUrl || (location.origin + location.pathname);

  // ───────────── Konstanten ─────────────
  const PERMS = {
    'members.approve': 'Neue Mitglieder freischalten',
    'members.manage': 'Mitglieder verwalten (Rollen vergeben, sperren)',
    'roles.manage': 'Rollen und Rechte bearbeiten',
    'forum.post': 'Beiträge und Antworten schreiben',
    'forum.announce': 'Bekanntmachungen veröffentlichen',
    'forum.moderate': 'Forum moderieren (anheften, fremde Beiträge bearbeiten und löschen)',
    'calendar.create': 'Termine erstellen',
    'calendar.manage': 'Alle Termine bearbeiten und löschen',
    'notify.broadcast': 'Rundschreiben an alle senden'
  };
  const CATS = {
    announcements: { tag: 'BEKANNTMACHUNG', cls: 'tag-gold', label: 'Bekanntmachungen' },
    general: { tag: 'ALLGEMEINES', cls: 'tag-green', label: 'Allgemeines' },
    questions: { tag: 'FRAGE', cls: 'tag-blue', label: 'Fragen & Hilfe' }
  };
  const PAGE_NAMES = { overview: 'Übersicht', members: 'Mitglieder', forum: 'Schwarzes Brett', post: 'Beitrag', calendar: 'Kalender', notifications: 'Benachrichtigungen', profile: 'Mein Profil', settings: 'Einstellungen', admin: 'Verwaltung' };
  const RSVP = { yes: 'Zusage', maybe: 'Vielleicht', no: 'Absage' };

  // ───────────── Zustand ─────────────
  const S = {
    user: null, me: null, roles: [], profiles: [], posts: [], replyCounts: {}, replies: [], events: [], rsvps: [], notifications: [], adminMembers: [],
    online: new Set(), page: 'overview', arg: null, forumCat: 'all', calDate: firstOfMonth(new Date()), calView: 'month', adminTab: null,
    lastVisit: 0, entered: false
  };
  let authMode = 'login', toastTimer = 0, presenceChannel = null, dbChannel = null, reloadTimer = 0, heartbeatTimer = 0, pendingTimer = 0;

  // ───────────── Hilfsfunktionen ─────────────
  function esc(s = '') { return String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])); }
  function initials(name = 'RR') { return String(name).split(/\s+/).filter(Boolean).slice(0, 2).map(p => [...p][0]).join('').toUpperCase() || 'RR'; }
  function fmt(d, o) { return new Intl.DateTimeFormat('de-DE', o).format(new Date(d)); }
  function firstOfMonth(d) { return new Date(d.getFullYear(), d.getMonth(), 1); }
  function sameDay(a, b) { a = new Date(a); b = new Date(b); return a.toDateString() === b.toDateString(); }
  function pad(n) { return String(n).padStart(2, '0'); }
  function toLocalInput(iso) { const d = new Date(iso); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`; }
  function rel(d) {
    const diff = (Date.now() - new Date(d)) / 1000;
    if (diff < 60) return 'gerade eben';
    if (diff < 3600) return `vor ${Math.floor(diff / 60)} Min.`;
    if (diff < 86400 && sameDay(d, new Date())) return `vor ${Math.floor(diff / 3600)} Std.`;
    const y = new Date(); y.setDate(y.getDate() - 1);
    if (sameDay(d, y)) return 'gestern, ' + fmt(d, { hour: '2-digit', minute: '2-digit' });
    return fmt(d, { day: '2-digit', month: 'short', year: new Date(d).getFullYear() === new Date().getFullYear() ? undefined : 'numeric' });
  }
  function dayLabel(d) {
    const t = new Date(); const tm = new Date(); tm.setDate(t.getDate() + 1);
    if (sameDay(d, t)) return 'Heute';
    if (sameDay(d, tm)) return 'Morgen';
    return fmt(d, { weekday: 'long' });
  }
  function toast(message, ms = 3000) { const el = $('#toast'); el.textContent = message; el.classList.add('show'); clearTimeout(toastTimer); toastTimer = setTimeout(() => el.classList.remove('show'), ms); }
  function errMsg(e) {
    const m = e?.message || String(e || 'Unbekannter Fehler');
    if (/Invalid login credentials/i.test(m)) return 'E-Mail oder Passwort ist falsch.';
    if (/Email not confirmed/i.test(m)) return 'Bitte bestätige zuerst deine E-Mail-Adresse.';
    if (/User already registered/i.test(m)) return 'Für diese E-Mail gibt es schon ein Konto.';
    if (/Password should be/i.test(m)) return 'Das Passwort muss mindestens 8 Zeichen haben.';
    if (/row-level security|permission denied/i.test(m)) return 'Dafür fehlt dir das Recht.';
    if (/violates check constraint/i.test(m)) return 'Eine Eingabe ist zu kurz oder zu lang.';
    if (/rate limit/i.test(m)) return 'Zu viele Versuche – bitte kurz warten.';
    return m;
  }
  async function run(promise) { const { data, error } = await promise; if (error) throw error; return data; }
  async function guarded(fn, okMsg) { try { const r = await fn(); if (okMsg) toast(okMsg); return r ?? true; } catch (e) { console.warn(e); toast(errMsg(e), 4500); return false; } }

  const roleById = id => S.roles.find(r => r.id === id) || null;
  const profileById = id => S.profiles.find(p => p.id === id) || null;
  const nameOf = id => profileById(id)?.display_name || 'Ehemaliges Mitglied';
  function rankOf(p) { if (!p) return -1; if (p.is_owner) return 1000; return roleById(p.role_id)?.rank ?? 0; }
  function roleLabel(p) { if (!p) return 'Mitglied'; const r = roleById(p.role_id); return r ? r.name : (p.is_owner ? 'Portal-Inhaber' : 'Ohne Rolle'); }
  function roleColor(p) { return roleById(p?.role_id)?.color || '#57b99a'; }
  function can(perm) { const me = S.me; if (!me || me.status !== 'active') return false; if (me.is_owner) return true; return (roleById(me.role_id)?.perms || []).includes(perm); }
  const myPerms = () => S.me?.is_owner ? Object.keys(PERMS) : (roleById(S.me?.role_id)?.perms || []);
  const activeMembers = () => S.profiles.filter(p => p.status === 'active');
  const isOnline = id => S.online.has(id);
  function avatar(p, cls = 'avatar avatar-sm') {
    const c = roleColor(p);
    return `<div class="${cls}" style="background:linear-gradient(145deg,${c}66,${c}22);border-color:${c}99">${esc(initials(p?.display_name))}</div>`;
  }
  function roleTag(p) { const c = roleColor(p); return `<span class="role-tag" style="color:${c};border-color:${c}55;background:${c}18">${esc(roleLabel(p))}${p?.is_owner ? ' ✦' : ''}</span>`; }

  // ───────────── Datenzugriff: Supabase ─────────────
  const remote = db && {
    async join(name) { return run(db.rpc('arr_join', { p_name: name || null })); },
    async loadAll() {
      const uid = S.user.id;
      const [roles, profiles, posts, replies, events, rsvps, notifs] = await Promise.all([
        run(db.from('arr_roles').select('*').order('rank', { ascending: false })),
        run(db.from('arr_profiles').select('id,display_name,discord_name,character_name,bio,role_id,status,is_owner,show_online,notify_enabled,last_seen_at,created_at')),
        run(db.from('arr_posts').select('*').order('created_at', { ascending: false }).limit(500)),
        run(db.from('arr_replies').select('post_id')),
        run(db.from('arr_events').select('*').order('starts_at').limit(1000)),
        run(db.from('arr_rsvps').select('*')),
        run(db.from('arr_notifications').select('*').eq('user_id', uid).order('created_at', { ascending: false }).limit(150))
      ]);
      const replyCounts = {}; replies.forEach(r => { replyCounts[r.post_id] = (replyCounts[r.post_id] || 0) + 1; });
      return { roles, profiles, posts, replyCounts, events, rsvps, notifications: notifs };
    },
    async loadReplies(postId) { return run(db.from('arr_replies').select('*').eq('post_id', postId).order('created_at')); },
    async updateMe(patch) { return run(db.from('arr_profiles').update(patch).eq('id', S.user.id)); },
    async createPost(row) { return run(db.from('arr_posts').insert(row).select().single()); },
    async updatePost(id, patch) { return run(db.from('arr_posts').update(patch).eq('id', id)); },
    async deletePost(id) { return run(db.from('arr_posts').delete().eq('id', id)); },
    async createReply(post_id, body) { return run(db.from('arr_replies').insert({ post_id, body })); },
    async updateReply(id, body) { return run(db.from('arr_replies').update({ body }).eq('id', id)); },
    async deleteReply(id) { return run(db.from('arr_replies').delete().eq('id', id)); },
    async createEvent(row) { return run(db.from('arr_events').insert(row)); },
    async updateEvent(id, row) { return run(db.from('arr_events').update(row).eq('id', id)); },
    async deleteEvent(id) { return run(db.from('arr_events').delete().eq('id', id)); },
    async setRsvp(event_id, status) {
      if (!status) return run(db.from('arr_rsvps').delete().eq('event_id', event_id).eq('user_id', S.user.id));
      return run(db.from('arr_rsvps').upsert({ event_id, user_id: S.user.id, status, updated_at: new Date().toISOString() }));
    },
    async markRead(ids) { let q = db.from('arr_notifications').update({ read: true }).eq('user_id', S.user.id).eq('read', false); if (ids) q = q.in('id', ids); return run(q); },
    async deleteNotifications(ids) { return run(db.from('arr_notifications').delete().in('id', ids)); },
    async setMember(uid, status, roleId) { return run(db.rpc('arr_set_member', { p_user: uid, p_status: status, p_role: roleId || null })); },
    async saveRole(r) { return run(db.rpc('arr_save_role', { p_id: r.id || null, p_name: r.name, p_color: r.color, p_rank: r.rank, p_perms: r.perms })); },
    async deleteRole(id) { return run(db.rpc('arr_delete_role', { p_id: id })); },
    async reorderRoles(ids) { return run(db.rpc('arr_reorder_roles', { p_ids: ids })); },
    async broadcast(title, body) { return run(db.rpc('arr_broadcast', { p_title: title, p_body: body })); },
    async adminMembers() { const data = await run(db.functions.invoke('arr-admin-members', { body: { action: 'list' } })); return data.members || []; },
    async inviteMember(row) { return run(db.functions.invoke('arr-admin-members', { body: { action: 'invite', ...row } })); },
    async updateAdminDetails(uid, row) { return run(db.functions.invoke('arr-admin-members', { body: { action: 'update-details', user_id: uid, ...row } })); }
  };

  // ───────────── Datenzugriff: Vorschau (nur im Browser) ─────────────
  function makeMock() {
    const now = Date.now(), H = 3600e3, D = 24 * H;
    const iso = t => new Date(t).toISOString();
    const at = (days, hour) => { const d = new Date(); d.setDate(d.getDate() + days); d.setHours(hour, 0, 0, 0); return d.toISOString(); };
    let n = 100; const id = () => 'x' + (n++);
    const roles = [
      { id: 'r1', name: 'Leitung', color: '#d0ad68', rank: 100, perms: Object.keys(PERMS) },
      { id: 'r2', name: 'Arzt', color: '#57b99a', rank: 50, perms: ['forum.post', 'calendar.create'] },
      { id: 'r3', name: 'Sanitäter', color: '#77a8bd', rank: 30, perms: ['forum.post', 'calendar.create'] },
      { id: 'r4', name: 'Anwärter', color: '#92a19f', rank: 10, perms: ['forum.post'] }
    ];
    const P = (i, name, role, status, extra = {}) => ({ id: i, display_name: name, discord_name: null, character_name: null, bio: null, role_id: role, status, is_owner: false, show_online: true, notify_enabled: true, last_seen_at: iso(now - 5 * H), created_at: iso(now - 30 * D), ...extra });
    const profiles = [
      P('u1', 'Mary-Beth', 'r1', 'active', { is_owner: true, character_name: 'Dr. Mary-Beth Gaskill', bio: 'Koordiniert die medizinische Versorgung in Valentine.', discord_name: 'marybeth' }),
      P('u2', 'Elias Crowe', 'r2', 'active', { character_name: 'Dr. Elias Crowe', bio: 'Unterwegs zwischen Valentine und Strawberry.' }),
      P('u3', 'Jonah Reed', 'r3', 'active', { bio: 'Bereitschaft und Erstversorgung.' }),
      P('u4', 'Clara Whitmore', 'r2', 'active', { bio: 'Sprechstunde in Saint Denis.' }),
      P('u5', 'Arthur Bell', 'r4', 'active'),
      P('u6', 'Rose Carter', 'r3', 'active'),
      P('u7', 'Samuel Pike', null, 'pending', { discord_name: 'sam_pike', character_name: 'Samuel Pike', created_at: iso(now - 2 * H) })
    ];
    const posts = [
      { id: 'p1', title: 'Willkommen im neuen Ärzteportal', body: 'Hier findet ihr künftig Diensttermine, Neuigkeiten und wichtige Absprachen. Schaut euch gern um und ergänzt euer Profil.', category: 'announcements', author_id: 'u1', pinned: true, created_at: iso(now - 26 * H), updated_at: iso(now - 26 * H) },
      { id: 'p2', title: 'Winterlicher Bereitschaftsdienst', body: 'Tragt bitte eure Verfügbarkeit für die kommenden Tage im Kalender ein, damit wir die Versorgung verlässlich planen können.', category: 'announcements', author_id: 'u1', pinned: false, created_at: iso(now - 20 * H), updated_at: iso(now - 20 * H) },
      { id: 'p3', title: 'Neue Vorräte in Valentine', body: 'Medizinische Ausrüstung wurde am Bahnhof eingelagert. Bitte gebt kurz Bescheid, wenn etwas entnommen wird.', category: 'general', author_id: 'u2', pinned: false, created_at: iso(now - 6 * H), updated_at: iso(now - 6 * H) },
      { id: 'p4', title: 'Wer kann am Sonntag die Schicht übernehmen?', body: 'Ich suche noch Unterstützung für den Bereitschaftsdienst ab 14 Uhr in Saint Denis.', category: 'questions', author_id: 'u3', pinned: false, created_at: iso(now - 2 * H), updated_at: iso(now - 2 * H) }
    ];
    const replies = [
      { id: 'a1', post_id: 'p4', body: 'Ich kann ab 15 Uhr dazukommen.', author_id: 'u4', created_at: iso(now - 90 * 60e3), updated_at: iso(now - 90 * 60e3) },
      { id: 'a2', post_id: 'p3', body: 'Danke! Ich hole morgen Verbände ab.', author_id: 'u3', created_at: iso(now - 4 * H), updated_at: iso(now - 4 * H) }
    ];
    const events = [
      { id: 'e1', title: 'Dienstbesprechung', description: 'Kurze Lagebesprechung und Wochenplanung.', location: 'Valentine · Praxis', starts_at: at(0, 20), ends_at: null, created_by: 'u1' },
      { id: 'e2', title: 'Bereitschaftsdienst', description: 'Ärztliche Bereitschaft in Saint Denis.', location: 'Saint Denis', starts_at: at(2, 14), ends_at: at(2, 18), created_by: 'u1' },
      { id: 'e3', title: 'Versorgungsritt', description: 'Medizinische Vorräte zu den Außenposten bringen.', location: 'Valentine', starts_at: at(5, 12), ends_at: null, created_by: 'u2' }
    ];
    const rsvps = [{ event_id: 'e1', user_id: 'u2', status: 'yes' }, { event_id: 'e1', user_id: 'u3', status: 'maybe' }, { event_id: 'e2', user_id: 'u4', status: 'yes' }];
    const notifications = [
      { id: 'n1', user_id: 'u1', kind: 'member', title: 'Neue Anmeldung', body: 'Samuel Pike wartet auf Freischaltung.', link: 'admin', read: false, created_at: iso(now - 2 * H) },
      { id: 'n2', user_id: 'u1', kind: 'post', title: 'Neuer Beitrag', body: 'Jonah Reed: „Wer kann am Sonntag die Schicht übernehmen?“', link: 'post:p4', read: false, created_at: iso(now - 2 * H) },
      { id: 'n3', user_id: 'u1', kind: 'event', title: 'Neuer Termin', body: 'Versorgungsritt', link: 'event:e3', read: true, created_at: iso(now - 30 * H) }
    ];
    const clone = x => JSON.parse(JSON.stringify(x));
    const counts = () => { const c = {}; replies.forEach(r => { c[r.post_id] = (c[r.post_id] || 0) + 1; }); return c; };
    const me = () => profiles.find(p => p.id === 'u1');
    return {
      async join() { return clone(me()); },
      async loadAll() { return clone({ roles, profiles, posts, replyCounts: counts(), events, rsvps, notifications }); },
      async loadReplies(pid) { return clone(replies.filter(r => r.post_id === pid)); },
      async updateMe(patch) { Object.assign(me(), patch); },
      async createPost(row) { const p = { id: id(), author_id: 'u1', pinned: false, created_at: iso(Date.now()), updated_at: iso(Date.now()), ...row }; posts.unshift(p); return clone(p); },
      async updatePost(pid, patch) { Object.assign(posts.find(p => p.id === pid), patch, { updated_at: iso(Date.now()) }); },
      async deletePost(pid) { posts.splice(posts.findIndex(p => p.id === pid), 1); },
      async createReply(post_id, body) { replies.push({ id: id(), post_id, body, author_id: 'u1', created_at: iso(Date.now()), updated_at: iso(Date.now()) }); },
      async updateReply(rid, body) { Object.assign(replies.find(r => r.id === rid), { body, updated_at: iso(Date.now()) }); },
      async deleteReply(rid) { replies.splice(replies.findIndex(r => r.id === rid), 1); },
      async createEvent(row) { events.push({ id: id(), created_by: 'u1', ...row }); },
      async updateEvent(eid, row) { Object.assign(events.find(e => e.id === eid), row); },
      async deleteEvent(eid) { events.splice(events.findIndex(e => e.id === eid), 1); },
      async setRsvp(event_id, status) { const i = rsvps.findIndex(r => r.event_id === event_id && r.user_id === 'u1'); if (i >= 0) rsvps.splice(i, 1); if (status) rsvps.push({ event_id, user_id: 'u1', status }); },
      async markRead(ids) { notifications.forEach(x => { if (!ids || ids.includes(x.id)) x.read = true; }); },
      async deleteNotifications(ids) { ids.forEach(i => notifications.splice(notifications.findIndex(x => x.id === i), 1)); },
      async setMember(uid, status, roleId) { Object.assign(profiles.find(p => p.id === uid), { status, role_id: roleId || null }); },
      async saveRole(r) { if (r.id) Object.assign(roles.find(x => x.id === r.id), { name: r.name, color: r.color, perms: r.perms }); else roles.push({ ...r, id: id(), rank: Math.min(...roles.map(x => x.rank)) - 1 }); roles.sort((a, b) => b.rank - a.rank); },
      async reorderRoles(ids) { ids.forEach((rid, i) => { roles.find(x => x.id === rid).rank = 990 - i * 10; }); roles.sort((a, b) => b.rank - a.rank); },
      async deleteRole(rid) { roles.splice(roles.findIndex(r => r.id === rid), 1); profiles.forEach(p => { if (p.role_id === rid) p.role_id = null; }); },
      async broadcast() { return profiles.filter(p => p.status === 'active').length; },
      async adminMembers() { return clone(profiles.map(p => ({ ...p, service_number: p.service_number || null, birthday: p.birthday || null, requested_department: p.requested_department || null, role: roleById(p.role_id) }))); },
      async inviteMember(row) { const p = P(id(), row.display_name, row.role_id || null, 'active', { service_number: row.service_number || null, birthday: row.birthday || null, requested_department: row.requested_department || null }); profiles.push(p); return clone(p); },
      async updateAdminDetails(uid, row) { Object.assign(profiles.find(p => p.id === uid), row); }
    };
  }
  const api = preview ? makeMock() : remote;

  // ───────────── Laden & Live-Updates ─────────────
  async function reload() {
    const d = await api.loadAll();
    Object.assign(S, d);
    const fresh = profileById(S.user.id); if (fresh) S.me = fresh;
    if (S.page === 'post' && S.arg) S.replies = await api.loadReplies(S.arg);
    renderAll();
  }
  function scheduleReload() { clearTimeout(reloadTimer); reloadTimer = setTimeout(() => reload().catch(e => console.warn(e)), 400); }

  function startRealtime() {
    if (!db) return;
    dbChannel = db.channel('arr-db')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_posts' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_replies' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_events' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_rsvps' }, scheduleReload)
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'arr_notifications', filter: `user_id=eq.${S.user.id}` }, payload => {
        if (payload.new?.title) toast(`♧ ${payload.new.title}`);
        scheduleReload();
      })
      .subscribe(status => {
        $('#connection-label').textContent = status === 'SUBSCRIBED' ? 'Live verbunden' : 'Verbinde …';
        $('#connection-dot').classList.toggle('online', status === 'SUBSCRIBED');
      });
    presenceChannel = db.channel('arr-online', { config: { presence: { key: S.user.id } } });
    presenceChannel.on('presence', { event: 'sync' }, () => {
      S.online = new Set(Object.keys(presenceChannel.presenceState()));
      renderPresence();
    }).subscribe(async status => { if (status === 'SUBSCRIBED' && S.me.show_online) await presenceChannel.track({ at: new Date().toISOString() }); });
    const beat = () => api.updateMe({ last_seen_at: new Date().toISOString() }).catch(() => {});
    beat(); heartbeatTimer = setInterval(beat, 120000);
    // Zur Sicherheit regelmäßig neu laden, falls ein Live-Ereignis verloren geht
    setInterval(() => { if (document.visibilityState === 'visible') scheduleReload(); }, 90000);
    document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') scheduleReload(); });
  }

  // ───────────── Ansichten wechseln ─────────────
  function showOnly(id) { ['#boot', '#auth-view', '#pending-view', '#app-shell'].forEach(s => $(s).classList.toggle('hidden', s !== id)); }

  function go(page, arg) {
    const h = '#' + page + (arg ? '/' + arg : '');
    if (location.hash !== h) location.hash = h; else show(page, arg);
  }
  function fromHash() {
    const [page, arg] = location.hash.replace(/^#/, '').split('/');
    show(PAGE_NAMES[page] ? page : 'overview', arg || null);
  }
  async function show(page, arg) {
    if (!S.entered) return;
    if (page === 'admin' && !adminTabs().length) page = 'overview';
    if (page === 'post' && !arg) page = 'forum';
    S.page = page; S.arg = arg;
    $$('.page-view').forEach(p => p.classList.toggle('active', p.id === `page-${page}`));
    const navPage = page === 'post' ? 'forum' : page;
    $$('.nav-link[data-page]').forEach(n => n.classList.toggle('active', n.dataset.page === navPage));
    $('#crumb-current').textContent = PAGE_NAMES[page] || page;
    closeSidebar();
    if (page === 'post') {
      $('#post-detail').innerHTML = '<p class="muted pad">Lade Beitrag …</p>'; $('#reply-list').innerHTML = '';
      try { S.replies = await api.loadReplies(arg); } catch (e) { S.replies = []; }
    }
    if (page === 'notifications') setTimeout(() => {
      const unread = S.notifications.filter(n => !n.read && n.kind !== 'member').map(n => n.id);
      if (S.page === 'notifications' && unread.length) api.markRead(unread).then(() => { S.notifications.forEach(n => { if (unread.includes(n.id)) n.read = true; }); renderBadges(); }).catch(() => {});
    }, 2500);
    renderPage(page);
    window.scrollTo({ top: 0 });
  }
  function closeSidebar() { $('#sidebar').classList.remove('open'); $('#sidebar-backdrop').classList.remove('show'); }

  // ───────────── Rendering ─────────────
  function renderAll() { renderIdentity(); renderBadges(); renderPresence(); renderPage(S.page); }
  function renderPage(page) {
    ({ overview: renderOverview, members: renderMembers, forum: renderForum, post: renderPost, calendar: renderCalendar, notifications: renderNotifications, profile: renderProfile, settings: renderSettings, admin: renderAdmin })[page]?.();
    $$('.needs-post').forEach(el => el.classList.toggle('hidden', !can('forum.post')));
    $$('.needs-calendar').forEach(el => el.classList.toggle('hidden', !can('calendar.create')));
  }

  function renderIdentity() {
    const me = S.me; const n = me.display_name;
    $('#side-name').textContent = n; $('#welcome-name').textContent = n.split(' ')[0];
    $('#side-avatar').outerHTML = avatar(me, 'avatar" id="side-avatar');
    $('#top-avatar').textContent = initials(n); $('#profile-avatar').textContent = initials(n);
    $('#side-role').textContent = roleLabel(me);
    $('#settings-email').textContent = S.user?.email || 'Vorschau';
    $('#admin-nav').classList.toggle('hidden', !adminTabs().length);
    const h = new Date().getHours();
    $('#greeting').textContent = h < 5 ? 'Gute Nacht' : h < 11 ? 'Guten Morgen' : h < 18 ? 'Guten Tag' : 'Guten Abend';
  }

  function renderBadges() {
    const unread = S.notifications.filter(n => !n.read).length;
    $$('.unread-count').forEach(x => { x.textContent = String(unread); x.classList.toggle('hidden', !unread); });
    $('.notification-pip').classList.toggle('hidden', !unread);
    document.title = (unread ? `(${unread}) ` : '') + 'Ärzte Red Redriver';
    $('#nav-members').textContent = String(activeMembers().length);
    const fresh = newPosts().length; $('#nav-forum').textContent = String(fresh); $('#nav-forum').classList.toggle('hidden', !fresh);
    const pend = (can('members.approve') || can('members.manage')) ? S.profiles.filter(p => p.status === 'pending').length : 0;
    $('#nav-pending').textContent = String(pend); $('#nav-pending').classList.toggle('hidden', !pend);
  }

  function renderPresence() {
    const onlineMembers = activeMembers().filter(p => isOnline(p.id));
    const c = onlineMembers.length;
    $('#online-count').textContent = `${c} ${c === 1 ? 'Mitglied' : 'Mitglieder'} online`;
    $('#stat-online').textContent = String(c);
    $('#duty-count').textContent = `${c} online`;
    $('#duty-list').innerHTML = onlineMembers.slice(0, 6).map(p => `<button class="mini-member" data-member="${p.id}">${avatar(p)}<span><b>${esc(p.display_name)}</b><small>${esc(roleLabel(p))}</small></span><i class="status-dot"></i></button>`).join('')
      || '<p class="muted empty-line">Gerade ist niemand sonst im Portal.</p>';
    if (S.page === 'members') renderMembers();
  }

  const newPosts = () => S.posts.filter(p => new Date(p.created_at).getTime() > S.lastVisit && p.author_id !== S.me?.id);
  const sortedPosts = list => [...list].sort((a, b) => (b.pinned - a.pinned) || (new Date(b.created_at) - new Date(a.created_at)));
  const upcoming = () => S.events.filter(e => new Date(e.ends_at || e.starts_at) >= new Date(Date.now() - 2 * 3600e3)).sort((a, b) => new Date(a.starts_at) - new Date(b.starts_at));

  function renderOverview() {
    const members = activeMembers();
    $('#stat-members').textContent = String(members.length);
    $('#stat-members-sub').textContent = `${S.roles.length} Rollen im Team`;
    const next = upcoming()[0];
    $('#next-event-stat').textContent = next ? dayLabel(next.starts_at) : '–';
    $('#next-event-sub').textContent = next ? `${next.title} · ${fmt(next.starts_at, { hour: '2-digit', minute: '2-digit' })}` : 'Nichts geplant';
    $('#stat-new-posts').textContent = String(newPosts().length);
    const today = upcoming().filter(e => sameDay(e.starts_at, new Date()));
    if (today.length) {
      $('#hero-pill').textContent = 'HEUTE IM DIENST';
      $('#hero-title').innerHTML = `${esc(today[0].title)}<br>um ${fmt(today[0].starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr.`;
      $('#hero-text').textContent = today[0].location ? `Treffpunkt: ${today[0].location}` : 'Schau in den Kalender für alle Details.';
    } else {
      $('#hero-pill').textContent = 'DIENSTBEREIT';
      $('#hero-title').innerHTML = 'Ein ruhiger Dienst<br>beginnt mit Überblick.';
      $('#hero-text').textContent = 'Behalte Termine, Neuigkeiten und dein Team im Blick.';
    }
    const news = sortedPosts(S.posts).slice(0, 3);
    $('#news-list').innerHTML = news.map((p, i) => `<button class="news-item" data-post="${p.id}"><div class="news-date ${i ? 'muted-date' : ''}"><b>${fmt(p.created_at, { day: '2-digit' })}</b><span>${fmt(p.created_at, { month: 'short' }).replace('.', '').toUpperCase()}</span></div><div><span class="tag ${CATS[p.category].cls}">${p.pinned ? '⚑ ' : ''}${CATS[p.category].tag}</span><h4>${esc(p.title)}</h4><p>${esc(p.body.length > 160 ? p.body.slice(0, 160) + ' …' : p.body)}</p><small>Von ${esc(nameOf(p.author_id))} · ${rel(p.created_at)} · ${S.replyCounts[p.id] || 0} Antworten</small></div></button>`).join('')
      || `<p class="muted empty-line">Noch keine Beiträge. ${can('forum.post') ? 'Schreib den ersten!' : ''}</p>`;
    const up = upcoming().slice(0, 3);
    $('#upcoming-list').innerHTML = up.map((e, i) => `<button class="event-row" data-event="${e.id}"><div class="event-day"><b>${fmt(e.starts_at, { day: '2-digit' })}</b><span>${fmt(e.starts_at, { month: 'short' }).replace('.', '').toUpperCase()}</span></div><div class="event-info"><b>${esc(e.title)}</b><span>${dayLabel(e.starts_at)} · ${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr</span><small>${esc(e.location || 'Ort folgt')}</small></div><span class="event-dot ${i ? 'gold-dot' : ''}"></span></button>`).join('')
      || '<p class="muted empty-line">Keine anstehenden Termine.</p>';
  }

  function renderMembers() {
    const q = ($('#member-search').value || '').toLowerCase().trim();
    const onlyOnline = $('#member-filter').value === 'online';
    const list = activeMembers()
      .filter(p => !q || [p.display_name, p.character_name, p.discord_name, roleLabel(p), p.bio].join(' ').toLowerCase().includes(q))
      .filter(p => !onlyOnline || isOnline(p.id))
      .sort((a, b) => (rankOf(b) - rankOf(a)) || a.display_name.localeCompare(b.display_name, 'de'));
    $('#members-pill').textContent = `${activeMembers().length} MITGLIEDER`;
    $('#members-grid').innerHTML = list.map(p => {
      const on = isOnline(p.id);
      return `<button class="panel member-card" data-member="${p.id}">${avatar(p, 'member-avatar')}<div class="member-copy"><h3>${esc(p.display_name)}</h3>${roleTag(p)}${p.character_name ? `<p class="char-line">${esc(p.character_name)}</p>` : ''}${p.bio ? `<p class="muted">${esc(p.bio)}</p>` : ''}</div><span class="member-state"><i class="status-dot ${on ? '' : 'off'}"></i>${on ? 'Online' : (p.last_seen_at ? rel(p.last_seen_at) : 'Offline')}</span></button>`;
    }).join('') || '<div class="panel empty-panel">Keine Mitglieder gefunden.</div>';
  }

  function openMember(uid) {
    const p = profileById(uid); if (!p) return;
    const on = isOnline(p.id);
    const manage = canManage(p);
    modal({
      eyebrow: 'MITGLIED', title: p.display_name, submit: manage ? 'Verwalten' : null,
      body: `<div class="member-sheet">${avatar(p, 'profile-avatar')}<div>${roleTag(p)}<p class="muted">${on ? '● Gerade online' : (p.last_seen_at ? 'Zuletzt gesehen ' + rel(p.last_seen_at) : 'Offline')}</p></div></div>
        <dl class="detail-list">${p.character_name ? `<dt>Charakter</dt><dd>${esc(p.character_name)}</dd>` : ''}${p.discord_name ? `<dt>Discord</dt><dd>${esc(p.discord_name)}</dd>` : ''}<dt>Dabei seit</dt><dd>${fmt(p.created_at, { day: '2-digit', month: 'long', year: 'numeric' })}</dd></dl>
        ${p.bio ? `<p class="sheet-bio">${esc(p.bio)}</p>` : ''}`,
      onSubmit: () => { S.adminTab = 'members'; setTimeout(() => go('admin'), 0); return true; }
    });
  }

  function renderForum() {
    const counts = { all: S.posts.length }; Object.keys(CATS).forEach(c => { counts[c] = S.posts.filter(p => p.category === c).length; });
    Object.entries(counts).forEach(([k, v]) => { const el = $(`#count-${k}`); if (el) el.textContent = String(v); });
    $$('.category-button').forEach(b => b.classList.toggle('active', b.dataset.category === S.forumCat));
    const list = sortedPosts(S.forumCat === 'all' ? S.posts : S.posts.filter(p => p.category === S.forumCat));
    $('#forum-list').innerHTML = list.map(p => {
      const isNew = new Date(p.created_at).getTime() > S.lastVisit && p.author_id !== S.me.id;
      return `<button class="panel forum-item" data-post="${p.id}"><div class="forum-symbol">${p.pinned ? '⚑' : '▤'}</div><div class="forum-content"><span class="tag ${CATS[p.category].cls}">${CATS[p.category].tag}</span>${isNew ? '<span class="tag tag-new">NEU</span>' : ''}<h3>${esc(p.title)}</h3><p>${esc(p.body.length > 220 ? p.body.slice(0, 220) + ' …' : p.body)}</p><div class="forum-meta"><b>${esc(nameOf(p.author_id))}</b> · ${rel(p.created_at)}</div></div><div class="forum-stats">◌ ${S.replyCounts[p.id] || 0}</div></button>`;
    }).join('') || '<div class="panel empty-panel">In diesem Bereich gibt es noch keine Beiträge.</div>';
  }

  function renderPost() {
    const p = S.posts.find(x => x.id === S.arg);
    if (!p) { $('#post-detail').innerHTML = '<p class="muted pad">Dieser Beitrag existiert nicht mehr.</p>'; $('#reply-list').innerHTML = ''; $('#reply-form').classList.add('hidden'); return; }
    const author = profileById(p.author_id);
    const mine = p.author_id === S.me.id; const mod = can('forum.moderate');
    const edited = new Date(p.updated_at) - new Date(p.created_at) > 60000;
    $('#post-detail').innerHTML = `<div class="post-head">${avatar(author, 'member-avatar')}<div><b>${esc(nameOf(p.author_id))}</b><small>${esc(roleLabel(author))} · ${fmt(p.created_at, { day: '2-digit', month: 'long', hour: '2-digit', minute: '2-digit' })}${edited ? ' · bearbeitet' : ''}</small></div><span class="tag ${CATS[p.category].cls}">${p.pinned ? '⚑ ' : ''}${CATS[p.category].tag}</span></div>
      <h1 class="post-title">${esc(p.title)}</h1><div class="post-body">${esc(p.body)}</div>
      <div class="item-actions">${mod ? `<button class="text-action" data-post-pin="${p.id}">${p.pinned ? 'Lösen' : 'Anheften'}</button>` : ''}${mine || mod ? `<button class="text-action" data-post-edit="${p.id}">Bearbeiten</button><button class="text-action danger-text" data-post-delete="${p.id}">Löschen</button>` : ''}</div>`;
    $('#reply-list').innerHTML = `<p class="eyebrow reply-caption">${S.replies.length} ${S.replies.length === 1 ? 'ANTWORT' : 'ANTWORTEN'}</p>` + S.replies.map(r => {
      const a = profileById(r.author_id); const own = r.author_id === S.me.id;
      return `<article class="panel reply-item">${avatar(a)}<div class="reply-copy"><div class="reply-meta"><b>${esc(nameOf(r.author_id))}</b> · ${rel(r.created_at)}${new Date(r.updated_at) - new Date(r.created_at) > 60000 ? ' · bearbeitet' : ''}</div><p>${esc(r.body)}</p>${own || mod ? `<div class="item-actions">${own ? `<button class="text-action" data-reply-edit="${r.id}">Bearbeiten</button>` : ''}<button class="text-action danger-text" data-reply-delete="${r.id}">Löschen</button></div>` : ''}</div></article>`;
    }).join('');
  }

  function renderCalendar() {
    const d = S.calDate, year = d.getFullYear(), month = d.getMonth();
    $('#month-title').textContent = fmt(d, { month: 'long', year: 'numeric' });
    $('#agenda-title').textContent = `Im ${fmt(d, { month: 'long' })}`;
    $$('.view-switch button').forEach(b => b.classList.toggle('active', b.dataset.view === S.calView));
    $('#calendar-month').classList.toggle('hidden', S.calView !== 'month');
    $('#calendar-list').classList.toggle('hidden', S.calView !== 'list');
    const start = (new Date(year, month, 1).getDay() + 6) % 7;
    let html = ['MO', 'DI', 'MI', 'DO', 'FR', 'SA', 'SO'].map(h => `<div class="cal-weekday">${h}</div>`).join('');
    for (let i = 0; i < 42; i++) {
      const dt = new Date(year, month, 1 - start + i);
      const outside = dt.getMonth() !== month;
      const same = S.events.filter(e => sameDay(e.starts_at, dt)).sort((a, b) => new Date(a.starts_at) - new Date(b.starts_at));
      html += `<div class="cal-day ${outside ? 'outside' : ''} ${sameDay(dt, new Date()) ? 'today' : ''}" data-day="${dt.getFullYear()}-${pad(dt.getMonth() + 1)}-${pad(dt.getDate())}"><span>${dt.getDate()}</span>${same.slice(0, 3).map((e, j) => `<button class="cal-event ${j % 2 ? 'gold-event' : ''}" data-event="${e.id}" title="${esc(e.title)}">${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })} ${esc(e.title)}</button>`).join('')}${same.length > 3 ? `<span class="cal-more">+${same.length - 3}</span>` : ''}</div>`;
    }
    $('#calendar-grid').innerHTML = html;
    $('#calendar-grid').classList.toggle('can-create', can('calendar.create'));
    const thisMonth = S.events.filter(e => { const x = new Date(e.starts_at); return x.getMonth() === month && x.getFullYear() === year; }).sort((a, b) => new Date(a.starts_at) - new Date(b.starts_at));
    $('#agenda-list').innerHTML = thisMonth.map(e => `<button class="agenda-entry" data-event="${e.id}"><span class="agenda-time">${fmt(e.starts_at, { day: '2-digit', month: '2-digit' })}<br>${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })}</span><div><b>${esc(e.title)}</b><small>${esc(e.location || e.description || 'ÄRR Termin')}</small></div></button>`).join('') || '<p class="muted empty-line">Keine Termine eingetragen.</p>';
    // Listenansicht: alle kommenden Termine
    const list = upcoming();
    let lastMonth = '';
    $('#calendar-list').innerHTML = list.map(e => {
      const m = fmt(e.starts_at, { month: 'long', year: 'numeric' });
      const head = m !== lastMonth ? `<p class="eyebrow list-month">${m.toUpperCase()}</p>` : ''; lastMonth = m;
      const yes = S.rsvps.filter(r => r.event_id === e.id && r.status === 'yes').length;
      const mineR = S.rsvps.find(r => r.event_id === e.id && r.user_id === S.me.id);
      return `${head}<button class="event-row list-event" data-event="${e.id}"><div class="event-day"><b>${fmt(e.starts_at, { day: '2-digit' })}</b><span>${fmt(e.starts_at, { weekday: 'short' }).replace('.', '').toUpperCase()}</span></div><div class="event-info"><b>${esc(e.title)}</b><span>${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr${e.ends_at ? ' – ' + fmt(e.ends_at, { hour: '2-digit', minute: '2-digit' }) + ' Uhr' : ''} · ${esc(e.location || 'Ort folgt')}</span><small>${yes} Zusagen${mineR ? ' · Du: ' + RSVP[mineR.status] : ''}</small></div><span class="event-dot"></span></button>`;
    }).join('') || '<p class="muted empty-line">Keine anstehenden Termine.</p>';
  }

  function canEditEvent(e) { return can('calendar.manage') || (e.created_by === S.me.id && can('calendar.create')); }
  function openEvent(eid) {
    const e = S.events.find(x => x.id === eid); if (!e) { toast('Dieser Termin existiert nicht mehr.'); return; }
    const rs = S.rsvps.filter(r => r.event_id === e.id);
    const mine = rs.find(r => r.user_id === S.me.id)?.status;
    const group = st => rs.filter(r => r.status === st).map(r => esc(nameOf(r.user_id)));
    const editable = canEditEvent(e);
    modal({
      eyebrow: 'ÄRR KALENDER', title: e.title, submit: null,
      body: `<dl class="detail-list"><dt>Wann</dt><dd>${fmt(e.starts_at, { weekday: 'long', day: '2-digit', month: 'long' })}, ${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr${e.ends_at ? ' – ' + (sameDay(e.starts_at, e.ends_at) ? '' : fmt(e.ends_at, { day: '2-digit', month: 'short' }) + ', ') + fmt(e.ends_at, { hour: '2-digit', minute: '2-digit' }) + ' Uhr' : ''}</dd>${e.location ? `<dt>Ort</dt><dd>${esc(e.location)}</dd>` : ''}<dt>Eingetragen von</dt><dd>${esc(nameOf(e.created_by))}</dd></dl>
        ${e.description ? `<p class="sheet-bio">${esc(e.description)}</p>` : ''}
        <p class="eyebrow">DEINE ANTWORT</p><div class="rsvp-row">${Object.entries(RSVP).map(([k, v]) => `<button type="button" class="button ${mine === k ? 'primary' : 'ghost'}" data-rsvp="${k}" data-rsvp-event="${e.id}">${v}</button>`).join('')}</div>
        <div class="rsvp-lists">${Object.keys(RSVP).map(k => { const g = group(k); return `<p><b>${RSVP[k]} (${g.length})</b><span>${g.join(', ') || '–'}</span></p>`; }).join('')}</div>
        ${editable ? `<div class="item-actions modal-extra"><button type="button" class="text-action" data-event-edit="${e.id}">Bearbeiten</button><button type="button" class="text-action danger-text" data-event-delete="${e.id}">Löschen</button></div>` : ''}`
    });
  }

  function notifIcon(kind) { return ({ post: '▤', reply: '◌', event: '▦', member: '♙', broadcast: '✦' })[kind] || '♧'; }
  function renderNotifications() {
    $('#notification-list').innerHTML = S.notifications.map(n => `<div class="notification-item ${!n.read ? 'unread' : ''}"><button class="notification-main" data-notif="${n.id}"><div class="notification-icon">${notifIcon(n.kind)}</div><div><h3>${esc(n.title)}</h3><p>${esc(n.body)}</p><small>${rel(n.created_at)}</small></div></button><button class="icon-button small-icon notif-delete" data-notif-delete="${n.id}" aria-label="Löschen">×</button></div>`).join('')
      || '<p class="muted empty-line pad">Keine Benachrichtigungen. Alles erledigt!</p>';
  }

  function renderProfile() {
    const me = S.me;
    $('#profile-name').value = me.display_name || '';
    $('#profile-email').value = S.user?.email || 'Vorschau-Modus';
    $('#profile-discord').value = me.discord_name || '';
    $('#profile-character').value = me.character_name || '';
    $('#profile-bio').value = me.bio || '';
    $('#member-since').textContent = fmt(me.created_at, { day: '2-digit', month: 'long', year: 'numeric' });
    $('#profile-role').textContent = me.is_owner ? `${roleLabel(me)} · Portal-Inhaber` : roleLabel(me);
    const perms = myPerms();
    $('#my-perms').innerHTML = perms.length ? perms.map(p => `<span class="perm-tag">✓ ${esc(PERMS[p])}</span>`).join('') : '<span class="muted">Lesen – weitere Rechte vergibt die Leitung.</span>';
  }

  function renderSettings() {
    $('#presence-setting').checked = !!S.me.show_online;
    $('#notify-setting').checked = !!S.me.notify_enabled;
    setModeLabel();
  }

  // ───────────── Verwaltung ─────────────
  function adminTabs() {
    const t = [];
    if (can('members.approve') || can('members.manage')) t.push('requests');
    if (can('members.manage')) { t.push('users'); t.push('members'); }
    if (can('roles.manage')) t.push('roles');
    if (can('notify.broadcast')) t.push('broadcast');
    return t;
  }
  function canManage(p) { return p && p.id !== S.me.id && !p.is_owner && rankOf(p) < rankOf(S.me) && (p.status === 'pending' ? (can('members.approve') || can('members.manage')) : can('members.manage')); }
  function assignableRoles() { const mine = rankOf(S.me); return S.roles.filter(r => r.rank < mine).sort((a, b) => b.rank - a.rank); }
  function sortedRoles() { return [...S.roles].sort((a, b) => (b.rank - a.rank) || String(a.created_at || '').localeCompare(String(b.created_at || ''))); }
  function lockedCount(list) { const mine = rankOf(S.me); return list.filter(r => r.rank >= mine).length; }
  function inkOn(hex) { const n = parseInt(String(hex).slice(1), 16); const l = (0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255; return l > 0.6 ? '#13201a' : '#f4f7f2'; }
  async function applyRoleOrder(ids, movedName) {
    $('#role-list')?.classList.add('busy');
    if (await guarded(() => api.reorderRoles(ids), movedName ? `„${movedName}“ verschoben.` : null)) await reload();
    else renderAdmin();
  }
  function roleSelect(current, attr) { return `<select class="select-box" ${attr}><option value="">Ohne Rolle</option>${assignableRoles().map(r => `<option value="${r.id}" ${r.id === current ? 'selected' : ''}>${esc(r.name)}</option>`).join('')}</select>`; }

  function renderAdmin() {
    const tabs = adminTabs();
    if (!tabs.includes(S.adminTab)) S.adminTab = tabs[0];
    $$('#admin-tabs button').forEach(b => { b.classList.toggle('hidden', !tabs.includes(b.dataset.tab)); b.classList.toggle('active', b.dataset.tab === S.adminTab); });
    const pending = S.profiles.filter(p => p.status === 'pending');
    $('#tab-pending-count').textContent = String(pending.length); $('#tab-pending-count').classList.toggle('hidden', !pending.length);
    const body = $('#admin-body');
    if (S.adminTab === 'requests') {
      const blocked = S.profiles.filter(p => p.status === 'blocked');
      const def = assignableRoles().slice(-1)[0]?.id;
      body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">WARTEN AUF FREISCHALTUNG</p><h3>Neue Anmeldungen</h3></div></div>${pending.map(p => `<div class="admin-row" data-row="${p.id}">${avatar(p)}<div class="admin-who"><b>${esc(p.display_name)}</b><small>${[p.character_name, p.discord_name && 'Discord: ' + p.discord_name, 'angemeldet ' + rel(p.created_at)].filter(Boolean).map(esc).join(' · ')}</small></div>${roleSelect(def, 'data-role-for="' + p.id + '"')}<button class="button primary" data-approve="${p.id}">Freischalten</button><button class="button ghost" data-reject="${p.id}">Ablehnen</button></div>`).join('') || '<p class="muted empty-line">Keine offenen Anfragen.</p>'}</div>
        ${blocked.length ? `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">GESPERRT ODER ABGELEHNT</p><h3>Gesperrte Konten</h3></div></div>${blocked.map(p => `<div class="admin-row">${avatar(p)}<div class="admin-who"><b>${esc(p.display_name)}</b><small>${esc(p.discord_name || p.character_name || '')}</small></div>${canManage(p) ? `<button class="button ghost" data-unblock="${p.id}">Wieder zulassen</button>` : ''}</div>`).join('')}</div>` : ''}`;
    } else if (S.adminTab === 'members') {
      const list = activeMembers().sort((a, b) => (rankOf(b) - rankOf(a)) || a.display_name.localeCompare(b.display_name, 'de'));
      body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">AKTIVE MITGLIEDER</p><h3>Rollen vergeben</h3></div><span class="pill muted-pill">${list.length}</span></div><p class="muted admin-hint">Du kannst nur Mitgliedern unter deinem Rang Rollen geben, und nur Rollen unter deinem eigenen Rang.</p>${list.map(p => {
        const ok = canManage(p);
        return `<div class="admin-row">${avatar(p)}<div class="admin-who"><b>${esc(p.display_name)}${p.id === S.me.id ? ' (du)' : ''}</b><small>${esc(p.character_name || '')}${p.last_seen_at ? ' · zuletzt ' + rel(p.last_seen_at) : ''}</small></div>${ok ? `${roleSelect(p.role_id, 'data-change-role="' + p.id + '"')}<button class="button ghost danger" data-block="${p.id}">Sperren</button>` : roleTag(p)}</div>`;
      }).join('')}</div>`;
    } else if (S.adminTab === 'users') {
      body.innerHTML = '<div class="panel admin-panel"><p class="muted empty-line">Benutzer werden geladen …</p></div>';
      loadAdminUsers(body);
    } else if (S.adminTab === 'roles') {
      const list = sortedRoles(); const locked = lockedCount(list);
      body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">ROLLEN &amp; RECHTE</p><h3>Rollen im Team</h3></div><button class="button primary" data-role-new>＋ Neue Rolle</button></div><p class="muted admin-hint">Oben steht die höchste Rolle. Mit ▲ ▼ oder durch Ziehen am ⠿ verschiebst du Rollen. Rollen auf oder über deiner eigenen Stufe kannst du nicht verschieben oder bearbeiten.</p><div id="role-list">${list.map((r, i) => {
        const count = activeMembers().filter(p => p.role_id === r.id).length;
        const lock = i < locked;
        return `<div class="admin-row role-row ${lock ? 'locked' : ''}" data-rrow="${r.id}"><span class="mv"><span class="grip" ${lock ? '' : 'draggable="true"'} title="${lock ? 'Gesperrt' : 'Ziehen zum Verschieben'}" aria-hidden="true">⠿</span><button type="button" class="icon-button small-icon" data-role-move="-1" data-role-id="${r.id}" aria-label="Nach oben" ${lock || i <= locked ? 'disabled' : ''}>▲</button><button type="button" class="icon-button small-icon" data-role-move="1" data-role-id="${r.id}" aria-label="Nach unten" ${lock || i === list.length - 1 ? 'disabled' : ''}>▼</button></span><div class="admin-who"><span class="role-badge" style="background:${r.color};color:${inkOn(r.color)}">${esc(r.name)}</span><small>${r.perms.length} von ${Object.keys(PERMS).length} Rechten · ${count} ${count === 1 ? 'Mitglied' : 'Mitglieder'}</small></div>${lock ? '<span class="muted small">🔒 deine Stufe oder höher</span>' : `<button class="button ghost" data-role-edit="${r.id}">Bearbeiten</button>`}</div>`;
      }).join('')}</div></div>`;
    } else if (S.adminTab === 'broadcast') {
      body.innerHTML = `<form class="panel admin-panel" id="broadcast-form"><div class="panel-head"><div><p class="eyebrow">RUNDSCHREIBEN</p><h3>Nachricht an alle Mitglieder</h3></div></div><p class="muted admin-hint">Erscheint bei allen aktiven Mitgliedern unter Benachrichtigungen – auch bei denen, die allgemeine Hinweise ausgeschaltet haben.</p><label class="field">Titel<input name="title" maxlength="120" required placeholder="Zum Beispiel: Dienstplan geändert"></label><label class="field">Nachricht<textarea name="body" rows="4" maxlength="1000" placeholder="Was sollen alle wissen?"></textarea></label><button class="button primary" type="submit">An alle senden</button></form>`;
    }
  }

  async function loadAdminUsers(body = $('#admin-body')) {
    try {
      S.adminMembers = await api.adminMembers();
      if (S.page === 'admin' && S.adminTab === 'users' && body === $('#admin-body')) renderAdminUsers(body);
    } catch (e) {
      body.innerHTML = `<div class="panel admin-panel"><p class="muted">Benutzer konnten nicht geladen werden: ${esc(errMsg(e))}</p></div>`;
    }
  }

  function renderAdminUsers(body = $('#admin-body')) {
    const searchHadFocus = document.activeElement?.id === 'admin-user-search';
    const searchCursor = searchHadFocus ? document.activeElement.selectionStart : null;
    const active = S.adminMembers.filter(p => p.status === 'active');
    const archived = S.adminMembers.filter(p => p.status === 'blocked');
    const admins = active.filter(p => p.is_owner || (p.role?.perms || []).some(x => ['members.approve','members.manage','roles.manage'].includes(x)));
    const q = ($('#admin-user-search')?.value || '').trim().toLowerCase();
    const status = $('#admin-user-status')?.value || 'active';
    const list = S.adminMembers.filter(p => status === 'all' || (status === 'archived' ? p.status === 'blocked' : p.status === 'active'))
      .filter(p => !q || [p.display_name, p.service_number, p.requested_department, p.role?.name].join(' ').toLowerCase().includes(q))
      .sort((a,b) => (rankOf(b)-rankOf(a)) || a.display_name.localeCompare(b.display_name,'de'));
    body.innerHTML = `<div class="admin-user-stats">
      <article class="panel admin-user-stat"><span>Gesamt</span><b>${S.adminMembers.length}</b></article>
      <article class="panel admin-user-stat"><span>Aktiv</span><b>${active.length}</b></article>
      <article class="panel admin-user-stat"><span>Archiv</span><b>${archived.length}</b></article>
      <article class="panel admin-user-stat"><span>Verwaltung</span><b>${admins.length}</b></article>
    </div>
    <div class="admin-user-toolbar"><label class="search-box">⌕<input id="admin-user-search" value="${esc(q)}" placeholder="Name, Dienstnummer, Rang oder Rolle suchen …"></label><button class="button primary" data-user-new>＋ Neuen Benutzer erstellen</button></div>
    <div class="panel admin-user-table-panel"><div class="panel-head"><div><p class="eyebrow">PORTALZUGÄNGE</p><h3>Benutzerübersicht</h3></div><select class="select-box" id="admin-user-status"><option value="active" ${status==='active'?'selected':''}>Aktive Benutzer</option><option value="archived" ${status==='archived'?'selected':''}>Archiv</option><option value="all" ${status==='all'?'selected':''}>Alle Konten</option></select></div>
    <div class="admin-user-table-wrap"><table class="admin-user-table"><thead><tr><th>Benutzer</th><th>DN</th><th>Einstellung</th><th>Geburtstag</th><th>Wunschabteilung</th><th>Rang</th><th>Rollen</th><th>Status</th><th>Aktionen</th></tr></thead><tbody>${list.map(p => {
      const editable = canManage(p);
      const role = p.role || roleById(p.role_id);
      const statusLabel = p.status === 'active' ? 'Aktiv' : p.status === 'blocked' ? 'Archiviert' : 'Wartet';
      return `<tr><td><button class="admin-user-identity" data-user-view="${p.id}">${avatar(p)}<span><b>${esc(p.display_name)}</b><small>${p.character_name ? esc(p.character_name) : (p.discord_name ? 'Discord: '+esc(p.discord_name) : 'ÄRR Mitglied')}</small></span></button></td>
        <td>${esc(p.service_number || '–')}</td><td>${p.created_at ? fmt(p.created_at,{day:'2-digit',month:'2-digit',year:'numeric'}) : '–'}</td>
        <td>${p.birthday ? fmt(p.birthday,{day:'2-digit',month:'2-digit',year:'numeric'}) : '–'}</td><td>${esc(p.requested_department || '–')}</td>
        <td>${role ? `<span class="rank-pill">${esc(role.name)} · ${role.rank}</span>` : '–'}</td><td>${role ? roleTag({ ...p, role_id: role.id }) : '<span class="muted">Ohne Rolle</span>'}</td>
        <td><span class="status-pill ${p.status}">${statusLabel}</span></td><td><div class="admin-user-actions">
          <button class="icon-button small-icon" data-user-view="${p.id}" aria-label="Benutzer ansehen" title="Ansehen">◉</button>
          ${editable ? `<button class="icon-button small-icon" data-user-edit="${p.id}" aria-label="Benutzer bearbeiten" title="Bearbeiten">✎</button>${p.status==='blocked' ? `<button class="icon-button small-icon" data-user-unblock="${p.id}" aria-label="Wieder aktivieren" title="Wieder aktivieren">↻</button>` : `<button class="icon-button small-icon danger" data-user-block="${p.id}" aria-label="Archivieren" title="Archivieren">⌑</button>`}` : ''}
        </div></td></tr>`;
    }).join('') || '<tr><td colspan="9" class="empty-cell">Keine Benutzer gefunden.</td></tr>'}</tbody></table></div></div>`;
    $('#admin-user-search')?.addEventListener('input', () => renderAdminUsers(body));
    $('#admin-user-status')?.addEventListener('change', () => renderAdminUsers(body));
    if (searchHadFocus) { const input = $('#admin-user-search'); input?.focus(); if (searchCursor !== null) input?.setSelectionRange(searchCursor, searchCursor); }
  }

  function openAdminUserEditor(uid = null) {
    const p = uid ? S.adminMembers.find(x => x.id === uid) : null;
    const roleOptions = assignableRoles().map(r => `<option value="${r.id}" ${p?.role_id === r.id ? 'selected' : ''}>${esc(r.name)} · Rang ${r.rank}</option>`).join('');
    modal({
      eyebrow: 'BENUTZERVERWALTUNG', title: uid ? 'Benutzer bearbeiten' : 'Neuen Benutzer einladen',
      submit: uid ? 'Änderungen speichern' : 'Einladung senden',
      body: `${uid ? '' : '<p class="muted admin-hint">Der Benutzer erhält eine E-Mail mit einem sicheren Einladungslink und legt sein Passwort selbst fest.</p>'}
        <label class="field">Anzeigename<input name="display_name" maxlength="40" required value="${esc(p?.display_name || '')}" placeholder="Vor- und Nachname"></label>
        ${uid ? '' : '<label class="field">E-Mail-Adresse<input name="email" type="email" maxlength="254" required autocomplete="email" placeholder="name@beispiel.de"></label>'}
        <div class="form-grid"><label class="field">Dienstnummer<input name="service_number" inputmode="numeric" pattern="[0-9]{1,8}" maxlength="8" value="${esc(p?.service_number || '')}" placeholder="Optional"></label><label class="field">Geburtstag<input name="birthday" type="date" value="${esc(p?.birthday || '')}"></label></div>
        <label class="field">Wunschabteilung<input name="requested_department" maxlength="80" value="${esc(p?.requested_department || '')}" placeholder="Optional"></label>
        <label class="field">Rolle<select class="select-box" name="role_id"><option value="">Ohne Rolle</option>${roleOptions}</select></label>`,
      onSubmit: async fd => {
        const row = { display_name: String(fd.get('display_name')).trim(), service_number: String(fd.get('service_number') || '').trim() || null, birthday: String(fd.get('birthday') || '') || null, requested_department: String(fd.get('requested_department') || '').trim() || null, role_id: String(fd.get('role_id') || '') || null };
        if (row.display_name.length < 1) { toast('Bitte einen Anzeigenamen angeben.'); return false; }
        if (uid) {
          const saved = await guarded(() => api.updateAdminDetails(uid, { display_name: row.display_name, service_number: row.service_number, birthday: row.birthday, requested_department: row.requested_department }), 'Benutzerdaten gespeichert.');
          if (!saved) return false;
          const old = S.adminMembers.find(x => x.id === uid);
          if (old && old.status !== 'blocked' && old.role_id !== row.role_id) {
            const changed = await guarded(() => api.setMember(uid, 'active', row.role_id), 'Rolle aktualisiert.');
            if (!changed) return false;
          }
        } else {
          const invited = await guarded(() => api.inviteMember({ ...row, email: String(fd.get('email') || '').trim() }), 'Einladung wurde versendet.');
          if (!invited) return false;
        }
        await reload();
        return true;
      }
    });
  }

  function openRoleEditor(rid) {
    const r = rid ? S.roles.find(x => x.id === rid) : { name: '', color: '#57b99a', rank: null, perms: ['forum.post'] };
    const mineP = myPerms();
    modal({
      eyebrow: 'ROLLEN & RECHTE', title: rid ? 'Rolle bearbeiten' : 'Neue Rolle', submit: 'Rolle speichern',
      body: `<div class="form-grid"><label class="field">Name<input name="name" maxlength="40" required value="${esc(r.name)}"></label><label class="field">Farbe<input name="color" type="color" value="${esc(r.color)}" class="color-input"></label></div>${rid ? '' : '<p class="muted admin-hint">Neue Rollen kommen ganz nach unten. Danach kannst du sie in der Liste nach oben schieben.</p>'}<p class="eyebrow">RECHTE</p><div class="perm-checks">${Object.entries(PERMS).map(([k, v]) => `<label class="check-row ${mineP.includes(k) ? '' : 'disabled'}"><input type="checkbox" name="perm" value="${k}" ${r.perms.includes(k) ? 'checked' : ''} ${mineP.includes(k) ? '' : 'disabled'}><span>${esc(v)}</span></label>`).join('')}</div>${rid ? `<div class="item-actions modal-extra"><button type="button" class="text-action danger-text" data-role-delete="${rid}">Rolle löschen</button></div>` : ''}`,
      onSubmit: async fd => {
        const perms = fd.getAll('perm');
        // Rechte, die man selbst nicht hat, bleiben unverändert erhalten
        if (rid) r.perms.filter(p => !mineP.includes(p)).forEach(p => perms.push(p));
        const ok = await guarded(() => api.saveRole({ id: rid, name: String(fd.get('name')).trim(), color: String(fd.get('color')), rank: rid ? r.rank : null, perms }), 'Rolle gespeichert.');
        if (ok) await reload();
        return ok;
      }
    });
  }

  // ───────────── Modal ─────────────
  let modalSubmit = null;
  function modal({ eyebrow = 'ÄRR PORTAL', title, body, submit = 'Speichern', onSubmit, danger = false }) {
    $('#modal-eyebrow').textContent = eyebrow; $('#modal-title').textContent = title;
    $('#modal-fields').innerHTML = body;
    const btn = $('#modal-submit');
    btn.classList.toggle('hidden', !submit); btn.textContent = submit || '';
    btn.classList.toggle('danger-button', danger);
    $('#modal-cancel').textContent = submit ? 'Abbrechen' : 'Schließen';
    modalSubmit = onSubmit || null;
    const m = $('#modal'); if (!m.open) m.showModal();
    setTimeout(() => $('#modal-fields input:not([disabled]):not([type=checkbox]):not([type=color]), #modal-fields textarea')?.focus(), 30);
  }
  function confirmBox(title, text, label, fn) {
    modal({ eyebrow: 'BITTE BESTÄTIGEN', title, body: `<p class="muted">${esc(text)}</p>`, submit: label, danger: true, onSubmit: fn });
  }
  $('#modal-form').addEventListener('submit', async e => {
    e.preventDefault();
    if (e.submitter?.value === 'cancel') { $('#modal').close(); return; }
    if (!modalSubmit) { $('#modal').close(); return; }
    const btn = $('#modal-submit'); btn.disabled = true;
    const fn = modalSubmit;
    try { const ok = await fn(new FormData($('#modal-form'))); if (ok !== false && modalSubmit === fn) $('#modal').close(); }
    finally { btn.disabled = false; }
  });
  $('#modal').addEventListener('close', () => { if ($('#modal').open) return; modalSubmit = null; $('#modal-fields').innerHTML = ''; });

  // ───────────── Formulare: Beitrag & Termin ─────────────
  function openPostEditor(pid) {
    const p = pid ? S.posts.find(x => x.id === pid) : { title: '', body: '', category: S.forumCat !== 'all' && (S.forumCat !== 'announcements' || can('forum.announce')) ? S.forumCat : 'general' };
    const cats = Object.entries(CATS).filter(([k]) => k !== 'announcements' || can('forum.announce') || p.category === 'announcements');
    modal({
      eyebrow: 'SCHWARZES BRETT', title: pid ? 'Beitrag bearbeiten' : 'Beitrag erstellen', submit: pid ? 'Speichern' : 'Veröffentlichen',
      body: `<label class="field">Titel<input name="title" minlength="3" maxlength="120" required value="${esc(p.title)}" placeholder="Worum geht es?"></label><label class="field">Bereich<select name="category" class="select-box">${cats.map(([k, v]) => `<option value="${k}" ${p.category === k ? 'selected' : ''}>${v.label}</option>`).join('')}</select></label><label class="field">Nachricht<textarea name="body" rows="7" maxlength="6000" required placeholder="Schreibe deine Nachricht …">${esc(p.body)}</textarea></label>`,
      onSubmit: async fd => {
        const row = { title: String(fd.get('title')).trim(), body: String(fd.get('body')).trim(), category: String(fd.get('category')) };
        if (row.title.length < 3) { toast('Der Titel braucht mindestens 3 Zeichen.'); return false; }
        if (!row.body) { toast('Bitte schreib eine Nachricht.'); return false; }
        const res = await guarded(() => pid ? api.updatePost(pid, row) : api.createPost(row), pid ? 'Beitrag gespeichert.' : 'Beitrag veröffentlicht.');
        if (!res) return false;
        await reload();
        if (!pid && res?.id) go('post', res.id);
        return true;
      }
    });
  }

  function openEventEditor(eid, day) {
    let e = eid ? S.events.find(x => x.id === eid) : null;
    const startDefault = day ? `${day}T19:00` : (() => { const d = new Date(); d.setHours(d.getHours() + 1, 0, 0, 0); return toLocalInput(d); })();
    modal({
      eyebrow: 'ÄRR KALENDER', title: eid ? 'Termin bearbeiten' : 'Termin erstellen', submit: 'Termin speichern',
      body: `<label class="field">Titel<input name="title" minlength="3" maxlength="120" required value="${esc(e?.title || '')}" placeholder="Zum Beispiel: Dienstbesprechung"></label><div class="form-grid"><label class="field">Beginn<input name="starts_at" type="datetime-local" required value="${e ? toLocalInput(e.starts_at) : startDefault}"></label><label class="field">Ende (optional)<input name="ends_at" type="datetime-local" value="${e?.ends_at ? toLocalInput(e.ends_at) : ''}"></label></div><label class="field">Ort<input name="location" maxlength="120" value="${esc(e?.location || '')}" placeholder="Zum Beispiel: Valentine · Praxis"></label><label class="field">Beschreibung<textarea name="description" rows="3" maxlength="3000" placeholder="Weitere Informationen …">${esc(e?.description || '')}</textarea></label>`,
      onSubmit: async fd => {
        const s = String(fd.get('starts_at')), en = String(fd.get('ends_at') || '');
        if (!s) { toast('Bitte Beginn angeben.'); return false; }
        const row = { title: String(fd.get('title')).trim(), starts_at: new Date(s).toISOString(), ends_at: en ? new Date(en).toISOString() : null, location: String(fd.get('location') || '').trim() || null, description: String(fd.get('description') || '').trim() || null };
        if (row.ends_at && row.ends_at < row.starts_at) { toast('Das Ende liegt vor dem Beginn.'); return false; }
        const ok = await guarded(() => eid ? api.updateEvent(eid, row) : api.createEvent(row), 'Termin gespeichert.');
        if (ok) { S.calDate = firstOfMonth(new Date(row.starts_at)); await reload(); }
        return ok;
      }
    });
  }

  // ───────────── Klicks (zentral) ─────────────
  document.addEventListener('click', async e => {
    const t = e.target.closest('button, [data-day]'); if (!t) return;
    const d = t.dataset;
    if (t.closest('#auth-view, #pending-view')) return;
    if (d.page) { if (d.filter) { $('#member-filter').value = d.filter; } if ($('#modal').open) $('#modal').close(); go(d.page); return; }
    if (d.action === 'new-post') return openPostEditor();
    if (d.action === 'new-event') return openEventEditor();
    if (d.post) return go('post', d.post);
    if (d.event) { e.stopPropagation(); return openEvent(d.event); }
    if (d.member) return openMember(d.member);
    if (d.day !== undefined && t.classList.contains('cal-day')) {
      const [y, mo, da] = d.day.split('-').map(Number); const dayDate = new Date(y, mo - 1, da);
      const evs = S.events.filter(x => sameDay(x.starts_at, dayDate)).sort((a, b) => new Date(a.starts_at) - new Date(b.starts_at));
      if (evs.length === 1) return openEvent(evs[0].id);
      if (evs.length > 1) return modal({ eyebrow: 'ÄRR KALENDER', title: fmt(dayDate, { weekday: 'long', day: '2-digit', month: 'long' }), submit: can('calendar.create') ? '＋ Termin an diesem Tag' : null,
        body: evs.map(x => `<button type="button" class="event-row" data-event="${x.id}"><div class="event-info"><b>${esc(x.title)}</b><span>${fmt(x.starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr · ${esc(x.location || 'Ort folgt')}</span></div></button>`).join(''),
        onSubmit: () => { setTimeout(() => openEventEditor(null, d.day), 0); return true; } });
      if (can('calendar.create')) openEventEditor(null, d.day);
      return;
    }
    if (d.category) { S.forumCat = d.category; return renderForum(); }
    if (d.view) { S.calView = d.view; return renderCalendar(); }
    if (d.tab) { S.adminTab = d.tab; return renderAdmin(); }
    // Beiträge
    if (d.postEdit) return openPostEditor(d.postEdit);
    if (d.postPin) { const p = S.posts.find(x => x.id === d.postPin); if (await guarded(() => api.updatePost(p.id, { pinned: !p.pinned }), p.pinned ? 'Beitrag gelöst.' : 'Beitrag angeheftet.')) await reload(); return; }
    if (d.postDelete) return confirmBox('Beitrag löschen?', 'Der Beitrag und alle Antworten werden endgültig gelöscht.', 'Löschen', async () => { const ok = await guarded(() => api.deletePost(d.postDelete), 'Beitrag gelöscht.'); if (ok) { await reload(); go('forum'); } return ok; });
    if (d.replyEdit) {
      const r = S.replies.find(x => x.id === d.replyEdit);
      return modal({ eyebrow: 'ANTWORT', title: 'Antwort bearbeiten', body: `<label class="field">Antwort<textarea name="body" rows="5" maxlength="3000" required>${esc(r.body)}</textarea></label>`, onSubmit: async fd => { const ok = await guarded(() => api.updateReply(r.id, String(fd.get('body')).trim()), 'Antwort gespeichert.'); if (ok) await reload(); return ok; } });
    }
    if (d.replyDelete) return confirmBox('Antwort löschen?', 'Die Antwort wird endgültig gelöscht.', 'Löschen', async () => { const ok = await guarded(() => api.deleteReply(d.replyDelete), 'Antwort gelöscht.'); if (ok) await reload(); return ok; });
    // Termine
    if (d.rsvp) {
      const ev = d.rsvpEvent; const cur = S.rsvps.find(r => r.event_id === ev && r.user_id === S.me.id)?.status;
      const next = cur === d.rsvp ? null : d.rsvp;
      if (await guarded(() => api.setRsvp(ev, next), next ? `Gespeichert: ${RSVP[next]}` : 'Antwort zurückgenommen.')) { await reload(); openEvent(ev); }
      return;
    }
    if (d.eventEdit) return openEventEditor(d.eventEdit);
    if (d.eventDelete) return confirmBox('Termin löschen?', 'Der Termin und alle Zusagen werden gelöscht.', 'Löschen', async () => { const ok = await guarded(() => api.deleteEvent(d.eventDelete), 'Termin gelöscht.'); if (ok) await reload(); return ok; });
    // Benachrichtigungen
    if (d.notif) {
      const n = S.notifications.find(x => x.id === d.notif); if (!n) return;
      if (!n.read) { n.read = true; api.markRead([n.id]).catch(() => {}); renderBadges(); renderNotifications(); }
      const [kind, ref] = String(n.link || '').split(':');
      if (kind === 'post' && ref) return go('post', ref);
      if (kind === 'event' && ref) { const ev = S.events.find(x => x.id === ref); if (ev) S.calDate = firstOfMonth(new Date(ev.starts_at)); go('calendar'); return setTimeout(() => openEvent(ref), 50); }
      if (kind === 'admin') { S.adminTab = 'requests'; return go('admin'); }
      if (PAGE_NAMES[kind]) return go(kind);
      return;
    }
    if (d.notifDelete) { if (await guarded(() => api.deleteNotifications([d.notifDelete]))) { S.notifications = S.notifications.filter(n => n.id !== d.notifDelete); renderNotifications(); renderBadges(); } return; }
    // Verwaltung
    if (d.userNew !== undefined) return openAdminUserEditor();
    if (d.userView) return openMember(d.userView);
    if (d.userEdit) return openAdminUserEditor(d.userEdit);
    if (d.userBlock) return confirmBox('Benutzer archivieren?', 'Der Login bleibt erhalten, aber der Zugang zum Portal wird gesperrt.', 'Archivieren', async () => { const ok = await guarded(() => api.setMember(d.userBlock, 'blocked', profileById(d.userBlock)?.role_id), 'Benutzer archiviert.'); if (ok) await reload(); return ok; });
    if (d.userUnblock) { if (await guarded(() => api.setMember(d.userUnblock, 'active', profileById(d.userUnblock)?.role_id), 'Benutzer wieder aktiviert.')) await reload(); return; }
    if (d.approve) { const role = $(`[data-role-for="${d.approve}"]`)?.value || null; if (await guarded(() => api.setMember(d.approve, 'active', role), `${nameOf(d.approve)} ist freigeschaltet.`)) await reload(); return; }
    if (d.reject) return confirmBox('Anfrage ablehnen?', `${nameOf(d.reject)} bekommt keinen Zugang. Du kannst das später unter „Gesperrte Konten“ rückgängig machen.`, 'Ablehnen', async () => { const ok = await guarded(() => api.setMember(d.reject, 'blocked', null), 'Anfrage abgelehnt.'); if (ok) await reload(); return ok; });
    if (d.block) return confirmBox('Mitglied sperren?', `${nameOf(d.block)} verliert sofort den Zugang zum Portal.`, 'Sperren', async () => { const ok = await guarded(() => api.setMember(d.block, 'blocked', profileById(d.block)?.role_id), 'Mitglied gesperrt.'); if (ok) await reload(); return ok; });
    if (d.unblock) { if (await guarded(() => api.setMember(d.unblock, 'pending', null), 'Wieder in die Anfragen verschoben.')) await reload(); return; }
    if (d.roleMove) {
      const list = sortedRoles(); const i = list.findIndex(r => r.id === d.roleId); const j = i + Number(d.roleMove);
      if (i < 0 || j < lockedCount(list) || j >= list.length) return;
      const ids = list.map(r => r.id); [ids[i], ids[j]] = [ids[j], ids[i]];
      return applyRoleOrder(ids, list[i].name);
    }
    if (d.roleNew !== undefined) return openRoleEditor(null);
    if (d.roleEdit) return openRoleEditor(d.roleEdit);
    if (d.roleDelete) { const r = S.roles.find(x => x.id === d.roleDelete); return confirmBox(`Rolle „${r.name}“ löschen?`, 'Mitglieder mit dieser Rolle stehen danach ohne Rolle da.', 'Löschen', async () => { const ok = await guarded(() => api.deleteRole(r.id), 'Rolle gelöscht.'); if (ok) await reload(); return ok; }); }
  });

  (() => {
    let from = null; const box = $('#admin-body');
    const clear = () => box.querySelectorAll('.dragging,.dropb,.dropa').forEach(x => x.classList.remove('dragging', 'dropb', 'dropa'));
    box.addEventListener('dragstart', e => { const row = e.target.closest?.('.grip')?.closest('[data-rrow]'); if (!row || row.classList.contains('locked')) { from = null; return; } from = row.dataset.rrow; row.classList.add('dragging'); e.dataTransfer.effectAllowed = 'move'; try { e.dataTransfer.setData('text/plain', from); e.dataTransfer.setDragImage(row, 20, 20); } catch {} });
    box.addEventListener('dragover', e => { if (!from) return; const row = e.target.closest('[data-rrow]'); if (!row) return; e.preventDefault(); box.querySelectorAll('.dropb,.dropa').forEach(x => x.classList.remove('dropb', 'dropa')); if (row.dataset.rrow === from) return; const rc = row.getBoundingClientRect(); row.classList.add(e.clientY < rc.top + rc.height / 2 ? 'dropb' : 'dropa'); });
    box.addEventListener('drop', e => {
      if (!from) return; e.preventDefault();
      const row = e.target.closest('[data-rrow]'); const list = sortedRoles(); const ids = list.map(r => r.id); const i = ids.indexOf(from);
      if (row && i >= 0 && row.dataset.rrow !== from) {
        const rc = row.getBoundingClientRect(), before = e.clientY < rc.top + rc.height / 2;
        ids.splice(i, 1); let j = ids.indexOf(row.dataset.rrow); if (!before) j++;
        const locked = lockedCount(list);
        if (j < locked) toast('Rollen auf oder über deiner Stufe kannst du nicht verschieben.');
        else { ids.splice(j, 0, from); applyRoleOrder(ids, list[i].name); }
      }
      from = null; clear();
    });
    box.addEventListener('dragend', () => { from = null; clear(); });
  })();

  document.addEventListener('change', async e => {
    const t = e.target;
    if (t.dataset.changeRole) {
      const uid = t.dataset.changeRole;
      if (await guarded(() => api.setMember(uid, 'active', t.value || null), `Rolle von ${nameOf(uid)} geändert.`)) await reload(); else renderAdmin();
    }
  });
  document.addEventListener('submit', async e => {
    if (e.target.id !== 'broadcast-form') return;
    e.preventDefault();
    const fd = new FormData(e.target);
    const n = await guarded(() => api.broadcast(String(fd.get('title')).trim(), String(fd.get('body') || '').trim()));
    if (n !== false) { toast(`Rundschreiben an ${n} Mitglieder gesendet.`); e.target.reset(); await reload(); }
  });

  // ───────────── Feste Bedienelemente ─────────────
  function setModeLabel() { const light = document.body.classList.contains('light'); $('#theme-toggle').textContent = light ? '☀' : '☾'; $('#theme-setting').textContent = light ? 'Hellmodus' : 'Dunkelmodus'; $('meta[name=theme-color]').content = light ? '#f8faf8' : '#0b1118'; }
  try { if (localStorage.getItem('arr-theme') === 'light') document.body.classList.add('light'); } catch {}
  setModeLabel();
  $('#theme-toggle').addEventListener('click', () => { document.body.classList.toggle('light'); try { localStorage.setItem('arr-theme', document.body.classList.contains('light') ? 'light' : 'dark'); } catch {} setModeLabel(); });
  $('#theme-setting').addEventListener('click', () => $('#theme-toggle').click());
  $('#menu-toggle').addEventListener('click', () => { $('#sidebar').classList.add('open'); $('#sidebar-backdrop').classList.add('show'); });
  $('#mobile-close').addEventListener('click', closeSidebar);
  $('#sidebar-backdrop').addEventListener('click', closeSidebar);
  $('#member-search').addEventListener('input', renderMembers);
  $('#member-filter').addEventListener('change', renderMembers);
  $('#prev-month').addEventListener('click', () => { S.calDate = new Date(S.calDate.getFullYear(), S.calDate.getMonth() - 1, 1); renderCalendar(); });
  $('#next-month').addEventListener('click', () => { S.calDate = new Date(S.calDate.getFullYear(), S.calDate.getMonth() + 1, 1); renderCalendar(); });
  $('#go-today').addEventListener('click', () => { S.calDate = firstOfMonth(new Date()); renderCalendar(); });
  $('#mark-read').addEventListener('click', async () => { if (await guarded(() => api.markRead(null), 'Alles als gelesen markiert.')) { S.notifications.forEach(n => { n.read = true; }); renderNotifications(); renderBadges(); } });
  $('#clear-read').addEventListener('click', async () => {
    const ids = S.notifications.filter(n => n.read).map(n => n.id); if (!ids.length) { toast('Keine gelesenen Benachrichtigungen.'); return; }
    if (await guarded(() => api.deleteNotifications(ids), `${ids.length} gelöscht.`)) { S.notifications = S.notifications.filter(n => !n.read); renderNotifications(); }
  });
  $('#reply-form').addEventListener('submit', async e => {
    e.preventDefault();
    const body = $('#reply-body').value.trim(); if (!body) return;
    const btn = e.target.querySelector('button'); btn.disabled = true;
    const ok = await guarded(() => api.createReply(S.arg, body), 'Antwort gesendet.');
    btn.disabled = false;
    if (ok) { $('#reply-body').value = ''; await reload(); }
  });
  $('#profile-form').addEventListener('submit', async e => {
    e.preventDefault();
    const patch = { display_name: $('#profile-name').value.trim(), discord_name: $('#profile-discord').value.trim() || null, character_name: $('#profile-character').value.trim() || null, bio: $('#profile-bio').value.trim() || null };
    if (!patch.display_name) { toast('Bitte einen Anzeigenamen angeben.'); return; }
    if (await guarded(() => api.updateMe(patch), 'Profil gespeichert.')) { Object.assign(S.me, patch); renderIdentity(); await reload(); }
  });
  $('#presence-setting').addEventListener('change', async e => {
    const on = e.target.checked;
    if (!await guarded(() => api.updateMe({ show_online: on }), on ? 'Online-Status sichtbar.' : 'Du bist jetzt unsichtbar.')) { e.target.checked = !on; return; }
    S.me.show_online = on;
    if (presenceChannel) { if (on) presenceChannel.track({ at: new Date().toISOString() }); else presenceChannel.untrack(); }
  });
  $('#notify-setting').addEventListener('change', async e => {
    const on = e.target.checked;
    if (!await guarded(() => api.updateMe({ notify_enabled: on }), on ? 'Benachrichtigungen aktiviert.' : 'Allgemeine Benachrichtigungen pausiert.')) { e.target.checked = !on; return; }
    S.me.notify_enabled = on;
  });
  function openPasswordModal(title = 'Passwort ändern') {
    modal({
      eyebrow: 'DEIN KONTO', title, submit: 'Passwort speichern',
      body: `<label class="field">Neues Passwort<input name="pw" type="password" minlength="8" required autocomplete="new-password" placeholder="Mindestens 8 Zeichen"></label><label class="field">Wiederholen<input name="pw2" type="password" minlength="8" required autocomplete="new-password"></label>`,
      onSubmit: async fd => {
        if (fd.get('pw') !== fd.get('pw2')) { toast('Die Passwörter stimmen nicht überein.'); return false; }
        if (!db) { toast('In der Vorschau nicht verfügbar.'); return true; }
        return guarded(() => run(db.auth.updateUser({ password: String(fd.get('pw')) })), 'Passwort geändert.');
      }
    });
  }
  $('#change-password').addEventListener('click', () => openPasswordModal());
  window.addEventListener('hashchange', fromHash);

  // ───────────── Anmeldung ─────────────
  function setAuthMode(mode) {
    authMode = mode; const signup = mode === 'signup', forgot = mode === 'forgot';
    $('#auth-title').textContent = signup ? 'Konto erstellen' : forgot ? 'Passwort zurücksetzen' : 'Willkommen zurück';
    $('#auth-subtitle').textContent = signup ? 'Erstelle deinen Zugang zum Ärzteportal.' : forgot ? 'Wir schicken dir einen Link per E-Mail.' : 'Melde dich mit deinem Konto an.';
    $('#name-wrap').classList.toggle('hidden', !signup); $('#auth-name').required = signup;
    $('#password-wrap').classList.toggle('hidden', forgot); $('#auth-password').required = !forgot;
    $('#auth-password').autocomplete = signup ? 'new-password' : 'current-password';
    $('#auth-submit').textContent = signup ? 'Registrieren' : forgot ? 'Link senden' : 'Anmelden';
    $('#auth-switch-text').textContent = signup || forgot ? 'Du hast schon ein Konto?' : 'Noch kein Konto?';
    $('#auth-switch').textContent = signup || forgot ? 'Anmelden' : 'Registrieren';
    $('#auth-forgot').classList.toggle('hidden', forgot || signup);
    $('#discord-login').classList.toggle('hidden', forgot);
  }
  $('#auth-switch').addEventListener('click', () => setAuthMode(authMode === 'login' ? 'signup' : 'login'));
  $('#auth-forgot').addEventListener('click', () => setAuthMode('forgot'));
  $('#auth-form').addEventListener('submit', async e => {
    e.preventDefault();
    if (!db) { toast('Die Datenbank ist noch nicht verbunden. Nutze ?preview=1 für die Vorschau.'); return; }
    const email = $('#auth-email').value.trim(), password = $('#auth-password').value;
    const btn = $('#auth-submit'), label = btn.textContent; btn.disabled = true; btn.textContent = 'Einen Moment …';
    try {
      if (authMode === 'forgot') {
        await run(db.auth.resetPasswordForEmail(email, { redirectTo: redirectUrl }));
        toast('Falls ein Konto existiert, ist der Link unterwegs.', 5000); setAuthMode('login');
      } else if (authMode === 'signup') {
        const data = await run(db.auth.signUp({ email, password, options: { data: { display_name: $('#auth-name').value.trim() }, emailRedirectTo: redirectUrl } }));
        if (!data.session) toast('Fast geschafft: Bitte bestätige deine E-Mail-Adresse über den Link in deinem Postfach.', 7000);
      } else {
        await run(db.auth.signInWithPassword({ email, password }));
      }
    } catch (err) { toast(errMsg(err), 5000); }
    finally { btn.disabled = false; btn.textContent = label; }
  });
  $('#discord-login').addEventListener('click', async () => {
    if (!db) { toast('Die Datenbank ist noch nicht verbunden.'); return; }
    const { error } = await db.auth.signInWithOAuth({ provider: 'discord', options: { redirectTo: redirectUrl, scopes: 'identify email' } });
    if (error) toast(errMsg(error));
  });
  async function logout() {
    clearInterval(heartbeatTimer); clearInterval(pendingTimer);
    try { if (presenceChannel) await presenceChannel.untrack(); } catch {}
    if (db) await db.auth.signOut();
    location.hash = ''; location.reload();
  }
  $('#logout').addEventListener('click', logout);
  $('#settings-logout').addEventListener('click', logout);
  $('#pending-logout').addEventListener('click', logout);

  // ───────────── Wartebereich (noch nicht freigeschaltet) ─────────────
  function showPending() {
    const me = S.me;
    showOnly('#pending-view');
    const blocked = me.status === 'blocked';
    $('#pending-title').textContent = blocked ? 'Kein Zugang' : 'Fast geschafft';
    $('#pending-text').textContent = blocked
      ? 'Dein Zugang zum Ärzteportal wurde gesperrt oder abgelehnt. Wende dich bei Fragen an die Leitung.'
      : 'Dein Konto ist angelegt und wartet auf die Freischaltung durch die Leitung. Sobald du freigeschaltet bist, öffnet sich das Portal automatisch.';
    $('#pending-name').value = me.display_name || '';
    $('#pending-character').value = me.character_name || '';
    $('#pending-discord').value = me.discord_name || '';
    $$('#pending-view .field, #pending-save').forEach(el => el.classList.toggle('hidden', blocked));
    clearInterval(pendingTimer);
    pendingTimer = setInterval(async () => {
      try { const p = await api.join(); if (p.status === 'active') { clearInterval(pendingTimer); S.me = p; await enterApp(); } } catch {}
    }, 15000);
  }
  $('#pending-save').addEventListener('click', async () => {
    const patch = { display_name: $('#pending-name').value.trim() || S.me.display_name, character_name: $('#pending-character').value.trim() || null, discord_name: $('#pending-discord').value.trim() || null };
    if (await guarded(() => api.updateMe(patch), 'Gespeichert. Die Leitung sieht jetzt deine Angaben.')) Object.assign(S.me, patch);
  });

  // ───────────── Start ─────────────
  async function boot(authUser) {
    S.user = authUser;
    try {
      S.me = await api.join(authUser?.user_metadata?.display_name || null);
    } catch (e) {
      console.error(e);
      showOnly('#auth-view'); toast('Profil konnte nicht geladen werden: ' + errMsg(e), 6000); return;
    }
    if (S.me.status !== 'active') return showPending();
    await enterApp();
  }
  async function enterApp() {
    try {
      const stored = Number(localStorage.getItem('arr-last-visit-' + S.user.id) || 0);
      S.lastVisit = stored || Date.now() - 3 * 86400e3;
      setTimeout(() => { try { localStorage.setItem('arr-last-visit-' + S.user.id, String(Date.now())); } catch {} }, 4000);
    } catch { S.lastVisit = Date.now() - 3 * 86400e3; }
    Object.assign(S, await api.loadAll());
    S.me = profileById(S.user.id) || S.me;
    S.entered = true;
    showOnly('#app-shell');
    $('#today-label').textContent = fmt(new Date(), { weekday: 'short', day: '2-digit', month: 'short' });
    renderIdentity(); renderBadges();
    if (preview) { $('#connection-label').textContent = 'Vorschau-Modus'; S.online = new Set(['u1', 'u2', 'u3', 'u4']); }
    else startRealtime();
    renderPresence();
    fromHash();
  }

  setAuthMode('login');
  if (preview) {
    boot({ id: 'u1', email: 'vorschau@aerr.local', user_metadata: {} });
  } else if (db) {
    let started = false;
    const startOnce = session => { if (started || !session) return; started = true; boot(session.user); };
    db.auth.onAuthStateChange((event, session) => {
      if (event === 'PASSWORD_RECOVERY') { setTimeout(() => startOnce(session), 0); setTimeout(() => openPasswordModal('Neues Passwort festlegen'), 800); return; }
      if (event === 'SIGNED_OUT') { if (started) location.reload(); return; }
      if (session) setTimeout(() => startOnce(session), 0);
    });
    db.auth.getSession().then(({ data }) => { if (data.session) startOnce(data.session); else showOnly('#auth-view'); });
  } else {
    showOnly('#auth-view');
    if (!configured) toast('Die Datenbank ist noch nicht verbunden (config.js).', 5000);
  }
})();
