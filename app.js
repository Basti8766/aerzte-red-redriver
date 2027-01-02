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
  // Rechte wie in Squad Hub (gleiche Namen), passend für das Ärzteportal
  const PERMS = {
    forum_read: 'Forum lesen', forum_new: 'Neue Themen erstellen', forum_reply: 'Im Forum antworten',
    forum_edit_own: 'Eigene Beiträge bearbeiten', forum_delete_own: 'Eigene Beiträge löschen', announce: 'Bekanntmachungen schreiben',
    events_view: 'Kalender sehen', events_create: 'Termine erstellen', events_edit_own: 'Eigene Termine bearbeiten & löschen',
    events_rsvp: 'Zu Terminen zu- und absagen', events_rsvp_view: 'Zusagen anderer sehen',
    members_view: 'Mitgliederliste sehen', members_lastseen: '„Zuletzt online“ sehen', profile_edit: 'Eigenes Profil bearbeiten', absence_view: 'Abmeldungen ansehen', absence_self: 'Eigene Abmeldungen erstellen & bearbeiten',
    pin: 'Beiträge anpinnen', edit_others: 'Beiträge anderer bearbeiten', moderate: 'Beiträge anderer löschen',
    events_edit: 'Termine anderer bearbeiten', series_edit: 'Feste Termine verwalten', events_delete: 'Termine anderer löschen', timeout: 'Timeout vergeben',
    warns_view: 'Verwarnungen sehen', warn: 'Verwarnungen geben', warns_delete: 'Verwarnungen löschen',
    approve_members: 'Mitglieder freischalten', assign_ranks: 'Ränge zuweisen', assign_roles: 'Rollen zuweisen',
    remove_members: 'Mitglieder entfernen', members_dismiss: 'Mitarbeiter kündigen', manage_ranks: 'Ränge bearbeiten', manage_roles: 'Rollen bearbeiten',
    users_view: 'Benutzerübersicht sehen', users_edit: 'Benutzerdaten bearbeiten', invite: 'Benutzer anlegen & einladen',
    warn_settings: 'Verwarnungs-Regeln ändern', view_log: 'Protokoll sehen', broadcast: 'Rundschreiben senden', manage_nav: 'Menü „Zusammenarbeit“ sortieren',
    duty_clock: 'Ein- und ausstempeln', duty_board: 'Sehen, wer im Dienst ist', duty_settings: 'Automatische Abmeldung einstellen', manage_cities: 'Städte verwalten', duty_log: 'Dienstprotokoll sehen', duty_edit: 'Dienstzeiten bearbeiten', duty_delete_log: 'Dienstprotokoll löschen', password_links: 'Passwort-Links erstellen', users_delete: 'Benutzer endgültig löschen',
    meds_view: 'Medikamente ansehen', meds_edit: 'Medikamente bearbeiten',
    book_view: 'Lehrbuch ansehen', book_edit: 'Lehrbuch bearbeiten', resp_view: 'Zuständigkeiten ansehen', resp_edit: 'Zuständigkeiten bearbeiten',
    absence_others: 'Abmeldungen anderer bearbeiten & für andere erstellen', quals_view: 'Fachbereiche ansehen', prices_view: 'Preisliste ansehen', prices_edit: 'Preisliste bearbeiten', precipe_view: 'Rezepte ansehen', precipe_edit: 'Rezepte bearbeiten', pharma_produce: 'Herstellen (Lager buchen)', duty_stats: 'Dienststatistik ansehen', alerts_receive: 'Automatische Hinweise erhalten', alerts_settings: 'Hinweise einstellen', report_pdf: 'Monatsbericht erstellen', file_view: 'Personalakte ansehen', file_edit: 'Personalakte bearbeiten (Notizen)', blacklist_view: 'Blacklist ansehen', blacklist_suggest: 'Blacklist: Einträge vorschlagen', blacklist_edit: 'Blacklist: eintragen, ändern & Vorschläge freigeben', backup_view: 'Sicherungen herunterladen & erstellen', weekly_receive: 'Wochenrückblick erhalten', must_read: 'Pflicht-Lektüre festlegen', reads_view: 'Lesebestätigungen einsehen', polls_create: 'Umfragen erstellen', activity_view: 'Aktivitäts-Warnung sehen', cert_create: 'Urkunden erstellen', inventory: 'Inventur durchführen', docs_view: 'Dokumente ansehen', docs_edit: 'Dokumente verwalten', test_undo: 'Teständerungen ansehen & rückgängig machen', errors_view: 'Fehlerberichte ansehen', it_create: 'IT-Anliegen erstellen', it_edit: 'IT-Anliegen bearbeiten & löschen', it_status: 'IT-Anliegen: Status abhaken (In Bearbeitung / Erledigt)', docs_archive: 'Dokumente archivieren & zurückholen', docs_archive_view: 'Dokumenten-Archiv ansehen', notice_view: 'Wichtige Hinweise ansehen', notice_edit: 'Wichtige Hinweise bearbeiten', quals_edit: 'Fachbereiche & Eid vergeben',
    contacts_view: 'Kontakte ansehen', contacts_edit: 'Kontakte bearbeiten', partners_view: 'Kooperationen ansehen', partners_edit: 'Kooperationen bearbeiten',
    applicants_view: 'Bewerbungen ansehen', applicants_add: 'Bewerber eintragen', applicants_edit: 'Bewerbungen bearbeiten', resign_view: 'Kündigungen ansehen', resign_edit: 'Kündigungen bearbeiten',
    pstock_view: 'Bestand ansehen', pstock_edit: 'Bestand bearbeiten', psale_view: 'Verkäufe ansehen', psale_edit: 'Verkäufe eintragen & bearbeiten',
    pcash_view: 'Kassenbuch ansehen', pcash_edit: 'Kassenbuch führen', pcollect_view: 'Sammelliste ansehen', pcollect_edit: 'Sammelliste bearbeiten',
    horses_view: 'Pferde ansehen', horses_edit: 'Pferde verwalten', carriages_view: 'Kutschen ansehen', carriages_edit: 'Kutschen verwalten', weapons_view: 'Waffen ansehen', weapons_edit: 'Waffen verwalten'
  };
  const PGROUPS = [
    ['Forum', ['forum_read', 'forum_new', 'forum_reply', 'forum_edit_own', 'forum_delete_own', 'announce']],
    ['Kalender', ['events_view', 'events_create', 'events_edit_own', 'events_rsvp', 'events_rsvp_view', 'series_edit']],
    ['Mitglieder & Profil', ['members_view', 'members_lastseen', 'profile_edit']],
    ['Abmeldungen', ['absence_view', 'absence_self', 'absence_others']],
    ['Dienst', ['duty_clock', 'duty_board', 'duty_stats', 'duty_settings', 'manage_cities', 'duty_log', 'duty_edit', 'duty_delete_log']],
    ['Wichtige Hinweise', ['notice_view', 'notice_edit']],
    ['Personalakte', ['file_view', 'file_edit']],
    ['Blacklist', ['blacklist_view', 'blacklist_suggest', 'blacklist_edit']],
    ['Fachbereiche', ['quals_view', 'quals_edit']],
    ['Preisliste', ['prices_view', 'prices_edit']],
    ['Moderation', ['pin', 'edit_others', 'moderate', 'events_edit', 'events_delete', 'timeout', 'warns_view', 'warn', 'warns_delete']],
    ['Verwaltung', ['approve_members', 'assign_ranks', 'assign_roles', 'remove_members', 'members_dismiss', 'manage_ranks', 'manage_roles', 'users_view', 'users_edit', 'invite', 'password_links', 'users_delete', 'warn_settings', 'view_log', 'broadcast', 'manage_nav', 'alerts_receive', 'alerts_settings', 'report_pdf']],
    ['Medikamente', ['meds_view', 'meds_edit']],
    ['Lehrbuch', ['book_view', 'book_edit']],
    ['Adressbuch', ['contacts_view', 'contacts_edit', 'partners_view', 'partners_edit']],
    ['Pharmazie', ['pstock_view', 'pstock_edit', 'precipe_view', 'precipe_edit', 'pharma_produce', 'psale_view', 'psale_edit', 'pcash_view', 'pcash_edit', 'pcollect_view', 'pcollect_edit', 'inventory']],
    ['Schwarzes Brett: Pflicht-Lektüre & Umfragen', ['must_read', 'reads_view', 'polls_create']],
    ['Berichte, Sicherung & Dokumente', ['weekly_receive', 'activity_view', 'backup_view', 'docs_view', 'docs_edit', 'docs_archive', 'docs_archive_view', 'cert_create', 'test_undo', 'errors_view']],
    ['IT-Anliegen', ['it_create', 'it_edit', 'it_status']],
    ['Ausrüstung', ['horses_view', 'horses_edit', 'carriages_view', 'carriages_edit', 'weapons_view', 'weapons_edit']],
    ['Personal', ['applicants_view', 'applicants_add', 'applicants_edit', 'resign_view', 'resign_edit']],
    ['Übersicht', ['resp_view', 'resp_edit']]
  ];
  const BASIC = ['notice_view', 'blacklist_view', 'blacklist_suggest', 'forum_read', 'forum_reply', 'forum_edit_own', 'forum_delete_own', 'events_view', 'events_rsvp', 'events_rsvp_view', 'members_view', 'members_lastseen', 'profile_edit', 'absence_view', 'absence_self', 'duty_clock', 'duty_board'];
  const WRITE_P = ['forum_new', 'forum_reply', 'events_create'];
  const CATS = {
    announcements: { tag: 'BEKANNTMACHUNG', cls: 'tag-gold', label: 'Bekanntmachungen' },
    general: { tag: 'ALLGEMEINES', cls: 'tag-green', label: 'Allgemeines' },
    questions: { tag: 'FRAGE', cls: 'tag-blue', label: 'Fragen & Hilfe' }
  };
  const PAGE_NAMES = { applicants: 'Bewerber', overview: 'Übersicht', members: 'Mitglieder', forum: 'Schwarzes Brett', post: 'Beitrag', calendar: 'Kalender', meds: 'Medikamente', book: 'Lehrbuch', contacts: 'Adressbuch', quals: 'Fachbereiche', absences: 'Abmeldungen', dstats: 'Dienststatistik', prices: 'Preisliste', pharma: 'Pharmazie', equip: 'Ausrüstung', notifications: 'Benachrichtigungen', profile: 'Mein Profil', settings: 'Einstellungen', admin: 'Verwaltung', file: 'Personalakte', blacklist: 'Blacklist' };
  const RSVP = { yes: 'Zusage', maybe: 'Vielleicht', no: 'Absage' };

  // ───────────── Zustand ─────────────
  const S = {
    user: null, me: null, blacklist: [], myReads: new Set(), polls: [], blQ: '', blLevel: 'all', roles: [], profiles: [], posts: [], replyCounts: {}, replies: [], events: [], rsvps: [], notifications: [], adminMembers: [], warnings: [], settings: null, log: null, ranks: [], memberRoles: [], dns: {}, cities: [], onDuty: [], dutyLog: null, meds: [], bookCh: [], bookEn: [], resp: [], respReady: false, records: [], recQ: {}, sub: {}, absences: [],
    online: new Set(), page: 'overview', arg: null, forumCat: 'all', calDate: firstOfMonth(new Date()), calView: (() => { try { return localStorage.getItem('arr_cal_view') || (innerWidth < 620 ? 'list' : 'month'); } catch { return 'month'; } })(), adminTab: null,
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
  function toast(message, ms = 3000) { const el = $('#toast'), m = $('#modal'); const host = m?.open ? m : document.body; if (el.parentNode !== host) host.appendChild(el); el.textContent = message; el.classList.add('show'); clearTimeout(toastTimer); toastTimer = setTimeout(() => el.classList.remove('show'), ms); }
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
  async function guarded(fn, okMsg) { try { const r = await fn(); if (okMsg) toast(okMsg); return r ?? true; } catch (e) { console.warn(e); if (e instanceof Error && /^(TypeError|ReferenceError|RangeError|SyntaxError)$/.test(e.name)) reportError?.(`${e.name}: ${e.message}`, e.stack); toast(errMsg(e), 4500); return false; } }

  const roleById = id => S.roles.find(r => r.id === id) || null;
  const profileById = id => S.profiles.find(p => p.id === id) || null;
  const nameOf = id => profileById(id)?.display_name || 'Ehemaliges Mitglied';
  const tgOf = id => profileById(id)?.tg || '';
  const tgTag = id => tgOf(id) ? `<span class="tg-tag" title="Telegramm-Nummer">TG ${esc(tgOf(id))}</span>` : '';
  const rankById = id => S.ranks.find(r => r.id === id) || null;
  const defaultRank = () => S.ranks.find(r => r.is_default) || null;
  const rankOfP = p => p ? (rankById(p.rank_id) || defaultRank()) : null;
  const rolesOfP = p => p ? S.memberRoles.filter(m => m.user_id === p.id).map(m => roleById(m.role_id)).filter(Boolean).sort((a, b) => ((b.rank || 0) - (a.rank || 0)) || a.name.localeCompare(b.name, 'de')) : [];
  function permsOfP(p) {
    if (!p || p.status !== 'active') return [];
    if (p.is_owner) return Object.keys(PERMS);
    return [...new Set(rolesOfP(p).flatMap(r => r.perms || []))];
  }
  function rankOf(p) { if (!p) return -1; if (p.is_owner) return 1000; return rankOfP(p)?.number ?? 0; }
  function roleLabel(p) { if (!p) return 'Mitglied'; if (p.status === 'pending') return 'Wartet auf Freischaltung'; return rankOfP(p)?.name || (p.is_owner ? 'Owner' : 'Ohne Rang'); }
  function roleColor(p) { return rankOfP(p)?.color || '#57b99a'; }
  function can(perm) {
    if (perm.includes('|')) return perm.split('|').some(can);
    const me = S.me; if (!me || me.status !== 'active') return false; if (me.is_owner) return true;
    if (WRITE_P.includes(perm) && me.timeout_until && new Date(me.timeout_until) > new Date()) return false;
    return permsOfP(me).includes(perm);
  }
  const myPerms = () => permsOfP(S.me);
  const sortedRanks = () => [...S.ranks].sort((a, b) => (b.number - a.number) || a.name.localeCompare(b.name, 'de'));
  const sortedRoleList = () => [...S.roles].sort((a, b) => ((b.rank || 0) - (a.rank || 0)) || a.name.localeCompare(b.name, 'de'));
  const roleChip = r => `<span class="role-chip" style="--c:${r.color}">${esc(r.name)}</span>`;
  const activeMembers = () => S.profiles.filter(p => p.status === 'active');
  const isOnline = id => S.online.has(id);
  function avatar(p, cls = 'avatar avatar-sm') {
    const c = roleColor(p);
    if (p?.avatar_url) return `<div class="has-img ${cls}" style="background-image:url(&quot;${esc(p.avatar_url)}&quot;);border-color:${c}99" role="img" aria-label="${esc(p.display_name || '')}" data-av-zoom="${esc(p.id || '')}" title="Bild groß anzeigen"></div>`;
    return `<div class="${cls}" style="background:linear-gradient(145deg,${c}66,${c}22);border-color:${c}99">${esc(initials(p?.display_name))}</div>`;
  }
  function rolesChips(p) { const l = rolesOfP(p); return l.length ? `<span class="chips">${l.map(roleChip).join('')}</span>` : ''; }
  function roleTag(p) { const c = roleColor(p); return `<span class="role-tag" style="color:${c};border-color:${c}55;background:${c}18">${p?.is_owner ? '👑 ' : ''}${esc(roleLabel(p))}</span>`; }

  // ───────────── Datenzugriff: Supabase ─────────────
  // Edge-Function aufrufen und die deutsche Fehlermeldung aus der Antwort übernehmen
  async function adminFn(body) {
    const { data, error } = await db.functions.invoke('arr-admin-members', { body });
    if (error) { let msg = error.message; try { const j = await error.context?.json?.(); if (j?.error) msg = j.error; } catch {} throw new Error(msg); }
    if (data?.error) throw new Error(data.error);
    return data;
  }
  const remote = db && {
    async join(name) { return run(db.rpc('arr_join', { p_name: name || null })); },
    async loadAll() {
      const uid = S.user.id;
      const [roles, profiles, posts, replies, events, rsvps, notifs, warnings, settings, ranks, memberRoles, dnRows, cities, onDuty, meds, bookCh, bookEn, resp, records, absences, myDuty, myDash, blacklist, myReads, polls] = await Promise.all([
        run(db.from('arr_roles').select('id,name,color,perms,rank,is_default,created_at').order('rank', { ascending: false })),
        run(db.from('arr_profiles').select('id,display_name,username,tg,discord_name,bio,rank_id,status,is_owner,show_online,notify_enabled,timeout_until,timeout_reason,last_seen_at,created_at,absent_until,absent_reason,qual_vet,qual_aus,qual_pha,oath,avatar_url,is_test')),
        run(db.from('arr_posts').select('*').order('created_at', { ascending: false }).limit(500)),
        run(db.from('arr_replies').select('post_id')),
        run(db.from('arr_events').select('*').order('starts_at').limit(1000)),
        run(db.from('arr_rsvps').select('*')),
        run(db.from('arr_notifications').select('*').eq('user_id', uid).order('created_at', { ascending: false }).limit(150)),
        run(db.from('arr_warnings').select('*').order('created_at', { ascending: false }).limit(1000)),
        run(db.from('arr_settings').select('*').eq('id', 1).maybeSingle()),
        run(db.from('arr_ranks').select('*').order('number', { ascending: false })),
        run(db.from('arr_member_roles').select('user_id,role_id')),
        run(db.rpc('arr_service_numbers')),
        run(db.from('arr_cities').select('*').order('sort')),
        run(db.from('arr_duty').select('id,user_id,city_id,city_name,started_at').is('ended_at', null)),
        run(db.from('arr_medications').select('*').order('sort')),
        run(db.from('arr_book_chapters').select('*').order('sort')).catch(() => []),
        run(db.from('arr_book_entries').select('*').order('sort')).catch(() => []),
        run(db.from('arr_responsibilities').select('*').order('sort')).catch(() => null),
        run(db.from('arr_records').select('id,kind,data,sort,created_at').order('sort')).catch(() => []),
        run(db.from('arr_absences').select('*').order('date_from')).catch(() => []),
        run(db.from('arr_duty').select('id,started_at,ended_at,city_name').eq('user_id', uid).gte('started_at', new Date(Date.now() - 35 * 864e5).toISOString()).order('started_at')).catch(() => []),
        run(db.from('arr_profiles').select('dashboard').eq('id', uid).maybeSingle()).catch(() => null),
        run(db.from('arr_blacklist').select('*').order('created_at', { ascending: false })).catch(() => []),
        run(db.from('arr_post_reads').select('post_id').eq('user_id', uid)).catch(() => []),
        run(db.from('arr_polls').select('id,post_id,question,ends_at')).catch(() => [])
      ]);
      const replyCounts = {}; replies.forEach(r => { replyCounts[r.post_id] = (replyCounts[r.post_id] || 0) + 1; });
      const dns = {}; (dnRows || []).forEach(x => { dns[x.user_id] = x.service_number; });
      return { roles, profiles, posts, replyCounts, events, rsvps, notifications: notifs, warnings, settings, ranks, memberRoles, dns, cities, onDuty, meds, bookCh, bookEn, resp: resp || [], respReady: resp !== null, records, absences, myDuty, dashboard: myDash?.dashboard || null, blacklist: blacklist || [], myReads: new Set((myReads || []).map(x => x.post_id)), polls: polls || [] };
    },
    async loadReplies(postId) { return run(db.from('arr_replies').select('*').eq('post_id', postId).order('created_at')); },
    async updateMe(patch) { return run(db.from('arr_profiles').update(patch).eq('id', S.user.id)); },
    async setTg(uid, tg) { return run(db.rpc('arr_set_tg', { p_user: uid, p_tg: tg || null })); },
    async createPost(row) { return run(db.from('arr_posts').insert(row).select().single()); },
    async updatePost(id, patch) { return run(db.from('arr_posts').update(patch).eq('id', id)); },
    async deletePost(id) { return run(db.from('arr_posts').delete().eq('id', id)); },
    async createReply(post_id, body) { return run(db.from('arr_replies').insert({ post_id, body })); },
    async updateReply(id, body) { return run(db.from('arr_replies').update({ body }).eq('id', id)); },
    async deleteReply(id) { return run(db.from('arr_replies').delete().eq('id', id)); },
    async createEvent(row) { return run(db.from('arr_events').insert(row)); },
    async updateEvent(id, row) { return run(db.from('arr_events').update(row).eq('id', id)); },
    async deleteEvent(id) { return run(db.from('arr_events').delete().eq('id', id)); },
    async seriesList() { return (await run(db.rpc('arr_series_list'))) || []; },
    async seriesSave(id, data) { return run(db.rpc('arr_series_save', { p_id: id || null, p_data: data })); },
    async seriesActive(id, on) { return run(db.rpc('arr_series_active', { p_id: id, p_on: !!on })); },
    async seriesDelete(id, removeFuture) { return run(db.rpc('arr_series_delete', { p_id: id, p_remove_future: !!removeFuture })); },
    async setRsvp(event_id, status) {
      if (!status) return run(db.from('arr_rsvps').delete().eq('event_id', event_id).eq('user_id', S.user.id));
      return run(db.from('arr_rsvps').upsert({ event_id, user_id: S.user.id, status, updated_at: new Date().toISOString() }));
    },
    async markRead(ids) { let q = db.from('arr_notifications').update({ read: true }).eq('user_id', S.user.id).eq('read', false); if (ids) q = q.in('id', ids); return run(q); },
    async deleteNotifications(ids) { return run(db.from('arr_notifications').delete().in('id', ids)); },
    async setMember(uid, status, rankId) { return run(db.rpc('arr_set_member', { p_user: uid, p_status: status, p_rank: rankId || null })); },
    async setMemberRoles(uid, ids) { return run(db.rpc('arr_set_member_roles', { p_user: uid, p_roles: ids })); },
    async dismissMember(uid, reason, date, notes) { return run(db.rpc('arr_dismiss_member', { p_user: uid, p_reason: reason || null, p_date: date || null, p_notes: notes || null })); },
    async leftInfo() { return run(db.rpc('arr_left_info')).catch(() => []); },
    async saveRank(r) { return run(db.rpc('arr_save_rank', { p_id: r.id || null, p_name: r.name, p_number: r.number, p_color: r.color, p_perms: [], p_default: !!r.is_default })); },
    async deleteRank(id) { return run(db.rpc('arr_delete_rank', { p_id: id })); },
    async reorderRanks(ids) { return run(db.rpc('arr_reorder_ranks', { p_ids: ids })); },
    async saveRole(r) { return run(db.rpc('arr_save_role', { p_id: r.id || null, p_name: r.name, p_color: r.color, p_perms: r.perms, p_default: !!r.is_default })); },
    async deleteRole(id) { return run(db.rpc('arr_delete_role', { p_id: id })); },
    async reorderRoles(ids) { return run(db.rpc('arr_reorder_roles', { p_ids: ids })); },
    async warn(uid, why) { return run(db.rpc('arr_warn', { p_user: uid, p_reason: why })); },
    async timeout(uid, hours, why) { return run(db.rpc('arr_timeout', { p_user: uid, p_hours: hours || 0, p_reason: why || null })); },
    async deleteWarning(id) { return run(db.rpc('arr_delete_warning', { p_id: id })); },
    async saveSettings(limit, hours, days) { return run(db.rpc('arr_save_settings', { p_limit: limit, p_hours: hours, p_days: days })); },
    async loadLog() { return run(db.from('arr_log').select('*').order('created_at', { ascending: false }).limit(300)); },
    async pin(id, on) { return run(db.rpc('arr_pin', { p_post: id, p_pinned: on })); },
    async dutyStart(cityId) { return run(db.rpc('arr_duty_start', { p_city: cityId })); },
    async dutyEnd() { return run(db.rpc('arr_duty_end')); },
    async dutyUpdate(id, cityId, start, end) { return run(db.rpc('arr_duty_update', { p_id: id, p_city: cityId || null, p_start: start, p_end: end || null })); },
    async dutyDelete(id) { return run(db.rpc('arr_duty_delete', { p_id: id })); },
    async dutyClear(from, user, city) { return run(db.rpc('arr_duty_clear', { p_from: from || null, p_user: user || null, p_city: city || null })); },
    async dutyClearIds(ids) { return run(db.rpc('arr_duty_clear_ids', { p_ids: ids })); },
    async dutyUnarchiveIds(ids) { return run(db.rpc('arr_duty_unarchive', { p_ids: ids })); },
    async dutyPing() { return run(db.rpc('arr_duty_ping')); },
    async sellCart(items, buyer, partner, cash, force) { return run(db.rpc('arr_sell_cart', { p_items: items, p_buyer: buyer || null, p_partner: partner || null, p_cash: !!cash, p_force: !!force })); },
    async saleCancel(id, reason) { return run(db.rpc('arr_sale_cancel', { p_sale: id, p_reason: reason || null })); },
    async stockMoves(id) { return run(db.rpc('arr_stock_moves_of', { p_stock: id })); },
    async stockAdd(id, qty, reason) { return run(db.rpc('arr_stock_add', { p_stock: id, p_qty: qty, p_reason: reason || null })); },
    async cashChecks() { return run(db.rpc('arr_cash_checks_list')); },
    async cashCheckAdd(counted, note) { return run(db.rpc('arr_cash_check_add', { p_counted: counted, p_note: note || null })); },
    async saveSaleArchive(n) { return run(db.rpc('arr_save_sale_archive', { p: n })); },
    async saveCashArchive(n) { return run(db.rpc('arr_save_cash_archive', { p: n })); },
    async produce(rid, n, force) { return run(db.rpc('arr_produce', { p_recipe: rid, p_times: n, p_force: !!force })); },
    async sell(o) { return run(db.rpc('arr_sell', { p_price: o.price, p_qty: o.qty, p_buyer: o.buyer || null, p_stock: o.stock || null, p_cash: !!o.cash })); },
    async dutyStats(from, to) { return run(db.rpc('arr_duty_stats', { p_from: from, p_to: to })); },
    async saveNote(b) { return run(db.rpc('arr_save_note', { p_body: b })); },
    async confirmRead(pid) { return run(db.rpc('arr_post_confirm', { p_post: pid })); },
    async postReaders(pid) { return run(db.rpc('arr_post_readers', { p_post: pid })); },
    async pollCreate(pid, q, opts, multi, anon, ends) { return run(db.rpc('arr_poll_create', { p_post: pid, p_question: q, p_options: opts, p_multi: multi, p_anon: anon, p_ends: ends })); },
    async pollVote(id, arr) { return run(db.rpc('arr_poll_vote', { p_poll: id, p_options: arr })); },
    async pollGet(pid) { return run(db.rpc('arr_poll_get', { p_post: pid })); },
    async pollDelete(id) { return run(db.rpc('arr_poll_delete', { p_poll: id })); },
    async pollClose(id) { return run(db.rpc('arr_poll_close', { p_poll: id })); },
    async inactive() { return run(db.rpc('arr_inactive_members')); },
    async saveInactiveDays(n) { return run(db.rpc('arr_save_inactive_days', { p_days: n })); },
    async weeklyList() { return run(db.from('arr_weekly').select('*').order('week_start', { ascending: false }).limit(12)); },
    async weeklyPreview() { return run(db.rpc('arr_weekly_preview')); },
    async weeklyNow() { return run(db.rpc('arr_weekly_now')); },
    async saveWeeklyPost(b) { return run(db.rpc('arr_save_weekly_post', { p_on: b })); },
    async itList() { return run(db.rpc('arr_it_list')); },
    async itSave(id, p) { return run(db.rpc('arr_it_save', { p_id: id || null, p })); },
    async itStatus(id, ip, done, note) { return run(db.rpc('arr_it_status', { p_id: id, p_in_progress: ip, p_done: done, p_note: note ?? null })); },
    async itDelete(id) { return run(db.rpc('arr_it_delete', { p_id: id })); },
    async reportError(e) { return run(db.rpc('arr_report_error', { p_msg: e.msg, p_stack: e.stack || null, p_page: e.page || null, p_ua: e.ua || null, p_version: e.version || null })); },
    async errorsList() { return run(db.rpc('arr_errors_list')); },
    async errorsClear(ids) { return run(db.rpc('arr_errors_clear', { p_ids: ids || null })); },
    async setTest(uid, on) { return run(db.rpc('arr_test_set', { p_user: uid, p_on: on })); },
    async undoList() { return run(db.rpc('arr_undo_list', { p_limit: 200 })); },
    async undoTx(tx, actor) { return run(db.rpc('arr_undo_tx', { p_tx: tx, p_actor: actor })); },
    async undoAll(actor) { return run(db.rpc('arr_undo_all', { p_actor: actor })); },
    async undoClear(actor) { return run(db.rpc('arr_undo_clear', { p_actor: actor })); },
    async docArchive(id, on) { return run(db.rpc('arr_doc_archive', { p_id: id, p_on: !!on })); },
    async docUpload(file) { const safe = String(file.name || 'datei').normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^A-Za-z0-9._-]+/g, '_').slice(-80); const path = `${crypto.randomUUID ? crypto.randomUUID() : Date.now()}/${safe}`; const { error } = await db.storage.from('arr-docs').upload(path, file, { contentType: file.type || 'application/octet-stream', upsert: false }); if (error) throw error; return path; },
    async docUrl(path, name, download) { const { data, error } = await db.storage.from('arr-docs').createSignedUrl(path, 600, download ? { download: name || true } : undefined); if (error) throw error; return data.signedUrl; },
    async docDelete(path) { const { error } = await db.storage.from('arr-docs').remove([path]); if (error) throw error; },
    async backups() { const { data, error } = await db.storage.from('arr-backups').list('', { limit: 30, sortBy: { column: 'name', order: 'desc' } }); if (error) throw error; return (data || []).filter(f => f.name.endsWith('.xlsx')); },
    async backupUrl(name) { const { data, error } = await db.storage.from('arr-backups').createSignedUrl(name, 300, { download: name }); if (error) throw error; return data.signedUrl; },
    async backupNow() { const { data, error } = await db.functions.invoke('arr-backup', { body: { source: 'manual' } }); if (error) { let m = error.message; try { m = (await error.context.json()).error || m; } catch {} throw new Error(m); } if (data?.error) throw new Error(data.error); return data; },
    async certLog(uid, title) { return run(db.rpc('arr_cert_log', { p_user: uid, p_title: title })); },
    async inventorySave(items, note) { return run(db.rpc('arr_inventory_save', { p_items: items, p_note: note || null })); },
    async inventories() { return run(db.from('arr_inventories').select('*').order('created_at', { ascending: false }).limit(20)); },
    async uploadAvatar(blob) { const path = `${S.me.id}/${Date.now()}.jpg`; const { error } = await db.storage.from('arr-avatars').upload(path, blob, { contentType: 'image/jpeg', upsert: false }); if (error) throw error; const url = db.storage.from('arr-avatars').getPublicUrl(path).data.publicUrl; const old = S.me.avatar_url; await run(db.rpc('arr_set_avatar', { p_url: url })); if (old) { const m = old.split('/arr-avatars/')[1]; if (m && m.startsWith(S.me.id + '/')) db.storage.from('arr-avatars').remove([m]).catch(() => {}); } return url; },
    async removeAvatar(uid) { const p = S.profiles.find(x => x.id === uid); await run(db.rpc('arr_remove_avatar', { p_user: uid })); const m = p?.avatar_url?.split('/arr-avatars/')[1]; if (m) db.storage.from('arr-avatars').remove([m]).catch(() => {}); },
    async blSave(id, f) { return run(db.rpc('arr_blacklist_save', { p_id: id || null, p_name: f.name, p_reason: f.reason, p_level: f.level, p_features: f.features || null, p_until: f.until || null, p_tg: f.tg || null })); },
    async blDecide(id, ok, note) { return run(db.rpc('arr_blacklist_decide', { p_id: id, p_approve: ok, p_note: note || null })); },
    async blDelete(id) { return run(db.rpc('arr_blacklist_delete', { p_id: id })); },
    async staffFile(u) { return run(db.rpc('arr_staff_file', { p_user: u })); },
    async staffNoteAdd(u, k, b) { return run(db.rpc('arr_staff_note_add', { p_user: u, p_kind: k, p_body: b })); },
    async staffNoteDelete(id) { return run(db.rpc('arr_staff_note_delete', { p_id: id })); },
    async saveRemind(m) { return run(db.rpc('arr_save_remind', { p_min: m })); },
    async pushSubscribe(sub, label) { const j = sub.toJSON(); return run(db.rpc('arr_push_subscribe', { p_endpoint: j.endpoint, p_p256dh: j.keys.p256dh, p_auth: j.keys.auth, p_label: label })); },
    async pushUnsubscribe(endpoint) { return run(db.rpc('arr_push_unsubscribe', { p_endpoint: endpoint })); },
    async loadNote() { const r = await run(db.from('arr_notes').select('body').eq('user_id', S.user.id).maybeSingle()); return r?.body || ''; },
    async birthdays() { return run(db.rpc('arr_birthdays')); },
    async recentProduction(n) { return run(db.rpc('arr_recent_production', { p_limit: n })); },
    async saveDashboard(l) { return run(db.rpc('arr_save_dashboard', { p: l })); },
    async saveNavOrder(order) { return run(db.rpc('arr_save_nav_order', { p_order: order })); },
    async saveAlertSettings(st, ab, min) { return run(db.rpc('arr_save_alert_settings', { p_stock: st, p_absence: ab, p_staff_min: min })); },
    async reportProduction(from, to) { return run(db.rpc('arr_report_production', { p_from: from, p_to: to })); },
    async saveDutySettings(on, min) { return run(db.rpc('arr_save_duty_settings', { p_on: on, p_minutes: min })); },
    async saveMed(m) { const { id, ...p } = m; return run(db.rpc('arr_save_med', { p_id: id || null, p })); },
    async saveBookChapter(c) { return run(db.rpc('arr_save_book_chapter', { p_id: c.id || null, p_name: c.name, p_intro: c.intro || null })); },
    async deleteBookChapter(id) { return run(db.rpc('arr_delete_book_chapter', { p_id: id })); },
    async reorderBookChapters(ids) { return run(db.rpc('arr_reorder_book_chapters', { p_ids: ids })); },
    async bookVersions(eid) { return run(db.rpc('arr_book_versions_of', { p_entry: eid })); },
    async bookRestore(vid) { return run(db.rpc('arr_book_restore', { p_version: vid })); },
    async saveSynonyms(list) { return run(db.rpc('arr_save_synonyms', { p: list })); },
    async saveBookEntry(e) { const { id, ...p } = e; return run(db.rpc('arr_save_book_entry', { p_id: id || null, p })); },
    async deleteBookEntry(id) { return run(db.rpc('arr_delete_book_entry', { p_id: id })); },
    async reorderBookEntries(cid, ids) { return run(db.rpc('arr_reorder_book_entries', { p_chapter: cid, p_ids: ids })); },
    async saveResp(r) { const { id, ...p } = r; return run(db.rpc('arr_save_resp', { p_id: id || null, p })); },
    async deleteResp(id) { return run(db.rpc('arr_delete_resp', { p_id: id })); },
    async saveAbsence(id, uid, from, until, reason) { return run(db.rpc('arr_save_absence', { p_id: id || null, p_user: uid, p_from: from, p_until: until, p_reason: reason || null })); },
    async deleteAbsence(id) { return run(db.rpc('arr_delete_absence', { p_id: id })); },
    async saveRecord(kind, id, data) { return run(db.rpc('arr_save_record', { p_kind: kind, p_id: id || null, p_data: data })); },
    async deleteRecord(id) { return run(db.rpc('arr_delete_record', { p_id: id })); },
    async reorderRecords(kind, ids) { return run(db.rpc('arr_reorder_records', { p_kind: kind, p_ids: ids })); },
    async setAbsence(uid, until, reason) { return run(db.rpc('arr_set_absence', { p_user: uid, p_until: until || null, p_reason: reason || null })); },
    async setQuals(uid, q) { return run(db.rpc('arr_set_quals', { p_user: uid, p_vet: !!q.qual_vet, p_aus: !!q.qual_aus, p_pha: !!q.qual_pha, p_oath: !!q.oath })); },
    async reorderResp(ids) { return run(db.rpc('arr_reorder_resp', { p_ids: ids })); },
    async deleteMed(id) { return run(db.rpc('arr_delete_med', { p_id: id })); },
    async reorderMeds(ids) { return run(db.rpc('arr_reorder_meds', { p_ids: ids })); },
    async deleteUser(uid) { return adminFn({ action: 'delete', user_id: uid }); },
    async setCityMin(id, n) { return run(db.rpc('arr_set_city_min', { p_id: id, p_min: n })); },
    async saveCity(c) { return run(db.rpc('arr_save_city', { p_id: c.id || null, p_name: c.name })); },
    async deleteCity(id) { return run(db.rpc('arr_delete_city', { p_id: id })); },
    async reorderCities(ids) { return run(db.rpc('arr_reorder_cities', { p_ids: ids })); },
    async loadDutyLog() { return run(db.from('arr_duty').select('*').order('started_at', { ascending: false }).limit(2000)); },
    async broadcast(title, body) { return run(db.rpc('arr_broadcast', { p_title: title, p_body: body })); },
    async adminMembers() { const data = await run(db.functions.invoke('arr-admin-members', { body: { action: 'list' } })); return data.members || []; },
    async inviteMember(row) { return adminFn({ action: 'invite', ...row }); },
    async createLink(uid) { return adminFn({ action: 'link', user_id: uid }); },
    async updateAdminDetails(uid, row) { return adminFn({ action: 'update-details', user_id: uid, ...row }); }
  };

  // ───────────── Datenzugriff: Vorschau (nur im Browser) ─────────────
  const ME = new URLSearchParams(location.search).get('as') || 'u1';
  function makeMock() {
    const now = Date.now(), H = 3600e3, D = 24 * H;
    const iso = t => new Date(t).toISOString();
    const at = (days, hour) => { const d = new Date(); d.setDate(d.getDate() + days); d.setHours(hour, 0, 0, 0); return d.toISOString(); };
    let n = 100; const id = () => 'x' + (n++);
    const ALLP = Object.keys(PERMS);
    const ranks = [
      { id: 'k1', name: 'Administrator', number: 12, color: '#facc15', perms: [], is_default: false },
      { id: 'k2', name: 'Chefarzt', number: 10, color: '#de0b35', perms: [], is_default: false },
      { id: 'k3', name: 'Arzt', number: 5, color: '#a78bfa', perms: [], is_default: false },
      { id: 'k4', name: 'Sanitäter', number: 3, color: '#77a8bd', perms: [], is_default: false },
      { id: 'k5', name: 'Anwärter', number: 1, color: '#92a19f', perms: [], is_default: true }
    ];
    const roles = [
      { id: 'r0', name: 'Mitglied', color: '#57b99a', rank: 4, perms: [...BASIC, 'forum_new', 'events_create', 'events_edit_own'], is_default: true },
      { id: 'r3', name: 'Leitung', color: '#de0b35', rank: 3, perms: ALLP.filter(p => !['manage_ranks', 'manage_roles', 'view_log'].includes(p)), is_default: false },
      { id: 'r1', name: 'Ausbilder', color: '#2e6bd6', rank: 2, perms: ['events_create', 'warns_view', 'warn', 'pin'], is_default: false },
      { id: 'r2', name: 'Personalabteilung', color: '#f28c00', rank: 1, perms: ['approve_members', 'users_view', 'users_edit', 'invite'], is_default: false }
    ];
    const memberRoles = ['u2', 'u3', 'u4', 'u5', 'u6'].map(u => ({ user_id: u, role_id: 'r0' })).concat([{ user_id: 'u2', role_id: 'r1' }, { user_id: 'u4', role_id: 'r2' }, { user_id: 'u4', role_id: 'r3' }]);
    const uname = n => n.toLowerCase().replace(/^dr\.\s*/, '').replace(/ä/g, 'ae').replace(/ö/g, 'oe').replace(/ü/g, 'ue').replace(/ß/g, 'ss').replace(/\s+/g, '.').replace(/[^a-z0-9._-]/g, '');
    const itMock = [
      { id: 'it1', title: 'Dienstplan als Kalender-Abo', kind: 'idea', prio: 'normal', body: 'Es wäre gut, wenn man die Termine im Handy-Kalender abonnieren könnte.', in_progress: true, done: false, created_by: 'u2', created_at: iso(Date.now() - 3 * D), updated_at: iso(Date.now() - 3 * D), status_by: 'u1', status_at: iso(Date.now() - D) },
      { id: 'it2', title: 'Preisliste: Spalte für Natives', kind: 'change', prio: 'high', body: 'In der Preisliste soll man sehen, ob ein Produkt für Natives geeignet ist.', in_progress: false, done: false, created_by: 'u1', created_at: iso(Date.now() - D), updated_at: iso(Date.now() - D) },
      { id: 'it3', title: 'Lagerliste druckbar', kind: 'idea', prio: 'low', body: '', in_progress: false, done: true, status_note: 'Über Bestellliste möglich', created_by: 'u3', created_at: iso(Date.now() - 9 * D), updated_at: iso(Date.now() - 9 * D), done_at: iso(Date.now() - 5 * D) }];
    const mockFiles = {};
    const errMock = [{ id: 'e1', first_at: iso(Date.now() - 2 * D), last_at: iso(Date.now() - 3600e3), user_id: 'u3', msg: "TypeError: Cannot read properties of undefined (reading 'name')", stack: 'at renderPharma (app.js:3051:12)', page: 'pharma', ua: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) Safari', version: '202612262213', count: 4 }];
    const stockMovesMock = [], cashChecksMock = [{ at: iso(Date.now() - 4 * D), by: 'u2', counted: 1200, expected: 1210, diff: -10, note: 'Wechselgeld fehlte' }];
    const undoMock = [
      { tx: 9001, actor: 'u3', at: iso(Date.now() - 50 * 60e3), count: 4, undone: false, conflict: null, items: [{ id: 1, tbl: 'arr_posts', op: 'INSERT', label: 'Testbeitrag' }, { id: 2, tbl: 'arr_notifications', op: 'INSERT', label: 'Neuer Beitrag' }, { id: 3, tbl: 'arr_notifications', op: 'INSERT', label: 'Neuer Beitrag' }, { id: 4, tbl: 'arr_log', op: 'INSERT', label: 'Beitrag erstellt' }] },
      { tx: 9002, actor: 'u3', at: iso(Date.now() - 20 * 60e3), count: 1, undone: false, conflict: 'Eintrag wurde danach von jemand anderem geändert', items: [{ id: 5, tbl: 'arr_records', op: 'UPDATE', label: 'Verband', kind: 'pharma_stock', changed: ['data'] }] },
      { tx: 9003, actor: 'u3', at: iso(Date.now() - 5 * 60e3), count: 1, undone: false, conflict: null, items: [{ id: 6, tbl: 'arr_medications', op: 'DELETE', label: 'Riechsalz' }] }];
    const P = (i, name, rank, status, extra = {}) => ({ id: i, display_name: name, username: uname(name), discord_name: null, character_name: null, bio: null, rank_id: rank, status, is_owner: false, show_online: true, notify_enabled: true, last_seen_at: iso(now - 5 * H), created_at: iso(now - 30 * D), ...extra });
    const profiles = [
      P('u1', 'Dr. Mary-Beth Gaskill', 'k1', 'active', { is_owner: true, service_number: '1', bio: 'Koordiniert die medizinische Versorgung in Valentine.', discord_name: 'marybeth' }),
      P('u2', 'Dr. Elias Crowe', 'k3', 'active', { service_number: '4', bio: 'Unterwegs zwischen Valentine und Strawberry.', tg: '4711', qual_vet: true, oath: true, absent_until: iso(now + 5 * D).slice(0, 10), absent_reason: 'Urlaub' }),
      P('u3', 'Jonah Reed', 'k4', 'active', { bio: 'Bereitschaft und Erstversorgung.', is_test: true }),
      P('u4', 'Clara Whitmore', 'k2', 'active', { service_number: '2', bio: 'Sprechstunde in Saint Denis.' }),
      P('u5', 'Arthur Bell', 'k5', 'active'),
      P('u6', 'Rose Carter', 'k4', 'active'),
      P('u7', 'Samuel Pike', null, 'pending', { discord_name: 'sam_pike', created_at: iso(now - 2 * H) })
    ];
    const posts = [
      { id: 'p1', title: 'Willkommen im neuen Ärzteportal', body: 'Hier findet ihr künftig Diensttermine, Neuigkeiten und wichtige Absprachen. Schaut euch gern um und ergänzt euer Profil.', category: 'announcements', author_id: 'u1', pinned: true, created_at: iso(now - 26 * H), updated_at: iso(now - 26 * H) },
      { must_read: true, id: 'p2', title: 'Winterlicher Bereitschaftsdienst', body: 'Tragt bitte eure Verfügbarkeit für die kommenden Tage im Kalender ein, damit wir die Versorgung verlässlich planen können.', category: 'announcements', author_id: 'u1', pinned: false, created_at: iso(now - 20 * H), updated_at: iso(now - 20 * H) },
      { id: 'p3', title: 'Neue Vorräte in Valentine', body: 'Medizinische Ausrüstung wurde am Bahnhof eingelagert. Bitte gebt kurz Bescheid, wenn etwas entnommen wird.', category: 'general', author_id: 'u2', pinned: false, created_at: iso(now - 6 * H), updated_at: iso(now - 6 * H) },
      { id: 'p4', title: 'Wer kann am Sonntag die Schicht übernehmen?', body: 'Ich suche noch Unterstützung für den Bereitschaftsdienst ab 14 Uhr in Saint Denis.', category: 'questions', author_id: 'u3', pinned: false, created_at: iso(now - 2 * H), updated_at: iso(now - 2 * H) }
    ];
    const warnings = [{ id: 'w1', target: 'u5', by_id: 'u1', reason: 'Dienst ohne Abmeldung verlassen', created_at: iso(now - 3 * D) }];
    const settings = { id: 1, warn_limit: 3, warn_timeout_hours: 24, warn_days: 90, duty_auto_off: true, duty_timeout_min: 10, alert_stock: true, alert_absence: true, alert_staff_min: 30, event_remind_min: 60, cash_archive_days: 14, sale_archive_days: 7 };
    const log = [
      { id: 'l1', actor: 'u1', action: 'hat freigeschaltet:', target: 'u6', detail: '→ Sanitäter', created_at: iso(now - 2 * D) },
      { id: 'l2', actor: ME, action: 'hat verwarnt:', target: 'u5', detail: 'Dienst ohne Abmeldung verlassen', created_at: iso(now - 3 * D) }
    ];
    const replies = [
      { id: 'a1', post_id: 'p4', body: 'Ich kann ab 15 Uhr dazukommen.', author_id: 'u4', created_at: iso(now - 90 * 60e3), updated_at: iso(now - 90 * 60e3) },
      { id: 'a2', post_id: 'p3', body: 'Danke! Ich hole morgen Verbände ab.', author_id: 'u3', created_at: iso(now - 4 * H), updated_at: iso(now - 4 * H) }
    ];
    const seriesMock = [{ id: 's1', title: 'Ärztebesprechung', nth: 2, weekday: 0, at_time: '20:00', duration_min: 60, location: null, description: 'Feste Besprechung aller Ärzte – jeden 2. Sonntag im Monat.', active: true }];
    const events = [
      { id: 'e1', title: 'Dienstbesprechung', description: 'Kurze Lagebesprechung und Wochenplanung.', location: 'Valentine · Praxis', starts_at: at(0, 20), ends_at: null, created_by: 'u1' },
      { id: 'e2', title: 'Bereitschaftsdienst', description: 'Ärztliche Bereitschaft in Saint Denis.', location: 'Saint Denis', starts_at: at(2, 14), ends_at: at(2, 18), created_by: 'u1' },
      { id: 'e4', title: 'Ärztebesprechung', description: 'Feste Besprechung aller Ärzte – jeden 2. Sonntag im Monat.', location: null, starts_at: at(4, 20), ends_at: null, created_by: null, series_id: 's1' },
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
    const me = () => profiles.find(p => p.id === ME);
    const meds = [
      { id: 'm1', category: 'Erste Hilfe', name: 'Riechsalz', usage: 'Bewusstlosigkeit', effect: 'stimulierend | „belebend“', recommendation: 'Riechsalz unter die Nase halten ➔ wirkt „sofort“', natives: 'yes', notes: 'Riecht sehr unangenehm!', ingredient: 'Salz & Kräuter', price: null, recipe: null, sort: 1 },
      { id: 'm2', category: 'Erste Hilfe', name: 'Adrenalinspritze | Epinephrinspritze', usage: 'Bewusstlosigkeit', effect: 'stimulierend', recommendation: 'Injektion in den Oberschenkel ➔ wirkt nach 30–45 Sek.', natives: 'no', notes: 'Beachten ob Nativ oder nicht!', ingredient: 'Epinephrin', price: null, recipe: null, sort: 2 },
      { id: 'm3', category: 'Betäubungsmittel', name: 'Morphintablette', usage: 'sehr starke Schmerzen (Skala 9–?)', effect: 'Betäubend | Sedierend', recommendation: 'Patient vor der Behandlung die Tablette einnehmen lassen', natives: 'no', notes: 'Achtung, keine Einnahme mit Alkohol!', ingredient: 'Morphium', price: null, recipe: 'Ergibt 5 Stück: 2× Schlafmohn, 1× Schwefel, 1× Nitrite, 1× Salz', sort: 3 },
      { id: 'm4', category: 'Teesorten', name: 'Kamillen Tee', usage: 'Hals & Magenbeschwerden', effect: 'Beruhigend | wohltuend', recommendation: 'Patient zum Trinken geben / mitgeben', natives: 'yes', notes: null, ingredient: 'Kamille, Honig', price: '$3,00', recipe: '1× Kamille, 1× Sauberes Trinkwasser, 1× Bienenhonig', sort: 4 }
    ];
    const bookCh = [
      { id: 'b1', name: 'Grundsätze', intro: null, sort: 1 },
      { id: 'b2', name: 'Schussverletzungen', intro: null, sort: 2 },
      { id: 'b3', name: 'Operationen', intro: 'Operationen sind erst ab Assistenzarzt und nach Freigabe des Ausbilders gestattet!\nStudenten dürfen nur unter Anleitung des Ausbilders operieren!', sort: 3 }
    ];
    const bookEn = [
      { id: 'e1', chapter_id: 'b1', title: 'Grundsätzliches', symptoms: null, treatment: '• Lebensbedrohliche Verletzungen haben Vorrang!\n• Bei JEDER Behandlung MÜSSEN Mundschutz & Handschuhe getragen werden!', aftercare: null, sort: 1 },
      { id: 'e2', chapter_id: 'b2', title: 'Streifschuss', symptoms: '• Blutende Wunde, meist an Arm, Bein oder Ohr\n• Schmerzen & mögliche Schwellung', treatment: '1. Blutung stillen:\n➔ Durch direkten Druck oder Abbinden stoppen.\n2. Wunde reinigen:\n➔ Säubern & desinfizieren.\n➔ Bei Natives wird Karbol anstelle von Alkohol verwendet!\n3. Wunde vernähen und Aktivkohle-Salbe auftragen', aftercare: 'Nachsorge -nach jeder Behandlung-\n1. Schmerzmittel und Aktivkohle-Salbe mitgeben\n2. Nach 3-4 Tagen Kontrolle\n\nNachbehandlung:\n1. Verband entfernen\n2. Fäden ziehen', sort: 1 },
      { id: 'e3', chapter_id: 'b2', title: 'Durchschuss', symptoms: '• Blutende Ein- & Austrittswunde', treatment: '1. Blutung stillen\n2. Wunde reinigen\n3. Auf innere Verletzungen prüfen', aftercare: 'Nachsorge:\n1. Nach 3-4 Tagen Kontrolle', sort: 2 }
    ];
    const resp = [
      { id: 'r1', grp: 'Direktion', title: 'Direktorin', people: 'Dr. Mary-Beth Gaskill', sort: 1 },
      { id: 'r2', grp: 'Fachbereiche', title: 'Pharmazie', people: 'Rosie Bolt\nJax Carter', sort: 2 },
      { id: 'r3', grp: 'Praxisleitung', title: 'Saint Denis', people: 'Percival Harrington – Oberarzt', sort: 3 }
    ];
    let mockDash = null, mockNote = '';
    const mockFile = {}, mockReads = new Set(), mockPolls = [], mockInv = [];
    const mockWeekly = [{ id: 'w1', week_start: '2026-12-14', week_end: '2026-12-21', created_at: iso(now - 3 * D), data: { from: iso(now - 10 * D), to: iso(now - 3 * D), duty_total: 151200, duty_count: 23, duty: [{ id: 'u1', name: 'Mary-Beth', secs: 61200, count: 8 }, { id: 'u2', name: 'Silas', secs: 50400, count: 9 }, { id: 'u3', name: 'Abigail', secs: 39600, count: 6 }], income: 19425, expense: 6470, cash_count: 14, low_stock: [{ name: 'Druckverband', amount: '33', target: '35' }], production: [{ at: iso(now - 4 * D), by: 'Mary-Beth', detail: '10× Druckverband' }], new_members: ['Jonny Motz'], absences: [{ name: 'Gina Reed', from: '2026-12-22', until: '2026-12-27', reason: 'Urlaub' }], blacklist: [], pending_blacklist: 1, events: [{ title: 'Oberarzt-Besprechung', starts_at: iso(now + 3 * D) }], inactive: [{ name: 'Jax Carter', days: 19 }] } }];
    const blacklist = [{ id: 'bl1', tg: '6612', name: 'Silas Mercer', reason: 'Hat in Valentine einen Arzt bedroht und die Rechnung nicht bezahlt.', level: 'no_treat', features: 'Narbe am Kinn, schwarzer Hut', valid_until: null, status: 'active', created_by: 'u1', created_at: iso(now - 9 * D), decided_by: 'u1', decided_at: iso(now - 9 * D) }, { id: 'bl2', name: 'Martha Doyle', reason: 'Zahlt regelmäßig nicht.', level: 'prepay', features: null, valid_until: iso(now + 20 * D).slice(0, 10), status: 'active', created_by: 'u2', created_at: iso(now - 3 * D), decided_by: 'u1', decided_at: iso(now - 2 * D) }, { id: 'bl3', name: 'Jeb „Rattle“ Hollis', reason: 'Wurde in Saint Denis mit gestohlenen Medikamenten erwischt.', level: 'caution', features: null, valid_until: null, status: 'pending', created_by: 'u3', created_at: iso(now - 5 * H), decided_by: null, decided_at: null }];
    const absences = [{ id: 'ab1', user_id: 'u2', date_from: iso(now - D).slice(0, 10), date_until: iso(now + 5 * D).slice(0, 10), reason: 'Urlaub', created_at: iso(now) }, { id: 'ab2', user_id: 'u4', date_from: iso(now + 10 * D).slice(0, 10), date_until: iso(now + 14 * D).slice(0, 10), reason: 'Familie', created_at: iso(now) }];
    const records = [
      ['contact', { group: 'Army of the United States', sub: 'Fort Wallace', rank: 'Colonel', name: 'Josie Roberts', tg: '13038', prio: true }],
      ['contact', { group: 'Army of the United States', sub: 'Ärzteschutz', rank: 'Corporal', name: 'Jack Blackwood', tg: '29798' }],
      ['contact', { group: 'Marshals & Sheriffs', sub: 'Sheriff Valentine', rank: 'Town Sheriff Valentine', name: 'Garry Galway', tg: '18783', prio: true }],
      ['contact', { group: 'Justiz', rank: 'Richter', name: 'Katelyn Collins', tg: '26308', prio: true }],
      ['partner', { company: 'Holy Gun', contact: 'Thomas von Duckstein', tg: '22264', benefits: 'Munition 29$, Waffenöl 23$' }],
      ['applicant', { name: 'Barry Smith', date: '01.11.', by: 'W.W', tg: '10393', info: 'Kein Stationierungswunsch', reminded: true }],
      ['applicant', { name: 'Scarlett Sinclaire', date: '16.11.', by: 'K.B.', tg: '35435', info: 'Führungszeugnis da', reminded: true, record: true }],
      ['resignation', { date: '02.12.', name: 'Walter Stone', rank: 'Assistenzarzt', reason: 'Umzug nach Blackwater' }],
      ['pharma_stock', { name: 'Bandagen', amount: '3171' }], ['pharma_stock', { name: 'Vitamin-Serum / Ausdauer', target: '300', amount: '200' }], ['pharma_stock', { name: 'Heilsalbe', amount: '0', target: '50' }],
      ['pharma_sale', { product: 'Vitaminspritze', qty: '5', buyer: 'Sophia Clark', date: '10.11', doctor: 'J. Hunter' }],
      ['pharma_cash', { date: '08.11', staff: 'James Hunter', party: 'Lucky Horse Ranch', item: '50x Tierwasser, 50x Tierfutter', delivered: true, paid: true, income: 300 }],
      ['pharma_cash', { date: '12.11', staff: 'Rose Claymore', party: 'Katelyn Slade', item: '2000x Schwefel', ordered: true, expense: 1200 }],
      ['pharma_collect', { item: 'Orangen', amount: '500', who: 'Florence' }],
      ['document', { title: 'RR Ärzte Changelog', url: 'https://docs.google.com/document/d/17q3tMlZB6iEh85VGgCwfHPsh9zKeM-2y2eeoZX-5sHE/view', note: 'Alle Änderungen an der Webseite' }],
      ['notice', { title: 'Feldübungen', text: 'Nur wenn mindestens 3 Ärzte im Dienst sind!' }], ['notice', { title: 'Natives', text: 'Nicht mit einer Spritze aufwecken, sondern mit Riechsalz.' }],
      ['recipe', { name: 'Hustensaft', yield: 1, cost: 3.25, ingredients: [{ qty: 1, item: 'Sauberes Trinkwasser' }, { qty: 2, item: 'Kamille' }, { qty: 1, item: 'Fenchel' }] }], ['recipe', { name: 'Morphintabletten', yield: 5, cost: 2, ingredients: [{ qty: 2, item: 'Schlafmohn' }, { qty: 1, item: 'Bandagen' }] }],
      ['price', { section: 'Verkauf', name: 'Tabletten ASS', price: 5 }], ['price', { section: 'Verkauf', name: 'Tierverband', price: 18, note: 'Nur von Tierärzten' }], ['price', { section: 'Verkauf', name: 'Seife', price: 1.75 }], ['price', { section: 'Behandlung', name: 'Spritze & Bandage', price: 40, note: 'bei Bewusstlosigkeit' }], ['price', { section: 'Einkauf', name: 'Agave', price: 0.35 }], ['price', { section: 'Einkauf', name: 'Stoff', price: 3 }],
      ['horse', { name: 'Anis', sex: 'Hengst', stall: '46545', status: 'Im Stall', info: '11 Jahre' }], ['horse', { name: 'Henry', sex: 'Hengst', stall: '106275', status: 'Im Einsatz', recipient: 'Kate Brown', issued_at: '20.04.1899', issued_by: 'Rosie' }],
      ['carriage', { name: 'Praxis-Kutsche Rhodes', status: 'Im Einsatz', recipient: 'Jonathan Starrk', issued_at: '12.04.1899', issued_by: 'Daniel' }],
      ['weapon', { model: 'Navy', serial: '1705058675-2005', status: 'Im Lager' }], ['weapon', { model: 'LeMat', serial: '1707846487-7052', status: 'Im Einsatz', recipient: 'Judith Rembrandt', approved_by: 'Cassandra' }]
    ].map(([kind, data], i) => ({ id: 'rc' + i, kind, data, sort: i + 1, created_at: iso(now) }));
    const cities = [{ id: 'c1', name: 'Saint Denis', sort: 1 }, { id: 'c2', name: 'Valentine', sort: 2, min_staff: 2 }, { id: 'c3', name: 'Rhodes', sort: 3, min_staff: 1 }, { id: 'c4', name: 'Strawberry', sort: 4 }, { id: 'c5', name: 'Blackwater', sort: 5 }];
    const duty = [
      { id: 'd1', user_id: 'u2', city_id: 'c2', city_name: 'Valentine', started_at: iso(now - 1.5 * H), ended_at: null },
      { id: 'd2', user_id: 'u3', city_id: 'c1', city_name: 'Saint Denis', started_at: iso(now - 26 * H), ended_at: iso(now - 22.5 * H), auto_ended: true },
      { id: 'd3', user_id: 'u1', city_id: 'c3', city_name: 'Rhodes', started_at: iso(now - 50 * H), ended_at: iso(now - 47 * H) },
      { id: 'd4', user_id: 'u2', city_id: 'c1', city_name: 'Saint Denis', started_at: iso(now - 74 * H), ended_at: iso(now - 69.75 * H) },
      { id: 'd5', user_id: 'u1', city_id: 'c2', city_name: 'Valentine', started_at: iso(now - 240 * H), ended_at: iso(now - 236 * H) }
    ];
    return {
      async join() { return clone(me()); },
      async loadAll() { const dns = {}; profiles.forEach(p => { if (p.service_number) dns[p.id] = p.service_number; }); return clone({ blacklist, myReads: [...mockReads], polls: mockPolls.map(p => ({ id: p.id, post_id: p.post_id, question: p.question, ends_at: p.ends_at })), roles, profiles, posts, replyCounts: counts(), events, rsvps, notifications, warnings, settings, ranks, memberRoles, dns, cities: [...cities].sort((a, b) => a.sort - b.sort), onDuty: duty.filter(x => !x.ended_at), meds: [...meds].sort((a, b) => a.sort - b.sort), bookCh, bookEn, resp, respReady: true, records, absences, myDuty: duty.filter(x => x.user_id === ME), dashboard: mockDash }); },
      async saveBookChapter(c) { if (c.id) { Object.assign(bookCh.find(x => x.id === c.id), { name: c.name, intro: c.intro || null }); return c.id; } const n = { id: id(), name: c.name, intro: c.intro || null, sort: Math.max(0, ...bookCh.map(x => x.sort)) + 1 }; bookCh.push(n); return n.id; },
      async deleteBookChapter(cid) { bookCh.splice(bookCh.findIndex(x => x.id === cid), 1); for (let i = bookEn.length - 1; i >= 0; i--) if (bookEn[i].chapter_id === cid) bookEn.splice(i, 1); },
      async reorderBookChapters(ids) { ids.forEach((x, i) => { bookCh.find(c => c.id === x).sort = i + 1; }); },
      async bookVersions(eid) { const e = bookEn.find(x => x.id === eid); return e ? [{ id: 'v1', snapshot: { title: e.title, symptoms: (e.symptoms || '') + ' (alte Fassung)', treatment: e.treatment, aftercare: e.aftercare, urgency: null, chapter_id: e.chapter_id }, version_at: iso(Date.now() - 5 * D), version_by: 'u2', replaced_at: iso(Date.now() - 2 * D), replaced_by: 'u1' }] : []; },
      async bookRestore() { },
      async saveSynonyms(list) { settings.diag_synonyms = list; },
      async saveBookEntry(e) { if (e.id) { const x = bookEn.find(y => y.id === e.id); if (x.chapter_id !== e.chapter_id) x.sort = Math.max(0, ...bookEn.filter(y => y.chapter_id === e.chapter_id).map(y => y.sort)) + 1; Object.assign(x, e); return e.id; } const n = { ...e, id: id(), sort: Math.max(0, ...bookEn.filter(y => y.chapter_id === e.chapter_id).map(y => y.sort)) + 1 }; bookEn.push(n); return n.id; },
      async deleteBookEntry(eid) { bookEn.splice(bookEn.findIndex(x => x.id === eid), 1); },
      async reorderBookEntries(cid, ids) { ids.forEach((x, i) => { bookEn.find(e => e.id === x).sort = i + 1; }); },
      async saveResp(r) { if (r.id) Object.assign(resp.find(x => x.id === r.id), r); else resp.push({ ...r, id: id(), sort: Math.max(0, ...resp.map(x => x.sort)) + 1 }); return true; },
      async deleteResp(rid) { resp.splice(resp.findIndex(x => x.id === rid), 1); },
      async saveAbsence(aid, uid, from, until, reason) { if (until < from) throw new Error('„Bis“ darf nicht vor „Von“ liegen.'); if (aid) { Object.assign(absences.find(a => a.id === aid), { user_id: uid, date_from: from, date_until: until, reason: reason || null }); return aid; } const a = { id: id(), user_id: uid, date_from: from, date_until: until, reason: reason || null, created_at: iso(Date.now()) }; absences.push(a); return a.id; },
      async deleteAbsence(aid) { absences.splice(absences.findIndex(a => a.id === aid), 1); },
      async saveRecord(kind, rid, data) { if (rid) { records.find(x => x.id === rid).data = data; return rid; } const r = { id: id(), kind, data, sort: Math.max(0, ...records.filter(x => x.kind === kind).map(x => x.sort)) + 1, created_at: iso(Date.now()) }; records.push(r); return r.id; },
      async deleteRecord(rid) { records.splice(records.findIndex(x => x.id === rid), 1); },
      async reorderRecords(kind, ids) { ids.forEach((x, i) => { records.find(r => r.id === x).sort = i + 1; }); },
      async setAbsence(uid, until, reason) { Object.assign(profiles.find(p => p.id === uid), { absent_until: until || null, absent_reason: until ? (reason || null) : null }); },
      async setQuals(uid, q) { Object.assign(profiles.find(p => p.id === uid), { qual_vet: !!q.qual_vet, qual_aus: !!q.qual_aus, qual_pha: !!q.qual_pha, oath: !!q.oath }); },
      async reorderResp(ids) { ids.forEach((x, i) => { resp.find(r => r.id === x).sort = i + 1; }); },
      async saveMed(m) { if (!m.name?.trim()) throw new Error('Bitte einen Namen angeben.'); const row = { name: m.name.trim(), updated_at: iso(Date.now()), updated_by: ME }; ['category', 'ingredient', 'usage', 'effect', 'recommendation', 'natives', 'notes', 'price', 'recipe'].forEach(k => { row[k] = m[k] || null; }); if (m.id) Object.assign(meds.find(x => x.id === m.id), row); else meds.push({ id: id(), sort: Math.max(0, ...meds.map(x => x.sort)) + 1, ...row }); },
      async deleteMed(mid) { meds.splice(meds.findIndex(x => x.id === mid), 1); },
      async reorderMeds(ids) { ids.forEach((mid, i) => { meds.find(x => x.id === mid).sort = i + 1; }); },
      async deleteUser(uid) { const i = profiles.findIndex(x => x.id === uid); if (profiles[i]?.status !== 'blocked') throw new Error('Nur archivierte Benutzer können endgültig gelöscht werden.'); profiles.splice(i, 1); posts.forEach(x => { if (x.author_id === uid) x.author_id = null; }); return { deleted: true, login_deleted: true }; },
      async dutyStart(cid) { const c = cities.find(x => x.id === cid); if (!c) throw new Error('Diese Stadt gibt es nicht mehr – bitte neu laden.'); duty.forEach(x => { if (x.user_id === ME && !x.ended_at) x.ended_at = iso(Date.now()); }); duty.unshift({ id: id(), user_id: ME, city_id: c.id, city_name: c.name, started_at: iso(Date.now()), ended_at: null }); },
      async dutyUpdate(did, cid, start, end) { const x = duty.find(d => d.id === did); if (!x) throw new Error('Dieser Eintrag existiert nicht mehr.'); if (end && end < start) throw new Error('Das Ende liegt vor dem Beginn.'); const c = cid && cities.find(k => k.id === cid); Object.assign(x, { started_at: start, ended_at: end || null, auto_ended: end === x.ended_at ? x.auto_ended : false }, c ? { city_id: c.id, city_name: c.name } : {}); },
      async dutyDelete(did) { duty.splice(duty.findIndex(d => d.id === did), 1); },
      async dutyClear(from, user, city) { const keep = duty.filter(d => !d.ended_at || (from && d.started_at < from) || (user && d.user_id !== user) || (city && d.city_name !== city)); const n = duty.length - keep.length; duty.splice(0, duty.length, ...keep); return n; },
      async dutyUnarchiveIds(ids) { const set = new Set(ids); let n = 0; duty.forEach(d => { if (set.has(d.id)) { d.kept = true; n++; } }); return n; },
      async dutyClearIds(ids) { const set = new Set(ids); const keep = duty.filter(d => !(d.ended_at && set.has(d.id))); const n = duty.length - keep.length; duty.splice(0, duty.length, ...keep); return n; },
      async dutyPing() { return duty.some(x => x.user_id === ME && !x.ended_at); },
      async saveNavOrder(order) { settings.nav_order = order; },
      async saveDashboard(l) { mockDash = l; },
      async saveNote(b) { mockNote = b; }, async loadNote() { return mockNote; },
      async confirmRead(pid) { mockReads.add(pid); },
      async postReaders(pid) { return clone({ read: [...mockReads].includes(pid) ? [{ id: ME, name: 'Mary-Beth', at: iso(Date.now()) }] : [], missing: profiles.filter(p => p.status === 'active' && p.id !== ME).map(p => ({ id: p.id, name: p.display_name })) }); },
      async pollCreate(pid, q, opts, multi, anon, ends) { const pl = { id: id(), post_id: pid, question: q, options: opts.filter(Boolean), multi, anonymous: anon, ends_at: ends, created_by: ME, votes: {} }; mockPolls.push(pl); return pl.id; },
      async pollVote(pidv, arr) { const pl = mockPolls.find(x => x.id === pidv); pl.votes[ME] = arr; },
      async pollGet(pid) { const pl = mockPolls.find(x => x.post_id === pid); if (!pl) return null; const counts = pl.options.map((_, i) => Object.values(pl.votes).filter(v => v.includes(i)).length); return clone({ id: pl.id, question: pl.question, options: pl.options, multi: pl.multi, anonymous: pl.anonymous, ends_at: pl.ends_at, closed: !!pl.ends_at && new Date(pl.ends_at) < new Date(), created_by: pl.created_by, counts, voters: Object.keys(pl.votes).length, mine: pl.votes[ME] || [], names: pl.anonymous ? null : pl.options.map((_, i) => Object.entries(pl.votes).filter(([, v]) => v.includes(i)).map(([u]) => profiles.find(p => p.id === u)?.display_name)) }); },
      async pollDelete(pidv) { const i = mockPolls.findIndex(x => x.id === pidv); if (i >= 0) mockPolls.splice(i, 1); },
      async pollClose(pidv) { mockPolls.find(x => x.id === pidv).ends_at = iso(Date.now() - 1000); },
      async inactive() { return clone(profiles.filter(p => p.status === 'active').slice(2, 4).map((p, i) => ({ user_id: p.id, name: p.display_name, last_duty: i ? null : iso(now - 19 * D), days: i ? 40 : 19 }))); },
      async saveInactiveDays(n) { settings.inactive_days = n; },
      async weeklyList() { return clone(mockWeekly); },
      async weeklyPreview() { return clone(mockWeekly[0].data); },
      async weeklyNow() {}, async saveWeeklyPost(b) { settings.weekly_post = b; },
      async itList() { return clone(itMock); },
      async itSave(tid, p) { if (tid) { Object.assign(itMock.find(x => x.id === tid), p, { updated_at: iso(Date.now()) }); return tid; } const n = { id: id(), in_progress: false, done: false, created_by: ME, created_at: iso(Date.now()), updated_at: iso(Date.now()), kind: 'idea', prio: 'normal', ...p }; itMock.unshift(n); return n.id; },
      async itStatus(tid, ip, done, note) { const t = itMock.find(x => x.id === tid); if (done !== null && done !== undefined) { t.done = done; t.done_at = done ? iso(Date.now()) : null; } if (ip !== null && ip !== undefined) t.in_progress = ip; if (t.done) t.in_progress = false; if (note !== null && note !== undefined) t.status_note = note || null; t.status_by = ME; t.status_at = iso(Date.now()); },
      async itDelete(tid) { const i = itMock.findIndex(x => x.id === tid); if (i >= 0) itMock.splice(i, 1); },
      async reportError(e) { errMock.unshift({ id: id(), first_at: iso(Date.now()), last_at: iso(Date.now()), user_id: ME, count: 1, ...e }); },
      async errorsList() { return clone(errMock); },
      async errorsClear(ids) { if (!ids) errMock.length = 0; else ids.forEach(x => { const i = errMock.findIndex(e => e.id === x); if (i >= 0) errMock.splice(i, 1); }); },
      async setTest(uid, on) { const p = profiles.find(x => x.id === uid); if (p) p.is_test = !!on; },
      async undoList() { return clone(undoMock); },
      async undoTx(tx) { undoMock.filter(g => g.tx === tx).forEach(g => { g.undone = true; g.undone_at = iso(Date.now()); g.items.forEach(i => i.undone = true); }); return { ok: true }; },
      async undoAll(actor) { let n = 0; undoMock.filter(g => g.actor === actor && !g.undone).forEach(g => { g.undone = true; g.undone_at = iso(Date.now()); n++; }); return { ok: n, conflicts: 0 }; },
      async undoClear(actor) { for (let i = undoMock.length - 1; i >= 0; i--) if (undoMock[i].actor === actor && undoMock[i].undone) undoMock.splice(i, 1); },
      async docArchive(rid, on) { const r = records.find(x => x.id === rid); if (on) Object.assign(r.data, { archived: true, archived_at: iso(Date.now()), archived_by: profiles.find(p => p.id === ME)?.display_name }); else { delete r.data.archived; delete r.data.archived_at; delete r.data.archived_by; } },
      async docUpload(file) { const path = 'mock/' + file.name; mockFiles[path] = URL.createObjectURL(file); return path; },
      async docUrl(path) { return mockFiles[path] || 'about:blank'; },
      async docDelete(path) { delete mockFiles[path]; },
      async backups() { return [{ name: 'ARR_Datenbank_Backup_2026-12-24_0046.xlsx', metadata: { size: 784590 }, created_at: iso(Date.now()) }]; },
      async backupUrl() { return '#'; }, async backupNow() { return { name: 'ARR_Datenbank_Backup_vorschau.xlsx' }; },
      async certLog() {},
      async inventorySave(items, note) { const res = []; items.forEach(it => { const r = records.find(x => x.id === it.id); if (!r || it.counted === '') return; res.push({ id: r.id, name: r.data.name, before: r.data.amount, counted: it.counted, target: r.data.target, diff: Number(it.counted) - (Number(r.data.amount) || 0) }); r.data.amount = it.counted; }); mockInv.unshift({ id: id(), created_by: ME, created_at: iso(Date.now()), note, items: res }); },
      async inventories() { return clone(mockInv); },
      async uploadAvatar(blob) { const url = URL.createObjectURL(blob); profiles.find(p => p.id === ME).avatar_url = url; return url; },
      async removeAvatar(uid) { profiles.find(p => p.id === uid).avatar_url = null; },
      async blSave(bid, f) { const ed = can('blacklist_edit'); if (bid) { Object.assign(blacklist.find(x => x.id === bid), { name: f.name, reason: f.reason, level: f.level, features: f.features || null, valid_until: f.until || null, tg: f.tg || null }); return; } blacklist.unshift({ id: id(), name: f.name, reason: f.reason, level: f.level, features: f.features || null, tg: f.tg || null, valid_until: f.until || null, status: ed ? 'active' : 'pending', created_by: ME, created_at: iso(Date.now()), decided_by: ed ? ME : null, decided_at: ed ? iso(Date.now()) : null }); },
      async blDecide(bid, ok, note) { Object.assign(blacklist.find(x => x.id === bid), { status: ok ? 'active' : 'rejected', decided_by: ME, decided_at: iso(Date.now()), decision_note: note || null }); },
      async blDelete(bid) { const i = blacklist.findIndex(x => x.id === bid); if (i >= 0) blacklist.splice(i, 1); },
      async staffFile(u) { const p = profiles.find(x => x.id === u); return clone({ joined: p?.created_at || iso(now - 120 * D), last_seen: iso(now - H), duty: { d7: 41400, d30: 152000, total: 402000, count: 37, last: iso(now - 20 * H) }, cities: [{ name: 'Valentine', secs: 250000 }, { name: 'Saint Denis', secs: 152000 }], warnings: [], absences: [{ from: '2026-12-10', until: '2026-12-14', reason: 'Urlaub' }], history: [{ at: iso(now - 30 * D), by: 'Mary-Beth', action: 'hat einen Rang zugewiesen:', detail: 'Oberarzt' }, { at: iso(now - 90 * D), by: 'Mary-Beth', action: 'hat freigeschaltet:', detail: p?.display_name }], notes: mockFile[u] || [] }); },
      async staffNoteAdd(u, k, b) { (mockFile[u] = mockFile[u] || []).unshift({ id: id(), kind: k, body: b, by: 'Mary-Beth', by_id: ME, at: iso(Date.now()) }); },
      async staffNoteDelete(nid) { Object.values(mockFile).forEach(l => { const i = l.findIndex(x => x.id === nid); if (i >= 0) l.splice(i, 1); }); },
      async saveRemind(m) { settings.event_remind_min = m; },
      async pushSubscribe() {}, async pushUnsubscribe() {},
      async birthdays() { const d = new Date(Date.now() + 3 * D); return [{ user_id: 'u2', day: d.getDate(), month: d.getMonth() + 1 }]; },
      async sellCart(items, buyer, partner, cash, force) {
        const me = profiles.find(p => p.id === ME)?.display_name, pa = partner ? records.find(x => x.id === partner) : null, pct = pa ? Math.min(100, Math.max(0, Number(pa.data.discount) || 0)) : 0;
        const lines = items.map(it => { const pr = records.find(x => x.id === it.price), sid = 'stock' in it ? it.stock : pr.data.stock_id, st = sid ? records.find(x => x.id === sid) : null; return { price_id: pr.id, name: pr.data.name, qty: it.qty, unit: Number(pr.data.price) || 0, stock_id: st?.id, stock_name: st?.data.name, taken: st ? it.qty : undefined }; });
        const need = {}; lines.forEach(l => { if (l.stock_id) need[l.stock_id] = (need[l.stock_id] || 0) + l.qty; });
        const short = Object.entries(need).filter(([k, n]) => (parseFloat(records.find(x => x.id === k).data.amount) || 0) < n).map(([k, n]) => `${records.find(x => x.id === k).data.name} (${records.find(x => x.id === k).data.amount} da, ${n} nötig)`);
        if (short.length && !force) return { ok: false, short };
        const sub = lines.reduce((a, l) => a + l.unit * l.qty, 0), total = Math.round(sub * (1 - pct / 100) * 100) / 100, d = new Date(), date = `${pad(d.getDate())}.${pad(d.getMonth() + 1)}.${d.getFullYear()}`, names = lines.map(l => `${l.qty}x ${l.name}`).join(', ');
        let cash_id; if (cash && total > 0) { cash_id = id(); records.push({ id: cash_id, kind: 'pharma_cash', data: { date, ts: d.toISOString(), staff: me, accepted: me, party: buyer || pa?.data.company, item: names + ' (Verkauf)', delivered: true, paid: true, income: total }, sort: 999, created_at: iso(Date.now()) }); }
        Object.entries(need).forEach(([k, n]) => { const st = records.find(x => x.id === k); st.data.amount = String(Math.max(0, (parseFloat(st.data.amount) || 0) - n)); stockMovesMock.unshift({ stock_id: k, at: d.toISOString(), by: ME, delta: -n, amount: st.data.amount, reason: 'Verkauf' + (buyer ? ' an ' + buyer : '') }); });
        const sid = id(); records.push({ id: sid, kind: 'pharma_sale', data: { date, ts: d.toISOString(), product: names, qty: String(lines.reduce((a, l) => a + l.qty, 0)), buyer: buyer || pa?.data.company, doctor: me, total, subtotal: pct ? sub : undefined, discount: pct || undefined, partner: pa?.data.company, items: lines, cash_id }, sort: 999, created_at: iso(Date.now()) });
        return { ok: true, total, subtotal: sub, discount: pct, sale: sid, changes: [] };
      },
      async saleCancel(sid, reason) { const s = records.find(x => x.id === sid), me = profiles.find(p => p.id === ME)?.display_name; (s.data.items || []).forEach(l => { if (!l.stock_id || !l.taken) return; const st = records.find(x => x.id === l.stock_id); if (st) st.data.amount = String((parseFloat(st.data.amount) || 0) + l.taken); }); if (s.data.cash_id) records.push({ id: id(), kind: 'pharma_cash', data: { date: s.data.date, ts: new Date().toISOString(), staff: me, item: 'Storno: ' + s.data.product, expense: s.data.total, paid: true, delivered: true }, sort: 999, created_at: iso(Date.now()) }); Object.assign(s.data, { cancelled: true, cancelled_by: me, cancel_reason: reason || undefined }); return { ok: true }; },
      async stockMoves(sid) { return stockMovesMock.filter(m => m.stock_id === sid).concat([{ at: iso(Date.now() - 3 * D), by: 'u2', delta: 40, amount: '?', reason: 'Herstellung: 40× Probe' }, { at: iso(Date.now() - 6 * D), by: 'u1', delta: null, amount: '?', reason: 'Inventur' }]); },
      async stockAdd(sid, q) { const st = records.find(x => x.id === sid); st.data.amount = String((parseFloat(st.data.amount) || 0) + q); delete st.data.buyer; return st.data.amount; },
      async cashChecks() { const bal = records.filter(x => x.kind === 'pharma_cash' && x.data.paid).reduce((a, r) => a + (Number(r.data.income) || 0) - (Number(r.data.expense) || 0), 0); return { balance: bal, checks: cashChecksMock }; },
      async cashCheckAdd(counted, note) { const bal = records.filter(x => x.kind === 'pharma_cash' && x.data.paid).reduce((a, r) => a + (Number(r.data.income) || 0) - (Number(r.data.expense) || 0), 0); const c = { at: iso(Date.now()), by: ME, counted, expected: bal, diff: Math.round((counted - bal) * 100) / 100, note }; cashChecksMock.unshift(c); return c; },
      async saveCashArchive(n) { settings.cash_archive_days = n; },
      async saveSaleArchive(n) { settings.sale_archive_days = n; },
      async recentProduction() { return [{ created_at: iso(Date.now() - 2 * H), actor: 'Rosie Bolt', detail: '10× Hustensaft' }]; },
      async produce(rid, n, force) { const r = records.find(x => x.id === rid), norm = x => String(x || '').toLowerCase().replace(/[^a-z0-9äöüß]/g, ''), st = x => records.find(y => y.kind === 'pharma_stock' && norm(y.data.name) === norm(x)); const short = [], used = [];
        (r.data.ingredients || []).forEach(i => { const s = st(i.item), have = s ? parseFloat(s.data.amount) : NaN; if (!isNaN(have) && have < i.qty * n) short.push(`${i.item} (${have} von ${i.qty * n})`); });
        if (short.length && !force) return { ok: false, short };
        (r.data.ingredients || []).forEach(i => { const s = st(i.item); if (s && !isNaN(parseFloat(s.data.amount))) { s.data.amount = String(Math.max(0, parseFloat(s.data.amount) - i.qty * n)); used.push(`${i.qty * n}× ${i.item}`); } });
        const made = (r.data.yield || 1) * n, pr = st(r.data.name); if (pr) pr.data.amount = String((parseFloat(pr.data.amount) || 0) + made); else records.push({ id: id(), kind: 'pharma_stock', data: { name: r.data.name, amount: String(made) }, sort: 999, created_at: iso(Date.now()) });
        return { ok: true, made, used, skipped: [], short }; },
      async sell(o) { const pr = records.find(x => x.id === o.price), total = Math.round((pr.data.price || 0) * o.qty * 100) / 100, d = new Date(), dd = `${pad(d.getDate())}.${pad(d.getMonth() + 1)}.`, me = profiles.find(p => p.id === ME)?.display_name;
        records.push({ id: id(), kind: 'pharma_sale', data: { date: dd, product: pr.data.name, qty: String(o.qty), buyer: o.buyer, doctor: me, total }, sort: 999, created_at: iso(Date.now()) });
        let st = null; if (o.stock) { st = records.find(x => x.id === o.stock); st.data.amount = String(Math.max(0, (parseFloat(st.data.amount) || 0) - o.qty)); }
        if (o.cash && total) records.push({ id: id(), kind: 'pharma_cash', data: { date: dd, staff: me, party: o.buyer, item: `${o.qty}x ${pr.data.name} (Verkauf)`, delivered: true, paid: true, income: total }, sort: 999, created_at: iso(Date.now()) });
        return { total, stock: st?.data.name, new_amount: st?.data.amount }; },
      async dutyStats(from, to) { const f = new Date(from), t = new Date(to); return profiles.filter(p => p.status === 'active').map(p => { const mine = duty.filter(x => x.user_id === p.id); let sec = 0, n = 0; mine.forEach(x => { const a = new Date(x.started_at), b = x.ended_at ? new Date(x.ended_at) : new Date(); if (a < t && b > f) { n++; sec += (Math.min(b, t) - Math.max(a, f)) / 1000; } }); return { user_id: p.id, seconds: Math.round(sec), shifts: n, last_duty: mine.length ? mine.map(x => x.ended_at || iso(Date.now())).sort().pop() : null }; }); },
      async saveAlertSettings(st, ab, min) { Object.assign(settings, { alert_stock: st, alert_absence: ab, alert_staff_min: min }); },
      async reportProduction() { return [{ created_at: iso(Date.now() - 3 * H), actor: 'Rosie Bolt', detail: '10× Hustensaft' }]; },
      async saveDutySettings(on, min) { Object.assign(settings, { duty_auto_off: on, duty_timeout_min: min }); },
      async dutyEnd() { duty.forEach(x => { if (x.user_id === ME && !x.ended_at) x.ended_at = iso(Date.now()); }); },
      async setCityMin(cid, n) { cities.find(x => x.id === cid).min_staff = n; },
      async saveCity(c) { const v = c.name.trim(); if (cities.some(x => x.name.toLowerCase() === v.toLowerCase() && x.id !== c.id)) throw new Error('Diese Stadt gibt es schon.'); if (c.id) { cities.find(x => x.id === c.id).name = v; duty.forEach(x => { if (x.city_id === c.id && !x.ended_at) x.city_name = v; }); } else cities.push({ id: id(), name: v, sort: Math.max(0, ...cities.map(x => x.sort)) + 1 }); },
      async deleteCity(cid) { cities.splice(cities.findIndex(x => x.id === cid), 1); duty.forEach(x => { if (x.city_id === cid) x.city_id = null; }); },
      async reorderCities(ids) { ids.forEach((cid, i) => { cities.find(x => x.id === cid).sort = i + 1; }); },
      async loadDutyLog() { return clone(duty).map(d => ({ ...d, archived_at: d.archived_at || (!d.kept && d.ended_at && Date.now() - new Date(d.started_at) > 10 * 864e5 ? new Date().toISOString() : null) })); },
      async loadReplies(pid) { return clone(replies.filter(r => r.post_id === pid)); },
      async updateMe(patch) { Object.assign(me(), patch); },
      async setTg(uid, tg) { if (tg && !/^\d{1,8}$/.test(tg)) throw new Error('Die TG-Nummer darf nur aus 1 bis 8 Ziffern bestehen.'); profiles.find(p => p.id === uid).tg = tg || null; },
      async createPost(row) { const p = { id: id(), author_id: ME, pinned: false, created_at: iso(Date.now()), updated_at: iso(Date.now()), ...row }; posts.unshift(p); return clone(p); },
      async updatePost(pid, patch) { Object.assign(posts.find(p => p.id === pid), patch, { updated_at: iso(Date.now()) }); },
      async deletePost(pid) { posts.splice(posts.findIndex(p => p.id === pid), 1); },
      async createReply(post_id, body) { replies.push({ id: id(), post_id, body, author_id: ME, created_at: iso(Date.now()), updated_at: iso(Date.now()) }); },
      async updateReply(rid, body) { Object.assign(replies.find(r => r.id === rid), { body, updated_at: iso(Date.now()) }); },
      async deleteReply(rid) { replies.splice(replies.findIndex(r => r.id === rid), 1); },
      async createEvent(row) { events.push({ id: id(), created_by: ME, ...row }); },
      async updateEvent(eid, row) { Object.assign(events.find(e => e.id === eid), row); },
      async deleteEvent(eid) { events.splice(events.findIndex(e => e.id === eid), 1); },
      async seriesList() { return clone(seriesMock.map(x => ({ ...x, next: events.filter(e => e.series_id === x.id && new Date(e.starts_at) > new Date()).map(e => e.starts_at).sort()[0] || null, skips: 0 }))); },
      async seriesSave(sid, data) { if (sid) Object.assign(seriesMock.find(x => x.id === sid), data); else { sid = id(); seriesMock.push({ id: sid, active: true, ...data }); } return sid; },
      async seriesActive(sid, on) { seriesMock.find(x => x.id === sid).active = !!on; if (!on) for (let i = events.length - 1; i >= 0; i--) if (events[i].series_id === sid && new Date(events[i].starts_at) > new Date()) events.splice(i, 1); },
      async seriesDelete(sid, rm) { for (let i = events.length - 1; i >= 0; i--) if (events[i].series_id === sid) { if (rm && new Date(events[i].starts_at) > new Date()) events.splice(i, 1); else events[i].series_id = null; } seriesMock.splice(seriesMock.findIndex(x => x.id === sid), 1); },
      async setRsvp(event_id, status) { const i = rsvps.findIndex(r => r.event_id === event_id && r.user_id === ME); if (i >= 0) rsvps.splice(i, 1); if (status) rsvps.push({ event_id, user_id: ME, status }); },
      async markRead(ids) { notifications.forEach(x => { if (!ids || ids.includes(x.id)) x.read = true; }); },
      async deleteNotifications(ids) { ids.forEach(i => notifications.splice(notifications.findIndex(x => x.id === i), 1)); },
      async setMember(uid, status, rankId) { const p = profiles.find(x => x.id === uid); if (status === 'active' && p.status !== 'active') roles.filter(r => r.is_default).forEach(r => { if (!memberRoles.some(m => m.user_id === uid && m.role_id === r.id)) memberRoles.push({ user_id: uid, role_id: r.id }); }); Object.assign(p, { status, rank_id: status === 'active' ? (rankId || ranks.find(r => r.is_default).id) : p.rank_id }); if (status === 'pending') memberRoles.splice(0, memberRoles.length, ...memberRoles.filter(m => m.user_id !== uid)); },
      async dismissMember(uid, reason, date, notes) { const p = profiles.find(x => x.id === uid); memberRoles.splice(0, memberRoles.length, ...memberRoles.filter(m => m.user_id !== uid)); const rk = (S.ranks || []).find(r => r.id === p.rank_id)?.name; p.status = 'blocked'; p.rank_id = null; p.left_at = iso(Date.now()); p.left_reason = reason || null; await this.saveRecord('resignation', null, JSON.parse(JSON.stringify({ date: date || new Date().toLocaleDateString('de-DE'), name: p.display_name, rank: rk, reason: reason || undefined, notes: notes || undefined, user_id: uid }))); return { rank: rk }; },
      async leftInfo() { return profiles.filter(p => p.status === 'blocked').map(p => ({ id: p.id, left_at: p.left_at || null, left_reason: p.left_reason || null })); },
      async setMemberRoles(uid, ids) { memberRoles.splice(0, memberRoles.length, ...memberRoles.filter(m => m.user_id !== uid), ...ids.map(r => ({ user_id: uid, role_id: r }))); },
      async saveRank(r) { if (r.is_default) ranks.forEach(x => { x.is_default = false; }); if (r.id) Object.assign(ranks.find(x => x.id === r.id), r); else ranks.push({ ...r, id: id() }); },
      async reorderRanks(ids) { ids.forEach((rid, i) => { ranks.find(r => r.id === rid).number = ids.length - i; }); },
      async deleteRank(rid) { ranks.splice(ranks.findIndex(r => r.id === rid), 1); profiles.forEach(p => { if (p.rank_id === rid) p.rank_id = null; }); },
      async saveRole(r) { if (r.is_default) roles.forEach(x => { x.is_default = false; }); if (r.id) Object.assign(roles.find(x => x.id === r.id), r); else roles.push({ ...r, id: id(), rank: 0 }); },
      async reorderRoles(ids) { ids.forEach((rid, i) => { roles.find(r => r.id === rid).rank = ids.length - i; }); },
      async deleteRole(rid) { roles.splice(roles.findIndex(r => r.id === rid), 1); memberRoles.splice(0, memberRoles.length, ...memberRoles.filter(m => m.role_id !== rid)); },
      async warn(uid, why) {
        warnings.unshift({ id: id(), target: uid, by_id: ME, reason: why, created_at: iso(Date.now()) });
        const n = warnings.filter(w => w.target === uid).length;
        if (settings.warn_limit && n % settings.warn_limit === 0) Object.assign(profiles.find(p => p.id === uid), { timeout_until: iso(Date.now() + settings.warn_timeout_hours * H), timeout_reason: `Automatisch nach ${n} Verwarnungen` });
        log.unshift({ id: id(), actor: ME, action: 'hat verwarnt:', target: uid, detail: why, created_at: iso(Date.now()) }); return n;
      },
      async timeout(uid, hours, why) { Object.assign(profiles.find(p => p.id === uid), hours ? { timeout_until: iso(Date.now() + hours * H), timeout_reason: why || null } : { timeout_until: null, timeout_reason: null }); },
      async deleteWarning(wid) { warnings.splice(warnings.findIndex(w => w.id === wid), 1); },
      async saveSettings(limit, hours, days) { Object.assign(settings, { warn_limit: limit, warn_timeout_hours: hours, warn_days: days }); },
      async loadLog() { return clone(log); },
      async pin(pid, on) { posts.find(p => p.id === pid).pinned = on; },
      async broadcast() { return profiles.filter(p => p.status === 'active').length; },
      async adminMembers() { return clone(profiles.map(p => ({ ...p, email: p.email || null, open_link: p.open_link || null, service_number: p.service_number || null, birthday: p.birthday || null, requested_department: p.requested_department || null, role_ids: memberRoles.filter(m => m.user_id === p.id).map(m => m.role_id) }))); },
      async inviteMember(row) { if (profiles.some(x => x.username === row.username)) throw new Error('Dieser Benutzername ist schon vergeben.'); const p = P(id(), row.display_name, row.rank_id || null, 'invited', { username: row.username, email: row.email || null, service_number: row.service_number || null, birthday: row.birthday || null, requested_department: row.requested_department || null }); profiles.push(p); (row.role_ids || []).forEach(r => memberRoles.push({ user_id: p.id, role_id: r })); return this.createLink(p.id); },
      async createLink(uid) { const p = profiles.find(x => x.id === uid); const kind = p.status === 'invited' ? 'invite' : 'reset'; const expires_at = iso(Date.now() + (kind === 'invite' ? 7 * D : D)); p.open_link = { kind, expires_at }; return { link: location.origin + location.pathname + '#link=' + Math.random().toString(36).slice(2) + Math.random().toString(36).slice(2) + 'Xyz12', expires_at, kind }; },
      async updateAdminDetails(uid, row) { Object.assign(profiles.find(p => p.id === uid), row); }
    };
  }
  const api = preview ? makeMock() : remote;

  // ───────────── Laden & Live-Updates ─────────────
  // Lokaler Zwischenspeicher: beim nächsten Öffnen sofort die letzten Daten zeigen
  const SNAP_KEY = uid => 'arr_snap_' + uid;
  let snapTimer = 0;
  function saveSnap(d) {
    if (preview || !S.user) return;
    clearTimeout(snapTimer);
    snapTimer = setTimeout(() => { try { const o = { ...d, myReads: [...(d.myReads || [])], _at: Date.now(), _v: 1 }; const txt = JSON.stringify(o); if (txt.length < 3.5e6) localStorage.setItem(SNAP_KEY(S.user.id), txt); else localStorage.removeItem(SNAP_KEY(S.user.id)); } catch { try { localStorage.removeItem(SNAP_KEY(S.user.id)); } catch { } } }, 1500);
  }
  function readSnap(uid) { try { const o = JSON.parse(localStorage.getItem(SNAP_KEY(uid)) || 'null'); if (!o || o._v !== 1 || Date.now() - o._at > 14 * 864e5) return null; return o; } catch { return null; } }
  function dropSnap(uid) { try { if (uid) localStorage.removeItem(SNAP_KEY(uid)); Object.keys(localStorage).filter(k => k.startsWith('arr_snap_')).forEach(k => { if (!uid || k === SNAP_KEY(uid)) localStorage.removeItem(k); }); } catch { } }

  async function reload() {
    const d = await api.loadAll();
    saveSnap(d);
    Object.assign(S, d);
    if (!(S.myReads instanceof Set)) S.myReads = new Set(S.myReads || []);
    const fresh = profileById(S.user.id); if (fresh) S.me = fresh;
    if (S.page === 'post' && S.arg) S.replies = await api.loadReplies(S.arg);
    renderAll();
  }
  let reloadWaitSince = 0;
  function uiBusy() {
    const a = document.activeElement, modalOpen = !!document.querySelector('#modal[open], dialog[open]');
    const typing = a && /^(INPUT|TEXTAREA|SELECT)$/.test(a.tagName) && !a.matches('[type=checkbox],[type=radio],[type=button]');
    return modalOpen || typing || (a && a.isContentEditable);
  }
  function scheduleReload() {
    clearTimeout(reloadTimer);
    reloadTimer = setTimeout(() => {
      if (uiBusy() && (!reloadWaitSince || Date.now() - reloadWaitSince < 120000)) { reloadWaitSince = reloadWaitSince || Date.now(); return scheduleReload(); }
      reloadWaitSince = 0; reload().catch(e => console.warn(e));
    }, reloadWaitSince ? 2500 : 400);
  }
  // Nur „zuletzt gesehen“ geändert? Dann nichts neu laden, nur den Wert übernehmen.
  function onProfileChange(payload) {
    const n = payload?.new, p = n && profileById(n.id);
    if (p && payload.eventType === 'UPDATE' && Object.keys(p).every(k => ['last_seen_at', 'updated_at'].includes(k) || !(k in n) || JSON.stringify(p[k] ?? null) === JSON.stringify(n[k] ?? null))) {
      p.last_seen_at = n.last_seen_at; if (S.me?.id === p.id) S.me.last_seen_at = n.last_seen_at; return;
    }
    scheduleReload();
  }

  function startRealtime() {
    if (!db) return;
    dbChannel = db.channel('arr-db')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_posts' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_replies' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_events' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_rsvps' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_warnings' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_ranks' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_member_roles' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_cities' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_medications' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_book_chapters' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_book_entries' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_responsibilities' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_records' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_absences' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_blacklist' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_polls' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_poll_votes' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_roles' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_post_reads' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_it_tickets' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_profiles' }, onProfileChange)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_settings' }, scheduleReload)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'arr_duty' }, () => { S.dutyLog = null; scheduleReload(); })
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'arr_notifications', filter: `user_id=eq.${S.user.id}` }, payload => {
        if (payload.new?.title) toast(`♧ ${payload.new.title}`);
        scheduleReload();
      })
      .on('system', {}, msg => { if (msg?.status === 'error' || /error/i.test(msg?.extension || '')) { console.warn('Realtime', msg); reportError('Live-Aktualisierung: ' + (msg?.message || 'Fehler beim Abonnieren'), JSON.stringify(msg).slice(0, 500)); $('#connection-label').textContent = 'Live eingeschränkt'; } })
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
    // Dienst: Lebenszeichen jede Minute – ohne Lebenszeichen meldet der Server automatisch ab
    setInterval(dutyPing, 60000);
    document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') dutyPing(); });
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
    const NEED = { applicants: 'applicants_view|applicants_add', blacklist: 'blacklist_view|blacklist_suggest|blacklist_edit', file: 'file_view', forum: 'forum_read', post: 'forum_read', calendar: 'events_view', members: 'members_view', meds: 'meds_view', book: 'book_view', contacts: 'contacts_view|partners_view', quals: 'quals_view', dstats: 'duty_stats', absences: 'absence_view|absence_self|absence_others', prices: 'prices_view', pharma: 'pstock_view|precipe_view|psale_view|pcash_view|pcollect_view', equip: 'horses_view|carriages_view|weapons_view' };
    if (NEED[page] && !can(NEED[page])) page = 'overview';
    if (page === 'post' && !arg) page = 'forum';
    if (page === 'file' && !arg) page = 'members';
    if (S.page !== page) { clearSearches(S.page); if (S.ovEdit) { S.ovEdit = false; S.ovDraft = null; } }
    document.querySelector('.page-wrap')?.classList.toggle('wide', page === 'overview');
    S.page = page; S.arg = arg;
    $$('.page-view').forEach(p => p.classList.toggle('active', p.id === `page-${page}`));
    const navPage = page === 'post' ? 'forum' : page === 'file' ? 'members' : page;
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
  // Beim Seitenwechsel alle Suchfelder (Namensfilter) leeren
  function clearSearches(prev) {
    const ms = $('#member-search'); if (ms) ms.value = '';
    const au = $('#admin-user-search'); if (au) au.value = '';
    S.medQ = ''; S.bookQ = ''; S.qualQ = ''; S.absQ = ''; S.recQ = {}; S.wQ = ''; S.logQ = '';
    if (prev === 'admin') S.memQ = '';
    if (prev === 'members') resetMemberFilters(false);
    if (prev === 'blacklist') { S.blQ = ''; S.blLevel = 'all'; }
  }
  function resetMemberFilters(render = true) {
    [['#member-search', ''], ['#member-role-filter', ''], ['#member-rank-filter', ''], ['#member-qual-filter', ''], ['#member-filter', 'all']].forEach(([sel, v]) => { const el = $(sel); if (el) el.value = v; });
    if (render) renderMembers();
  }
  function closeSidebar() { $('#sidebar').classList.remove('open'); $('#sidebar-backdrop').classList.remove('show'); }

  // ───────────── Rendering ─────────────
  function renderAll() { renderIdentity(); renderBadges(); renderPresence(); renderPage(S.page); }
  function renderPage(page) {
    ({ applicants: renderApplicants, blacklist: renderBlacklist, file: renderFile, overview: renderOverview, members: renderMembers, forum: renderForum, post: renderPost, calendar: renderCalendar, meds: renderMeds, book: renderBook, contacts: renderContacts, quals: renderQuals, dstats: renderDutyStats, absences: renderAbsences, prices: renderPrices, pharma: renderPharma, equip: renderEquip, notifications: renderNotifications, profile: renderProfile, settings: renderSettings, admin: renderAdmin })[page]?.();
    $$('.needs-post').forEach(el => el.classList.toggle('hidden', !can('forum_new')));
    $$('.needs-reply').forEach(el => el.classList.toggle('hidden', !can('forum_reply')));
    $$('.needs-calendar').forEach(el => el.classList.toggle('hidden', !can('events_create')));
    $$('[data-need]').forEach(el => el.classList.toggle('hidden', !can(el.dataset.need)));
    applyNavOrder();
  }

  function renderIdentity() {
    const me = S.me; const n = me.display_name;
    $('#side-name').textContent = n; $('#welcome-name').textContent = n.split(' ')[0];
    $('#side-avatar').outerHTML = avatar(me, 'avatar" id="side-avatar');
    $('#top-avatar').textContent = me.avatar_url ? '' : initials(n); $('#top-avatar').style.backgroundImage = me.avatar_url ? `url("${me.avatar_url}")` : ''; $('#top-avatar').classList.toggle('has-img', !!me.avatar_url);
    const pa = $('#profile-avatar'); if (pa) { pa.textContent = me.avatar_url ? '' : initials(n); pa.style.backgroundImage = me.avatar_url ? `url("${me.avatar_url}")` : ''; pa.classList.toggle('has-img', !!me.avatar_url); }
    $('#avatar-remove')?.classList.toggle('hidden', !me.avatar_url);
    $('#side-role').textContent = roleLabel(me);
    renderDutyButton();
    $('#settings-email').textContent = [me.username && '@' + me.username, S.user?.email && !/@nomail\.aerzte-red-river\.de$/i.test(S.user.email) ? S.user.email : ''].filter(Boolean).join(' · ') || 'Vorschau';
    $('#admin-nav').classList.toggle('hidden', !adminTabs().length);
    const tb = $('#timeout-banner'), to = timedOut(me);
    tb.classList.toggle('hidden', !to);
    tb.innerHTML = to ? `⏳ <b>Du hast einen Timeout bis ${fmtUntil(me.timeout_until)}.</b> Bis dahin kannst du lesen, aber keine Beiträge, Antworten oder Termine erstellen.${me.timeout_reason ? ' Grund: ' + esc(me.timeout_reason) : ''}` : '';
    const h = new Date().getHours();
    $('#greeting').textContent = h < 5 ? 'Gute Nacht' : h < 11 ? 'Guten Morgen' : h < 18 ? 'Guten Tag' : 'Guten Abend';
  }

  function renderBadges() {
    const unread = S.notifications.filter(n => !n.read).length;
    $$('.unread-count').forEach(x => { x.textContent = String(unread); x.classList.toggle('hidden', !unread); });
    $('.notification-pip').classList.toggle('hidden', !unread);
    document.title = (unread ? `(${unread}) ` : '') + 'Ärzte Red River';
    { const el = $('#nav-bl-pending'), n = can('blacklist_edit') ? S.blacklist.filter(b => b.status === 'pending').length : 0; if (el) { el.textContent = String(n); el.classList.toggle('hidden', !n); el.title = 'Offene Vorschläge'; } }
    renderBottomBar();
    $('#nav-members').textContent = String(activeMembers().length);
    const fresh = newPosts().length; $('#nav-forum').textContent = String(fresh); $('#nav-forum').classList.toggle('hidden', !fresh);
    const pend = can('assign_roles') ? S.profiles.filter(p => p.status === 'pending').length : 0;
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
    renderDutyBoard();
    renderRespBoard();
    renderOvExtras();
    applyLayout();
    const members = activeMembers();
    $('#stat-members').textContent = String(members.length);
    $('#stat-members-sub').textContent = `${S.roles.length} Rollen im Team`;
    const next = upcoming()[0];
    $('#next-event-stat').textContent = next ? dayLabel(next.starts_at) : '–';
    $('#next-event-sub').textContent = next ? `${next.title} · ${fmt(next.starts_at, { hour: '2-digit', minute: '2-digit' })}` : 'Nichts geplant';
    $('#stat-new-posts').textContent = String(newPosts().length);
    const today = upcoming().filter(e => sameDay(e.starts_at, new Date()));
    if (today.length) {
      $('#hero-pill').textContent = 'HEUTE GEPLANT';
      $('#hero-title').innerHTML = `${esc(today[0].title)}<br>um ${fmt(today[0].starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr.`;
      $('#hero-text').textContent = today[0].location ? `Treffpunkt: ${today[0].location}` : 'Schau in den Kalender für alle Details.';
    } else {
      $('#hero-pill').textContent = 'DIENSTBEREIT';
      $('#hero-title').innerHTML = 'Ein ruhiger Dienst<br>beginnt mit Überblick.';
      $('#hero-text').textContent = 'Behalte Termine, Neuigkeiten und dein Team im Blick.';
    }
    const news = sortedPosts(S.posts).slice(0, 3);
    $('#news-list').innerHTML = news.map((p, i) => `<button class="news-item" data-post="${p.id}"><div class="news-date ${i ? 'muted-date' : ''}"><b>${fmt(p.created_at, { day: '2-digit' })}</b><span>${fmt(p.created_at, { month: 'short' }).replace('.', '').toUpperCase()}</span></div><div><span class="tag ${CATS[p.category].cls}">${p.pinned ? '⚑ ' : ''}${CATS[p.category].tag}</span><h4>${esc(p.title)}</h4><p>${esc(p.body.length > 160 ? p.body.slice(0, 160) + ' …' : p.body)}</p><small>Von ${esc(nameOf(p.author_id))} · ${rel(p.created_at)} · ${S.replyCounts[p.id] || 0} Antworten</small></div></button>`).join('')
      || `<p class="muted empty-line">Noch keine Beiträge. ${can('forum_new') ? 'Schreib den ersten!' : ''}</p>`;
    const up = upcoming().slice(0, 3);
    $('#upcoming-list').innerHTML = up.map((e, i) => `<button class="event-row" data-event="${e.id}"><div class="event-day"><b>${fmt(e.starts_at, { day: '2-digit' })}</b><span>${fmt(e.starts_at, { month: 'short' }).replace('.', '').toUpperCase()}</span></div><div class="event-info"><b>${esc(e.title)}${e.series_id ? ' <small class="muted" title="Fester Termin, wiederholt sich monatlich">🔁</small>' : ''}</b><span>${dayLabel(e.starts_at)} · ${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr</span><small>${esc(e.location || (e.series_id ? 'Fester Termin' : 'Ort folgt'))}${can('events_rsvp_view') ? ' · ' + rsvpSum(e.id) : ''}</small></div>${(() => { const m = S.rsvps.find(r => r.event_id === e.id && r.user_id === S.me.id); return m ? `<span class="tag rsvp-me ${m.status}">${RSVP[m.status]}</span>` : `<span class="event-dot ${i ? 'gold-dot' : ''}"></span>`; })()}</button>`).join('')
      || '<p class="muted empty-line">Keine anstehenden Termine.</p>';
  }

  function renderMembers() {
    const fillSel = (sel, items, first) => { const el = $(sel), v = el.value; el.innerHTML = `<option value="">${first}</option>` + items.map(([id, n]) => `<option value="${id}">${esc(n)}</option>`).join(''); el.value = items.some(([id]) => id === v) ? v : ''; };
    fillSel('#member-role-filter', sortedRoleList().map(r => [r.id, r.name]), 'Rolle: Alle');
    fillSel('#member-rank-filter', sortedRanks().map(r => [r.id, `${r.name} (${r.number})`]), 'Rang: Alle');
    const q = ($('#member-search').value || '').toLowerCase().trim(), onlyOnline = $('#member-filter').value === 'online';
    const roleF = $('#member-role-filter').value, rankF = $('#member-rank-filter').value, sort = $('#member-sort').value;
    const dn = p => S.dns[p.id] || '';
    const byName = (a, b) => a.display_name.localeCompare(b.display_name, 'de');
    const sorter = { rank: (a, b) => (rankOf(b) - rankOf(a)) || byName(a, b), name: byName, date: (a, b) => new Date(a.created_at) - new Date(b.created_at), dn: (a, b) => ((Number(dn(a)) || 1e9) - (Number(dn(b)) || 1e9)) || byName(a, b) }[sort] || byName;
    const list = activeMembers()
      .filter(p => !q || [p.display_name, p.discord_name, dn(p), p.tg, roleLabel(p)].join(' ').toLowerCase().includes(q))
      .filter(p => !onlyOnline || isOnline(p.id))
      .filter(p => !roleF || rolesOfP(p).some(r => r.id === roleF))
      .filter(p => !rankF || rankOfP(p)?.id === rankF)
      .filter(p => { const qf = $('#member-qual-filter')?.value || ''; return !qf || (qf === 'absent' ? isAbsent(p) : qf === 'present' ? !isAbsent(p) : !!p[qf]); })
      .sort(sorter);
    $('#members-pill').textContent = `${activeMembers().length} MITGLIEDER`;
    { const parts = [], txt = sel => { const el = $(sel); return el?.selectedOptions?.[0]?.textContent || ''; };
      if (q) parts.push(`Suche „${esc($('#member-search').value.trim())}“`);
      if (onlyOnline) parts.push('nur gerade online');
      if (roleF) parts.push('Rolle: ' + esc(txt('#member-role-filter')));
      if (rankF) parts.push('Rang: ' + esc(txt('#member-rank-filter')));
      if ($('#member-qual-filter')?.value) parts.push(esc(txt('#member-qual-filter')));
      const bn = $('#member-filter-banner');
      if (bn) { bn.classList.toggle('hidden', !parts.length); bn.innerHTML = parts.length ? `<span>🔎 Filter aktiv: ${parts.join(' · ')} – es werden <b>${list.length} von ${activeMembers().length}</b> Mitgliedern angezeigt.</span><button type="button" class="button ghost sm-btn" data-member-reset>Filter zurücksetzen</button>` : ''; } }
    $('#members-grid').innerHTML = list.map(p => {
      const on = isOnline(p.id), rk = rankOfP(p), roles = rolesOfP(p);
      return `<tr><td><button type="button" class="member-name" data-member="${p.id}"><span class="av-wrap">${avatar(p, 'avatar')}<i class="status-dot ${on ? '' : 'off'}" title="${on ? 'Online' : 'Offline'}"></i></span><span><span class="nm-line"><b>${esc(p.display_name)}</b>${dn(p) ? ` <span class="dn">(DN: ${esc(dn(p))})</span>` : ''}${p.is_owner ? ' <span title="Owner">👑</span>' : ''}${p.is_test ? ' <span class="test-badge" title="Testkonto">🧪 Test</span>' : ''}${qualBadges(p)}</span>${absentHint(p)}</span></button></td>
        <td data-label="Rang">${rk ? `<span class="rank-pill" style="--c:${rk.color}"><i></i>${esc(rk.name)} (${rk.number})</span>` : '–'}</td>
        <td data-label="TG">${p.tg ? `<span class="tg-tag">${esc(p.tg)}</span>` : '<span class="muted">–</span>'}</td>
        <td data-label="Einstellung">${fmt(p.created_at, { day: '2-digit', month: '2-digit', year: 'numeric' })}</td>
        <td data-label="Rollen">${roles.length ? `<span class="chips">${roles.map(roleChip).join('')}</span>` : '<span class="muted">–</span>'}</td>
        <td class="right"><button type="button" class="button ghost sm-btn" ${can('file_view') ? `data-file="${p.id}" title="Personalakte öffnen"` : `data-member="${p.id}"`}>Akte</button></td></tr>`;
    }).join('') || '<tr><td colspan="6" class="empty-cell">Keine Mitglieder gefunden.</td></tr>';
  }


  function openMember(uid) {
    const p = profileById(uid); if (!p) return;
    const on = isOnline(p.id);
    const manage = canManage(p) && adminTabs().includes('members');
    modal({
      eyebrow: 'MITGLIED', title: p.display_name, submit: manage ? 'Verwalten' : null,
      body: `<div class="member-sheet">${avatar(p, 'profile-avatar')}<div>${roleTag(p)}${rolesChips(p)}<p class="muted">${on ? '● Gerade online' : (can('members_lastseen') && p.last_seen_at ? 'Zuletzt gesehen ' + rel(p.last_seen_at) : 'Offline')}</p></div></div>
        <dl class="detail-list"><dt>Fachbereiche</dt><dd class="q-line">${qualBadges(p) ? QUALS.filter(([k]) => p[k]).map(([k, s, l]) => `<span class="q-badge q-${k}">${s}</span> ${l}`).join(' &nbsp; ') : '<span class="muted">Keine</span>'}</dd><dt>Abmeldung</dt><dd>${(() => { const a = curAbs(p.id), n = nextAbs(p.id); return a ? `<span class="absent-tag">Abgemeldet bis ${fmtDay(a.date_until)}</span>${a.reason ? `<br><small class="muted">Grund: ${esc(a.reason)}</small>` : ''}` : n ? `<span class="muted">Geplant: ${fmtDay(n.date_from)} – ${fmtDay(n.date_until)}${n.reason ? ' · ' + esc(n.reason) : ''}</span>` : '<span class="muted">Nicht abgemeldet</span>'; })()}</dd>${p.tg ? `<dt>TG-Nummer</dt><dd><b>${esc(p.tg)}</b></dd>` : ''}${p.discord_name ? `<dt>Discord</dt><dd>${esc(p.discord_name)}</dd>` : ''}<dt>Dabei seit</dt><dd>${fmt(p.created_at, { day: '2-digit', month: 'long', year: 'numeric' })}</dd></dl>
        ${p.bio ? `<p class="sheet-bio">${esc(p.bio)}</p>` : ''}${toInfo(p)}
        ${can('warns_view') && activeWarns(p.id).length ? `<div class="wlist"><small class="muted">Verwarnungen (${activeWarns(p.id).length}${warnLimit() ? ' von ' + warnLimit() + ' bis Timeout' : ''})</small>${activeWarns(p.id).map(w => `<div class="wrow"><span>⚠️ ${esc(w.reason)}<small>${fmt(w.created_at, { day: '2-digit', month: '2-digit', year: 'numeric' })} · von ${esc(nameOf(w.by_id))}</small></span></div>`).join('')}</div>` : ''}
        ${modButtons(p) || can('file_view') || (p.avatar_url && can('users_edit')) ? `<div class="item-actions modal-extra">${can('file_view') ? `<button type="button" class="button ghost sm-btn" data-file="${p.id}">🗂 Personalakte</button>` : ''}${p.avatar_url && p.id !== S.me.id && can('users_edit') ? `<button type="button" class="button ghost sm-btn danger-text" data-avatar-del="${p.id}">Bild entfernen</button>` : ''}${modButtons(p)}</div>` : ''}`,
      onSubmit: () => { S.adminTab = 'members'; S.memQ = p.display_name; setTimeout(() => go('admin'), 0); return true; }
    });
  }

  function renderForum() {
    const counts = { all: S.posts.length }; Object.keys(CATS).forEach(c => { counts[c] = S.posts.filter(p => p.category === c).length; });
    Object.entries(counts).forEach(([k, v]) => { const el = $(`#count-${k}`); if (el) el.textContent = String(v); });
    $$('.category-button').forEach(b => b.classList.toggle('active', b.dataset.category === S.forumCat));
    const list = sortedPosts(S.forumCat === 'all' ? S.posts : S.posts.filter(p => p.category === S.forumCat));
    $('#forum-list').innerHTML = list.map(p => {
      const isNew = new Date(p.created_at).getTime() > S.lastVisit && p.author_id !== S.me.id;
      return `<button class="panel forum-item" data-post="${p.id}"><div class="forum-symbol">${p.pinned ? '⚑' : '▤'}</div><div class="forum-content"><span class="tag ${CATS[p.category].cls}">${CATS[p.category].tag}</span>${isNew ? '<span class="tag tag-new">NEU</span>' : ''}${p.must_read ? (S.myReads.has(p.id) || p.author_id === S.me.id ? '<span class="tag mr-tag done">📌 Pflicht · gelesen ✓</span>' : '<span class="tag mr-tag">📌 Pflicht-Lektüre – bitte bestätigen</span>') : ''}${S.polls.some(x => x.post_id === p.id) ? '<span class="tag poll-tag">📊 Umfrage</span>' : ''}<h3>${esc(p.title)}</h3><p>${esc(p.body.length > 220 ? p.body.slice(0, 220) + ' …' : p.body)}</p><div class="forum-meta"><b>${esc(nameOf(p.author_id))}</b> · ${rel(p.created_at)}</div></div><div class="forum-stats">◌ ${S.replyCounts[p.id] || 0}</div></button>`;
    }).join('') || '<div class="panel empty-panel">In diesem Bereich gibt es noch keine Beiträge.</div>';
  }

  function renderPost() {
    const p = S.posts.find(x => x.id === S.arg);
    if (!p) { $('#post-detail').innerHTML = '<p class="muted pad">Dieser Beitrag existiert nicht mehr.</p>'; $('#reply-list').innerHTML = ''; $('#reply-form').classList.add('hidden'); return; }
    const author = profileById(p.author_id);
    const mine = p.author_id === S.me.id, above = outranks(author);
    const canEditP = (mine && can('forum_edit_own')) || (can('edit_others') && above), canDelP = (mine && can('forum_delete_own')) || (can('moderate') && above);
    const edited = new Date(p.updated_at) - new Date(p.created_at) > 60000;
    $('#post-detail').innerHTML = `<div class="post-head">${avatar(author, 'member-avatar')}<div><b>${esc(nameOf(p.author_id))}</b><small>${esc(roleLabel(author))} · ${fmt(p.created_at, { day: '2-digit', month: 'long', hour: '2-digit', minute: '2-digit' })}${edited ? ' · bearbeitet' : ''}</small></div><span class="tag ${CATS[p.category].cls}">${p.pinned ? '⚑ ' : ''}${CATS[p.category].tag}</span></div>
      <h1 class="post-title">${esc(p.title)}</h1>${mustReadBanner(p, mine)}<div class="post-body">${esc(p.body)}</div><div id="post-poll"></div>
      <div class="item-actions">${can('pin') ? `<button class="text-action" data-post-pin="${p.id}">${p.pinned ? 'Lösen' : 'Anpinnen'}</button>` : ''}${canEditP ? `<button class="text-action" data-post-edit="${p.id}">Bearbeiten</button>` : ''}${canDelP ? `<button class="text-action danger-text" data-post-delete="${p.id}">Löschen</button>` : ''}${!mine && author ? modButtons(author).replace(/button ghost sm-btn/g, 'text-action') : ''}</div>`;
    renderPoll(p, mine);
    $('#reply-list').innerHTML = `<p class="eyebrow reply-caption">${S.replies.length} ${S.replies.length === 1 ? 'ANTWORT' : 'ANTWORTEN'}</p>` + S.replies.map(r => {
      const a = profileById(r.author_id); const own = r.author_id === S.me.id, ab = outranks(a);
      const ed = (own && can('forum_edit_own')) || (can('edit_others') && ab), del = (own && can('forum_delete_own')) || (can('moderate') && ab);
      return `<article class="panel reply-item">${avatar(a)}<div class="reply-copy"><div class="reply-meta"><b>${esc(nameOf(r.author_id))}</b> · ${rel(r.created_at)}${new Date(r.updated_at) - new Date(r.created_at) > 60000 ? ' · bearbeitet' : ''}</div><p>${esc(r.body)}</p>${ed || del ? `<div class="item-actions">${ed ? `<button class="text-action" data-reply-edit="${r.id}">Bearbeiten</button>` : ''}${del ? `<button class="text-action danger-text" data-reply-delete="${r.id}">Löschen</button>` : ''}</div>` : ''}</div></article>`;
    }).join('');
  }

  const calShowSeries = () => { try { return localStorage.getItem('arr_cal_series') !== '0'; } catch { return true; } };
  const calEvents = () => calShowSeries() ? S.events : S.events.filter(e => !e.series_id);
  function renderCalendar() {
    const d = S.calDate, year = d.getFullYear(), month = d.getMonth(), EV = calEvents();
    const sw = $('#cal-series'); if (sw) { sw.checked = calShowSeries(); sw.closest('label')?.classList.toggle('hidden', !S.events.some(e => e.series_id)); }
    $('#series-manage')?.classList.toggle('hidden', !can('series_edit'));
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
      const same = EV.filter(e => sameDay(e.starts_at, dt)).sort((a, b) => new Date(a.starts_at) - new Date(b.starts_at));
      html += `<div class="cal-day ${outside ? 'outside' : ''} ${sameDay(dt, new Date()) ? 'today' : ''}" data-day="${dt.getFullYear()}-${pad(dt.getMonth() + 1)}-${pad(dt.getDate())}"><span>${dt.getDate()}</span>${same.slice(0, 3).map((e, j) => `<button class="cal-event ${e.series_id ? 'series-event' : j % 2 ? 'gold-event' : ''}" data-event="${e.id}" title="${esc(e.title)}">${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })} ${esc(e.title)}</button>`).join('')}${same.length > 3 ? `<span class="cal-more">+${same.length - 3}</span>` : ''}</div>`;
    }
    $('#calendar-grid').innerHTML = html;
    $('#calendar-grid').classList.toggle('can-create', can('events_create'));
    const thisMonth = EV.filter(e => { const x = new Date(e.starts_at); return x.getMonth() === month && x.getFullYear() === year; }).sort((a, b) => new Date(a.starts_at) - new Date(b.starts_at));
    $('#agenda-list').innerHTML = thisMonth.map(e => `<button class="agenda-entry" data-event="${e.id}"><span class="agenda-time">${fmt(e.starts_at, { day: '2-digit', month: '2-digit' })}<br>${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })}</span><div><b>${esc(e.title)}</b><small>${esc(e.location || e.description || 'ÄRR Termin')}</small></div></button>`).join('') || '<p class="muted empty-line">Keine Termine eingetragen.</p>';
    // Listenansicht: alle kommenden Termine
    const list = upcoming().filter(e => calShowSeries() || !e.series_id);
    let lastMonth = '';
    $('#calendar-list').innerHTML = list.map(e => {
      const m = fmt(e.starts_at, { month: 'long', year: 'numeric' });
      const head = m !== lastMonth ? `<p class="eyebrow list-month">${m.toUpperCase()}</p>` : ''; lastMonth = m;
      const yes = S.rsvps.filter(r => r.event_id === e.id && r.status === 'yes').length;
      const mineR = S.rsvps.find(r => r.event_id === e.id && r.user_id === S.me.id);
      return `${head}<div class="list-event-wrap"><button class="event-row list-event" data-event="${e.id}"><div class="event-day"><b>${fmt(e.starts_at, { day: '2-digit' })}</b><span>${fmt(e.starts_at, { weekday: 'short' }).replace('.', '').toUpperCase()}</span></div><div class="event-info"><b>${esc(e.title)}${e.series_id ? ' <small class="muted" title="Fester Termin">🔁</small>' : ''}</b><span>${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr${e.ends_at ? ' – ' + fmt(e.ends_at, { hour: '2-digit', minute: '2-digit' }) + ' Uhr' : ''} · ${esc(e.location || (e.series_id ? 'Fester Termin' : 'Ort folgt'))}</span><small>${rsvpSum(e.id)}${mineR ? ' · Du: ' + RSVP[mineR.status] : (can('events_rsvp') ? ' · <span class="m">noch keine Antwort von dir</span>' : '')}</small></div></button>${rsvpQuick(e)}</div>`;
    }).join('') || '<p class="muted empty-line">Keine anstehenden Termine.</p>';
  }

  function rsvpSum(eid) { const rs = S.rsvps.filter(r => r.event_id === eid), c = k => rs.filter(r => r.status === k).length; return `<span class="rsvp-sum"><span class="y" title="Zusagen">✓ ${c('yes')}</span><span class="m" title="Vielleicht">? ${c('maybe')}</span><span class="n" title="Absagen">✗ ${c('no')}</span></span>`; }
  function rsvpQuick(e) { if (!can('events_rsvp')) return ''; const m = S.rsvps.find(r => r.event_id === e.id && r.user_id === S.me.id)?.status; return `<div class="rsvp-quick">${[['yes', '✓', 'Zusagen'], ['maybe', '?', 'Vielleicht'], ['no', '✗', 'Absagen']].map(([k, ic, l]) => `<button type="button" class="${k} ${m === k ? 'on' : ''}" data-rsvp="${k}" data-rsvp-event="${e.id}" title="${l}" aria-label="${l}">${ic}</button>`).join('')}</div>`; }
  function canEditEvent(e) { return (e.created_by === S.me.id && can('events_edit_own')) || (can('events_edit') && outranks(profileById(e.created_by))); }
  function canDeleteEvent(e) { return (e.created_by === S.me.id && can('events_edit_own')) || (can('events_delete') && outranks(profileById(e.created_by))); }
  function openEvent(eid) {
    const e = S.events.find(x => x.id === eid); if (!e) { toast('Dieser Termin existiert nicht mehr.'); return; }
    const rs = S.rsvps.filter(r => r.event_id === e.id);
    const mine = rs.find(r => r.user_id === S.me.id)?.status;
    const group = st => rs.filter(r => r.status === st).map(r => esc(nameOf(r.user_id)));
    const editable = canEditEvent(e);
    modal({
      eyebrow: 'ÄRR KALENDER', title: e.title, submit: null,
      body: `<dl class="detail-list"><dt>Wann</dt><dd>${fmt(e.starts_at, { weekday: 'long', day: '2-digit', month: 'long' })}, ${fmt(e.starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr${e.ends_at ? ' – ' + (sameDay(e.starts_at, e.ends_at) ? '' : fmt(e.ends_at, { day: '2-digit', month: 'short' }) + ', ') + fmt(e.ends_at, { hour: '2-digit', minute: '2-digit' }) + ' Uhr' : ''}</dd>${e.location ? `<dt>Ort</dt><dd>${esc(e.location)}</dd>` : ''}<dt>Eingetragen von</dt><dd>${esc(nameOf(e.created_by))}</dd></dl>
        ${e.series_id ? `<p class="series-hint">🔁 Fester Termin${can('series_edit') ? ' · <button type="button" class="text-action" data-series-manage>Feste Termine verwalten</button>' : ''}</p>` : ''}
        ${e.description ? `<p class="sheet-bio">${esc(e.description)}</p>` : ''}
        ${can('events_rsvp') ? `<p class="eyebrow">DEINE ANTWORT</p><div class="rsvp-row">${Object.entries(RSVP).map(([k, v]) => `<button type="button" class="button ${mine === k ? 'primary' : 'ghost'}" data-rsvp="${k}" data-rsvp-event="${e.id}">${v}</button>`).join('')}</div>` : ''}
        ${can('events_rsvp_view') ? `<div class="rsvp-lists">${Object.keys(RSVP).map(k => { const g = group(k); return `<p><b>${RSVP[k]} (${g.length})</b><span>${g.join(', ') || '–'}</span></p>`; }).join('')}${(() => { const open = S.profiles.filter(p => p.status === 'active' && !rs.some(r => r.user_id === p.id)).map(p => esc(p.display_name)); return `<p><b>Noch keine Antwort (${open.length})</b><span>${open.join(', ') || '–'}</span></p>`; })()}</div>` : ''}
        ${editable || canDeleteEvent(e) ? `<div class="item-actions modal-extra">${editable ? `<button type="button" class="text-action" data-event-edit="${e.id}">Bearbeiten</button>` : ''}${canDeleteEvent(e) ? `<button type="button" class="text-action danger-text" data-event-delete="${e.id}">${e.series_id ? 'Diesen Termin absagen' : 'Löschen'}</button>` : ''}</div>` : ''}`
    });
  }

  // ───────────── Feste Termine (Serien) ─────────────
  const WD = ['Sonntag', 'Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag'];
  const NTH = [[0, 'Jede Woche'], [1, 'Jeden 1.'], [2, 'Jeden 2.'], [3, 'Jeden 3.'], [4, 'Jeden 4.'], [5, 'Jeden 5.'], [-1, 'Jeden letzten']];
  const seriesRule = x => x.nth === 0 ? `Jeden ${WD[x.weekday]}` : `Jeden ${x.nth === -1 ? 'letzten' : x.nth + '.'} ${WD[x.weekday]} im Monat`;
  async function openSeriesManager() {
    let list;
    try { list = await api.seriesList(); } catch (e) { return toast(errMsg(e)); }
    S.seriesList = list;
    modal({
      eyebrow: 'ÄRR KALENDER', title: 'Feste Termine', wide: true, submit: '＋ Neuer fester Termin',
      body: `<p class="muted">Feste Termine werden automatisch für die nächsten 12 Monate (wöchentliche für 13 Wochen) in den Kalender eingetragen. Einzelne Tage sagst du direkt im Termin ab.</p>
        <div class="series-list">${list.map(x => `<div class="series-row${x.active ? '' : ' is-paused'}"><div class="series-info"><b>${esc(x.title)}</b><small>${esc(seriesRule(x))} · ${esc(x.at_time)} Uhr${x.duration_min ? ' · ' + x.duration_min + ' Min.' : ''}${x.location ? ' · ' + esc(x.location) : ''}</small><small class="muted">${x.active ? (x.next ? 'Nächster: ' + fmt(x.next, { weekday: 'short', day: '2-digit', month: '2-digit', year: 'numeric' }) : 'Kein kommender Termin') : '⏸ Pausiert'}${x.skips ? ' · ' + x.skips + ' Tag(e) abgesagt' : ''}</small></div>
          <div class="series-actions"><button type="button" class="icon-button small-icon" data-series-edit="${x.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon" data-series-toggle="${x.id}" title="${x.active ? 'Pausieren' : 'Fortsetzen'}" aria-label="${x.active ? 'Pausieren' : 'Fortsetzen'}">${x.active ? '⏸' : '▶'}</button><button type="button" class="icon-button small-icon danger-text" data-series-del="${x.id}" title="Löschen" aria-label="Löschen">🗑</button></div></div>`).join('') || '<p class="muted empty-line">Noch keine festen Termine.</p>'}</div>`,
      onSubmit: () => { setTimeout(() => openSeriesEditor(null), 0); return true; }
    });
  }
  function openSeriesEditor(sid) {
    const x = sid ? (S.seriesList || []).find(y => y.id === sid) : null;
    modal({
      eyebrow: 'FESTER TERMIN', title: x ? 'Festen Termin bearbeiten' : 'Neuer fester Termin', submit: 'Speichern',
      body: `<label class="field">Titel<input name="title" minlength="3" maxlength="120" required value="${esc(x?.title || '')}" placeholder="z. B. Ärztebesprechung"></label>
        <div class="form-grid"><label class="field">Rhythmus<select class="select-box" name="nth">${NTH.map(([v, l]) => `<option value="${v}" ${(x ? x.nth : 1) === v ? 'selected' : ''}>${l}</option>`).join('')}</select></label>
        <label class="field">Wochentag<select class="select-box" name="weekday">${[1, 2, 3, 4, 5, 6, 0].map(v => `<option value="${v}" ${(x ? x.weekday : 0) === v ? 'selected' : ''}>${WD[v]}</option>`).join('')}</select></label>
        <label class="field">Uhrzeit<input type="time" name="at_time" required value="${esc(x?.at_time || '20:00')}"></label>
        <label class="field">Dauer (Minuten)<input type="number" name="duration_min" min="0" max="1440" step="5" value="${x ? x.duration_min : 60}"></label></div>
        <label class="field">Ort<input name="location" maxlength="120" value="${esc(x?.location || '')}" placeholder="optional"></label>
        <label class="field">Beschreibung<textarea name="description" maxlength="3000" rows="3" placeholder="optional">${esc(x?.description || '')}</textarea></label>
        <p class="muted small-note" id="series-preview"></p>
        ${x ? '<p class="muted small-note">Ändern sich Rhythmus, Wochentag oder Uhrzeit, werden alle kommenden Termine neu angelegt (abgesagte Tage und Zusagen für kommende Termine entfallen). Vergangene bleiben unverändert.</p>' : ''}`,
      onSubmit: async fd => {
        const data = { title: String(fd.get('title') || '').trim(), nth: Number(fd.get('nth')), weekday: Number(fd.get('weekday')), at_time: String(fd.get('at_time') || ''), duration_min: Number(fd.get('duration_min') || 0), location: String(fd.get('location') || '').trim(), description: String(fd.get('description') || '').trim() };
        if (data.title.length < 3) { toast('Der Titel braucht mindestens 3 Zeichen.'); return false; }
        if (!data.at_time) { toast('Bitte eine Uhrzeit angeben.'); return false; }
        const ok = await guarded(() => api.seriesSave(sid, data), 'Fester Termin gespeichert ✓');
        if (ok) { await reload(); setTimeout(openSeriesManager, 0); }
        return !!ok;
      }
    });
    const upd = () => { const f = $('#modal-form'); if (!f) return; const el = $('#series-preview'); if (el) el.textContent = '🔁 ' + seriesRule({ nth: Number(f.nth.value), weekday: Number(f.weekday.value) }) + (f.at_time.value ? ', ' + f.at_time.value + ' Uhr' : ''); };
    $('#modal-form')?.addEventListener('change', upd); upd();
  }
  function openSeriesDelete(sid) {
    const x = (S.seriesList || []).find(y => y.id === sid); if (!x) return;
    modal({
      eyebrow: 'FESTER TERMIN', title: `„${x.title}“ löschen?`, submit: 'Löschen', danger: true,
      body: `<p>Der feste Termin wird gelöscht und nicht mehr neu angelegt. Vergangene Termine bleiben im Kalender.</p>
        <label class="check-row"><input type="checkbox" name="rm" checked> Kommende Termine aus dem Kalender entfernen</label>
        <p class="muted small-note">Ohne Haken bleiben die bereits eingetragenen kommenden Termine als normale Termine stehen.</p>`,
      onSubmit: async fd => { const ok = await guarded(() => api.seriesDelete(sid, fd.get('rm') === 'on'), 'Fester Termin gelöscht.'); if (ok) { await reload(); setTimeout(openSeriesManager, 0); } return !!ok; }
    });
  }

  function notifIcon(kind) { return ({ alert: '⚠', post: '▤', reply: '◌', event: '▦', member: '♙', broadcast: '✦' })[kind] || '♧'; }
  const NOTIF_F = [['all', 'Alle', () => true], ['unread', 'Ungelesen', n => !n.read], ['alert', '⚠ Hinweise', n => n.kind === 'alert'], ['post', '▤ Schwarzes Brett', n => ['post', 'reply', 'broadcast'].includes(n.kind)], ['event', '▦ Termine', n => n.kind === 'event'], ['member', '♙ Team', n => !['alert', 'post', 'reply', 'broadcast', 'event'].includes(n.kind)]];
  function notifDay(d) { const x = new Date(d), t = new Date(), y = new Date(); y.setDate(y.getDate() - 1); return sameDay(x, t) ? 'Heute' : sameDay(x, y) ? 'Gestern' : fmt(x, { weekday: 'long', day: '2-digit', month: 'long' }); }
  function renderNotifications() {
    const f = NOTIF_F.find(x => x[0] === S.notifF) || NOTIF_F[0];
    const counts = Object.fromEntries(NOTIF_F.map(([k, , fn]) => [k, S.notifications.filter(fn).length]));
    const list = S.notifications.filter(f[2]);
    let last = '';
    $('#notif-filter').innerHTML = NOTIF_F.filter(([k]) => k === 'all' || k === 'unread' || counts[k]).map(([k, l]) => `<button type="button" class="chip-btn ${f[0] === k ? 'active' : ''}" data-notif-f="${k}">${l}${counts[k] ? ` <span class="nav-count">${counts[k]}</span>` : ''}</button>`).join('');
    $('#notification-list').innerHTML = list.map(n => { const day = notifDay(n.created_at), head = day !== last ? `<p class="eyebrow notif-day">${esc(day.toUpperCase())}</p>` : ''; last = day; return `${head}<div class="notification-item ${!n.read ? 'unread' : ''}"><button class="notification-main" data-notif="${n.id}"><div class="notification-icon">${notifIcon(n.kind)}</div><div><h3>${esc(n.title)}</h3><p>${esc(n.body)}</p><small>${rel(n.created_at)}</small></div></button><button class="icon-button small-icon notif-delete" data-notif-delete="${n.id}" aria-label="Löschen">×</button></div>`; }).join('')
      || `<p class="muted empty-line pad">${S.notifications.length ? 'Keine Meldungen in diesem Filter.' : 'Keine Benachrichtigungen. Alles erledigt!'}</p>`;
  }

  function renderProfile() {
    const me = S.me;
    $('#profile-name').value = me.display_name || '';
    $('#profile-email').value = S.user?.email || 'Vorschau-Modus';
    $('#profile-discord').value = me.discord_name || '';
    $('#profile-tg').value = me.tg || '';
    $('#profile-bio').value = me.bio || '';
    $('#profile-quals').innerHTML = qualBadges(me) ? QUALS.filter(([k]) => me[k]).map(([k, s, l]) => `<span class="q-badge q-${k}">${s}</span> ${l}`).join(' &nbsp; ') : '<span class="muted">Keine – Fachbereiche und Eid trägt die Leitung im Reiter „Fachbereiche“ ein.</span>';
    $('#member-since').textContent = fmt(me.created_at, { day: '2-digit', month: 'long', year: 'numeric' });
    $('#profile-role').innerHTML = (me.is_owner ? `👑 Owner · ${esc(roleLabel(me))}` : esc(roleLabel(me))) + rolesChips(me);
    $$('#profile-form input:not([type=email]), #profile-form textarea, #profile-form button').forEach(el => { el.disabled = !can('profile_edit') && el.id !== 'profile-email'; });
    const perms = myPerms();
    $('#my-perms').innerHTML = perms.length ? PGROUPS.map(([g, keys]) => { const k = keys.filter(x => perms.includes(x)); return k.length ? `<div class="perm-group"><small>${g}</small>${k.map(p => `<span class="perm-tag">✓ ${esc(PERMS[p])}</span>`).join('')}</div>` : ''; }).join('') : '<span class="muted">Noch keine Rechte – die Leitung vergibt sie über deine Rolle.</span>';
    const mw = activeWarns(me.id), lim = warnLimit(), box = $('#my-warns');
    box.classList.toggle('hidden', !mw.length);
    box.innerHTML = mw.length ? `<p class="eyebrow">DEINE VERWARNUNGEN</p>${lim ? `<p class="muted admin-hint">Ab ${lim} Verwarnungen gibt es automatisch einen Timeout. Verwarnungen verfallen nach ${warnDays() || '∞'} Tagen.</p>` : ''}<div class="wlist">${mw.map(w => `<div class="wrow"><span>⚠️ ${esc(w.reason)}<small>${fmt(w.created_at, { day: '2-digit', month: '2-digit', year: 'numeric' })}</small></span></div>`).join('')}</div>` : '';
  }

  function renderSettings() {
    $('#presence-setting').checked = !!S.me.show_online;
    $('#notify-setting').checked = !!S.me.notify_enabled;
    setModeLabel();
    renderAppSettings();
  }

  // ───────────── Verwaltung (aufgebaut wie Squad Hub) ─────────────
  function adminTabs() {
    const t = [];
    if (['approve_members', 'assign_ranks', 'assign_roles', 'remove_members', 'members_dismiss', 'timeout', 'warn'].some(can)) t.push('members');
    if (can('users_view') || can('invite')) t.push('users');
    if (can('manage_ranks')) t.push('ranks');
    if (can('manage_roles')) t.push('roles');
    if (can('warns_view')) t.push('warns');
    if (can('view_log')) t.push('log');
    if (can('broadcast')) t.push('broadcast');
    if (can('duty_log') || can('duty_board')) t.push('dutylog');
    if (can('manage_cities') || can('duty_settings')) t.push('duty');
    if (can('applicants_view')) t.push('applicants');
    if (can('resign_view')) t.push('resign');
    if (can('manage_nav')) t.push('nav');
    if (can('alerts_settings')) t.push('alerts');
    if (can('report_pdf')) t.push('report');
    if (can('weekly_receive')) t.push('weekly');
    if (can('activity_view')) t.push('activity');
    if (can('backup_view')) t.push('backups');
    if (can('docs_view') || can('docs_edit')) t.push('docs');
    if (can('test_undo') || S.me?.is_owner) t.push('testundo');
    if (can('errors_view')) t.push('errors');
    if (['it_create', 'it_edit', 'it_status'].some(can)) t.push('it');
    return t;
  }
  const outranks = p => !!p && p.id !== S.me.id && rankOf(p) < rankOf(S.me);
  function canManage(p) { return !!p && p.id !== S.me.id && !p.is_owner && outranks(p) && (p.status === 'blocked' ? can('remove_members') : (can('assign_ranks') || can('approve_members'))); }
  // Ränge, die ich vergeben darf (unter meinem Rang); ohne „Ränge zuweisen“ nur der Standardrang
  function assignableRanks(forPending) {
    const mine = rankOf(S.me), def = defaultRank();
    return sortedRanks().filter(r => r.number < mine && (can('assign_ranks') || (forPending && can('approve_members') && r.id === def?.id)));
  }
  // Rollen, die ich vergeben darf (nur mit Rechten, die ich selbst habe)
  const roleGrantable = r => S.me.is_owner || (r.perms || []).every(x => myPerms().includes(x));
  const canGiveRoles = p => !!p && p.status === 'active' && can('assign_roles') && (S.me.is_owner || outranks(p));
  function inkOn(hex) { const n = parseInt(String(hex).slice(1), 16); const l = (0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255; return l > 0.6 ? '#13201a' : '#f4f7f2'; }
  function armed(btn, ask) {
    if (btn.dataset.armed) return true;
    const label = btn.textContent; btn.dataset.armed = '1'; btn.textContent = ask; btn.classList.add('armed');
    setTimeout(() => { if (btn.isConnected) { btn.dataset.armed = ''; btn.textContent = label; btn.classList.remove('armed'); } }, 3000);
    return false;
  }

  // Verwarnungen & Timeouts
  const warnLimit = () => S.settings?.warn_limit ?? 3;
  const warnDays = () => S.settings?.warn_days ?? 90;
  function activeWarns(uid) { const days = warnDays(), min = days ? Date.now() - days * 864e5 : 0; return S.warnings.filter(w => w.target === uid && new Date(w.created_at).getTime() >= min).sort((a, b) => new Date(b.created_at) - new Date(a.created_at)); }
  const timedOut = p => !!p && !p.is_owner && !!p.timeout_until && new Date(p.timeout_until) > new Date();
  function fmtUntil(d) { const t = new Date(d), tm = new Date(); tm.setDate(tm.getDate() + 1); return (sameDay(t, new Date()) ? 'heute ' : sameDay(t, tm) ? 'morgen ' : fmt(t, { day: '2-digit', month: '2-digit' }) + ', ') + fmt(t, { hour: '2-digit', minute: '2-digit' }) + ' Uhr'; }
  const warnBadge = p => { if (!can('warns_view') || !p) return ''; const n = activeWarns(p.id).length; return n ? ` <span class="warnb" title="Aktive Verwarnungen">⚠️ ${n}</span>` : ''; };
  const toInfo = p => timedOut(p) ? `<div class="to-info">⏳ Timeout bis ${fmtUntil(p.timeout_until)}${p.timeout_reason ? ' – ' + esc(p.timeout_reason) : ''}</div>` : '';
  function modButtons(p) {
    if (!p || p.status !== 'active' || p.is_owner || !outranks(p)) return '';
    let h = '';
    if (can('warn')) h += `<button type="button" class="button ghost sm-btn" data-warn="${p.id}">⚠️ Verwarnen</button>`;
    if (can('timeout')) h += timedOut(p) ? `<button type="button" class="button ghost sm-btn" data-tooff="${p.id}">Timeout aufheben</button>` : `<button type="button" class="button ghost sm-btn" data-to="${p.id}">⏳ Timeout</button>`;
    return h;
  }
  function openWarn(uid) {
    const p = profileById(uid); if (!p) return;
    const n = activeWarns(uid).length, lim = warnLimit();
    modal({
      eyebrow: 'VERWARNUNG', title: 'Verwarnen: ' + p.display_name, submit: 'Verwarnen', danger: true,
      body: `<p class="muted admin-hint">Bisher ${n} aktive Verwarnung${n === 1 ? '' : 'en'}.${lim && (n + 1) % lim === 0 ? ' <b>Mit dieser gibt es automatisch einen Timeout.</b>' : ''}</p><label class="field">Grund<textarea name="why" rows="3" maxlength="300" required placeholder="Was ist passiert?"></textarea></label>`,
      onSubmit: async fd => { const why = String(fd.get('why') || '').trim(); if (!why) { toast('Bitte einen Grund angeben.'); return false; } const ok = await guarded(() => api.warn(uid, why), 'Verwarnung vergeben ✓'); if (ok !== false) await reload(); return ok !== false; }
    });
  }
  function openTimeout(uid) {
    const p = profileById(uid); if (!p) return;
    modal({
      eyebrow: 'TIMEOUT', title: 'Timeout: ' + p.display_name, submit: 'Timeout vergeben', danger: true,
      body: `<p class="muted admin-hint">Während des Timeouts kann ${esc(p.display_name)} keine Beiträge, Antworten oder Termine erstellen – lesen geht weiter.</p><label class="field">Dauer<select class="select-box" name="hours"><option value="1">1 Stunde</option><option value="6">6 Stunden</option><option value="24" selected>1 Tag</option><option value="72">3 Tage</option><option value="168">1 Woche</option></select></label><label class="field">Grund (optional)<input name="why" maxlength="300" placeholder="Wird der Person angezeigt"></label>`,
      onSubmit: async fd => { const ok = await guarded(() => api.timeout(uid, Number(fd.get('hours')), String(fd.get('why') || '').trim()), 'Timeout vergeben ✓'); if (ok) await reload(); return ok; }
    });
  }

  const ADMIN_TAB_NAMES = { members: 'Mitglieder', users: 'Benutzer', applicants: 'Bewerbungen', resign: 'Kündigungen', warns: 'Verwarnungen', ranks: 'Ränge', roles: 'Rollen', dutylog: 'Dienstprotokoll', duty: 'Städte & Abmeldung', nav: 'Menü', alerts: 'Hinweise', broadcast: 'Rundschreiben', log: 'Systemprotokoll', report: 'Bericht', weekly: 'Wochenrückblick', activity: 'Aktivität', backups: 'Sicherungen', docs: 'Dokumente', testundo: 'Testkonten', errors: 'Fehlerberichte', it: 'IT-Anliegen' };
  const ADMIN_GROUPS = [['people', 'Personal', '♙', ['members', 'users', 'applicants', 'resign', 'warns', 'testundo']], ['rights', 'Rechte & Rollen', '♜', ['roles', 'ranks']], ['dutyg', 'Dienst', '⏱', ['dutylog']], ['config', 'Einstellungen', '⚙', ['duty', 'nav', 'alerts']], ['comm', 'Rundschreiben', '✦', ['broadcast']], ['reports', 'Berichte', '▤', ['report', 'weekly', 'activity', 'backups', 'docs', 'log']], ['feedback', 'Rückmeldungen', '✉', ['it', 'errors']]];
  function renderAdmin() {
    const tabs = adminTabs();
    if (!tabs.includes(S.adminTab)) S.adminTab = tabs[0];
    const pending = S.profiles.filter(p => p.status === 'pending').length, showPend = !!pending && can('approve_members');
    const grps = ADMIN_GROUPS.map(([k, l, ic, ts]) => [k, l, ic, ts.filter(x => tabs.includes(x))]).filter(g => g[3].length);
    const curG = grps.find(g => g[3].includes(S.adminTab)) || grps[0];
    $('#admin-tabs').innerHTML = `<div class="admin-groups">${grps.map(([k, l, ic, ts]) => `<button type="button" class="${curG && curG[0] === k ? 'active' : ''}" data-tab="${ts[0]}"><span>${ic}</span>${esc(l)}${k === 'people' && showPend ? ` <span class="nav-count">${pending}</span>` : ''}</button>`).join('')}</div>`
      + (curG && curG[3].length > 1 ? `<div class="admin-subtabs">${curG[3].map(x => `<button type="button" class="${x === S.adminTab ? 'active' : ''}" data-tab="${x}">${esc(ADMIN_TAB_NAMES[x] || x)}${x === 'members' && showPend ? ` <span class="nav-count">${pending}</span>` : ''}</button>`).join('')}</div>` : '');
    const body = $('#admin-body');
    if (S.adminTab === 'members' && document.activeElement?.matches?.('[data-a]')) return;
    if (S.adminTab === 'members') renderAdminMembers(body);
    else if (S.adminTab === 'users') { if (!S.adminMembers.length) body.innerHTML = '<div class="panel admin-panel"><p class="muted empty-line">Benutzer werden geladen …</p></div>'; loadAdminUsers(body); }
    else if (S.adminTab === 'warns') renderAdminWarns(body);
    else if (S.adminTab === 'ranks') renderAdminRanks(body);
    else if (S.adminTab === 'roles') renderAdminRoleList(body);
    else if (S.adminTab === 'duty') renderAdminDuty(body);
    else if (S.adminTab === 'dutylog') renderAdminDutyLog(body);
    else if (S.adminTab === 'applicants') renderAdminRecords(body, 'applicant');
    else if (S.adminTab === 'resign') renderAdminRecords(body, 'resignation');
    else if (S.adminTab === 'nav') renderAdminNav(body);
    else if (S.adminTab === 'alerts') renderAdminAlerts(body);
    else if (S.adminTab === 'report') renderAdminReport(body);
    else if (S.adminTab === 'weekly') renderAdminWeekly(body);
    else if (S.adminTab === 'activity') renderAdminActivity(body);
    else if (S.adminTab === 'backups') renderAdminBackups(body);
    else if (S.adminTab === 'docs') renderAdminDocs(body);
    else if (S.adminTab === 'testundo') renderAdminTestUndo(body);
    else if (S.adminTab === 'errors') renderAdminErrors(body);
    else if (S.adminTab === 'it') renderAdminIT(body);
    else if (S.adminTab === 'log') { if (!S.log) body.innerHTML = '<div class="panel admin-panel"><p class="muted empty-line">Protokoll wird geladen …</p></div>'; loadLog(body); }
    else if (S.adminTab === 'broadcast') {
      body.innerHTML = `<form class="panel admin-panel" id="broadcast-form"><div class="panel-head"><div><p class="eyebrow">RUNDSCHREIBEN</p><h3>Nachricht an alle Mitglieder</h3></div></div><p class="muted admin-hint">Erscheint bei allen aktiven Mitgliedern unter Benachrichtigungen – auch bei denen, die allgemeine Hinweise ausgeschaltet haben.</p><label class="field">Titel<input name="title" maxlength="120" required placeholder="Zum Beispiel: Dienstplan geändert"></label><label class="field">Nachricht<textarea name="body" rows="4" maxlength="1000" placeholder="Was sollen alle wissen?"></textarea></label><button class="button primary" type="submit">An alle senden</button></form>`;
    }
  }
  function keepFocus(id, fn) {
    const had = document.activeElement?.id === id; const pos = had ? document.activeElement.selectionStart : null;
    fn();
    if (had) { const el = document.getElementById(id); el?.focus(); if (pos !== null) try { el.setSelectionRange(pos, pos); } catch {} }
  }

  // Mitglieder & Freischaltung (Squad Hub: Liste mit Rollen-Auswahl)
  function renderAdminMembers(body) {
    keepFocus('mem-search', () => {
      const q = (S.memQ || '').toLowerCase().trim(), f = S.memF || 'all';
      const pendingN = S.profiles.filter(p => p.status === 'pending').length, blockedN = S.profiles.filter(p => p.status === 'blocked').length;
      const list = S.profiles
        .filter(p => f === 'all' ? !['blocked', 'invited'].includes(p.status) : f === 'pending' ? p.status === 'pending' : p.status === 'blocked')
        .filter(p => !q || [p.display_name, p.discord_name, roleLabel(p), ...rolesOfP(p).map(r => r.name)].join(' ').toLowerCase().includes(q))
        .sort((a, b) => ((a.status === 'pending') ? 0 : 1) - ((b.status === 'pending') ? 0 : 1) || (rankOf(b) - rankOf(a)) || a.display_name.localeCompare(b.display_name, 'de'));
      const def = defaultRank();
      body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">FREISCHALTUNG, RÄNGE &amp; ROLLEN</p><h3>Mitglieder <span class="tip" tabindex="0" title="Jeder hat genau einen Rang (Titel und Rangordnung) und beliebig viele Rollen (die Rechte). Man kann nur Leute mit niedrigerem Rang verwalten und nur Ränge unterhalb des eigenen vergeben. Der Owner steht über allen.">?</span></h3></div></div>
        <div class="toolbar admin-toolbar"><label class="search-box">⌕<input id="mem-search" value="${esc(S.memQ || '')}" placeholder="Name, Rang oder Rolle suchen …"></label><select class="select-box" id="mem-filter"><option value="all" ${f === 'all' ? 'selected' : ''}>Alle Mitglieder</option><option value="pending" ${f === 'pending' ? 'selected' : ''}>Wartend (${pendingN})</option><option value="blocked" ${f === 'blocked' ? 'selected' : ''}>Entfernt (${blockedN})</option></select></div>
        <div class="assign-list">${list.map(p => {
          const self = p.id === S.me.id, pend = p.status === 'pending', out = outranks(p);
          let control;
          if (p.is_owner) control = `<span class="meta">👑 Owner · ${esc(roleLabel(p))}</span>`;
          else if (p.status === 'blocked') control = canManage(p) ? `<button type="button" class="button ghost sm-btn" data-unblock="${p.id}">Wieder aufnehmen</button>` : '<span class="meta">Entfernt</span>';
          else {
            const cur = pend ? '' : (p.rank_id || def?.id || '');
            const okRanks = new Set(assignableRanks(pend).map(r => r.id));
            const canSel = !self && out && (pend ? can('approve_members') : (can('assign_ranks') || can('approve_members')));
            const dis = self ? ' disabled title="Den eigenen Rang kann nur der Owner ändern"' : !canSel ? ' disabled title="Gleicher oder höherer Rang – nicht änderbar"' : '';
            control = `<select class="select-box" data-a="${p.id}"${dis} aria-label="Rang von ${esc(p.display_name)}"><option value="" ${!can('approve_members') && !pend ? 'disabled' : ''}>Nicht freigeschaltet</option>${sortedRanks().map(r => `<option value="${r.id}" ${r.id === cur ? 'selected' : ''} ${okRanks.has(r.id) || r.id === cur ? '' : 'disabled'}>${esc(r.name)} (${r.number})</option>`).join('')}</select>`;
          }
          const rolesBtn = canGiveRoles(p) ? `<button type="button" class="button ghost sm-btn" data-roles-for="${p.id}">＋ Rollen</button>` : '';
          const rm = can('remove_members') && out && !p.is_owner && p.status !== 'blocked' ? `<button type="button" class="button ghost danger sm-btn" data-rm="${p.id}">${pend ? 'Ablehnen' : 'Entfernen'}</button>` : '';
          const dismiss = can('members_dismiss') && !self && !p.is_owner && p.status === 'active' && (S.me.is_owner || out) ? `<button type="button" class="button ghost danger sm-btn" data-dismiss="${p.id}" title="Alle Rollen entziehen, Rang zurücksetzen und ins Benutzer-Archiv verschieben">Kündigen</button>` : '';
          const sub = [p.discord_name && 'Discord: ' + p.discord_name, pend ? 'angemeldet ' + rel(p.created_at) : (can('members_lastseen') && p.last_seen_at && 'zuletzt ' + rel(p.last_seen_at))].filter(Boolean).map(esc).join(' · ');
          return `<div class="arow ${pend ? 'is-pending' : ''}">${avatar(p)}<div class="admin-who"><b><button type="button" class="link-name" data-member="${p.id}">${esc(p.display_name)}</button>${self ? ' (du)' : ''}${pend ? ' <span class="pend">· wartet auf Freischaltung</span>' : ''}${warnBadge(p)}</b><small>${sub}</small>${rolesChips(p)}${toInfo(p)}</div><div class="arow-actions">${control}${rolesBtn}${modButtons(p)}${dismiss}${rm}</div></div>`;
        }).join('') || `<p class="muted empty-line">${q ? 'Niemand gefunden.' : f === 'pending' ? 'Keine offenen Anfragen. 🎉' : f === 'blocked' ? 'Niemand entfernt.' : 'Noch keine Mitglieder.'}</p>`}</div></div>`;
    });
  }
  function openRolesPicker(uid) {
    const p = profileById(uid); if (!p) return;
    const have = new Set(rolesOfP(p).map(r => r.id)), list = sortedRoleList();
    modal({
      eyebrow: 'ROLLEN ZUWEISEN', title: p.display_name, submit: list.length ? 'Rollen speichern' : null,
      body: list.length ? `<p class="muted admin-hint">Rang: <b>${esc(roleLabel(p))}</b>. Rollen geben die Rechte. Du kannst nur Rollen vergeben, deren Rechte du selbst hast.</p><div class="perm-checks">${list.map(r => { const ok = roleGrantable(r); return `<label class="check-row ${ok ? '' : 'disabled'}"><input type="checkbox" name="role" value="${r.id}" ${have.has(r.id) ? 'checked' : ''} ${ok ? '' : 'disabled'}>${roleChip(r)}<small class="muted">${r.perms.length} Rechte</small></label>`; }).join('')}</div>`
        : `<p class="muted">Es gibt noch keine Rollen.${can('manage_roles') ? ' Lege sie unter Verwaltung → Rollen an.' : ''}</p>`,
      onSubmit: async fd => {
        const keep = [...have].filter(id => !roleGrantable(roleById(id) || { perms: [] }));
        const ids = [...new Set([...fd.getAll('role').map(String), ...keep])];
        const ok = await guarded(() => api.setMemberRoles(uid, ids), 'Rollen gespeichert ✓');
        if (ok) await reload();
        return ok;
      }
    });
  }

  // Verwarnungen
  function renderAdminWarns(body) {
    keepFocus('w-search', () => {
      const q = (S.wQ || '').toLowerCase().trim(), old = !!S.wOld, days = warnDays(), min = days ? Date.now() - days * 864e5 : 0, lim = warnLimit();
      const by = {};
      for (const w of S.warnings) {
        const t = new Date(w.created_at).getTime();
        if (!old && t < min) continue;
        if (q && !(nameOf(w.target).toLowerCase().includes(q) || (w.reason || '').toLowerCase().includes(q))) continue;
        (by[w.target] = by[w.target] || []).push(w);
      }
      const ppl = Object.entries(by).sort((a, b) => Math.max(...b[1].map(w => +new Date(w.created_at))) - Math.max(...a[1].map(w => +new Date(w.created_at))));
      const cfg = can('warn_settings') ? `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">REGELN</p><h3>Automatischer Timeout <span class="tip" tabindex="0" title="Ab der eingestellten Zahl aktiver Verwarnungen gibt es automatisch einen Timeout. Ältere Verwarnungen verfallen.">?</span></h3></div></div>
        <form class="wc-bar" id="warncfg-form"><span>Ab</span><input type="number" name="limit" min="0" max="20" value="${lim}" class="num-input" aria-label="Anzahl"><span>Verwarnungen →</span><select class="select-box" name="hours" aria-label="Timeout-Dauer">${[[1, '1 Std.'], [24, '1 Tag'], [72, '3 Tage'], [168, '1 Woche']].map(([h, l]) => `<option value="${h}" ${h === (S.settings?.warn_timeout_hours ?? 24) ? 'selected' : ''}>${l}</option>`).join('')}</select><span>Timeout · verfallen nach</span><input type="number" name="days" min="0" max="3650" value="${days}" class="num-input" aria-label="Tage"><span>Tagen</span><button class="button primary sm-btn" type="submit">Speichern</button></form>
        <p class="muted admin-hint">0 bei der Anzahl = kein automatischer Timeout. 0 Tage = Verwarnungen verfallen nie.</p></div>` : '';
      body.innerHTML = `${cfg}<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">MODERATION</p><h3>Verwarnungen</h3></div></div>
        <div class="toolbar admin-toolbar"><label class="search-box">⌕<input id="w-search" value="${esc(S.wQ || '')}" placeholder="Name oder Grund suchen …"></label><label class="check-inline"><input type="checkbox" id="w-old" ${old ? 'checked' : ''}> Verfallene anzeigen</label></div>
        ${ppl.length ? ppl.map(([id, l]) => {
          const p = profileById(id); const act = activeWarns(id).length;
          l.sort((a, b) => new Date(b.created_at) - new Date(a.created_at));
          return `<div class="wcard"><div class="arow">${avatar(p)}<div class="admin-who"><b><button type="button" class="link-name" data-member="${id}">${esc(nameOf(id))}</button> <span class="warnb">⚠️ ${act} aktiv${lim ? ' / ' + lim : ''}</span></b>${toInfo(p)}</div><div class="arow-actions">${modButtons(p)}</div></div>
            <div class="wlist">${l.map(w => { const gone = new Date(w.created_at).getTime() < min; return `<div class="wrow ${gone ? 'gone' : ''}"><span>${esc(w.reason)}<small>${fmt(w.created_at, { day: '2-digit', month: '2-digit', year: 'numeric' })} · von ${esc(nameOf(w.by_id))}${gone ? ' · verfallen' : ''}</small></span>${can('warns_delete') && outranks(p) ? `<button type="button" class="icon-button small-icon" data-wdel="${w.id}" aria-label="Verwarnung löschen" title="Löschen">✕</button>` : ''}</div>`; }).join('')}</div></div>`;
        }).join('') : `<p class="muted empty-line">${q ? 'Nichts gefunden.' : 'Keine Verwarnungen. 🎉'}</p>`}</div>`;
    });
  }

  // ───────────── Lehrbuch ─────────────
  const bookChapters = () => S.bookCh.slice().sort((a, b) => a.sort - b.sort);
  const bookEntries = cid => S.bookEn.filter(e => e.chapter_id === cid).sort((a, b) => a.sort - b.sort);
  // Text aus dem Lehrbuch übersichtlich formatieren (Schritte, Pfeile, Aufzählungen, Zwischenüberschriften)
  function fmtBook(text, q) {
    if (!text) return '<p class="muted">–</p>';
    const lines = String(text).split('\n').map(l => l.replace(/\s+$/, ''));
    const hi = s => { let h = esc(s).replace(/\b(Natives?|Nativs?)\b/g, '<mark class="nat-mark">$1</mark>'); if (q) { const re = new RegExp('(' + q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + ')', 'gi'); h = h.replace(/(<[^>]+>)|([^<]+)/g, (m, tag, txt) => tag || txt.replace(re, '<mark class="q-mark">$1</mark>')); } return h; };
    const out = [];
    lines.forEach((raw, i) => {
      const l = raw.trim(); if (!l) { out.push('<div class="bk-gap"></div>'); return; }
      const next = (lines[i + 1] || '').trim();
      let m;
      if ((m = l.match(/^(\d+[a-z]?(?:\.\d+)?)\.?\s*(.*)$/)) && /^\d/.test(l) && (l.match(/^\d+[a-z]?(\.\d+)?\./) || l.match(/^\d+[a-z]?\s/))) out.push(`<div class="bk-step"><span class="bk-num">${esc(m[1])}</span><div>${hi(m[2])}</div></div>`);
      else if (/^(➔|->|→)/.test(l)) out.push(`<div class="bk-arrow">${hi(l.replace(/^(➔|->|→)\s*/, ''))}</div>`);
      else if (/^[•\-–]/.test(l)) out.push(`<div class="bk-bullet">${hi(l.replace(/^[•\-–]\s*/, ''))}</div>`);
      else if (/:$/.test(l) || (l.length < 60 && !/[.!?)]$/.test(l) && /^(\d|➔|•|-)/.test(next))) out.push(`<div class="bk-sub">${hi(l.replace(/:$/, ''))}</div>`);
      else out.push(`<p>${hi(l)}</p>`);
    });
    return out.join('');
  }
  function renderBook() {
    const el = $('#book-body'); if (!el) return;
    if ($('#diag-head') && !$('#diag-head').innerHTML) renderDiag();
    const edit = can('book_edit'), chs = bookChapters();
    $('#book-new-ch')?.classList.toggle('hidden', !edit); $('#book-new-en')?.classList.toggle('hidden', !edit || !chs.length);
    if (!S.bookSel || !chs.some(c => c.id === S.bookSel)) S.bookSel = chs[0]?.id || null;
    const q = (S.bookQ || '').trim().toLowerCase();
    const nav = chs.map((c, i) => `<div class="bk-nav-item ${c.id === S.bookSel && !q ? 'active' : ''}"><button type="button" class="bk-nav-btn" data-book-ch="${c.id}"><span>${esc(c.name)}</span><small>${bookEntries(c.id).length || ''}</small></button>${edit ? `<span class="mv bk-nav-mv"><button type="button" class="mvb" data-bc-move="-1" data-bc-id="${c.id}" aria-label="Nach oben" ${i === 0 ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-bc-move="1" data-bc-id="${c.id}" aria-label="Nach unten" ${i === chs.length - 1 ? 'disabled' : ''}>▼</button></span>` : ''}</div>`).join('');
    let content;
    if (q) {
      const hits = S.bookEn.filter(e => [e.title, e.symptoms, e.treatment, e.aftercare].some(v => (v || '').toLowerCase().includes(q)));
      const chHits = chs.filter(c => (c.intro || '').toLowerCase().includes(q) || c.name.toLowerCase().includes(q));
      content = `<div class="bk-head"><div><p class="eyebrow">SUCHE</p><h2>${hits.length} ${hits.length === 1 ? 'Treffer' : 'Treffer'} für „${esc(S.bookQ.trim())}“</h2></div></div>
        ${chHits.filter(c => c.intro).map(c => `<div class="bk-intro"><b>${esc(c.name)}</b>${fmtBook(c.intro, q)}</div>`).join('')}
        ${hits.length ? hits.sort((a, b) => (chs.findIndex(c => c.id === a.chapter_id) - chs.findIndex(c => c.id === b.chapter_id)) || a.sort - b.sort).map(e => bookCard(e, true, q, true)).join('') : (chHits.length ? '' : '<div class="panel"><p class="muted empty-line">Nichts gefunden.</p></div>')}`;
    } else if (S.bookSel) {
      const c = chs.find(x => x.id === S.bookSel), list = bookEntries(c.id);
      content = `<div class="bk-head"><div><p class="eyebrow">KAPITEL ${chs.indexOf(c) + 1} VON ${chs.length}</p><h2>${esc(c.name)}</h2></div><div class="bk-head-actions">${list.length > 1 ? `<button type="button" class="button ghost sm-btn" data-book-all>${S.bookOpenAll ? 'Alle zuklappen' : 'Alle aufklappen'}</button>` : ''}${edit ? `<button type="button" class="icon-button small-icon" data-book-ch-edit="${c.id}" title="Kapitel bearbeiten" aria-label="Kapitel bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-book-ch-del="${c.id}" title="Kapitel löschen" aria-label="Kapitel löschen">🗑</button>` : ''}</div></div>
        ${c.intro ? `<div class="bk-intro">${fmtBook(c.intro)}</div>` : ''}
        ${list.map((e, i) => bookCard(e, S.bookOpenAll || S.bookOpen === e.id || list.length === 1, '', false, i, list.length)).join('') || (c.intro ? '' : `<div class="panel"><p class="muted empty-line">Noch keine Einträge in diesem Kapitel.</p></div>`)}
        <div class="bk-pager">${chs.indexOf(c) > 0 ? `<button type="button" class="button ghost" data-book-ch="${chs[chs.indexOf(c) - 1].id}">← ${esc(chs[chs.indexOf(c) - 1].name)}</button>` : '<span></span>'}${chs.indexOf(c) < chs.length - 1 ? `<button type="button" class="button ghost" data-book-ch="${chs[chs.indexOf(c) + 1].id}">${esc(chs[chs.indexOf(c) + 1].name)} →</button>` : ''}</div>`;
    } else content = '<div class="panel"><p class="muted empty-line">Das Lehrbuch ist noch leer.</p></div>';
    el.innerHTML = `<div class="bk-layout"><aside class="bk-nav panel"><label class="search-box"><span>⌕</span><input id="book-search" placeholder="Im Lehrbuch suchen …" value="${esc(S.bookQ || '')}"></label><p class="eyebrow bk-nav-cap">KAPITEL</p><div class="bk-nav-list">${nav}</div></aside><div class="bk-main" id="book-main">${content}</div></div>`;
  }
  function bookCard(e, open, q, showCh, i, n) {
    const edit = can('book_edit'), ch = S.bookCh.find(c => c.id === e.chapter_id);
    const [t1, ...tRest] = e.title.split('\n');
    const natives = /nativ/i.test([e.symptoms, e.treatment, e.aftercare].join(' '));
    const cols = [['Symptome & Erkennen', '🩺', e.symptoms, 'sym'], ['Vorgehen & Behandlung', '⚕', e.treatment, 'tre'], ['Nachsorge & Nachbehandlung', '↻', e.aftercare, 'aft']].filter(c => c[2]);
    return `<article class="bk-card panel ${open ? 'open' : ''}" data-entry="${e.id}"><div class="bk-card-head" data-book-toggle="${e.id}" role="button" tabindex="0" aria-expanded="${open}">
      <div class="bk-card-title">${showCh && ch ? `<span class="bk-ch-tag">${esc(ch.name)}</span>` : ''}<h3>${q ? fmtBook(t1, q).replace(/^<p>|<\/p>$/g, '') : esc(t1)}</h3>${tRest.length ? `<small>${esc(tRest.join(' '))}</small>` : ''}</div>
      <div class="bk-card-meta">${natives ? '<span class="nat-chip ok" title="Enthält Hinweise für Natives">Natives</span>' : ''}${edit && !showCh ? `<span class="mv" data-stop><button type="button" class="mvb" data-be-move="-1" data-be-id="${e.id}" aria-label="Nach oben" ${i === 0 ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-be-move="1" data-be-id="${e.id}" aria-label="Nach unten" ${i === n - 1 ? 'disabled' : ''}>▼</button></span>` : ''}${edit ? `<button type="button" class="icon-button small-icon" data-book-en-edit="${e.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-book-en-del="${e.id}" title="Löschen" aria-label="Löschen">🗑</button>` : ''}${!showCh ? `<button type="button" class="icon-button small-icon" data-book-hist="${e.id}" title="Versionen & Änderungen" aria-label="Versionen">⏱</button>` : ''}<span class="bk-chev">⌄</span></div></div>
      <div class="bk-card-body"><div class="bk-cols cols-${cols.length}">${cols.map(([l, ic, v, k]) => `<section class="bk-col ${k}"><h4><span>${ic}</span>${l}</h4>${fmtBook(v, q)}</section>`).join('')}</div>${e.updated_at ? `<p class="bk-stamp">Zuletzt geändert ${e.updated_by && profileById(e.updated_by) ? `von <b>${esc(profileById(e.updated_by).display_name)}</b> ` : ''}am ${esc(fmt(new Date(e.updated_at), { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' }))}</p>` : ''}</div></article>`;
  }
  // ───────────── Lehrbuch-Versionen ─────────────
  function versionDiff(a, b) {
    const L = [['title', 'Titel'], ['symptoms', 'Symptome'], ['treatment', 'Behandlung'], ['aftercare', 'Nachsorge'], ['urgency', 'Dringlichkeit']];
    return L.filter(([k]) => String(a?.[k] ?? '') !== String(b?.[k] ?? '')).map(([, l]) => l);
  }
  async function openBookHistory(eid) {
    const e = S.bookEn.find(x => x.id === eid); if (!e) return;
    let vs = []; try { vs = await api.bookVersions(eid) || []; } catch (err) { return toast(errMsg(err)); }
    const nm = id => esc(profileById(id)?.display_name || 'Unbekannt'), dt = t => t ? esc(fmt(new Date(t), { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' })) : '–';
    const cur = { title: e.title, symptoms: e.symptoms, treatment: e.treatment, aftercare: e.aftercare, urgency: e.urgency };
    const edit = can('book_edit');
    const rows = vs.map((v, i) => { const newer = i === 0 ? cur : vs[i - 1].snapshot, ch = versionDiff(v.snapshot, newer), sn = v.snapshot;
      return `<details class="ver-row"><summary><span class="ver-main"><b>Fassung vom ${dt(v.version_at)}</b><small class="muted">${v.version_by ? 'von ' + nm(v.version_by) + ' · ' : ''}ersetzt am ${dt(v.replaced_at)}${v.replaced_by ? ' durch ' + nm(v.replaced_by) : ''}${ch.length ? ' · danach geändert: ' + esc(ch.join(', ')) : ''}</small></span>${edit ? `<button type="button" class="button ghost sm-btn" data-book-restore="${v.id}">↺ Wiederherstellen</button>` : ''}</summary>
        <div class="ver-body">${[['Titel', sn.title], ['Symptome', sn.symptoms], ['Behandlung', sn.treatment], ['Nachsorge', sn.aftercare]].filter(x => x[1]).map(([l, t]) => `<p><small class="muted">${l}</small><br>${esc(t).replace(/\n/g, '<br>')}</p>`).join('')}</div></details>`; }).join('');
    modal({ eyebrow: 'LEHRBUCH · VERSIONEN', title: e.title.split('\n')[0], submit: '', wide: true,
      body: `<p class="muted admin-hint">Aktuelle Fassung${e.updated_by ? ' von <b>' + nm(e.updated_by) + '</b>' : ''}${e.updated_at ? ' vom ' + dt(e.updated_at) : ''}. Darunter die früheren Fassungen (die letzten 30). Beim Wiederherstellen wird die aktuelle Fassung ebenfalls aufbewahrt – das lässt sich also jederzeit wieder umkehren.</p>
        <div class="ver-list">${rows || '<p class="muted empty-line">Noch keine früheren Fassungen – sie entstehen ab jetzt bei jeder Änderung.</p>'}</div>`,
      onSubmit: async () => true });
  }
  function openBookChapterEditor(cid) {
    const c = cid ? S.bookCh.find(x => x.id === cid) : null;
    modal({
      eyebrow: 'LEHRBUCH', title: c ? 'Kapitel bearbeiten' : 'Neues Kapitel', submit: c ? 'Speichern' : 'Anlegen',
      body: `<label class="field">Kapitelname<input name="name" maxlength="80" required value="${esc(c?.name || '')}" placeholder="z. B. Schussverletzungen"></label>
        <label class="field">Einleitung / Hinweis (optional)<textarea name="intro" maxlength="2000" rows="4" placeholder="Wird oben im Kapitel hervorgehoben angezeigt.">${esc(c?.intro || '')}</textarea></label>`,
      onSubmit: async fd => {
        const name = String(fd.get('name') || '').trim(); if (!name) { toast('Bitte einen Namen angeben.'); return false; }
        const id = await guarded(() => api.saveBookChapter({ id: c?.id, name, intro: String(fd.get('intro') || '') }), c ? 'Kapitel gespeichert ✓' : 'Kapitel angelegt ✓');
        if (!id) return false;
        if (!c && typeof id === 'string') S.bookSel = id;
        await reload(); return true;
      }
    });
  }
  function openBookEntryEditor(eid) {
    const e = eid ? S.bookEn.find(x => x.id === eid) : null, chs = bookChapters();
    const cur = e?.chapter_id || S.bookSel || chs[0]?.id;
    modal({
      eyebrow: 'LEHRBUCH', title: e ? 'Eintrag bearbeiten' : 'Neuer Eintrag', submit: e ? 'Speichern' : 'Anlegen',
      body: `<div class="form-grid"><label class="field">Kapitel<select class="select-box" name="chapter_id">${chs.map(c => `<option value="${c.id}" ${c.id === cur ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select></label><label class="field">Titel<input name="title" maxlength="200" required value="${esc((e?.title || '').replace(/\n/g, ' '))}" placeholder="z. B. Streifschuss"></label></div>
        <p class="muted admin-hint">Tipp: Zeilen mit „1.“ werden als Schritte, mit „➔“ als Unterpunkte und mit „•“ oder „-“ als Aufzählung angezeigt. Zeilen mit „:“ am Ende werden Zwischenüberschriften.</p>
        <label class="field">Dringlichkeit <small class="muted">(für die Diagnose-Hilfe)</small><select class="select-box" name="urgency"><option value="">– nicht festgelegt –</option>${Object.entries(URG).map(([k, [ic, l]]) => `<option value="${k}" ${e?.urgency === k ? 'selected' : ''}>${ic} ${l}</option>`).join('')}</select></label>
        <label class="field">🩺 Symptome & Erkennen<textarea name="symptoms" maxlength="3000" rows="5">${esc(e?.symptoms || '')}</textarea></label>
        <label class="field">⚕ Vorgehen & Behandlung<textarea name="treatment" maxlength="6000" rows="9">${esc(e?.treatment || '')}</textarea></label>
        <label class="field">↻ Nachsorge & Nachbehandlung<textarea name="aftercare" maxlength="4000" rows="6">${esc(e?.aftercare || '')}</textarea></label>`,
      onSubmit: async fd => {
        const row = { id: e?.id, urgency: String(fd.get('urgency') || '') || null }; ['chapter_id', 'title', 'symptoms', 'treatment', 'aftercare'].forEach(k => { row[k] = String(fd.get(k) || '').trim(); });
        if (!row.title) { toast('Bitte einen Titel angeben.'); return false; }
        const id = await guarded(() => api.saveBookEntry(row), e ? 'Eintrag gespeichert ✓' : 'Eintrag angelegt ✓');
        if (!id) return false;
        S.bookSel = row.chapter_id; S.bookOpen = typeof id === 'string' ? id : e?.id; S.bookQ = '';
        await reload(); return true;
      }
    });
  }
  function askDeleteBookChapter(cid) {
    const c = S.bookCh.find(x => x.id === cid); if (!c) return; const n = bookEntries(cid).length;
    modal({ eyebrow: 'LEHRBUCH', title: 'Kapitel löschen?', submit: 'Endgültig löschen', danger: true,
      body: `<p class="muted">Soll das Kapitel <b>${esc(c.name)}</b>${n ? ` mit <b>${n} ${n === 1 ? 'Eintrag' : 'Einträgen'}</b>` : ''} gelöscht werden? Das kann nicht rückgängig gemacht werden.</p>`,
      onSubmit: async () => { const ok = await guarded(() => api.deleteBookChapter(cid), 'Kapitel gelöscht.'); if (ok) { S.bookSel = null; await reload(); } return ok; } });
  }

  // ───────────── Zuständigkeiten (Übersicht) ─────────────
  const respSorted = () => S.resp.slice().sort((a, b) => a.sort - b.sort);
  function renderRespBoard() {
    const el = $('#resp-board'); if (!el) return;
    const show = S.respReady && can('resp_view');
    el.classList.toggle('hidden', !show); if (!show) return;
    const edit = can('resp_edit'), all = respSorted();
    const groups = [...new Set(all.map(r => r.grp))];
    const person = line => { const [n, ...role] = line.split(/\s+[–-]\s+/); const p = S.profiles.find(x => x.status === 'active' && x.display_name.toLowerCase().replace(/^dr\.\s*/, '') === n.trim().toLowerCase().replace(/^dr\.\s*/, '')); return `<div class="resp-person">${p ? avatar(p) : `<div class="avatar avatar-sm resp-av">${esc(initials(n))}</div>`}<span>${p ? `<button type="button" class="link-name" data-member="${p.id}">${esc(n.trim())}</button>` : `<b>${esc(n.trim())}</b>`}${role.length || p?.tg ? `<small>${esc(role.join(' – '))}${p?.tg ? (role.length ? ' · ' : '') + 'TG ' + esc(p.tg) : ''}</small>` : ''}</span></div>`; };
    el.innerHTML = `<div class="panel-head"><div><p class="eyebrow">WER IST WOFÜR ZUSTÄNDIG?</p><h3>Zuständigkeiten</h3></div>${edit ? '<button type="button" class="button ghost sm-btn" data-resp-new>＋ Eintrag</button>' : ''}</div>
      ${groups.length ? `<div class="resp-groups">${groups.map(g => { const list = all.filter(r => r.grp === g); return `<div class="resp-group"><p class="resp-group-title">${esc(g)}</p><div class="resp-cards">${list.map((r, i) => `<div class="resp-card"><div class="resp-card-head"><b>${esc(r.title)}</b>${edit ? `<span class="resp-actions"><button type="button" class="mvb" data-rs-move="-1" data-rs-id="${r.id}" aria-label="Nach oben" ${i === 0 ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-rs-move="1" data-rs-id="${r.id}" aria-label="Nach unten" ${i === list.length - 1 ? 'disabled' : ''}>▼</button><button type="button" class="mvb" data-resp-edit="${r.id}" aria-label="Bearbeiten" title="Bearbeiten">✎</button><button type="button" class="mvb danger" data-resp-del="${r.id}" aria-label="Löschen" title="Löschen">🗑</button></span>` : ''}</div>${(r.people || '').split('\n').filter(x => x.trim()).map(person).join('') || '<p class="muted">Noch niemand eingetragen.</p>'}</div>`).join('')}</div></div>`; }).join('')}</div>` : '<p class="muted empty-line">Noch keine Zuständigkeiten eingetragen.</p>'}`;
  }
  function openRespEditor(rid) {
    const r = rid ? S.resp.find(x => x.id === rid) : null, groups = [...new Set(respSorted().map(x => x.grp))];
    modal({
      eyebrow: 'ZUSTÄNDIGKEITEN', title: r ? 'Eintrag bearbeiten' : 'Neuer Eintrag', submit: r ? 'Speichern' : 'Anlegen',
      body: `<div class="form-grid"><label class="field">Bereich<input name="grp" maxlength="60" required list="resp-grp-list" value="${esc(r?.grp || groups[0] || '')}" placeholder="z. B. Fachbereiche"><datalist id="resp-grp-list">${groups.map(g => `<option value="${esc(g)}">`).join('')}</datalist></label><label class="field">Bezeichnung<input name="title" maxlength="80" required value="${esc(r?.title || '')}" placeholder="z. B. Pharmazie oder Saint Denis"></label></div>
        <label class="field">Zuständige Personen (eine pro Zeile)<textarea name="people" maxlength="600" rows="5" placeholder="Rosie Bolt – Direktion&#10;Jax Carter">${esc(r?.people || '')}</textarea></label>
        <p class="muted admin-hint">Optional mit „ – Funktion“ hinter dem Namen. Stimmt der Name mit einem Mitglied überein, wird sein Profil verlinkt.</p>`,
      onSubmit: async fd => {
        const row = { id: r?.id }; ['grp', 'title', 'people'].forEach(k => { row[k] = String(fd.get(k) || '').trim(); });
        if (!row.grp || !row.title) { toast('Bitte Bereich und Bezeichnung angeben.'); return false; }
        const ok = await guarded(() => api.saveResp(row), 'Gespeichert ✓'); if (ok) await reload(); return !!ok;
      }
    });
  }

  // ───────────── Medikamente ─────────────
  const medsSorted = () => S.meds.slice().sort((a, b) => (a.sort - b.sort) || a.name.localeCompare(b.name, 'de'));
  const NATIVES = { yes: ['✔', 'Geeignet', 'ok'], no: ['✖', 'Nicht geeignet', 'bad'], unknown: ['?', 'Unbekannt – nicht anwenden', 'unk'] };
  const nativesChip = v => NATIVES[v] ? `<span class="nat-chip ${NATIVES[v][2]}" title="Für Natives: ${NATIVES[v][1]}">${NATIVES[v][0]} ${NATIVES[v][1]}</span>` : '<span class="muted">–</span>';
  const medCats = () => [...new Set(medsSorted().map(m => m.category || 'Ohne Kategorie'))];
  const medText = v => v ? esc(v).replace(/\n/g, '<br>') : '<span class="muted">–</span>';
  function renderMeds() {
    const el = $('#meds-body'); if (!el) return;
    $('#med-new-btn')?.classList.toggle('hidden', !can('meds_edit'));
    const cats = medCats(), fc = S.medCat || '', fn = S.medNat || '';
    el.innerHTML = `<div class="toolbar members-toolbar wrap-tools"><label class="search-box wide-search"><span>⌕</span><input id="med-search" placeholder="Medikament, Wirkstoff, Anwendung oder Wirkung suchen …" value="${esc(S.medQ || '')}"></label>
        <select class="select-box" id="med-cat" aria-label="Kategorie"><option value="">Alle Kategorien</option>${cats.map(c => `<option ${c === fc ? 'selected' : ''}>${esc(c)}</option>`).join('')}</select>
        <select class="select-box" id="med-nat" aria-label="Für Natives"><option value="">Natives: alle</option>${Object.entries(NATIVES).map(([k, v]) => `<option value="${k}" ${k === fn ? 'selected' : ''}>${v[0]} ${v[1]}</option>`).join('')}</select>
        <span class="pill muted-pill" id="med-count"></span></div>
      <div class="med-legend"><b>Für Natives:</b> ${Object.keys(NATIVES).map(nativesChip).join(' ')}<span class="muted">· Tippe auf ein Medikament für alle Details inkl. Herstellung.</span></div>
      <div id="meds-groups"></div>`;
    renderMedRows();
  }
  function renderMedRows() {
    const box = $('#meds-groups'); if (!box) return;
    const edit = can('meds_edit'), all = medsSorted(), q = (S.medQ || '').trim().toLowerCase(), fc = S.medCat || '', fn = S.medNat || '';
    const keys = ['name', 'ingredient', 'usage', 'effect', 'recommendation', 'notes', 'category', 'recipe'];
    const rows = all.filter(m => (!q || keys.some(k => (m[k] || '').toLowerCase().includes(q))) && (!fc || (m.category || 'Ohne Kategorie') === fc) && (!fn || m.natives === fn));
    $('#med-count').textContent = `${rows.length} von ${all.length}`;
    const filtered = !!(q || fc || fn);
    const groups = medCats().map(c => [c, rows.filter(m => (m.category || 'Ohne Kategorie') === c)]).filter(g => g[1].length);
    box.innerHTML = groups.map(([cat, list]) => {
      const full = all.filter(m => (m.category || 'Ohne Kategorie') === cat);
      return `<div class="panel table-panel med-group"><div class="med-group-head"><h3>${esc(cat)}</h3><span class="pill muted-pill">${list.length}</span></div>
      <div class="table-wrap"><table class="data-table meds-table"><thead><tr>${edit ? '<th class="mv-col c-mv"></th>' : ''}<th class="c-name">Medikament</th><th class="c-usage">Anwendungsbereich</th><th class="c-eff">Wirkung</th><th class="c-rec">Anwendungsempfehlung</th><th class="c-nat">Natives</th><th class="c-notes">Wichtige Hinweise</th><th class="c-price">Preis</th>${edit ? '<th class="right c-act">Aktionen</th>' : ''}</tr></thead>
      <tbody>${list.map(m => { const i = full.indexOf(m); return `<tr class="med-row" data-med-view="${m.id}">${edit ? `<td class="mv-col" data-l=""><span class="mv"><button type="button" class="mvb" data-md-move="-1" data-md-id="${m.id}" aria-label="Nach oben" ${i === 0 || filtered ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-md-move="1" data-md-id="${m.id}" aria-label="Nach unten" ${i === full.length - 1 || filtered ? 'disabled' : ''}>▼</button></span></td>` : ''}
        <td data-l="Medikament" class="med-name"><b>${esc(m.name)}</b>${m.ingredient ? `<small>${esc(m.ingredient)}</small>` : ''}</td>
        <td data-l="Anwendungsbereich">${medText(m.usage)}</td><td data-l="Wirkung">${medText(m.effect)}</td><td data-l="Anwendungsempfehlung">${medText(m.recommendation)}</td>
        <td data-l="Natives">${nativesChip(m.natives)}</td><td data-l="Wichtige Hinweise">${medText(m.notes)}</td><td data-l="Preis" class="nowrap">${m.price ? esc(m.price) : '<span class="muted">–</span>'}</td>
        ${edit ? `<td class="right" data-l=""><div class="row-actions"><button type="button" class="icon-button small-icon" data-med-edit="${m.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-med-del="${m.id}" title="Löschen" aria-label="Löschen">🗑</button></div></td>` : ''}</tr>`; }).join('')}</tbody></table></div></div>`;
    }).join('') || `<div class="panel"><p class="muted empty-line">${all.length ? 'Kein Medikament gefunden.' : 'Noch keine Medikamente eingetragen.'}</p></div>`;
  }
  function openMedView(mid) {
    const m = S.meds.find(x => x.id === mid); if (!m) return;
    const row = (l, v) => `<div class="med-detail-row"><span>${l}</span><div>${v}</div></div>`;
    modal({
      eyebrow: (m.category || 'MEDIKAMENT').toUpperCase(), title: m.name, submit: can('meds_edit') ? 'Bearbeiten' : null,
      body: `<div class="med-detail">${row('Wirkstoff / Inhalt', medText(m.ingredient))}${row('Anwendungsbereich', medText(m.usage))}${row('Wirkung', medText(m.effect))}${row('Anwendungsempfehlung', medText(m.recommendation))}${row('Für Natives', nativesChip(m.natives))}${row('Wichtige Hinweise', medText(m.notes))}${row('Verkaufspreis', m.price ? esc(m.price) : '<span class="muted">–</span>')}${row('Herstellung (Pharmazie)', medText(m.recipe))}</div>`,
      onSubmit: async () => { setTimeout(() => openMedEditor(m.id), 30); return true; }
    });
  }
  function openMedEditor(mid) {
    const m = mid ? S.meds.find(x => x.id === mid) : null;
    const v = k => esc(m?.[k] || '');
    modal({
      eyebrow: 'MEDIKAMENTE', title: m ? 'Medikament bearbeiten' : 'Neues Medikament', submit: m ? 'Speichern' : 'Hinzufügen',
      body: `<div class="form-grid"><label class="field">Medikament<input name="name" maxlength="80" required value="${v('name')}" placeholder="z. B. Riechsalz"></label><label class="field">Kategorie<input name="category" maxlength="60" list="med-cat-list" value="${v('category') || esc(S.medCat || '')}" placeholder="z. B. Erste Hilfe"><datalist id="med-cat-list">${medCats().map(c => `<option value="${esc(c)}">`).join('')}</datalist></label></div>
        <label class="field">Wirkstoff / Inhalt<input name="ingredient" maxlength="200" value="${v('ingredient')}" placeholder="Optional"></label>
        <div class="form-grid"><label class="field">Anwendungsbereich<textarea name="usage" maxlength="300" rows="2">${v('usage')}</textarea></label><label class="field">Wirkung<textarea name="effect" maxlength="200" rows="2">${v('effect')}</textarea></label></div>
        <label class="field">Anwendungsempfehlung<textarea name="recommendation" maxlength="400" rows="2">${v('recommendation')}</textarea></label>
        <div class="form-grid"><label class="field">Für Natives geeignet?<select class="select-box" name="natives"><option value="">– keine Angabe</option>${Object.entries(NATIVES).map(([k, n]) => `<option value="${k}" ${m?.natives === k ? 'selected' : ''}>${n[0]} ${n[1]}</option>`).join('')}</select></label><label class="field">Verkaufspreis<input name="price" maxlength="30" value="${v('price')}" placeholder="z. B. $5,00"></label></div>
        <label class="field">Wichtige Hinweise<textarea name="notes" maxlength="600" rows="2">${v('notes')}</textarea></label>
        <label class="field">Herstellung (Pharmazie)<textarea name="recipe" maxlength="300" rows="2" placeholder="z. B. 1× Kamille, 1× Sauberes Trinkwasser">${v('recipe')}</textarea></label>`,
      onSubmit: async fd => {
        const row = { id: m?.id };
        ['name', 'category', 'ingredient', 'usage', 'effect', 'recommendation', 'natives', 'price', 'notes', 'recipe'].forEach(k => { row[k] = String(fd.get(k) || '').trim(); });
        if (!row.name) { toast('Bitte einen Namen angeben.'); return false; }
        const ok = await guarded(() => api.saveMed(row), m ? 'Gespeichert ✓' : `„${row.name}“ hinzugefügt ✓`);
        if (ok) await reload();
        return ok;
      }
    });
  }

  // ───────────── Dienst ─────────────
  const myDuty = () => S.onDuty.find(x => x.user_id === S.me?.id);
  function durTxt(ms) { const m = Math.max(0, Math.round(ms / 60000)), h = Math.floor(m / 60); return h ? `${h} Std. ${pad(m % 60)} Min.` : `${m} Min.`; }
  function renderDutyButton() {
    const b = $('#duty-btn'); if (!b) return;
    const d = myDuty();
    b.classList.toggle('hidden', !d && !can('duty_clock'));
    b.classList.toggle('on', !!d); b.classList.toggle('off', !d);
    b.innerHTML = d
      ? `<span class="duty-dot"></span><span class="duty-copy"><b>Im Dienst</b><small>${esc(d.city_name)} · seit ${fmt(d.started_at, { hour: '2-digit', minute: '2-digit' })} Uhr</small></span><span class="duty-act">Beenden</span>`
      : `<span class="duty-dot"></span><span class="duty-copy"><b>Außer Dienst</b><small>Stadt wählen</small></span><span class="duty-act">Anmelden</span>`;
    b.title = d ? 'Vom Dienst abmelden' : 'Im Dienst anmelden';
    renderBottomBar();
  }
  const dutyAuto = () => S.settings?.duty_auto_off !== false;
  const dutyMin = () => S.settings?.duty_timeout_min || 10;
  async function dutyPing() {
    try {
      const on = await api.dutyPing();
      if (!on && myDuty()) { toast(`⏱ Du wurdest automatisch aus dem Dienst abgemeldet (${dutyMin()} Minuten ohne geöffnete Seite).`, 6000); S.dutyLog = null; await reload(); }
    } catch (e) { console.warn(e); }
  }
  async function toggleDuty() {
    const d = myDuty();
    if (d) {
      if (await guarded(() => api.dutyEnd(), `Außer Dienst – ${durTxt(Date.now() - new Date(d.started_at))} im Dienst.`)) { S.dutyLog = null; await reload(); }
      return;
    }
    if (!S.cities.length) {
      modal({ eyebrow: 'DIENST', title: 'Im Dienst anmelden', submit: null, body: `<p class="muted">Es sind noch keine Städte angelegt.${can('manage_cities') ? ' Lege sie unter Verwaltung → Einstellungen → Städte & Abmeldung an.' : ' Die Leitung muss sie erst in der Verwaltung anlegen.'}</p>` });
      return;
    }
    const last = (S.lastCity && S.cities.some(c => c.id === S.lastCity)) ? S.lastCity : S.cities[0].id;
    modal({
      eyebrow: 'DIENST', title: 'In welcher Stadt bist du im Dienst?', submit: 'Dienst beginnen',
      body: `${dutyAuto() ? `<p class="muted admin-hint">Wenn du die Seite schließt, wirst du nach ${dutyMin()} Minuten automatisch abgemeldet.</p>` : ''}<div class="city-pick">${S.cities.map(c => { const n = S.onDuty.filter(x => x.city_id === c.id).length; return `<label class="city-opt"><input type="radio" name="city" value="${c.id}" ${c.id === last ? 'checked' : ''}><span><b>${esc(c.name)}</b><small>${n ? n + ' im Dienst' : 'niemand im Dienst'}</small></span></label>`; }).join('')}</div>`,
      onSubmit: async fd => {
        const cid = String(fd.get('city') || ''); if (!cid) { toast('Bitte eine Stadt auswählen.'); return false; }
        S.lastCity = cid;
        const c = S.cities.find(x => x.id === cid);
        const ok = await guarded(() => api.dutyStart(cid), `Im Dienst in ${c?.name} ✓`);
        if (ok) { S.dutyLog = null; await reload(); }
        return ok;
      }
    });
  }
  function openCityEditor(cid) {
    const c = cid ? S.cities.find(x => x.id === cid) : null;
    modal({
      eyebrow: 'DIENST', title: c ? 'Stadt bearbeiten' : 'Neue Stadt', submit: c ? 'Speichern' : 'Anlegen',
      body: `<label class="field">Name<input name="name" maxlength="40" required value="${esc(c?.name || '')}" placeholder="Zum Beispiel: Saint Denis"></label>`,
      onSubmit: async fd => {
        const name = String(fd.get('name') || '').trim(); if (!name) { toast('Bitte einen Namen angeben.'); return false; }
        const ok = await guarded(() => api.saveCity({ id: c?.id, name }), c ? 'Stadt gespeichert ✓' : `Stadt „${name}“ angelegt ✓`);
        if (ok) await reload();
        return ok;
      }
    });
  }
  function renderAdminDuty(body) {
    const list = S.cities, last = list.length - 1;
    const cityPanel = can('manage_cities') ? `<div class="panel admin-panel table-panel"><div class="panel-head"><div><p class="eyebrow">DIENST</p><h3>Städte <span class="tip" tabindex="0" title="Diese Städte stehen beim Anmelden im Dienst zur Auswahl – in der Reihenfolge, die du hier mit ▲ ▼ festlegst.">?</span></h3></div><button type="button" class="button primary" data-city-new>＋ Neue Stadt</button></div>
      <div class="table-wrap"><table class="data-table" id="city-table"><thead><tr><th class="mv-col">Reihenfolge</th><th>Stadt</th><th>Jetzt im Dienst</th><th>Mindestbesetzung <span class="tip" tabindex="0" title="Wie viele Ärzte mindestens im Dienst sein sollen. 0 = keine Vorgabe. Auf der Übersicht wird angezeigt, wenn eine Praxis unterbesetzt ist.">?</span></th><th class="right">Aktionen</th></tr></thead><tbody>${list.map((c, i) => `<tr><td class="mv-col"><span class="mv"><button type="button" class="mvb" data-ct-move="-1" data-ct-id="${c.id}" aria-label="Nach oben" ${i === 0 ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-ct-move="1" data-ct-id="${c.id}" aria-label="Nach unten" ${i === last ? 'disabled' : ''}>▼</button></span></td><td><b>${esc(c.name)}</b></td><td>${S.onDuty.filter(x => x.city_id === c.id).length}</td><td><input class="qty-input min-input" type="number" min="0" max="20" step="1" data-city-min="${c.id}" value="${c.min_staff || 0}" aria-label="Mindestbesetzung ${esc(c.name)}"></td><td class="right"><div class="row-actions"><button type="button" class="icon-button small-icon" data-city-edit="${c.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-city-del="${c.id}" title="Löschen" aria-label="Löschen">🗑</button></div></td></tr>`).join('') || '<tr><td colspan="5" class="empty-cell">Noch keine Städte – lege z. B. „Saint Denis“ oder „Valentine“ an.</td></tr>'}</tbody></table></div></div>` : '';
    const autoPanel = can('duty_settings') ? `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">EINSTELLUNG</p><h3>Automatische Abmeldung <span class="tip" tabindex="0" title="Offene Seiten melden sich jede Minute beim Server. Kommt in der eingestellten Zeit kein Lebenszeichen (Seite geschlossen, Browser beendet, PC aus), wird man automatisch außer Dienst gesetzt. Als Dienstende gilt das letzte Lebenszeichen. Achtung: Am Handy pausiert der Browser im Hintergrund.">?</span></h3></div></div>
      <div class="auto-row"><label class="switch" title="Ein/Aus"><input type="checkbox" id="duty-auto" ${dutyAuto() ? 'checked' : ''}><span></span></label><span>${dutyAuto() ? 'Eingeschaltet – abmelden nach' : 'Ausgeschaltet'}</span><select class="select-box" id="duty-min" aria-label="Wartezeit" ${dutyAuto() ? '' : 'disabled'}>${[5, 10, 15, 20].map(m => `<option value="${m}" ${m === dutyMin() ? 'selected' : ''}>${m} Minuten</option>`).join('')}</select><span class="muted">ohne geöffnete Seite</span></div></div>` : '';
    body.innerHTML = cityPanel + autoPanel;
  }
  // Reiter „Dienstprotokoll“: wer ist jetzt im Dienst, dazu das Protokoll (Filter, Archiv, PDF)
  function renderAdminDutyLog(body) {
    const now = S.onDuty.slice().sort((a, b) => new Date(a.started_at) - new Date(b.started_at));
    const nowPanel = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">LIVE</p><h3>Jetzt im Dienst</h3></div><span class="pill muted-pill">${now.length}</span></div>${now.length ? `<div class="duty-now">${now.map(x => { const p = profileById(x.user_id); return `<div class="arow">${avatar(p)}<div class="admin-who"><b><button type="button" class="link-name" data-member="${x.user_id}">${esc(nameOf(x.user_id))}</button></b><small>${esc(x.city_name)} · seit ${fmt(x.started_at, { hour: '2-digit', minute: '2-digit' })} Uhr (${durTxt(Date.now() - new Date(x.started_at))})</small></div><span class="duty-chip on">Im Dienst</span></div>`; }).join('')}</div>` : '<p class="muted empty-line">Gerade ist niemand im Dienst.</p>'}</div>`;
    const logPanel = can('duty_log') ? `<div class="panel admin-panel" id="duty-log-panel"><p class="muted empty-line">Dienstprotokoll wird geladen …</p></div>` : '';
    body.innerHTML = nowPanel + logPanel;
    if (can('duty_log')) { if (S.dutyLog) renderDutyLog(); else loadDutyLog(); }
  }
  async function loadDutyLog() {
    try { S.dutyLog = await api.loadDutyLog(); renderDutyLog(); }
    catch (e) { const el = $('#duty-log-panel'); if (el) el.innerHTML = `<p class="muted">Dienstprotokoll konnte nicht geladen werden: ${esc(errMsg(e))}</p>`; }
  }
  // Hauptprotokoll zeigt Dienste bis 10 Tage; ältere liegen im Archiv (Zeitraum „Archiv“)
  const DUTY_RANGES = [['1', 'Letzte 24 Stunden'], ['10', 'Letzte 10 Tage'], ['all', 'Alles (ohne Archiv)'], ['archive', 'Archiv (älter als 10 Tage)']];
  // Aktueller Filter des Dienstprotokolls (gilt auch für PDF und Löschen)
  function dutyFilter() {
    const user = S['duty-user'] || '', city = S['duty-city'] || '', range = S['duty-range'] || '10';
    const archived = range === 'archive';
    const from = (range === 'all' || archived) ? null : new Date(Date.now() - Number(range) * 864e5).toISOString();
    const base = (S.dutyLog || []).filter(x => archived ? !!x.archived_at : !x.archived_at);
    const rows = base.filter(x => (!user || x.user_id === user) && (!city || x.city_name === city) && (!from || new Date(x.started_at) >= new Date(from)));
    const label = [DUTY_RANGES.find(r => r[0] === range)?.[1] || 'Alles', user ? nameOf(user) : 'alle Mitglieder', city || 'alle Städte'].join(' · ');
    return { user, city, range, from, rows, label };
  }
  const dutyMs = x => (x.ended_at ? new Date(x.ended_at) : new Date()) - new Date(x.started_at);
  const dtShort = d => `${fmt(d, { day: '2-digit', month: '2-digit', year: '2-digit' })}, ${fmt(d, { hour: '2-digit', minute: '2-digit' })}`;
  function renderDutyLog() {
    const el = $('#duty-log-panel'); if (!el || !S.dutyLog) return;
    const f = dutyFilter(), rows = f.rows, edit = can('duty_edit');
    const total = rows.reduce((a, x) => a + dutyMs(x), 0);
    const users = [...new Set(S.dutyLog.map(x => x.user_id))].map(id => [id, nameOf(id)]).sort((a, b) => a[1].localeCompare(b[1], 'de'));
    const cityNames = [...new Set([...S.cities.map(c => c.name), ...S.dutyLog.map(x => x.city_name)])];
    el.innerHTML = `<div class="panel-head"><div><p class="eyebrow">PROTOKOLL</p><h3>Dienstprotokoll</h3></div><span class="pill muted-pill">${rows.length} · ${durTxt(total)}</span></div>
      <div class="toolbar admin-toolbar wrap-tools"><select class="select-box" id="duty-user" aria-label="Mitglied"><option value="">Alle Mitglieder</option>${users.map(([id, n]) => `<option value="${id}" ${id === f.user ? 'selected' : ''}>${esc(n)}</option>`).join('')}</select><select class="select-box" id="duty-city" aria-label="Stadt"><option value="">Alle Städte</option>${cityNames.map(n => `<option ${n === f.city ? 'selected' : ''}>${esc(n)}</option>`).join('')}</select><select class="select-box" id="duty-range" aria-label="Zeitraum">${DUTY_RANGES.map(([v, l]) => `<option value="${v}" ${v === f.range ? 'selected' : ''}>${l}</option>`).join('')}</select>
        <span class="tool-gap"></span>${f.range === 'archive' && can('duty_log') ? `<button type="button" class="button secondary sm-btn" data-duty-unarchive ${rows.length ? '' : 'disabled'}>↩ Zurück ins Protokoll</button>` : ''}<button type="button" class="button secondary sm-btn" data-duty-pdf ${rows.length ? '' : 'disabled'}>⤓ PDF herunterladen</button>${can('duty_delete_log') ? `<button type="button" class="button ghost danger sm-btn" data-duty-clear ${rows.some(x => x.ended_at) ? '' : 'disabled'}>Protokoll löschen</button>` : ''}</div>
      <p class="muted admin-hint">PDF und Löschen gelten für den eingestellten Filter: <b>${esc(f.label)}</b>.${f.range === 'archive' ? ' Archiv: abgeschlossene Dienste, die älter als 10 Tage sind.' : ' Dienste, die älter als 10 Tage sind, wandern automatisch ins Archiv.'}</p>
      <div class="table-wrap"><table class="data-table duty-table"><thead><tr><th>Mitglied</th><th>Stadt</th><th>Im Dienst</th><th>Außer Dienst</th><th>Dauer</th>${edit ? '<th class="right">Aktionen</th>' : ''}</tr></thead><tbody>${rows.map(x => `<tr><td data-l="Mitglied"><button type="button" class="link-name" data-member="${x.user_id}">${esc(nameOf(x.user_id))}</button></td><td data-l="Stadt">${esc(x.city_name)}</td><td data-l="Im Dienst">${dtShort(x.started_at)}</td><td data-l="Außer Dienst">${x.ended_at ? dtShort(x.ended_at) + (x.auto_ended ? ' <span class="duty-chip auto" title="Automatisch abgemeldet – Seite war geschlossen">automatisch</span>' : '') : '<span class="duty-chip on">läuft</span>'}</td><td data-l="Dauer">${durTxt(dutyMs(x))}</td>${edit ? `<td class="right" data-l=""><div class="row-actions"><button type="button" class="icon-button small-icon" data-duty-edit="${x.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-duty-del="${x.id}" title="Löschen" aria-label="Löschen">🗑</button></div></td>` : ''}</tr>`).join('') || `<tr><td colspan="${edit ? 6 : 5}" class="empty-cell">Keine Einträge in diesem Zeitraum.</td></tr>`}</tbody></table></div>`;
  }
  // datetime-local <-> ISO (Ortszeit)
  const fromLocalInput = v => v ? new Date(v).toISOString() : null;
  function openDutyEditor(did) {
    const x = (S.dutyLog || []).find(d => d.id === did); if (!x) return;
    const known = S.cities.some(c => c.id === x.city_id);
    modal({
      eyebrow: 'DIENSTZEIT BEARBEITEN', title: nameOf(x.user_id), submit: 'Speichern',
      body: `<label class="field">Stadt<select class="select-box" name="city">${known ? '' : `<option value="" selected>${esc(x.city_name)} (gelöscht)</option>`}${S.cities.map(c => `<option value="${c.id}" ${c.id === x.city_id ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select></label>
        <label class="field">Im Dienst (Beginn)<input type="datetime-local" name="start" required value="${toLocalInput(x.started_at)}" max="${toLocalInput(new Date())}"></label>
        <label class="field">Außer Dienst (Ende)<input type="datetime-local" name="end" ${x.ended_at ? 'required' : ''} value="${x.ended_at ? toLocalInput(x.ended_at) : ''}" max="${toLocalInput(new Date())}"></label>
        ${x.ended_at ? '' : '<p class="muted admin-hint">Dieser Dienst läuft noch. Lass das Ende leer, damit er weiterläuft – oder trage ein Ende ein, um ihn zu beenden.</p>'}`,
      onSubmit: async fd => {
        const start = fromLocalInput(fd.get('start')), end = fromLocalInput(fd.get('end'));
        if (!start) { toast('Bitte einen Beginn angeben.'); return false; }
        if (x.ended_at && !end) { toast('Bitte ein Ende angeben.'); return false; }
        if (end && new Date(end) < new Date(start)) { toast('Das Ende liegt vor dem Beginn.'); return false; }
        const ok = await guarded(() => api.dutyUpdate(x.id, String(fd.get('city') || '') || null, start, end), 'Dienstzeit gespeichert ✓');
        if (ok) { S.dutyLog = null; await reload(); }
        return ok;
      }
    });
  }
  async function askDutyUnarchive() {
    const f = dutyFilter(), ids = f.rows.map(x => x.id);
    if (!ids.length) { toast('Im Archiv gibt es in diesem Filter nichts zurückzuholen.'); return; }
    const ok = await guarded(() => api.dutyUnarchiveIds(ids), `${ids.length} Einträge zurück im Dienstprotokoll ✓`);
    if (ok) { S.dutyLog = null; await reload(); }
  }
  function askDutyClear(afterPdf) {
    const f = dutyFilter(), n = f.rows.filter(x => x.ended_at).length, open = f.rows.length - n;
    if (!n) { if (!afterPdf) toast('Im eingestellten Zeitraum gibt es nichts zu löschen.'); return; }
    modal({
      eyebrow: afterPdf ? 'PDF HERUNTERGELADEN' : 'BITTE BESTÄTIGEN', title: 'Dienstprotokoll löschen?', submit: `Ja, ${n} ${n === 1 ? 'Eintrag' : 'Einträge'} löschen`, danger: true,
      body: `<p class="muted">${afterPdf ? 'Das PDF wurde heruntergeladen. ' : ''}Sollen die <b>${n} abgeschlossenen ${n === 1 ? 'Eintrag' : 'Einträge'}</b> im Filter <b>${esc(f.label)}</b> jetzt endgültig gelöscht werden?${open ? ` Laufende Dienste (${open}) bleiben erhalten.` : ''}</p><p class="muted admin-hint">Das kann nicht rückgängig gemacht werden.</p>`,
      onSubmit: async () => {
        const res = await guarded(() => api.dutyClearIds(f.rows.filter(x => x.ended_at).map(x => x.id)));
        if (res === false) return false;
        toast(`Dienstprotokoll gelöscht (${typeof res === 'number' ? res : n} Einträge).`);
        S.dutyLog = null; await reload();
        return true;
      }
    });
    $('#modal-cancel').textContent = afterPdf ? 'Nein, behalten' : 'Abbrechen';
  }
  // ───────────── PDF-Export ─────────────
  function loadScript(src) { return new Promise((ok, fail) => { const t = document.createElement('script'); t.src = src; t.onload = ok; t.onerror = () => fail(new Error('PDF-Bibliothek konnte nicht geladen werden.')); document.head.appendChild(t); }); }
  async function pdfLib() {
    if (!window.jspdf?.jsPDF) await loadScript('https://cdn.jsdelivr.net/npm/jspdf@4.2.1/dist/jspdf.umd.min.js');
    if (!window.jspdf?.jsPDF?.API?.autoTable) await loadScript('https://cdn.jsdelivr.net/npm/jspdf-autotable@5.0.9/dist/jspdf.plugin.autotable.min.js');
    return window.jspdf.jsPDF;
  }
  async function exportDutyPdf(btn) {
    const f = dutyFilter(); if (!f.rows.length) return;
    if (btn) { btn.disabled = true; btn.textContent = 'PDF wird erstellt …'; }
    try {
      const JsPDF = await pdfLib();
      const doc = new JsPDF({ unit: 'mm', format: 'a4' });
      const W = doc.internal.pageSize.getWidth(), now = new Date();
      const green = [38, 92, 72], gold = [150, 115, 40], ink = [30, 40, 36];
      const sum = list => list.reduce((a, x) => a + dutyMs(x), 0);
      const table = opts => (doc.autoTable ? doc.autoTable(opts) : window.jspdf.autoTable(doc, opts));
      const byCity = {}; f.rows.forEach(x => { (byCity[x.city_name] = byCity[x.city_name] || []).push(x); });
      const cities = Object.entries(byCity).map(([n, l]) => [n, l.length, sum(l)]).sort((a, b) => b[2] - a[2]);
      const byUser = {}; f.rows.forEach(x => { (byUser[x.user_id] = byUser[x.user_id] || []).push(x); });
      const people = Object.entries(byUser).map(([id, l]) => ({ id, name: nameOf(id), list: l, total: sum(l) }));
      const total = sum(f.rows);
      doc.setFillColor(...green); doc.rect(0, 0, W, 30, 'F');
      doc.setTextColor(255, 255, 255); doc.setFont('helvetica', 'bold'); doc.setFontSize(18); doc.text('Ärzte Red River – Dienstprotokoll', 14, 14);
      doc.setFont('helvetica', 'normal'); doc.setFontSize(9.5);
      doc.text(`Filter: ${f.label}`, 14, 21);
      doc.text(`Erstellt am ${fmt(now, { day: '2-digit', month: '2-digit', year: 'numeric' })} um ${fmt(now, { hour: '2-digit', minute: '2-digit' })} Uhr von ${S.me.display_name}`, 14, 26);
      doc.setTextColor(...ink); doc.setFontSize(10);
      doc.text(`${f.rows.length} Dienste · ${people.length} Mitarbeiter · Gesamtdienstzeit ${durTxt(total)}`, 14, 38);
      const base = { theme: 'striped', headStyles: { fillColor: green, textColor: 255, fontStyle: 'bold' }, styles: { fontSize: 9, cellPadding: 2, textColor: ink }, alternateRowStyles: { fillColor: [241, 246, 243] }, margin: { left: 14, right: 14 } };
      const h2 = (t, y) => { doc.setFont('helvetica', 'bold'); doc.setFontSize(13); doc.setTextColor(...green); doc.text(t, 14, y); doc.setFont('helvetica', 'normal'); doc.setTextColor(...ink); };
      const sumCols = { 0: { cellWidth: 10 }, 2: { halign: 'right', cellWidth: 22 }, 3: { halign: 'right', cellWidth: 40 } };
      h2('Städte nach Dienstzeit', 48);
      table({ ...base, startY: 51, head: [['#', 'Stadt', 'Dienste', 'Gesamtdienstzeit']], body: cities.map((c, i) => [i + 1, c[0], c[1], durTxt(c[2])]), columnStyles: sumCols });
      let y = doc.lastAutoTable.finalY + 12;
      if (y > 250) { doc.addPage(); y = 18; }
      h2('Mitarbeiter nach Gesamtdienstzeit', y);
      table({ ...base, startY: y + 3, head: [['#', 'Mitarbeiter', 'Dienste', 'Gesamtdienstzeit']], body: people.slice().sort((a, b) => b.total - a.total).map((p, i) => [i + 1, p.name, p.list.length, durTxt(p.total)]), columnStyles: sumCols });
      doc.addPage(); y = 18; h2('Ein- und Ausstempelzeiten je Mitarbeiter', y); y += 4;
      const dtl = d => `${fmt(d, { day: '2-digit', month: '2-digit', year: 'numeric' })}, ${fmt(d, { hour: '2-digit', minute: '2-digit' })} Uhr`;
      people.sort((a, b) => a.name.localeCompare(b.name, 'de')).forEach(p => {
        if (y > 255) { doc.addPage(); y = 12; }
        doc.setFont('helvetica', 'bold'); doc.setFontSize(11); doc.setTextColor(...ink); doc.text(p.name, 14, y + 6);
        doc.setFont('helvetica', 'normal'); doc.setFontSize(9); doc.setTextColor(...gold); doc.text(`${p.list.length} ${p.list.length === 1 ? 'Dienst' : 'Dienste'} · gesamt ${durTxt(p.total)}`, W - 14, y + 6, { align: 'right' });
        table({ ...base, startY: y + 8, head: [['Stadt', 'Eingestempelt', 'Ausgestempelt', 'Dauer']],
          body: p.list.slice().sort((a, b) => new Date(a.started_at) - new Date(b.started_at)).map(x => [x.city_name, dtl(x.started_at), x.ended_at ? dtl(x.ended_at) + (x.auto_ended ? ' (autom.)' : '') : 'läuft noch', durTxt(dutyMs(x))]),
          columnStyles: { 0: { cellWidth: 42 }, 1: { cellWidth: 52 }, 2: { cellWidth: 58 }, 3: { halign: 'right' } } });
        y = doc.lastAutoTable.finalY + 8;
      });
      const pages = doc.getNumberOfPages();
      for (let i = 1; i <= pages; i++) { doc.setPage(i); doc.setFontSize(8); doc.setTextColor(130); doc.text(`Ärzte Red River · Dienstprotokoll · Seite ${i} von ${pages}`, W / 2, 290, { align: 'center' }); }
      const fn = `Dienstprotokoll_${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}_${pad(now.getHours())}${pad(now.getMinutes())}.pdf`;
      doc.save(fn);
      toast('PDF heruntergeladen ✓');
      if (can('duty_delete_log')) setTimeout(() => askDutyClear(true), 700);
    } catch (e) { console.warn(e); toast(errMsg(e), 4500); }
    finally { if (btn?.isConnected) { btn.disabled = false; btn.textContent = '⤓ PDF herunterladen'; } }
  }

  function renderDutyBoard() {
    const el = $('#duty-board'); if (!el) return;
    el.classList.toggle('hidden', !can('duty_board')); if (!can('duty_board')) { el.innerHTML = ''; return; }
    const rows = S.onDuty.filter(x => profileById(x.user_id));
    const order = new Map(S.cities.map((c, i) => [c.id, i]));
    const groups = {};
    S.cities.filter(c => (c.min_staff || 0) > 0).forEach(c => { groups[c.id] = { name: c.name, list: [], min: c.min_staff }; });
    rows.forEach(x => { const k = x.city_id && order.has(x.city_id) ? x.city_id : 'n:' + x.city_name; (groups[k] = groups[k] || { name: x.city_name, list: [], min: S.cities.find(c => c.id === x.city_id)?.min_staff || 0 }).list.push(x); });
    const under = Object.values(groups).filter(g => g.min && g.list.length < g.min);
    const keys = Object.keys(groups).sort((a, b) => (order.get(a) ?? 999) - (order.get(b) ?? 999) || groups[a].name.localeCompare(groups[b].name, 'de'));
    const mine = myDuty();
    el.innerHTML = `<div class="panel-head"><div><p class="eyebrow">LIVE</p><h3>Im Dienst</h3></div><span class="duty-pills">${under.length ? `<span class="pill under-pill">${under.length} ${under.length === 1 ? 'Praxis' : 'Praxen'} unterbesetzt</span>` : ''}<span class="pill ${rows.length ? 'duty-count' : 'muted-pill'}">${rows.length} im Dienst</span></span></div>
      ${keys.length ? `<div class="duty-cities">${keys.map(k => { const g = groups[k]; g.list.sort((a, b) => new Date(a.started_at) - new Date(b.started_at)); const low = g.min && g.list.length < g.min; return `<div class="duty-city ${low ? 'understaffed' : ''}"><div class="duty-city-head"><b>${esc(g.name)}</b><span title="${g.min ? `Mindestbesetzung ${g.min}` : ''}">${g.min ? `${g.list.length} von ${g.min}` : g.list.length}</span></div>${low ? `<p class="under-note">Unterbesetzt – ${g.min - g.list.length} ${g.min - g.list.length === 1 ? 'Arzt fehlt' : 'Ärzte fehlen'}</p>` : ''}${g.list.map(x => `<button type="button" class="duty-person" data-member="${x.user_id}">${avatar(profileById(x.user_id))}<span><b>${esc(nameOf(x.user_id))}${x.user_id === S.me.id ? ' (du)' : ''}</b><small>seit ${fmt(x.started_at, { hour: '2-digit', minute: '2-digit' })} Uhr · ${durTxt(Date.now() - new Date(x.started_at))}${tgOf(x.user_id) ? ' · TG ' + esc(tgOf(x.user_id)) : ''}</small></span></button>`).join('')}</div>`; }).join('')}</div>`
        : `<p class="muted empty-line">Gerade ist niemand im Dienst.${mine ? '' : ' Melde dich links unter deinem Profil an.'}</p>`}`;
  }

  // Protokoll
  async function loadLog(body) {
    try { S.log = await api.loadLog(); if (S.page === 'admin' && S.adminTab === 'log') renderLog(body); }
    catch (e) { body.innerHTML = `<div class="panel admin-panel"><p class="muted">Protokoll konnte nicht geladen werden: ${esc(errMsg(e))}</p></div>`; }
  }
  function renderLog(body = $('#admin-body')) {
    keepFocus('log-search', () => {
      const q = (S.logQ || '').toLowerCase().trim();
      const list = (S.log || []).filter(l => !q || [nameOf(l.actor), l.action, l.target ? nameOf(l.target) : '', l.detail].join(' ').toLowerCase().includes(q));
      body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">VERWALTUNG</p><h3>Systemprotokoll</h3></div><span class="pill muted-pill">${(S.log || []).length}</span></div>
        <div class="toolbar admin-toolbar"><label class="search-box">⌕<input id="log-search" value="${esc(S.logQ || '')}" placeholder="Protokoll durchsuchen …"></label></div>
        <div class="log-list">${list.map(l => `<div class="log-row"><span class="log-time">${fmt(l.created_at, { day: '2-digit', month: '2-digit' })}<br>${fmt(l.created_at, { hour: '2-digit', minute: '2-digit' })}</span><span><b>${esc(l.actor ? nameOf(l.actor) : 'System')}</b> ${esc(l.action)}${l.target ? ` <b>${esc(nameOf(l.target))}</b>` : ''}${l.detail ? ` <span class="muted">${esc(l.detail)}</span>` : ''}</span></div>`).join('') || '<p class="muted empty-line">Noch keine Einträge.</p>'}</div></div>`;
    });
  }

  // Ränge & Rollen (Tabellen wie im DMV-Portal)
  const COLORS = ['#facc15', '#de0b35', '#a78bfa', '#2e6bd6', '#19b36b', '#f28c00', '#57b99a', '#77a8bd', '#ff2bd6', '#00b8d9', '#92a19f', '#5b6478'];
  const membersWithRank = r => S.profiles.filter(p => p.status === 'active' && !p.is_owner && (p.rank_id || defaultRank()?.id) === r.id).length + S.profiles.filter(p => p.is_owner && p.rank_id === r.id).length;
  const membersWithRole = r => S.memberRoles.filter(m => m.role_id === r.id).length;
  function colorPill(c) { return `<span class="color-pill" style="--c:${esc(c)}"><i></i>${esc(c)}</span>`; }
  function renderAdminRanks(body) {
    const mine = rankOf(S.me), list = sortedRanks(), locked = S.me.is_owner ? 0 : list.filter(r => r.number >= mine).length, last = list.length - 1;
    body.innerHTML = `<div class="panel admin-panel table-panel"><div class="panel-head"><div><p class="eyebrow">RANGORDNUNG</p><h3>Ränge <span class="tip" tabindex="0" title="Jeder Benutzer hat genau einen Rang. Die Nummer bestimmt die Rangordnung: Wer eine höhere Nummer hat, steht darüber. Gleiche Nummer = gleiche Stufe. Mit ▲ ▼ oder Ziehen am ⠿ sortierst du die Ränge – die Nummern werden dabei automatisch neu vergeben. Ränge haben keine Rechte – alle Rechte kommen über die Rollen.">?</span></h3></div><button type="button" class="button primary" data-rank-new>＋ Neuer Rang</button></div>
      <div class="table-wrap"><table class="data-table" id="rank-table"><thead><tr><th class="mv-col">Reihenfolge</th><th>Name</th><th>Nummer</th><th>Farbe</th><th>Mitglieder</th><th class="right">Aktionen</th></tr></thead><tbody>${list.map(r => {
        const i = list.indexOf(r), lock = i < locked;
        return `<tr class="${lock ? 'locked' : ''}" data-rk="${r.id}"><td class="mv-col"><span class="mv"><span class="grip" ${lock ? '' : 'draggable="true"'} title="Ziehen zum Verschieben" aria-hidden="true">⠿</span><button type="button" class="mvb" data-rk-move="-1" data-rk-id="${r.id}" aria-label="Nach oben" ${lock || i <= locked ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-rk-move="1" data-rk-id="${r.id}" aria-label="Nach unten" ${lock || i === last ? 'disabled' : ''}>▼</button></span></td><td><b>${esc(r.name)}</b>${r.is_default ? ' <span class="std-tag">Standard</span>' : ''}</td><td class="num">${r.number}</td><td>${colorPill(r.color)}</td><td>${membersWithRank(r)}</td><td class="right"><div class="row-actions">${lock ? '<span class="meta">🔒</span>' : `<button type="button" class="icon-button small-icon" data-rank-edit="${r.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button>${r.is_default ? '' : `<button type="button" class="icon-button small-icon danger" data-rank-del="${r.id}" title="Löschen" aria-label="Löschen">🗑</button>`}`}</div></td></tr>`;
      }).join('') || '<tr><td colspan="6" class="empty-cell">Noch keine Ränge.</td></tr>'}</tbody></table></div></div>`;
  }
  async function applyRankOrder(ids, name) {
    $('#rank-table')?.classList.add('busy');
    if (await guarded(() => api.reorderRanks(ids), name ? `„${name}“ verschoben.` : null)) await reload(); else renderAdmin();
  }
  async function applyRoleOrder(ids, name) {
    $('#role-table')?.classList.add('busy');
    if (await guarded(() => api.reorderRoles(ids), name ? `„${name}“ verschoben.` : null)) await reload(); else renderAdmin();
  }
  function renderAdminRoleList(body) {
    const list = sortedRoleList(), last = list.length - 1;
    body.innerHTML = `<div class="panel admin-panel table-panel"><div class="panel-head"><div><p class="eyebrow">RECHTE</p><h3>Rollen <span class="tip" tabindex="0" title="Alle Rechte kommen über Rollen. Rollen werden einzeln angelegt; die Standardrolle bekommt jedes Mitglied automatisch beim Freischalten. Ein Benutzer kann beliebig viele Rollen haben. Mit ▲ ▼ oder Ziehen am ⠿ legst du die Reihenfolge fest, in der sie angezeigt werden.">?</span></h3></div><button type="button" class="button primary" data-role-new>＋ Neue Rolle</button></div>
      <div class="table-wrap"><table class="data-table" id="role-table"><thead><tr><th class="mv-col">Reihenfolge</th><th>Name</th><th>Farbe</th><th>Rechte</th><th>Mitglieder</th><th class="right">Aktionen</th></tr></thead><tbody>${list.map(r => {
        const ok = roleGrantable(r), i = list.indexOf(r);
        return `<tr data-rl="${r.id}" class="${r.is_default ? 'is-std' : ''}"><td class="mv-col"><span class="mv"><span class="grip" draggable="true" title="Ziehen zum Verschieben" aria-hidden="true">⠿</span><button type="button" class="mvb" data-rl-move="-1" data-rl-id="${r.id}" aria-label="Nach oben" ${i === 0 ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-rl-move="1" data-rl-id="${r.id}" aria-label="Nach unten" ${i === last ? 'disabled' : ''}>▼</button></span></td><td>${roleChip(r)}${r.is_default ? ' <span class="std-tag">Standard</span>' : ''}</td><td>${colorPill(r.color)}</td><td class="perm-list">${r.perms.length ? r.perms.map(k => esc(PERMS[k] || k)).join(' · ') : '<span class="muted">keine</span>'}</td><td>${membersWithRole(r)}</td><td class="right"><div class="row-actions">${ok ? `<button type="button" class="icon-button small-icon" data-role-edit="${r.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-role-del="${r.id}" title="Löschen" aria-label="Löschen">🗑</button>` : '<span class="meta" title="Hat Rechte, die du selbst nicht hast">🔒</span>'}</div></td></tr>`;
      }).join('') || '<tr><td colspan="6" class="empty-cell">Noch keine Rollen – lege z. B. „Ausbilder“ oder „Personalabteilung“ an.</td></tr>'}</tbody></table></div></div>`;
  }
  function permChecks(current, keepLocked) {
    const mineP = myPerms(), owner = S.me.is_owner;
    return `<div class="perm-tools">${tip('Jedes Recht schaltet genau eine Sache frei. „Ansehen“ erlaubt nur das Lesen, „bearbeiten“ auch Ändern. „Gruppe an/aus“ schaltet alle Rechte einer Gruppe auf einmal. Grau = dieses Recht hast du selbst nicht und kannst es daher nicht vergeben.')}<label class="search-box perm-search"><span>⌕</span><input type="search" data-perm-search placeholder="Recht suchen, z. B. Lager, Dienst …" aria-label="Rechte durchsuchen"></label><button type="button" class="button ghost sm-btn" data-perm-all="1">Alle Rechte geben</button><button type="button" class="button ghost sm-btn" data-perm-all="0">Alle entfernen</button></div><div class="pgroups">${PGROUPS.map(([g, keys]) => `<div class="perms"><h4><span>${g}</span>${''}<button type="button" class="perm-gtoggle" data-perm-group title="Alle Rechte dieser Gruppe an- oder ausschalten">Gruppe an/aus</button></h4>${keys.map(k => { const no = !owner && !mineP.includes(k) && !(keepLocked && current.includes(k)); return `<label class="${no ? 'dis' : ''}" ${no ? 'title="Dieses Recht hast du selbst nicht"' : ''}><input type="checkbox" name="perm" value="${k}" ${current.includes(k) ? 'checked' : ''} ${no ? 'disabled' : ''}>${esc(PERMS[k])}</label>`; }).join('')}</div>`).join('')}</div>`;
  }
  function colorField(c) { return `<label class="field">Farbe<div class="color-row"><input type="color" name="color" value="${esc(c)}" class="color-input"><div class="sw">${COLORS.map(x => `<button type="button" data-pick-color="${x}" style="background:${x}" aria-label="Farbe ${x}"></button>`).join('')}</div></div></label>`; }
  function openRankEditor(rid) {
    const r = rid ? rankById(rid) : { name: '', number: Math.max(0, Math.min(99, (sortedRanks().slice(-1)[0]?.number ?? 1))), color: '#a78bfa', perms: [], is_default: false };
    const maxN = S.me.is_owner ? 99 : Math.min(99, rankOf(S.me) - 1);
    modal({
      eyebrow: 'RÄNGE', title: rid ? 'Rang bearbeiten' : 'Neuer Rang', submit: 'Rang speichern',
      body: `<div class="form-grid"><label class="field">Name<input name="name" maxlength="40" required value="${esc(r.name)}" placeholder="z. B. Oberarzt"></label><label class="field">Nummer (Rangordnung, 0–${maxN})<input name="number" type="number" min="0" max="${maxN}" required value="${r.number}"></label></div>${colorField(r.color)}<label class="check-inline std-check"><input type="checkbox" name="is_default" ${r.is_default ? 'checked disabled' : ''}> Standardrang (gilt für neue Mitglieder ohne eigenen Rang)</label><p class="muted admin-hint">Ränge bestimmen nur Titel und Rangordnung. Rechte vergibst du über die Rollen.</p>`,
      onSubmit: async fd => {
        const row = { id: rid, name: String(fd.get('name')).trim(), number: Number(fd.get('number')), color: String(fd.get('color')), perms: [], is_default: r.is_default || fd.get('is_default') === 'on' };
        const ok = await guarded(() => api.saveRank(row), 'Rang gespeichert ✓');
        if (ok) await reload();
        return ok;
      }
    });
  }
  function openRoleEditor(rid) {
    const r = rid ? roleById(rid) : { name: '', color: '#2e6bd6', perms: [...BASIC], is_default: false };
    modal({
      eyebrow: 'ROLLEN', title: rid ? 'Rolle bearbeiten' : 'Neue Rolle', submit: 'Rolle speichern',
      body: `<label class="field">Name<input name="name" maxlength="40" required value="${esc(r.name)}" placeholder="z. B. Ausbilder"></label>${colorField(r.color)}<label class="check-inline std-check"><input type="checkbox" name="is_default" ${r.is_default ? 'checked' : ''}> Standardrolle (bekommt jedes Mitglied automatisch beim Freischalten)</label><p class="eyebrow">RECHTE DIESER ROLLE</p>${permChecks(r.perms, false)}`,
      onSubmit: async fd => {
        const row = { id: rid, name: String(fd.get('name')).trim(), color: String(fd.get('color')), perms: fd.getAll('perm').map(String), is_default: fd.get('is_default') === 'on' };
        const ok = await guarded(() => api.saveRole(row), 'Rolle gespeichert ✓');
        if (ok) await reload();
        return ok;
      }
    });
  }

  // Kündigen: Rollen weg, Rang weg, ins Benutzer-Archiv
  function openDismiss(uid) {
    const pick = !uid;
    const cands = S.profiles.filter(x => x.status === 'active' && !x.is_owner && x.id !== S.me.id && (S.me.is_owner || outranks(x))).sort((x, y) => x.display_name.localeCompare(y.display_name, 'de'));
    if (pick && !cands.length) return can('resign_edit') ? openRecEditor('resignation') : toast('Es gibt niemanden, den du kündigen kannst.');
    const p = pick ? null : profileById(uid); if (!pick && !p) return;
    const info = x => { const roles = (S.memberRoles || []).filter(m => m.user_id === x.id).map(m => roleById(m.role_id)?.name).filter(Boolean);
      return `<b>Das passiert:</b><ul class="dismiss-list"><li>Rang <b>${esc(rankOfP(x)?.name || 'ohne Rang')}</b> wird entzogen → „Nicht freigeschaltet“</li><li>${roles.length ? 'Alle Rollen werden entzogen: ' + roles.map(esc).join(', ') : 'Keine Rollen vorhanden'}</li><li>Kein Zugang mehr zum Portal, laufender Dienst wird beendet</li><li>Eintrag unter <b>Personal → Kündigungen</b>, Konto unter <b>Benutzer → Archiv</b> (dort wieder aufnehmbar)</li></ul>`; };
    const today = new Date().toLocaleDateString('de-DE', { day: '2-digit', month: '2-digit', year: 'numeric' });
    modal({
      eyebrow: 'KÜNDIGUNG', title: pick ? 'Mitarbeiter kündigen' : `${p.display_name} kündigen`, submit: 'Kündigen', danger: true,
      body: `${pick ? `<label class="field"><span>Mitarbeiter</span><select class="select-box" name="user" id="dismiss-user" required><option value="">– bitte auswählen –</option>${cands.map(x => `<option value="${x.id}">${esc(x.display_name)} · ${esc(rankOfP(x)?.name || 'ohne Rang')}</option>`).join('')}</select></label>` : ''}
        <div class="dismiss-box" id="dismiss-info"${pick ? ' hidden' : ''}>${pick ? '' : info(p)}</div>
        <label class="field"><span>Datum</span><input name="date" value="${esc(today)}" maxlength="20"></label>
        <label class="field"><span>Grund (optional)</span><textarea name="reason" rows="2" maxlength="500" placeholder="z. B. auf eigenen Wunsch, Inaktivität …"></textarea></label>
        <label class="field"><span>Notizen (optional)</span><textarea name="notes" rows="3" maxlength="2000" placeholder="Interne Notizen zur Kündigung …"></textarea></label>
        ${pick && can('resign_edit') ? '<p class="muted small-note">Jemand ohne Portalkonto? <button type="button" class="text-action" data-dismiss-manual>Nur Eintrag anlegen</button></p>' : ''}`,
      onSubmit: async fd => {
        const id = pick ? String(fd.get('user') || '') : uid; const who = profileById(id);
        if (!who) { toast('Bitte einen Mitarbeiter auswählen.'); return false; }
        const ok = await guarded(() => api.dismissMember(id, String(fd.get('reason') || '').trim(), String(fd.get('date') || '').trim(), String(fd.get('notes') || '').trim()), `${who.display_name} wurde gekündigt und ins Archiv verschoben.`);
        if (ok) await reload();
        return !!ok;
      }
    });
    if (pick) $('#dismiss-user')?.addEventListener('change', e => { const x = profileById(e.target.value), box = $('#dismiss-info'); box.hidden = !x; box.innerHTML = x ? info(x) : ''; });
  }
  // Benutzerverwaltung (Tabelle, Einladungen)
  async function loadAdminUsers(body = $('#admin-body')) {
    try {
      const [mem, left] = await Promise.all([api.adminMembers(), api.leftInfo()]);
      const li = new Map((left || []).map(x => [x.id, x])); mem.forEach(m => { const x = li.get(m.id); if (x) { m.left_at = x.left_at; m.left_reason = x.left_reason; } });
      S.adminMembers = mem;
      if (S.page === 'admin' && S.adminTab === 'users' && body === $('#admin-body')) renderAdminUsers(body);
    } catch (e) {
      body.innerHTML = `<div class="panel admin-panel"><p class="muted">Benutzer konnten nicht geladen werden: ${esc(errMsg(e))}</p></div>`;
    }
  }
  function renderAdminUsers(body = $('#admin-body')) {
    const searchHadFocus = document.activeElement?.id === 'admin-user-search';
    const searchCursor = searchHadFocus ? document.activeElement.selectionStart : null;
    const active = S.adminMembers.filter(p => p.status === 'active');
    const invited = S.adminMembers.filter(p => p.status === 'invited');
    const archived = S.adminMembers.filter(p => p.status === 'blocked');
    const admins = active.filter(p => p.is_owner || permsOfP(profileById(p.id) || p).some(x => ['approve_members', 'assign_ranks', 'assign_roles', 'manage_ranks', 'manage_roles', 'remove_members'].includes(x)));
    const q = ($('#admin-user-search')?.value || '').trim().toLowerCase();
    const status = $('#admin-user-status')?.value || 'active';
    const list = S.adminMembers.filter(p => status === 'all' || (status === 'archived' ? p.status === 'blocked' : status === 'invited' ? p.status === 'invited' : ['active', 'invited'].includes(p.status)))
      .filter(p => !q || [p.display_name, p.username, p.email, p.service_number, p.requested_department, rankOfP(p)?.name, ...(p.role_ids || []).map(id => roleById(id)?.name)].join(' ').toLowerCase().includes(q))
      .sort((a,b) => (rankOf(b)-rankOf(a)) || a.display_name.localeCompare(b.display_name,'de'));
    body.innerHTML = `<div class="admin-user-stats">
      <article class="panel admin-user-stat"><span>Gesamt</span><b>${S.adminMembers.length}</b></article>
      <article class="panel admin-user-stat"><span>Aktiv</span><b>${active.length}</b></article>
      <article class="panel admin-user-stat"><span>Eingeladen</span><b>${invited.length}</b></article>
      <article class="panel admin-user-stat"><span>Verwaltung</span><b>${admins.length}</b></article>
    </div>
    <div class="admin-user-toolbar"><label class="search-box">⌕<input id="admin-user-search" value="${esc(q)}" placeholder="Name, Benutzername, Dienstnummer, Rang oder Rolle suchen …"></label>${can('invite') ? '<button class="button primary" data-user-new>＋ Neuen Benutzer anlegen</button>' : ''}</div>
    <div class="panel admin-user-table-panel"><div class="panel-head"><div><p class="eyebrow">PORTALZUGÄNGE</p><h3>Benutzerübersicht</h3></div><select class="select-box" id="admin-user-status"><option value="active" ${status==='active'?'selected':''}>Aktive &amp; eingeladene</option><option value="invited" ${status==='invited'?'selected':''}>Nur eingeladene</option><option value="archived" ${status==='archived'?'selected':''}>Archiv</option><option value="all" ${status==='all'?'selected':''}>Alle Konten</option></select></div>
    <div class="admin-user-table-wrap"><table class="admin-user-table"><thead><tr><th>Benutzer</th><th>DN</th><th>Einstellung</th><th>Geburtstag</th><th>Wunschabteilung</th><th>Rang</th><th>Rollen</th><th>Status</th><th>Aktionen</th></tr></thead><tbody>${list.map(p => {
      const editable = can('users_edit') && !p.is_owner && p.id !== S.me.id && outranks(p);
      const rk = p.status === 'active' ? rankOfP(p) : null; const pr = (p.role_ids || []).map(roleById).filter(Boolean);
      const statusLabel = p.status === 'active' ? 'Aktiv' : p.status === 'blocked' ? (p.left_at ? 'Gekündigt' : 'Archiviert') : p.status === 'invited' ? (p.open_link && new Date(p.open_link.expires_at) > new Date() ? 'Eingeladen' : 'Link abgelaufen') : 'Wartet';
      const linkBtn = p.status === 'invited' ? (can('invite') ? `<button class="icon-button small-icon" data-user-link="${p.id}" aria-label="Einladungslink erzeugen" title="Neuen Einladungslink erzeugen">🔗</button>` : '') : (p.status === 'active' && can('password_links') && !p.is_owner && p.id !== S.me.id && outranks(p) ? `<button class="icon-button small-icon" data-user-link="${p.id}" aria-label="Passwort-Link erzeugen" title="Passwort vergessen: Link zum Zurücksetzen erzeugen">🔑</button>` : '');
      return `<tr><td><button class="admin-user-identity" data-user-view="${p.id}">${avatar(p)}<span><b>${esc(p.display_name)}</b><small>${p.username ? '@' + esc(p.username) : '–'}${tgOf(p.id) ? ' · TG ' + esc(tgOf(p.id)) : ''}${p.email ? ' · ' + esc(p.email) : ''}</small></span></button></td>
        <td>${esc(p.service_number || '–')}</td><td>${p.created_at ? fmt(p.created_at,{day:'2-digit',month:'2-digit',year:'numeric'}) : '–'}</td>
        <td>${p.birthday ? fmt(p.birthday,{day:'2-digit',month:'2-digit',year:'numeric'}) : '–'}</td><td>${esc(p.requested_department || '–')}</td>
        <td>${rk ? `<span class="rank-pill" style="--c:${rk.color}"><i></i>${esc(rk.name)} · ${rk.number}</span>` : '–'}</td><td>${pr.length ? `<span class="chips">${pr.map(roleChip).join('')}</span>` : '<span class="muted">–</span>'}</td>
        <td><span class="status-pill ${p.status}">${statusLabel}</span>${p.status === 'blocked' && p.left_at ? `<small class="left-info" title="${esc(p.left_reason || '')}">${fmt(p.left_at,{day:'2-digit',month:'2-digit',year:'numeric'})}${p.left_reason ? ' · ' + esc(p.left_reason.length > 40 ? p.left_reason.slice(0, 40) + '…' : p.left_reason) : ''}</small>` : ''}</td><td><div class="admin-user-actions">
          <button class="icon-button small-icon" data-user-view="${p.id}" aria-label="Benutzer ansehen" title="Ansehen">◉</button>${linkBtn}
          ${editable ? `<button class="icon-button small-icon" data-user-edit="${p.id}" aria-label="Benutzer bearbeiten" title="Bearbeiten">✎</button>` : ''}${can('remove_members') && outranks(p) && !p.is_owner ? (p.status==='blocked' ? `<button class="icon-button small-icon" data-user-unblock="${p.id}" aria-label="Wieder aufnehmen" title="Wieder aufnehmen">↻</button>${can('users_delete') ? `<button class="icon-button small-icon danger" data-user-purge="${p.id}" aria-label="Endgültig löschen" title="Endgültig löschen">🗑</button>` : ''}` : `<button class="icon-button small-icon danger" data-user-block="${p.id}" aria-label="Entfernen" title="Entfernen">⌑</button>`) : ''}
        </div></td></tr>`;
    }).join('') || '<tr><td colspan="9" class="empty-cell">Keine Benutzer gefunden.</td></tr>'}</tbody></table></div></div>`;
    $('#admin-user-search')?.addEventListener('input', () => renderAdminUsers(body));
    $('#admin-user-status')?.addEventListener('change', () => renderAdminUsers(body));
    if (searchHadFocus) { const input = $('#admin-user-search'); input?.focus(); if (searchCursor !== null) input?.setSelectionRange(searchCursor, searchCursor); }
  }

  function openAdminUserEditor(uid = null, preset = null) {
    const p = uid ? S.adminMembers.find(x => x.id === uid) : null;
    const pp = uid ? profileById(uid) : null;
    const pending = p && p.status !== 'active';
    const invitedU = p?.status === 'invited';
    const okRanks = assignableRanks(!uid || pending), def = defaultRank();
    const curRank = p ? (p.status === 'active' ? (p.rank_id || def?.id) : '') : (def?.id || '');
    const rankOpts = sortedRanks().map(r => `<option value="${r.id}" ${r.id === curRank ? 'selected' : ''} ${okRanks.some(x => x.id === r.id) || r.id === curRank ? '' : 'disabled'}>${esc(r.name)} (${r.number})</option>`).join('');
    const have = new Set(p?.role_ids || []), roleList = sortedRoleList(), canRoles = can('assign_roles');
    modal({
      eyebrow: 'BENUTZERVERWALTUNG', title: uid ? 'Benutzer bearbeiten' : 'Neuen Benutzer anlegen',
      submit: uid ? 'Änderungen speichern' : 'Anlegen & Link erzeugen',
      body: `${uid ? '' : '<p class="muted admin-hint">Nach dem Anlegen bekommst du einen Einladungslink (7 Tage gültig) zum Kopieren. Darüber legt der Benutzer sein Passwort fest – damit ist der Zugang freigeschaltet.</p>'}
        <label class="field">Charaktername<input name="display_name" id="ue-name" maxlength="60" required value="${esc(p?.display_name || preset?.display_name || '')}" placeholder="z. B. Arthur Morgan"></label>
        <div class="form-grid"><label class="field">Benutzername (für die Anmeldung)<input name="username" id="ue-user" ${uid ? 'data-fixed="1"' : ''} maxlength="30" required pattern="[a-z0-9._\\-]{3,30}" autocapitalize="none" spellcheck="false" value="${esc(p?.username || (preset?.display_name ? preset.display_name.toLowerCase().replace(/^dr\.\s*/, '').replace(/ä/g, 'ae').replace(/ö/g, 'oe').replace(/ü/g, 'ue').replace(/ß/g, 'ss').trim().replace(/\s+/g, '.').replace(/[^a-z0-9._-]/g, '').slice(0, 30) : ''))}" placeholder="z. B. arthur.morgan"></label><label class="field">E-Mail-Adresse (optional)<input name="email" type="email" maxlength="254" autocomplete="off" value="${esc(p?.email || '')}" placeholder="Leer lassen = nur Benutzername"></label></div>
        <p class="muted admin-hint field-hint">Benutzername: 3–30 Zeichen, nur Kleinbuchstaben, Zahlen, Punkt, Bindestrich, Unterstrich.</p>
        <label class="field">TG-Nummer (Telegramm)<input name="tg" inputmode="numeric" maxlength="8" pattern="[0-9]{1,8}" value="${esc(uid ? tgOf(uid) : (preset?.tg || ''))}" placeholder="Optional, z. B. 14212"></label>
        <div class="form-grid"><label class="field">Dienstnummer<input name="service_number" inputmode="numeric" pattern="[0-9]{1,8}" maxlength="8" value="${esc(p?.service_number || '')}" placeholder="Optional"></label><label class="field">Geburtstag<input name="birthday" type="date" value="${esc(p?.birthday || '')}"></label></div>
        <label class="field">Wunschabteilung<input name="requested_department" maxlength="80" value="${esc(p?.requested_department || '')}" placeholder="Optional"></label>
        ${invitedU ? '<p class="muted admin-hint">Rang und Rollen kannst du ändern, sobald der Benutzer seinen Zugang über den Einladungslink aktiviert hat.</p>' : `<label class="field">Rang<select class="select-box" name="rank_id" ${okRanks.length ? '' : 'disabled'}>${uid && pending ? '<option value="">Nicht freigeschaltet</option>' : ''}${rankOpts}</select></label>`}
        ${!invitedU && roleList.length && (canRoles || !uid) ? `<p class="eyebrow">ROLLEN</p><div class="perm-checks">${roleList.map(r => { const ok = canRoles && roleGrantable(r); return `<label class="check-row ${ok ? '' : 'disabled'}"><input type="checkbox" name="role" value="${r.id}" ${have.has(r.id) ? 'checked' : ''} ${ok ? '' : 'disabled'}>${roleChip(r)}</label>`; }).join('')}</div>` : ''}
        ${pp ? `<p class="eyebrow">FACHBEREICHE &amp; EID</p><p class="q-line">${qualBadges(pp) ? QUALS.filter(([k]) => pp[k]).map(([k, sh, l]) => `<span class="q-badge q-${k}">${sh}</span> ${l}`).join(' &nbsp; ') : '<span class="muted">Keine</span>'}</p><p class="muted admin-hint">Vergeben wird das im Reiter „Fachbereiche“.</p>` : ''}`,
      onSubmit: async fd => {
        const row = { display_name: String(fd.get('display_name')).trim(), username: String(fd.get('username') || '').trim().toLowerCase(), email: String(fd.get('email') || '').trim(), service_number: String(fd.get('service_number') || '').trim() || null, birthday: String(fd.get('birthday') || '') || null, requested_department: String(fd.get('requested_department') || '').trim() || null };
        const rankId = String(fd.get('rank_id') ?? curRank) || null;
        const roleIds = [...new Set([...fd.getAll('role').map(String), ...[...have].filter(id => !(canRoles && roleGrantable(roleById(id) || { perms: [] })))])];
        if (!row.display_name) { toast('Bitte einen Charakternamen angeben.'); return false; }
        if (!/^[a-z0-9._-]{3,30}$/.test(row.username)) { toast('Der Benutzername muss 3–30 Zeichen haben (Kleinbuchstaben, Zahlen, . _ -).'); return false; }
        const tgNew = String(fd.get('tg') || '').replace(/\s/g, '');
        if (tgNew && !/^\d{1,8}$/.test(tgNew)) { toast('Die TG-Nummer darf nur aus 1 bis 8 Ziffern bestehen.'); return false; }
        if (uid) {
          const saved = await guarded(() => api.updateAdminDetails(uid, row), 'Benutzerdaten gespeichert ✓');
          if (!saved) return false;
          if (tgNew !== tgOf(uid) && !await guarded(() => api.setTg(uid, tgNew))) return false;
          if (!invitedU && p.status !== 'blocked' && rankId !== curRank && fd.get('rank_id') !== null) {
            if (!await guarded(() => rankId ? api.setMember(uid, 'active', rankId) : api.setMember(uid, 'pending', null), rankId ? 'Rang aktualisiert ✓' : 'Freischaltung entzogen.')) return false;
          }
          const before = [...have].sort().join(), after = [...roleIds].sort().join();
          if (!invitedU && canRoles && before !== after && (rankId || p.status === 'active')) {
            if (!await guarded(() => api.setMemberRoles(uid, roleIds), 'Rollen aktualisiert ✓')) return false;
          }
        } else {
          const res = await guarded(() => api.inviteMember({ ...row, rank_id: rankId, role_ids: canRoles ? roleIds : [] }), 'Benutzer angelegt ✓');
          if (!res) return false;
          if (tgNew && res.user_id) await guarded(() => api.setTg(res.user_id, tgNew));
          if (preset?.appId) { const ar = S.records.find(x => x.id === preset.appId); if (ar && !ar.data.hired) await guarded(() => api.saveRecord('applicant', ar.id, { ...ar.data, hired: true })); }
          await reload(); loadAdminUsers();
          setTimeout(() => showLinkModal(row.display_name, res), 50);
          return true;
        }
        await reload(); loadAdminUsers();
        return true;
      }
    });
  }

  function copyText(text, btn) {
    const done = () => { if (btn) { btn.textContent = '✓ Kopiert'; setTimeout(() => { if (btn.isConnected) btn.textContent = 'Kopieren'; }, 2000); } toast('Link kopiert ✓'); };
    const fallback = () => { const i = $('#link-copy-input'); if (i) { i.focus(); i.select(); try { document.execCommand('copy'); done(); } catch { toast('Bitte den Link markieren und kopieren.'); } } };
    if (navigator.clipboard?.writeText) navigator.clipboard.writeText(text).then(done, fallback); else fallback();
  }
  function showLinkModal(name, res) {
    const invite = res.kind === 'invite';
    modal({
      eyebrow: invite ? 'EINLADUNGSLINK' : 'PASSWORT-LINK', title: name, submit: null,
      body: `<p class="muted">${invite ? 'Schicke diesen Link an den neuen Benutzer (z. B. per Discord). Darüber legt er sein Passwort fest – damit ist sein Zugang freigeschaltet.' : 'Schicke diesen Link an den Mitarbeiter. Darüber legt er ein neues Passwort fest. Das alte Passwort gilt bis dahin weiter.'}</p>
        <div class="copy-row"><input id="link-copy-input" readonly value="${esc(res.link)}" aria-label="Link"><button type="button" class="button primary" data-copy-link>Kopieren</button></div>
        <p class="muted admin-hint">Gültig bis ${fmt(res.expires_at, { day: '2-digit', month: '2-digit', year: 'numeric' })}, ${fmt(res.expires_at, { hour: '2-digit', minute: '2-digit' })} Uhr · nur einmal verwendbar. Ein neuer Link macht diesen ungültig.</p>`
    });
    S.lastLink = res.link;
    setTimeout(() => $('#link-copy-input')?.select(), 60);
  }
  function askPurgeUser(uid) {
    const p = S.adminMembers.find(x => x.id === uid); if (!p) return;
    modal({
      eyebrow: 'BENUTZER ENDGÜLTIG LÖSCHEN', title: p.display_name, submit: 'Endgültig löschen', danger: true,
      body: `<p class="muted">Soll <b>${esc(p.display_name)}</b>${p.username ? ` (@${esc(p.username)})` : ''} wirklich endgültig gelöscht werden?</p>
        <p class="muted">Gelöscht werden der Zugang, Rollen, Dienstzeiten, Zusagen, Benachrichtigungen, Verwarnungen und Zusatzdaten. Forum-Beiträge und Termine bleiben erhalten und zeigen „Ehemaliges Mitglied“.</p>
        <p class="muted admin-hint">Das kann nicht rückgängig gemacht werden.</p>`,
      onSubmit: async () => {
        const res = await guarded(() => api.deleteUser(uid));
        if (!res) return false;
        toast(res.login_deleted === false ? `${p.display_name} wurde aus dem Portal gelöscht. Das Anmeldekonto bleibt, weil es noch woanders benutzt wird (z. B. Squad Hub).` : `${p.display_name} wurde endgültig gelöscht.`, 6000);
        await reload(); loadAdminUsers();
        return true;
      }
    });
  }
  async function makeUserLink(uid) {
    const p = S.adminMembers.find(x => x.id === uid); if (!p) return;
    const res = await guarded(() => api.createLink(uid));
    if (!res) return;
    showLinkModal(p.display_name, res);
    loadAdminUsers();
  }

  // ───────────── Übersicht: eigene Kacheln ─────────────
  const TILES = { notices: 'Wichtige Hinweise', duty: 'Im Dienst', resp: 'Zuständigkeiten', hero: 'Begrüßung', stats: 'Kennzahlen', news: 'Neuigkeiten', upcoming: 'Demnächst', online: 'Gerade im Portal', mytime: 'Meine Dienstzeit', absent: 'Abgemeldet', lowstock: 'Lager unter Soll', staffing: 'Praxis-Besetzung', myequip: 'Meine Ausrüstung', cash: 'Kassenstand', pharmalog: 'Verkäufe & Herstellungen', orders: 'Offene Bestellungen', applicants: 'Neue Bewerbungen', ranking: 'Dienst-Rangliste', dates: 'Geburtstage & Jubiläen', note: 'Notizzettel', quick: 'Schnellzugriff', inactive: 'Länger nicht im Dienst' };
  const DEF_LAYOUT = [{ id: 'notices', w: 12 }, { id: 'duty', w: 12 }, { id: 'resp', w: 12 }, { id: 'hero', w: 12 }, { id: 'stats', w: 12 }, { id: 'news', w: 8, t: 1 }, { id: 'upcoming', w: 4 }, { id: 'online', w: 4 },
    { id: 'mytime', w: 4, h: 1 }, { id: 'absent', w: 4, h: 1 }, { id: 'lowstock', w: 4, h: 1 }, { id: 'staffing', w: 4, h: 1 }, { id: 'myequip', w: 4, h: 1 },
    { id: 'quick', w: 12, h: 1 }, { id: 'cash', w: 4, h: 1 }, { id: 'orders', w: 4, h: 1 }, { id: 'pharmalog', w: 4, h: 1 }, { id: 'applicants', w: 4, h: 1 }, { id: 'ranking', w: 4, h: 1 }, { id: 'dates', w: 4, h: 1 }, { id: 'note', w: 4, h: 1 }, { id: 'inactive', w: 4, h: 1 }];
  const W_OPTS = [[3, '¼'], [4, '⅓'], [6, '½'], [8, '⅔'], [12, 'voll']];
  function layoutOf(src) {
    const saved = (Array.isArray(src) ? src : []).filter(x => TILES[x?.id]).map(x => ({ id: x.id, w: [3, 4, 6, 8, 12].includes(x.w) ? x.w : 4, t: x.t ? 1 : 0, h: x.h ? 1 : 0 }));
    const ids = new Set(saved.map(x => x.id));
    const miss = DEF_LAYOUT.filter(x => !ids.has(x.id)).map(x => ({ t: 0, h: 0, ...x }));
    return [...miss.filter(x => x.id === 'notices'), ...saved, ...miss.filter(x => x.id !== 'notices')];
  }
  const curLayout = () => S.ovEdit ? S.ovDraft : layoutOf(S.dashboard);
  function tileEmpty(el) { const main = el.querySelector(':scope > :not(.ov-ctrl)'); return !main || main.classList.contains('hidden'); }
  function applyLayout() {
    const grid = $('#ov-grid'); if (!grid) return;
    const edit = !!S.ovEdit, lay = curLayout();
    $('#ov-editbar')?.classList.toggle('hidden', !edit); grid.classList.toggle('editing', edit);
    $('[data-ov-edit]')?.classList.toggle('hidden', edit);
    lay.forEach((x, i) => {
      const el = grid.querySelector(`.ov-tile[data-tile="${x.id}"]`); if (!el) return;
      const need = el.dataset.tileNeed, allowed = !need || can(need);
      grid.appendChild(el);
      el.style.gridColumn = `span ${x.w}`; el.style.gridRow = x.t ? 'span 2' : ''; el.dataset.w = x.w;
      el.classList.toggle('ov-off', !!x.h); el.classList.toggle('ov-noperm', !allowed);
      el.classList.toggle('ov-empty', !edit && tileEmpty(el));
      el.draggable = edit && allowed;
      let c = el.querySelector(':scope > .ov-ctrl');
      if (edit && allowed) {
        if (!c) { c = document.createElement('div'); c.className = 'ov-ctrl'; el.prepend(c); }
        const vis = lay.filter(y => { const e = grid.querySelector(`.ov-tile[data-tile="${y.id}"]`); return e && (!e.dataset.tileNeed || can(e.dataset.tileNeed)); }), pos = vis.findIndex(y => y.id === x.id);
        c.innerHTML = `<span class="ov-grip" title="Ziehen zum Verschieben">⠿</span><b>${esc(TILES[x.id])}</b><span class="ov-sizes">${W_OPTS.map(([w, l]) => `<button type="button" class="${x.w === w ? 'on' : ''}" data-ov-w="${w}" data-ov-id="${x.id}" title="Breite ${l}">${l}</button>`).join('')}</span><button type="button" class="${x.t ? 'on' : ''}" data-ov-tall="${x.id}" title="Doppelte Höhe">↕</button><button type="button" data-ov-move="-1" data-ov-id="${x.id}" ${pos <= 0 ? 'disabled' : ''} aria-label="Nach vorne">▲</button><button type="button" data-ov-move="1" data-ov-id="${x.id}" ${pos >= vis.length - 1 ? 'disabled' : ''} aria-label="Nach hinten">▼</button><button type="button" class="ov-eye ${x.h ? '' : 'on'}" data-ov-hide="${x.id}" title="${x.h ? 'Einblenden' : 'Ausblenden'}">${x.h ? '◌' : '👁'}</button>`;
      } else if (c) c.remove();
    });
  }
  function ovStartEdit() { S.ovEdit = true; S.ovDraft = layoutOf(S.dashboard).map(x => ({ ...x })); renderOverview(); }
  async function ovDone() {
    const l = S.ovDraft.map(x => { const o = { id: x.id, w: x.w }; if (x.t) o.t = 1; if (x.h) o.h = 1; return o; });
    const full = [...l, ...favEntry()];
    const ok = await guarded(() => api.saveDashboard(full), 'Übersicht gespeichert ✓'); if (!ok) return;
    S.dashboard = full; S.ovEdit = false; S.ovDraft = null; renderOverview();
  }
  function ovReset() { S.ovDraft = layoutOf(null).map(x => ({ ...x })); applyLayout(); }
  const ovItem = id => S.ovDraft.find(x => x.id === id);
  (() => {
    let drag = null;
    document.addEventListener('dragstart', e => { const t = e.target.closest?.('#ov-grid.editing .ov-tile'); if (!t) return; drag = t; t.classList.add('dragging'); e.dataTransfer.effectAllowed = 'move'; try { e.dataTransfer.setData('text/plain', t.dataset.tile); } catch {} });
    document.addEventListener('dragover', e => { if (!drag) return; const over = e.target.closest?.('#ov-grid .ov-tile'); if (!over) return; e.preventDefault(); if (over === drag) return; const r = over.getBoundingClientRect(), after = (e.clientY - r.top) / r.height > 0.5 || ((e.clientX - r.left) / r.width > 0.5 && Math.abs(e.clientY - (r.top + r.height / 2)) < r.height / 3); over.parentNode.insertBefore(drag, after ? over.nextSibling : over); });
    document.addEventListener('drop', e => { if (drag) e.preventDefault(); });
    document.addEventListener('dragend', () => { if (!drag) return; drag.classList.remove('dragging'); drag = null; const order = $$('#ov-grid .ov-tile').map(t => t.dataset.tile); S.ovDraft.sort((a, b) => order.indexOf(a.id) - order.indexOf(b.id)); applyLayout(); });
  })();
  function ovAsync(key, loader) { S.ovCache = S.ovCache || {}; const c = S.ovCache[key]; if (c && Date.now() - c.t < 60000) return c.v; if (!c?.p) { S.ovCache[key] = { ...(c || {}), p: true, t: c?.t || 0 }; loader().then(v => { S.ovCache[key] = { v, t: Date.now() }; if (S.page === 'overview') renderOvExtras(); }).catch(() => { S.ovCache[key] = { v: null, t: Date.now(), err: true }; if (S.page === 'overview') renderOvExtras(); }); } return c?.v; }
  function renderOvMore() {
    const now = new Date(), key = `${now.getFullYear()}-${pad(now.getMonth() + 1)}`;
    const set = (id, html) => { const el = $(id); if (el) el.innerHTML = html; };
    const tileOn = id => { const l = curLayout().find(x => x.id === id); return S.ovEdit || (l && !l.h); };
    // 0 Wichtige Hinweise
    if ($('#ov-notices')) {
      const list = recsOf('notice'), edit = recCan('notice', true);
      const must = can('forum_read') ? S.posts.filter(p => p.must_read && p.author_id !== S.me.id && !S.myReads.has(p.id)) : [];
      set('#ov-notices', (must.length ? `<div class="mr-banner ov-mr"><span>📌 <b>Bitte lesen & bestätigen:</b> ${must.slice(0, 3).map(p => `<button type="button" class="text-action" data-post="${p.id}">${esc(p.title)}</button>`).join(', ')}${must.length > 3 ? ` und ${must.length - 3} weitere` : ''}</span></div>` : '') + (list.length ? `<ol class="notice-list">${list.map((r, i) => `<li><div class="notice-body"><b>${esc(r.data.title || '')}</b><span>${esc(r.data.text || '')}</span></div>${edit ? `<div class="row-actions"><button type="button" class="icon-button small-icon" data-rec-move="-1" data-rec-id="${r.id}" aria-label="Nach oben" ${i === 0 ? 'disabled' : ''}>▲</button><button type="button" class="icon-button small-icon" data-rec-move="1" data-rec-id="${r.id}" aria-label="Nach unten" ${i === list.length - 1 ? 'disabled' : ''}>▼</button><button type="button" class="icon-button small-icon" data-rec-edit="${r.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-rec-del="${r.id}" title="Löschen" aria-label="Löschen">🗑</button></div>` : ''}</li>`).join('')}</ol>` : '<p class="muted empty-line">Keine Hinweise eingetragen.</p>') + (edit ? '<button type="button" class="button ghost wide" data-rec-new="notice">＋ Hinweis hinzufügen</button>' : ''));
    }
    // Länger nicht im Dienst
    if ($('#ov-inactive') && tileOn('inactive') && can('activity_view')) {
      const ia = ovAsync('inactive', () => api.inactive());
      set('#ov-inactive', ia == null ? '<p class="muted empty-line">Lade …</p>' : ia.length ? `<div class="ov-mini-list">${ia.slice(0, 6).map(x => `<button type="button" class="ov-mini-row" data-${can('file_view') ? 'file' : 'member'}="${x.user_id}"><span>${esc(x.name)}</span><small class="muted">${x.days} Tage</small></button>`).join('')}</div>${ia.length > 6 ? `<button type="button" class="text-action" data-ov-admin-tab="activity" data-page="admin">Alle ${ia.length} anzeigen</button>` : ''}` : '<p class="muted empty-line">Alle waren in letzter Zeit im Dienst. 👍</p>');
    }
    // 1 Kassenstand
    if ($('#ov-cash')) {
      const all = recsOf('pharma_cash').filter(r => r.data.paid), sum = (l, k) => l.reduce((s, r) => s + (Number(r.data[k]) || 0), 0), mon = all.filter(r => monthOfText(r.data.date || r.data.order_date, r.created_at) === key);
      const saldo = sum(all, 'income') - sum(all, 'expense'), mi = sum(mon, 'income'), me = sum(mon, 'expense');
      set('#ov-cash', `<div class="ov-big ${saldo >= 0 ? 'pos' : 'neg'}">${money(saldo)}</div><p class="muted ov-sub">Saldo gesamt</p><div class="ov-kv"><span>Einnahmen ${now.toLocaleDateString('de-DE', { month: 'long' })}</span><b class="pos">${money(mi)}</b></div><div class="ov-kv"><span>Ausgaben ${now.toLocaleDateString('de-DE', { month: 'long' })}</span><b class="neg">${money(me)}</b></div><div class="ov-kv"><span>Saldo Monat</span><b class="${mi - me >= 0 ? 'pos' : 'neg'}">${money(mi - me)}</b></div>`);
    }
    // 2 Verkäufe & Herstellungen
    if ($('#ov-pharmalog')) {
      const sales = recCan('pharma_sale', false) ? recsOf('pharma_sale').slice(-5).reverse() : [];
      const prod = tileOn('pharmalog') && (can('pstock_view') || can('pharma_produce')) ? ovAsync('prod', () => api.recentProduction(5)) : null;
      set('#ov-pharmalog', `${recCan('pharma_sale', false) ? `<p class="eyebrow ov-mini-cap">LETZTE VERKÄUFE</p>${sales.length ? sales.map(r => `<div class="ov-kv"><span>${esc(r.data.date || '')} · ${esc(r.data.buyer || '–')}</span><b>${esc(r.data.qty || '')}× ${esc(r.data.product || '')}</b></div>`).join('') : '<p class="muted empty-line">Noch keine Verkäufe.</p>'}` : ''}
        ${(can('pstock_view') || can('pharma_produce')) ? `<p class="eyebrow ov-mini-cap">LETZTE HERSTELLUNGEN</p>${prod === undefined || prod === null ? `<p class="muted empty-line">${S.ovCache?.prod?.err ? 'Wird nach dem nächsten Datenbank-Update angezeigt.' : 'Lade …'}</p>` : prod.length ? prod.map(x => `<div class="ov-kv"><span>${rel(x.created_at)} · ${esc(x.actor)}</span><b>${esc(x.detail)}</b></div>`).join('') : '<p class="muted empty-line">Noch nichts hergestellt.</p>'}` : ''}`);
    }
    // 3 Offene Bestellungen
    if ($('#ov-orders')) {
      const open = recsOf('pharma_cash').filter(r => r.data.ordered && !r.data.delivered);
      set('#ov-orders', open.length ? open.slice(-8).reverse().map(r => `<div class="ov-kv"><span>${esc(r.data.order_date || r.data.date || '')}${r.data.party ? ' · ' + esc(r.data.party) : ''}</span><b>${esc(String(r.data.item || '').slice(0, 70))}</b></div>`).join('') + (recCan('pharma_cash', true) ? '<p class="muted ov-sub">Geliefert? Im Kassenbuch das Häkchen „Geliefert“ setzen.</p>' : '') : '<p class="muted empty-line">Keine offenen Bestellungen.</p>');
    }
    // 4 Neue Bewerbungen
    if ($('#ov-applicants')) {
      const open = recsOf('applicant').filter(r => !r.data.hired && !r.data.archived);
      set('#ov-applicants', open.length ? open.slice(0, 8).map(r => `<div class="ov-kv"><span>${esc(r.data.name)}${r.data.tg ? ` <small class="muted">TG ${esc(r.data.tg)}</small>` : ''}</span><b>${r.data.interview_date ? `Gespräch ${esc(r.data.interview_date)}` : r.data.interview ? 'Gespräch geführt' : r.data.reminded ? 'erinnert' : 'neu'}</b></div>`).join('') + (can('applicants_view') ? '<button type="button" class="button ghost wide" data-page="admin" data-ov-admin-tab="applicants">Alle Bewerbungen</button>' : '') : '<p class="muted empty-line">Keine offenen Bewerbungen.</p>');
    }
    // 5 Dienst-Rangliste
    if ($('#ov-ranking')) {
      const mon = new Date(now); mon.setHours(0, 0, 0, 0); mon.setDate(mon.getDate() - ((mon.getDay() + 6) % 7));
      const st = tileOn('ranking') && can('duty_stats') ? ovAsync('rank', () => api.dutyStats(mon.toISOString(), now.toISOString())) : null;
      const top = (st || []).filter(x => x.seconds > 0 && profileById(x.user_id)).sort((a, b) => b.seconds - a.seconds).slice(0, 5);
      const medal = ['🥇', '🥈', '🥉', '4.', '5.'];
      set('#ov-ranking', st == null ? '<p class="muted empty-line">Lade …</p>' : top.length ? top.map((x, i) => `<button type="button" class="ov-kv ov-rank" data-member="${x.user_id}"><span>${medal[i]} ${esc(nameOf(x.user_id))}</span><b>${durTxt(x.seconds * 1000)}</b></button>`).join('') + '<p class="muted ov-sub">diese Woche</p>' : '<p class="muted empty-line">Diese Woche war noch niemand im Dienst.</p>');
    }
    // 6 Geburtstage & Jubiläen
    if ($('#ov-dates')) {
      const bd = tileOn('dates') ? ovAsync('bd', () => api.birthdays()) : null, today0 = new Date(now); today0.setHours(0, 0, 0, 0);
      const inDays = (m, d) => { let x = new Date(now.getFullYear(), m - 1, d); if (x < today0) x = new Date(now.getFullYear() + 1, m - 1, d); return Math.round((x - today0) / 864e5); };
      const ev = [];
      (bd || []).forEach(b => { const n = inDays(b.month, b.day); if (n <= 30) ev.push({ n, uid: b.user_id, txt: `🎂 Geburtstag ${pad(b.day)}.${pad(b.month)}.` }); });
      activeMembers().forEach(p => { const c = new Date(p.created_at), yrs = now.getFullYear() - c.getFullYear() + (inDays(c.getMonth() + 1, c.getDate()) < (now.getMonth() === c.getMonth() && now.getDate() === c.getDate() ? 1 : 0) ? 0 : 0); const n = inDays(c.getMonth() + 1, c.getDate()), next = new Date(now.getFullYear() + (new Date(now.getFullYear(), c.getMonth(), c.getDate()) < today0 ? 1 : 0), c.getMonth(), c.getDate()), y = next.getFullYear() - c.getFullYear(); if (y >= 1 && n <= 30) ev.push({ n, uid: p.id, txt: `🏅 ${y} ${y === 1 ? 'Jahr' : 'Jahre'} dabei` }); });
      ev.sort((a, b) => a.n - b.n);
      set('#ov-dates', ev.length ? ev.slice(0, 8).map(e => `<button type="button" class="duty-person" data-member="${e.uid}">${avatar(profileById(e.uid))}<span><b>${esc(nameOf(e.uid))}</b><small>${e.txt} · ${e.n === 0 ? '<b class="pos">heute</b>' : e.n === 1 ? 'morgen' : `in ${e.n} Tagen`}</small></span></button>`).join('') : `<p class="muted empty-line">In den nächsten 30 Tagen nichts.${S.ovCache?.bd?.err ? ' Geburtstage folgen nach dem nächsten Datenbank-Update.' : ''}</p>`);
    }
    // 7 Notizzettel
    if ($('#ov-note') && !$('#ov-note-text')?.matches(':focus')) {
      const v = tileOn('note') ? ovAsync('note', () => api.loadNote()) : null, err = S.ovCache?.note?.err;
      set('#ov-note', err ? '<p class="muted empty-line">Der Notizzettel wird nach dem nächsten Datenbank-Update freigeschaltet.</p>' : `<textarea id="ov-note-text" class="ov-note" maxlength="4000" placeholder="Nur für dich sichtbar – z. B. To-dos, Telegramm-Nummern, Erinnerungen …">${esc(v ?? '')}</textarea><p class="muted ov-sub" id="ov-note-state">Wird automatisch gespeichert.</p>`);
    }
    // 8 Schnellzugriff
    if ($('#ov-quick')) {
      const b = [];
      if (can('duty_clock') || myDuty()) b.push(`<button type="button" class="quick-btn" data-quick="duty">${myDuty() ? '⏹ Dienst beenden' : '▶ In den Dienst'}</button>`);
      if (can('psale_edit') && recsOf('price').length) b.push('<button type="button" class="quick-btn" data-sell-new>＄ Verkauf buchen</button>');
      if (can('precipe_view')) b.push('<button type="button" class="quick-btn" data-quick="produce">⚗ Herstellen</button>');
      if (can('pstock_view')) b.push('<button type="button" class="quick-btn" data-order-list>🧾 Bestellliste</button>');
      if (can('absence_self')) b.push('<button type="button" class="quick-btn" data-abs-new>⏏ Abmeldung eintragen</button>');
      if (can('forum_new')) b.push('<button type="button" class="quick-btn" data-action="new-post">✎ Neuer Beitrag</button>');
      if (can('events_create')) b.push('<button type="button" class="quick-btn" data-action="new-event">▦ Termin planen</button>');
      if (can('invite')) b.push('<button type="button" class="quick-btn" data-user-new>＋ Benutzer anlegen</button>');
      set('#ov-quick', b.length ? `<div class="quick-grid">${b.join('')}</div>` : '<p class="muted empty-line">Keine Schnellaktionen verfügbar.</p>');
    }
  }
  let noteTimer = null;
  function noteChanged(el) {
    clearTimeout(noteTimer); const st = $('#ov-note-state'); if (st) st.textContent = 'Speichert gleich …';
    noteTimer = setTimeout(async () => { try { await api.saveNote(el.value); S.ovCache.note = { v: el.value, t: Date.now() }; if ($('#ov-note-state')) $('#ov-note-state').textContent = 'Gespeichert ✓'; } catch (e) { if ($('#ov-note-state')) $('#ov-note-state').textContent = 'Nicht gespeichert: ' + errMsg(e); } }, 800);
  }

  function renderOvExtras() {
    const t = todayStr();
    renderOvMore();
    // Meine Dienstzeit
    const md = $('#ov-mytime');
    if (md) {
      const now = new Date(), mon = new Date(now); mon.setHours(0, 0, 0, 0); mon.setDate(mon.getDate() - ((mon.getDay() + 6) % 7)); const lastMon = new Date(mon); lastMon.setDate(lastMon.getDate() - 7);
      const rows = [...(S.myDuty || [])]; const cur = myDuty(); if (cur && !rows.some(r => r.id === cur.id)) rows.push(cur);
      const sumIn = (f, to) => rows.reduce((s, r) => { const a = new Date(r.started_at), b = r.ended_at ? new Date(r.ended_at) : now; return s + Math.max(0, Math.min(b, to) - Math.max(a, f)); }, 0);
      const wk = sumIn(mon, now), lw = sumIn(lastMon, mon), shifts = rows.filter(r => new Date(r.started_at) >= mon).length;
      md.innerHTML = `<div class="ov-big">${durTxt(wk) || '0 Min.'}</div><p class="muted ov-sub">diese Woche · ${shifts} ${shifts === 1 ? 'Schicht' : 'Schichten'}</p><div class="ov-kv"><span>Letzte Woche</span><b>${durTxt(lw) || '0 Min.'}</b></div>${cur ? `<div class="ov-kv"><span>Jetzt im Dienst</span><b class="pos">${esc(cur.city_name)} · ${durTxt(now - new Date(cur.started_at))}</b></div>` : ''}`;
    }
    // Abgemeldet
    const ab = $('#ov-absent');
    if (ab) {
      const cur = S.absences.filter(a => a.date_from <= t && a.date_until >= t && profileById(a.user_id)), soon = S.absences.filter(a => a.date_from > t && profileById(a.user_id) && (new Date(a.date_from) - new Date(t)) / 864e5 <= 7);
      const row = (a, txt) => `<button type="button" class="duty-person" data-member="${a.user_id}">${avatar(profileById(a.user_id))}<span><b>${esc(nameOf(a.user_id))}</b><small>${txt}${a.reason ? ' · ' + esc(a.reason) : ''}</small></span></button>`;
      ab.innerHTML = (cur.length ? cur.map(a => row(a, `bis ${fmtDay(a.date_until)}`)).join('') : '<p class="muted empty-line">Gerade ist niemand abgemeldet.</p>') + (soon.length ? `<p class="eyebrow ov-mini-cap">IN DEN NÄCHSTEN 7 TAGEN</p>${soon.map(a => row(a, `${fmtDay(a.date_from)} – ${fmtDay(a.date_until)}`)).join('')}` : '');
    }
    // Lager unter Soll
    const ls = $('#ov-lowstock');
    if (ls) {
      const n = v => { const x = parseFloat(String(v ?? '').replace(',', '.')); return isNaN(x) ? null : x; };
      const low = recsOf('pharma_stock').map(r => ({ r, a: n(r.data.amount), t: n(r.data.target) })).filter(x => x.a !== null && x.t !== null && x.a < x.t).sort((x, y) => x.a / x.t - y.a / y.t);
      ls.innerHTML = low.length ? `<div class="ov-stock">${low.slice(0, 8).map(x => `<div class="ov-stock-row"><span>${esc(x.r.data.name)}</span><span class="ov-bar"><i style="width:${Math.round(x.a / x.t * 100)}%"></i></span><b>${x.a} / ${x.t}</b></div>`).join('')}</div>${low.length > 8 ? `<p class="muted ov-sub">… und ${low.length - 8} weitere</p>` : ''}<div class="ov-btn-row"><button type="button" class="button primary" data-shop-go>🛒 Einkaufsliste</button><button type="button" class="button ghost" data-order-list>🧾 Bestellliste</button></div>` : '<p class="muted empty-line">Alles über Soll. 👍</p>';
    }
    // Praxis-Besetzung
    const sf = $('#ov-staffing');
    if (sf) {
      sf.innerHTML = S.cities.length ? `<div class="ov-staff">${S.cities.map(c => { const k = S.onDuty.filter(x => x.city_id === c.id).length, m = c.min_staff || 0, low = m && k < m; return `<div class="ov-staff-row ${low ? 'low' : k ? 'ok' : ''}"><span>${esc(c.name)}</span><b>${m ? `${k} von ${m}` : k}</b></div>`; }).join('')}</div>` : '<p class="muted empty-line">Noch keine Städte angelegt.</p>';
    }
    // Meine Ausrüstung
    const me = $('#ov-myequip');
    if (me) {
      const my = S.me?.display_name?.toLowerCase().trim();
      const mine = ['horse', 'carriage', 'weapon'].filter(k => recCan(k, false)).flatMap(k => recsOf(k).filter(r => /einsatz/i.test(r.data.status || '') && String(r.data.recipient || '').toLowerCase().trim() === my));
      const lab = { horse: 'Pferd', carriage: 'Kutsche', weapon: 'Waffe' };
      me.innerHTML = mine.length ? mine.map(r => `<div class="ov-kv"><span>${lab[r.kind]}</span><b>${esc(REC[r.kind].title(r.data))}${r.data.issued_at ? ` <small class="muted">seit ${esc(r.data.issued_at)}</small>` : ''}</b></div>`).join('') : '<p class="muted empty-line">Dir ist gerade nichts ausgegeben.</p>';
    }
  }

  // ───────────── Automatische Hinweise (Einstellungen) ─────────────
  function renderAdminAlerts(body) {
    const st = S.settings || {};
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">HINWEISE</p><h3>Automatische Hinweise</h3></div></div>
      <p class="muted admin-hint">Alle mit dem Recht „Automatische Hinweise erhalten“ bekommen eine Benachrichtigung im Portal (Glocke oben rechts).</p>
      <form id="alert-form" class="alert-form">
        <label class="check-row"><input type="checkbox" name="stock" ${st.alert_stock !== false ? 'checked' : ''}>Lagerartikel fällt unter den Soll-Bestand</label>
        <label class="check-row"><input type="checkbox" name="absence" ${st.alert_absence !== false ? 'checked' : ''}>Jemand trägt eine Abmeldung ein</label>
        <label class="field">Praxis unterbesetzt – Hinweis nach<select class="select-box" name="staff">${[[0, 'aus'], [15, '15 Minuten'], [30, '30 Minuten'], [60, '1 Stunde'], [120, '2 Stunden']].map(([v, l]) => `<option value="${v}" ${Number(st.alert_staff_min ?? 30) === v ? 'selected' : ''}>${l}</option>`).join('')}</select></label>
        <p class="muted admin-hint">Gilt nur für Städte mit Mindestbesetzung (Verwaltung → Einstellungen → Städte & Abmeldung). Pro Unterbesetzung gibt es nur einen Hinweis, bis die Praxis wieder ausreichend besetzt ist.</p>
        <button type="submit" class="button primary">Speichern</button></form></div>
      <div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">KALENDER</p><h3>Erinnerung an Termine</h3></div></div>
      <p class="muted admin-hint">Alle, die Termine sehen dürfen und nicht abgesagt haben, bekommen vorher eine Meldung – auch als Push-Mitteilung aufs Handy, wenn sie das eingeschaltet haben. Wer noch nicht geantwortet hat, wird zusätzlich ans Zu- oder Absagen erinnert.</p>
      <form id="remind-form" class="alert-form"><label class="field">Erinnern<select class="select-box" name="min">${[[0, 'aus'], [15, '15 Minuten vorher'], [30, '30 Minuten vorher'], [60, '1 Stunde vorher'], [120, '2 Stunden vorher'], [180, '3 Stunden vorher'], [1440, '1 Tag vorher']].map(([v, l]) => `<option value="${v}" ${Number(st.event_remind_min ?? 60) === v ? 'selected' : ''}>${l}</option>`).join('')}</select></label>
      <button type="submit" class="button primary">Speichern</button></form></div>`;
    $('#remind-form').addEventListener('submit', async e => {
      e.preventDefault(); const m = Number(new FormData(e.target).get('min')) || 0;
      if (await guarded(() => api.saveRemind(m), m ? 'Erinnerung gespeichert ✓' : 'Erinnerung ausgeschaltet')) S.settings.event_remind_min = m;
    });
    $('#alert-form').addEventListener('submit', async e => {
      e.preventDefault(); const fd = new FormData(e.target);
      const v = [fd.get('stock') === 'on', fd.get('absence') === 'on', Number(fd.get('staff')) || 0];
      if (await guarded(() => api.saveAlertSettings(...v), 'Hinweise gespeichert ✓')) { Object.assign(S.settings, { alert_stock: v[0], alert_absence: v[1], alert_staff_min: v[2] }); }
    });
  }

  // ───────────── Bestellliste ─────────────
  function openOrderList() {
    const numOf = v => { const n = parseFloat(String(v ?? '').replace(',', '.')); return isNaN(n) ? null : n; };
    const normN = x => String(x || '').toLowerCase().replace(/[^a-z0-9äöüß]/g, '');
    const buy = recsOf('price').filter(r => r.data.section === 'Einkauf');
    const priceFor = name => { const n = normN(name); const r = buy.find(x => normN(x.data.name) === n) || buy.find(x => n.includes(normN(x.data.name)) || normN(x.data.name).includes(n)); return r ? Number(r.data.price) || 0 : null; };
    const low = recsOf('pharma_stock').map(r => ({ r, a: numOf(r.data.amount), t: numOf(r.data.target) })).filter(x => x.a !== null && x.t !== null && x.a < x.t);
    if (!low.length) return toast('Nichts unter Soll – keine Bestellung nötig.');
    const canCash = can('pcash_edit');
    modal({
      eyebrow: 'PHARMAZIE', title: 'Bestellliste', submit: canCash ? 'Als Bestellung ins Kassenbuch' : 'Schließen',
      body: `<p class="muted">Alle Artikel unter Soll-Bestand. Mengen kannst du anpassen; 0 = nicht bestellen.</p>
        <div class="table-wrap"><table class="data-table order-table"><thead><tr><th>Artikel</th><th class="right">Bestand</th><th class="right">Soll</th><th class="right">Bestellen</th><th class="right">EK</th><th class="right">Summe</th></tr></thead><tbody>${low.map(x => { const pr = priceFor(x.r.data.name), q = Math.ceil(x.t - x.a); return `<tr><td><b>${esc(x.r.data.name)}</b></td><td class="right">${x.a}</td><td class="right">${x.t}</td><td class="right"><input class="qty-input" type="number" min="0" step="1" name="q_${x.r.id}" data-order-q data-p="${pr ?? ''}" value="${q}"></td><td class="right nowrap">${pr !== null ? money(pr) : '<span class="muted">–</span>'}</td><td class="right nowrap" data-order-sum>${pr !== null ? money(pr * q) : '–'}</td></tr>`; }).join('')}</tbody></table></div>
        <p class="sell-total">Gesamt: <b id="order-total">–</b></p>
        ${canCash ? '<label class="field">Lieferant / Geschäftspartner (optional)<input name="party" maxlength="80" placeholder="z. B. Garcia Farm"></label>' : ''}
        <button type="button" class="button ghost" id="order-copy">Liste kopieren</button>`,
      onSubmit: async fd => {
        if (!canCash) return true;
        const items = low.map(x => ({ name: x.r.data.name, q: Math.max(0, Math.floor(Number(fd.get('q_' + x.r.id)) || 0)), p: priceFor(x.r.data.name) })).filter(x => x.q > 0);
        if (!items.length) { toast('Keine Mengen eingetragen.'); return false; }
        const d = new Date(), dd = `${pad(d.getDate())}.${pad(d.getMonth() + 1)}.`, total = Math.round(items.reduce((s, x) => s + (x.p || 0) * x.q, 0) * 100) / 100;
        const data = { date: dd, staff: S.me.display_name, accepted: S.me.display_name, item: 'Bestellung: ' + items.map(x => `${x.q}x ${x.name}`).join(', '), ordered: true, order_date: dd };
        const party = String(fd.get('party') || '').trim(); if (party) data.party = party; if (total) data.expense = total;
        const ok = await guarded(() => api.saveRecord('pharma_cash', null, data), 'Bestellung im Kassenbuch eingetragen ✓'); if (ok) await reload(); return !!ok;
      }
    });
    const upd = () => { let t = 0; $$('[data-order-q]').forEach(i => { const p = i.dataset.p === '' ? null : Number(i.dataset.p), q = Math.max(0, Number(i.value) || 0), c = i.closest('tr').querySelector('[data-order-sum]'); if (p !== null) { t += p * q; c.textContent = money(p * q); } }); $('#order-total').textContent = money(t); };
    $$('[data-order-q]').forEach(i => i.addEventListener('input', upd)); upd();
    $('#order-copy')?.addEventListener('click', () => { const txt = low.map(x => { const q = Math.max(0, Number($(`[name="q_${x.r.id}"]`)?.value) || 0); return q ? `${q}x ${x.r.data.name}` : ''; }).filter(Boolean).join('\n'); (navigator.clipboard?.writeText ? navigator.clipboard.writeText(txt) : Promise.reject()).then(() => toast('Bestellliste kopiert ✓'), () => toast('Kopieren nicht möglich – bitte markieren.')); });
  }

  // ───────────── Einkaufsliste (aus dem Lager) ─────────────
  const numV = v => { const n = parseFloat(String(v ?? '').replace(',', '.')); return isNaN(n) ? null : n; };
  const normN2 = x => String(x || '').toLowerCase().replace(/[^a-z0-9äöüß]/g, '');
  function buyPrice(name, sid) { const buy = recsOf('price').filter(r => r.data.section === 'Einkauf'), n = normN2(name); const lk = sid && buy.find(x => x.data.stock_id === sid); if (lk) return Number(lk.data.price) || 0; const r = buy.find(x => normN2(x.data.name) === n) || buy.find(x => normN2(x.data.name).length > 2 && (n.includes(normN2(x.data.name)) || normN2(x.data.name).includes(n))); return r ? Number(r.data.price) || 0 : null; }
  function shopItems() { return recsOf('pharma_stock').map(r => { const a = numV(r.data.amount), t = numV(r.data.target); return { r, a, t, miss: a !== null && t !== null ? Math.ceil(t - a) : 0, p: buyPrice(r.data.name, r.id) }; }).filter(x => x.miss > 0).sort((x, y) => (x.a / x.t) - (y.a / y.t)); }
  function shopHtml() {
    const items = shopItems(); if (!items.length) return '';
    const ed = can('pstock_edit'), total = items.reduce((s, x) => s + (x.p || 0) * x.miss, 0), open = S.shopOpen !== false;
    return `<details class="panel shop-panel" ${open ? 'open' : ''} id="shop-panel"><summary class="shop-head"><span class="shop-title">🛒 <b>Einkaufsliste</b> <span class="tag">${items.length} Artikel</span>${total ? `<span class="muted">ca. ${money(total)}</span>` : ''}</span><span class="shop-actions"><button type="button" class="button ghost sm-btn" data-shop-copy>Kopieren</button><button type="button" class="button ghost sm-btn" data-order-list>🧾 Bestellung</button></span></summary>
      <p class="muted admin-hint">Entsteht automatisch aus allen Artikeln unter Soll-Bestand. Mit „Übernehme ich“ sehen die anderen, dass du dich darum kümmerst. „Eingekauft“ bucht die Menge direkt ins Lager${can('pcash_edit') ? ' und auf Wunsch die Ausgabe ins Kassenbuch' : ''}.</p>
      <div class="shop-list">${items.map(x => { const b = x.r.data.buyer, mine = b?.id === S.me.id, pct = Math.max(0, Math.min(100, Math.round(x.a / x.t * 100)));
        return `<div class="shop-row ${b ? 'claimed' : ''}"><div class="shop-main"><b>${esc(x.r.data.name)}</b><small class="muted">Bestand ${x.a} von ${x.t} · <b class="shop-miss">${x.miss} fehlen</b>${x.p !== null ? ` · ca. ${money(x.p * x.miss)}` : ''}</small><span class="shop-bar"><i style="width:${pct}%"></i></span>${b ? `<small class="shop-buyer">🙋 ${mine ? 'Du kümmerst dich darum' : esc(b.name) + ' kauft ein'}${b.at ? ' · seit ' + esc(fmt(new Date(b.at), { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' })) : ''}</small>` : ''}</div>
          ${ed ? `<span class="shop-btns">${!b ? `<button type="button" class="button ghost sm-btn" data-shop-claim="${x.r.id}">🙋 Übernehme ich</button>` : mine || can('pstock_edit') ? `<button type="button" class="button ghost sm-btn" data-shop-unclaim="${x.r.id}">${mine ? 'Doch nicht' : 'Freigeben'}</button>` : ''}<button type="button" class="button primary sm-btn" data-shop-bought="${x.r.id}">✓ Eingekauft</button></span>` : ''}</div>`; }).join('')}</div></details>`;
  }
  async function shopClaim(rid, on) {
    const r = recsOf('pharma_stock').find(x => x.id === rid); if (!r) return;
    const data = { ...r.data }; if (on) data.buyer = { id: S.me.id, name: S.me.display_name, at: new Date().toISOString() }; else delete data.buyer;
    if (await guarded(() => api.saveRecord('pharma_stock', rid, data), on ? 'Eingetragen – die anderen sehen, dass du einkaufst' : 'Freigegeben')) await reload();
  }
  function openShopBought(rid) {
    const x = shopItems().find(i => i.r.id === rid); if (!x) return;
    const cash = can('pcash_edit');
    modal({ eyebrow: 'EINKAUFSLISTE', title: `${x.r.data.name} eingekauft`, submit: 'Ins Lager buchen',
      body: `<p class="muted">Bestand jetzt <b>${x.a}</b>, Soll <b>${x.t}</b>.</p>
        <label class="field">Gekaufte Menge<input type="number" name="qty" min="1" step="1" required value="${x.miss}" id="shop-qty"></label>
        ${cash ? `<label class="check-row"><input type="checkbox" name="cash" id="shop-cash" ${x.p !== null ? 'checked' : ''}>Ausgabe ins Kassenbuch eintragen</label>
        <div class="grid-2" id="shop-cash-fields"><label class="field">Betrag gesamt ($)<input type="number" name="cost" min="0" step="0.01" id="shop-cost" value="${x.p !== null ? (x.p * x.miss).toFixed(2) : ''}"></label><label class="field">Gekauft bei <small class="muted">(optional)</small><input name="party" maxlength="80" placeholder="z. B. Gemischtwarenladen"></label></div>` : ''}`,
      onSubmit: async fd => {
        const q = Math.floor(Number(fd.get('qty')) || 0); if (q <= 0) { toast('Bitte eine Menge eintragen.'); return false; }
        const r = recsOf('pharma_stock').find(y => y.id === rid);
        const ok = await guarded(() => api.stockAdd(rid, q, 'Eingekauft' + (String(fd.get('party') || '').trim() ? ' bei ' + String(fd.get('party')).trim() : ''))); if (!ok) return false;
        if (cash && fd.get('cash')) { const d = new Date(), dd = `${pad(d.getDate())}.${pad(d.getMonth() + 1)}.`, cost = Number(fd.get('cost')) || 0, cd = { date: dd, staff: S.me.display_name, accepted: S.me.display_name, item: `Einkauf: ${q}x ${r.data.name}`, delivered: true, delivery_date: dd, stored: true, paid: true }; const party = String(fd.get('party') || '').trim(); if (party) cd.party = party; if (cost) cd.expense = cost; await guarded(() => api.saveRecord('pharma_cash', null, cd)); }
        toast(`✓ ${q}x ${r.data.name} eingelagert`); await reload(); return true;
      } });
    const upd = () => { const c = $('#shop-cost'), q = Number($('#shop-qty')?.value) || 0; if (c && x.p !== null && !c.dataset.touched) c.value = (x.p * q).toFixed(2); $('#shop-cash-fields')?.classList.toggle('hidden', !$('#shop-cash')?.checked); };
    $('#shop-qty')?.addEventListener('input', upd); $('#shop-cash')?.addEventListener('change', upd); $('#shop-cost')?.addEventListener('input', e => { e.target.dataset.touched = '1'; }); upd();
  }
  // ───────────── Monatsbericht (PDF) ─────────────
  function renderAdminReport(body) {
    const now = new Date(), months = Array.from({ length: 12 }, (_, i) => new Date(now.getFullYear(), now.getMonth() - i, 1));
    const sel = S.reportMonth || `${months[0].getFullYear()}-${pad(months[0].getMonth() + 1)}`;
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">AUSWERTUNG</p><h3>Monatsbericht</h3></div></div>
      <p class="muted admin-hint">Ein PDF für die Direktion: Dienstzeiten je Mitarbeiter${can('pcash_view') ? ', Kassenbuch (Einnahmen, Ausgaben, Saldo)' : ''}${can('psale_view') ? ', Verkäufe' : ''} und Herstellungen des gewählten Monats.</p>
      <div class="toolbar wrap-tools"><select class="select-box" id="report-month">${months.map(m => { const k = `${m.getFullYear()}-${pad(m.getMonth() + 1)}`; return `<option value="${k}" ${k === sel ? 'selected' : ''}>${m.toLocaleDateString('de-DE', { month: 'long', year: 'numeric' })}</option>`; }).join('')}</select><button type="button" class="button primary" data-report-pdf>PDF erstellen</button></div></div>`;
  }
  const monthOfText = (txt, created) => { const m = String(txt || '').match(/^(\d{1,2})\.(\d{1,2})\.?(\d{2,4})?/); if (!m) return null; const y = m[3] ? (m[3].length === 2 ? 2000 + Number(m[3]) : Number(m[3])) : new Date(created).getFullYear(); return `${y}-${pad(Number(m[2]))}`; };
  async function exportMonthPdf(btn) {
    const key = $('#report-month')?.value || S.reportMonth; if (!key) return; S.reportMonth = key;
    const [y, m] = key.split('-').map(Number), from = new Date(y, m - 1, 1), to = new Date(y, m, 1), label = from.toLocaleDateString('de-DE', { month: 'long', year: 'numeric' });
    if (btn) { btn.disabled = true; btn.textContent = 'PDF wird erstellt …'; }
    try {
      const [stats, prod] = await Promise.all([api.dutyStats(from.toISOString(), to.toISOString()).catch(() => []), api.reportProduction(from.toISOString(), to.toISOString()).catch(() => [])]);
      const JsPDF = await pdfLib(), doc = new JsPDF({ unit: 'mm', format: 'a4' }), W = doc.internal.pageSize.getWidth(), now = new Date();
      const green = [38, 92, 72], ink = [30, 40, 36], table = o => (doc.autoTable ? doc.autoTable(o) : window.jspdf.autoTable(doc, o));
      const base = { theme: 'striped', headStyles: { fillColor: green, textColor: 255, fontStyle: 'bold' }, styles: { fontSize: 9, cellPadding: 2, textColor: ink }, alternateRowStyles: { fillColor: [241, 246, 243] }, margin: { left: 14, right: 14 } };
      const eur = n => (Number(n) || 0).toLocaleString('de-DE', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' $';
      const hrs = sec => { const mm = Math.round(sec / 60); return `${Math.floor(mm / 60)} Std. ${pad(mm % 60)} Min.`; };
      let yy = 40;
      const h2 = t => { if (yy > 255) { doc.addPage(); yy = 18; } doc.setFont('helvetica', 'bold'); doc.setFontSize(13); doc.setTextColor(...green); doc.text(t, 14, yy); doc.setFont('helvetica', 'normal'); doc.setTextColor(...ink); yy += 3; };
      const after = () => { yy = doc.lastAutoTable.finalY + 11; };
      doc.setFillColor(...green); doc.rect(0, 0, W, 30, 'F'); doc.setTextColor(255, 255, 255); doc.setFont('helvetica', 'bold'); doc.setFontSize(18); doc.text(`Ärzte Red River – Monatsbericht ${label}`, 14, 14);
      doc.setFont('helvetica', 'normal'); doc.setFontSize(9.5); doc.text(`Erstellt am ${fmt(now, { day: '2-digit', month: '2-digit', year: 'numeric' })} um ${fmt(now, { hour: '2-digit', minute: '2-digit' })} Uhr von ${S.me.display_name}`, 14, 22);
      // Dienst
      const st = (stats || []).filter(x => profileById(x.user_id)).sort((a, b) => b.seconds - a.seconds);
      const tot = st.reduce((s, x) => s + Number(x.seconds), 0);
      h2(`Dienstzeiten (gesamt ${hrs(tot)}, ${st.reduce((s, x) => s + x.shifts, 0)} Schichten)`);
      table({ ...base, startY: yy, head: [['#', 'Mitarbeiter', 'Rang', 'Schichten', 'Dienstzeit']], body: st.length ? st.map((x, i) => [i + 1, nameOf(x.user_id), rankOfP(profileById(x.user_id))?.name || '–', x.shifts, hrs(x.seconds)]) : [['', 'Keine Daten', '', '', '']], columnStyles: { 0: { cellWidth: 10 }, 3: { halign: 'right' }, 4: { halign: 'right' } } }); after();
      // Kasse
      if (can('pcash_view')) {
        const cash = recsOf('pharma_cash').filter(r => monthOfText(r.data.date || r.data.order_date, r.created_at) === key);
        const inc = cash.reduce((s, r) => s + (Number(r.data.income) || 0), 0), exp = cash.reduce((s, r) => s + (Number(r.data.expense) || 0), 0);
        h2(`Kassenbuch – Einnahmen ${eur(inc)} · Ausgaben ${eur(exp)} · Saldo ${eur(inc - exp)}`);
        table({ ...base, startY: yy, head: [['Datum', 'Mitarbeiter', 'Partner', 'Ware / Leistung', 'Einnahme', 'Ausgabe']], body: cash.length ? cash.map(r => [r.data.date || '', r.data.staff || '', r.data.party || '', r.data.item || '', r.data.income ? eur(r.data.income) : '', r.data.expense ? eur(r.data.expense) : '']) : [['', '', '', 'Keine Einträge', '', '']], columnStyles: { 4: { halign: 'right' }, 5: { halign: 'right' } }, styles: { ...base.styles, fontSize: 8 } }); after();
      }
      if (can('psale_view')) {
        const sales = recsOf('pharma_sale').filter(r => monthOfText(r.data.date, r.created_at) === key);
        h2(`Verkäufe (${sales.length})`);
        table({ ...base, startY: yy, head: [['Datum', 'Produkt', 'Menge', 'Käufer', 'Verkäufer', 'Betrag']], body: sales.length ? sales.map(r => [r.data.date || '', r.data.product || '', r.data.qty || '', r.data.buyer || '', r.data.doctor || '', r.data.total ? eur(r.data.total) : '']) : [['', 'Keine Verkäufe', '', '', '', '']], columnStyles: { 2: { halign: 'right' }, 5: { halign: 'right' } } }); after();
      }
      h2(`Herstellungen (${(prod || []).length})`);
      table({ ...base, startY: yy, head: [['Datum', 'Wer', 'Was']], body: (prod || []).length ? prod.map(x => [`${fmt(x.created_at, { day: '2-digit', month: '2-digit' })} ${fmt(x.created_at, { hour: '2-digit', minute: '2-digit' })}`, x.actor, x.detail]) : [['', '', 'Keine Herstellungen erfasst']] }); after();
      const pages = doc.getNumberOfPages(); for (let i = 1; i <= pages; i++) { doc.setPage(i); doc.setFontSize(8); doc.setTextColor(120); doc.text(`Seite ${i} von ${pages}`, W - 14, 290, { align: 'right' }); }
      doc.save(`Monatsbericht_${key}.pdf`); toast('Monatsbericht erstellt ✓');
    } catch (e) { toast('PDF konnte nicht erstellt werden: ' + errMsg(e)); }
    finally { if (btn) { btn.disabled = false; btn.textContent = 'PDF erstellen'; } }
  }

  // ───────────── Schnellsuche ─────────────
  document.addEventListener('keydown', e => {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { const i = $('#gsearch'); if (i) { e.preventDefault(); i.focus(); i.select(); } return; }
    if (e.target?.id !== 'gsearch') return;
    const items = $$('.gs-item');
    if (e.key === 'Escape') { closeSearch(); return; }
    if (e.key === 'Enter') { e.preventDefault(); pickSearch(S.gsSel || 0); return; }
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); if (!items.length) return; S.gsSel = ((S.gsSel || 0) + (e.key === 'ArrowDown' ? 1 : -1) + items.length) % items.length; items.forEach((x, i) => x.classList.toggle('sel', i === S.gsSel)); items[S.gsSel].scrollIntoView({ block: 'nearest' }); }
  });
  document.addEventListener('click', e => { if (!e.target.closest('.gsearch-wrap')) $('#gsearch-results')?.classList.add('hidden'); if (!e.target.closest('.new-wrap')) toggleNewMenu(false); });
  const goQ = (page, fn) => { show(page, null); fn(); renderPage(page); if (location.hash !== '#' + page) history.pushState(null, '', '#' + page); };
  function searchAll(q) {
    q = q.trim().toLowerCase(); if (q.length < 2) return [];
    const hit = (...xs) => xs.filter(Boolean).join(' ').toLowerCase().includes(q), out = [];
    if (can('members_view')) S.profiles.filter(p => ['active', 'invited'].includes(p.status) && hit(p.display_name, p.tg, p.username)).slice(0, 6).forEach(p => out.push({ g: 'Mitglieder', t: p.display_name, s: [rankOfP(p)?.name, p.tg ? 'TG ' + p.tg : ''].filter(Boolean).join(' · '), go: () => openMember(p.id) }));
    if (can('meds_view')) S.meds.filter(m => hit(m.name, m.category, m.effect, m.use)).slice(0, 5).forEach(m => out.push({ g: 'Medikamente', t: m.name, s: m.category || '', go: () => goQ('meds', () => { S.medQ = m.name; }) }));
    if (can('book_view')) S.bookEn.filter(e => hit(e.title, e.treatment, e.symptoms)).slice(0, 5).forEach(e => out.push({ g: 'Lehrbuch', t: e.title, s: S.bookCh.find(c => c.id === e.chapter_id)?.name || '', go: () => goQ('book', () => { S.bookQ = e.title; }) }));
    const recG = [['contact', 'Adressbuch', 'contacts', r => [r.data.rank, r.data.tg ? 'TG ' + r.data.tg : ''].filter(Boolean).join(' · ')], ['partner', 'Adressbuch', 'contacts', r => r.data.contact || ''], ['price', 'Preisliste', 'prices', r => money(r.data.price)], ['pharma_stock', 'Pharmazie-Bestand', 'pharma', r => `${r.data.amount ?? '?'} im Lager`], ['recipe', 'Rezepte', 'pharma', r => 'Rezept'], ['horse', 'Ausrüstung', 'equip', r => r.data.status || ''], ['carriage', 'Ausrüstung', 'equip', r => r.data.status || ''], ['weapon', 'Ausrüstung', 'equip', r => r.data.status || '']];
    recG.forEach(([kind, g, page, sub]) => { if (!recCan(kind, false)) return; recsOf(kind).filter(r => hit(...Object.values(r.data).filter(v => typeof v !== 'object'))).slice(0, 4).forEach(r => out.push({ g, t: REC[kind].title(r.data) || REC[kind].name, s: sub(r), go: () => goQ(page, () => { const t = REC[kind].title(r.data) || ''; S.recQ = { ...S.recQ, [kind]: t }; if (S.sub[page] !== undefined || ['contacts', 'pharma', 'equip'].includes(page)) S.sub[page] = kind; }) })); });
    return out.slice(0, 24);
  }
  function renderSearch() {
    const box = $('#gsearch-results'), q = $('#gsearch')?.value || ''; if (!box) return;
    const res = searchAll(q); S.gsRes = res; S.gsSel = 0;
    if (q.trim().length < 2) { box.classList.add('hidden'); box.innerHTML = ''; return; }
    let last = '';
    box.innerHTML = res.length ? res.map((r, i) => { const head = r.g !== last ? `<div class="gs-group">${esc(r.g)}</div>` : ''; last = r.g; return `${head}<button type="button" class="gs-item ${i === 0 ? 'sel' : ''}" data-gs="${i}"><b>${esc(r.t)}</b>${r.s ? `<small>${esc(r.s)}</small>` : ''}</button>`; }).join('') : '<p class="gs-empty">Nichts gefunden.</p>';
    box.classList.remove('hidden');
  }
  function pickSearch(i) { const r = S.gsRes?.[i]; if (!r) return; closeSearch(); r.go(); }
  function closeSearch() { const i = $('#gsearch'); if (i) { i.value = ''; i.blur(); } $('#gsearch-results')?.classList.add('hidden'); }

  // ───────────── Ausrüstung: Ausgabe / Rückgabe mit Verlauf ─────────────
  const EQUIP = ['horse', 'carriage', 'weapon'];
  const homeStatus = kind => kind === 'horse' ? 'Im Stall' : 'Im Lager';
  const dayStr = () => { const d = new Date(); return `${pad(d.getDate())}.${pad(d.getMonth() + 1)}.${d.getFullYear()}`; };
  function pushHist(data, entry) { const h = Array.isArray(data.history) ? data.history.slice(-29) : []; h.push(entry); return h; }
  function openEquipOut(rid) {
    const r = S.records.find(x => x.id === rid); if (!r) return;
    const people = S.profiles.filter(p => ['active', 'invited'].includes(p.status)).sort((a, b) => a.display_name.localeCompare(b.display_name, 'de'));
    modal({
      eyebrow: 'AUSGABE', title: `${REC[r.kind].title(r.data)} ausgeben`, submit: 'Ausgeben',
      body: `<div class="form-grid"><label class="field full-field">An wen?<input name="who" required maxlength="80" list="dl-eq-people" placeholder="Name eintippen oder auswählen"><datalist id="dl-eq-people">${people.map(p => `<option value="${esc(p.display_name)}">`).join('')}</datalist></label>
        <label class="field full-field">Notiz (optional)<input name="note" maxlength="150" placeholder="z. B. für Patrouille Blackwater"></label></div>`,
      onSubmit: async fd => {
        const who = String(fd.get('who') || '').trim(), note = String(fd.get('note') || '').trim(); if (!who) { toast('Bitte angeben, an wen.'); return false; }
        const me = S.me.display_name, data = { ...r.data, status: 'Im Einsatz', recipient: who, issued_at: dayStr() };
        data[r.kind === 'weapon' ? 'approved_by' : 'issued_by'] = me;
        data.history = pushHist(r.data, { t: 'out', who, by: me, at: new Date().toISOString(), note: note || undefined });
        const ok = await guarded(() => api.saveRecord(r.kind, r.id, data), `Ausgegeben an ${who} ✓`); if (ok) await reload(); return !!ok;
      }
    });
  }
  async function equipBack(rid) {
    const r = S.records.find(x => x.id === rid); if (!r) return;
    const who = r.data.recipient || '', data = { ...r.data, status: homeStatus(r.kind) };
    delete data.recipient; delete data.issued_at; delete data.issued_by; delete data.approved_by;
    data.history = pushHist(r.data, { t: 'back', who, by: S.me.display_name, at: new Date().toISOString() });
    if (await guarded(() => api.saveRecord(r.kind, r.id, data), `${REC[r.kind].title(r.data)} zurückgenommen ✓`)) await reload();
  }
  function showEquipHist(rid) {
    const r = S.records.find(x => x.id === rid); if (!r) return;
    const h = (r.data.history || []).slice().reverse();
    modal({ eyebrow: 'VERLAUF', title: REC[r.kind].title(r.data), submit: 'Schließen', body: h.length ? `<ul class="eq-hist">${h.map(e => `<li><span class="eq-hist-t ${e.t}">${e.t === 'out' ? 'Ausgegeben' : 'Zurück'}</span><span><b>${esc(e.who || '–')}</b>${e.note ? ` · ${esc(e.note)}` : ''}<br><small class="muted">${fmt(e.at, { day: '2-digit', month: '2-digit', year: 'numeric' })} ${fmt(e.at, { hour: '2-digit', minute: '2-digit' })} Uhr · von ${esc(e.by || '–')}</small></span></li>`).join('')}</ul>` : '<p class="muted">Noch kein Verlauf. Er wird ab jetzt bei jeder Ausgabe und Rückgabe geführt.</p>', onSubmit: () => true });
  }

  // ───────────── Pharmazie: Herstellen & Verkauf ─────────────
  async function doProduce(rid, force = false) {
    const r = S.records.find(x => x.id === rid); if (!r) return;
    const n = Math.max(1, Number(S.recipeN?.[rid]) || 1);
    const res = await guarded(() => api.produce(rid, n, force)); if (!res || res === true) return;
    if (!res.ok) {
      const sh = res.short || [], mi = res.missing || [];
      modal({ eyebrow: 'HERSTELLEN', title: sh.length ? 'Nicht genug im Lager' : 'Zutat nicht im Lager', submit: 'Trotzdem herstellen', danger: true,
        body: `${sh.length ? `<p>Für ${n}× ${esc(r.data.name)} reicht der Bestand nicht:</p><ul class="short-list">${sh.map(x => `<li>${esc(x)}</li>`).join('')}</ul>` : ''}${mi.length ? `<p>Diese Zutaten gibt es nicht im Lager – sie können nicht abgezogen werden:</p><ul class="short-list">${mi.map(x => `<li>${esc(x)}</li>`).join('')}</ul><p class="muted">Tipp: Lagerartikel anlegen oder die Zutat im Rezept so schreiben wie im Bestand.</p>` : ''}<p class="muted">„Trotzdem herstellen“ ${sh.length ? 'setzt knappe Zutaten auf 0' : ''}${sh.length && mi.length ? ', ' : ''}${mi.length ? 'überspringt fehlende Zutaten' : ''} und bucht das Produkt trotzdem dazu. Das wird im Protokoll vermerkt.</p>`,
        onSubmit: async () => { await doProduce(rid, true); return true; } });
      return;
    }
    toast(`${res.made}× ${r.data.name} hergestellt ✓${res.skipped?.length ? ` (nicht im Lager: ${res.skipped.join(', ')})` : ''}`);
    S.recipeN = { ...(S.recipeN || {}), [rid]: 0 }; await reload();
  }
  function openSell(pre) {
    const prices = recsOf('price').filter(r => (r.data.section || 'Verkauf') !== 'Einkauf'), stock = recsOf('pharma_stock').slice().sort((a, b) => String(a.data.name).localeCompare(String(b.data.name)));
    const canStock = can('pstock_edit'), canCash = can('pcash_edit'), partners = recsOf('partner').filter(p => Number(p.data.discount) > 0);
    if (!prices.length) return toast('Bitte zuerst Preise in der Preisliste eintragen.');
    const groups = [...new Set(prices.map(r => r.data.section || 'Verkauf'))];
    const first = pre && prices.some(p => p.id === pre) ? pre : prices[0].id;
    const lines = [{ price: first, qty: 1 }];
    let force = false;
    const pr = id => prices.find(p => p.id === id), stOf = l => { const sid = 'stock' in l ? l.stock : pr(l.price)?.data.stock_id; return sid ? stock.find(x => x.id === sid) || null : null; };
    const priceOpts = sel => groups.map(g => `<optgroup label="${esc(g)}">${prices.filter(r => (r.data.section || 'Verkauf') === g).map(r => `<option value="${r.id}" ${r.id === sel ? 'selected' : ''}>${esc(r.data.name)} – ${money(r.data.price)}</option>`).join('')}</optgroup>`).join('');
    const lineHtml = (l, i) => { const st = stOf(l), p = pr(l.price), sid = st?.id || '';
      return `<div class="cart-line" data-cl="${i}"><select class="select-box cl-price" data-cl-price="${i}">${priceOpts(l.price)}</select><input class="cl-qty qty-input" type="number" min="1" max="10000" step="1" value="${l.qty}" data-cl-qty="${i}" aria-label="Menge">
        ${canStock ? `<select class="select-box cl-stock" data-cl-stock="${i}" title="Vom Lager abziehen"><option value="">– kein Lagerabzug –</option>${stock.map(x => `<option value="${x.id}" ${x.id === sid ? 'selected' : ''}>📦 ${esc(x.data.name)} (${esc(x.data.amount ?? '?')})</option>`).join('')}</select>` : `<span class="cl-stock-ro muted">${st ? '📦 ' + esc(st.data.name) : 'kein Lagerabzug'}</span>`}
        <b class="cl-sum">${money((Number(p?.data.price) || 0) * l.qty)}</b>${lines.length > 1 ? `<button type="button" class="icon-button small-icon danger" data-cl-del="${i}" aria-label="Position entfernen">✕</button>` : '<span></span>'}</div>`; };
    const paint = () => {
      const box = $('#cart-lines'); if (!box) return;
      box.innerHTML = lines.map(lineHtml).join('');
      const pa = partners.find(p => p.id === $('#cart-partner')?.value), pct = pa ? Math.min(100, Number(pa.data.discount) || 0) : 0;
      const sub = lines.reduce((a, l) => a + (Number(pr(l.price)?.data.price) || 0) * l.qty, 0), tot = Math.round(sub * (1 - pct / 100) * 100) / 100;
      const need = {}; lines.forEach(l => { const st = stOf(l); if (st) need[st.id] = (need[st.id] || 0) + l.qty; });
      const short = Object.entries(need).map(([k, n]) => { const st = stock.find(x => x.id === k), have = parseFloat(String(st.data.amount ?? '').replace(',', '.')); return !isNaN(have) && have < n ? `${st.data.name}: nur ${have} im Lager, ${n} benötigt` : null; }).filter(Boolean);
      $('#cart-sum').innerHTML = `${pct ? `<span class="muted">Zwischensumme ${money(sub)} · Rabatt ${pct} % (−${money(sub - tot)})</span>` : ''}<span>Gesamt: <b>${money(tot)}</b></span>`;
      const w = $('#cart-warn'); w.innerHTML = short.length ? `⚠ <b>Nicht genug im Lager:</b> ${short.map(esc).join(' · ')}${force ? '<br><b>Nochmal auf „Trotzdem verkaufen“ drücken</b>, um den Bestand auf 0 zu setzen.' : ''}` : ''; w.classList.toggle('hidden', !short.length);
      const sb = $('#modal-submit'); if (sb) sb.textContent = force ? 'Trotzdem verkaufen' : 'Verkauf buchen';
    };
    modal({ eyebrow: 'VERKAUF', title: 'Verkauf buchen', submit: 'Verkauf buchen', wide: true,
      body: `<div id="cart-lines" class="cart-lines"></div><button type="button" class="button ghost sm-btn" data-cl-add>＋ Position</button>
        <div class="form-grid cart-meta"><label class="field">Käufer<input name="buyer" maxlength="80" placeholder="z. B. Sheriff Valentine"></label>
        ${partners.length ? `<label class="field">Partner-Rabatt<select class="select-box" id="cart-partner" name="partner"><option value="">– kein Rabatt –</option>${partners.map(p => `<option value="${p.id}">${esc(p.data.company)} (−${esc(p.data.discount)} %)</option>`).join('')}</select></label>` : ''}
        ${canCash ? '<label class="check-row full-field"><input type="checkbox" name="cash" checked>Als Einnahme ins Kassenbuch buchen</label>' : ''}</div>
        <div class="cart-warn hidden" id="cart-warn"></div><p class="sell-total cart-sum" id="cart-sum"></p>`,
      onSubmit: async fd => {
        const items = lines.map(l => { const o = { price: l.price, qty: Math.floor(l.qty) }; if (canStock && 'stock' in l) o.stock = l.stock || null; return o; });
        if (items.some(x => !x.price || x.qty < 1)) { toast('Bitte bei jeder Position Produkt und Menge angeben.'); return false; }
        const res = await guarded(() => api.sellCart(items, String(fd.get('buyer') || '').trim(), String(fd.get('partner') || '') || null, fd.get('cash') === 'on', force)); if (!res) return false;
        if (res.ok === false) { force = true; paint(); toast('Nicht genug im Lager – bitte prüfen.'); return false; }
        toast(`Verkauf gebucht: ${money(res.total)}${res.discount ? ` (−${res.discount} %)` : ''} ✓`); await reload(); return true;
      } });
    const box = $('#cart-lines');
    box.addEventListener('change', e => { const t = e.target; if (t.dataset.clPrice) { const l = lines[+t.dataset.clPrice]; l.price = t.value; delete l.stock; } else if (t.dataset.clStock !== undefined) { lines[+t.dataset.clStock].stock = t.value || null; } force = false; paint(); });
    box.addEventListener('input', e => { const t = e.target; if (t.dataset.clQty === undefined) return; lines[+t.dataset.clQty].qty = Math.max(1, Math.floor(Number(t.value) || 1)); force = false; const sel = t.selectionStart; paint(); const ni = $(`[data-cl-qty="${t.dataset.clQty}"]`); if (ni) { ni.focus(); try { ni.setSelectionRange(sel, sel); } catch { } } });
    box.addEventListener('click', e => { const b = e.target.closest('[data-cl-del]'); if (!b) return; e.stopPropagation(); lines.splice(+b.dataset.clDel, 1); force = false; paint(); });
    $('[data-cl-add]')?.addEventListener('click', e => { e.stopPropagation(); lines.push({ price: prices[0].id, qty: 1 }); paint(); });
    $('#cart-partner')?.addEventListener('change', paint);
    paint();
  }

  // ───────────── Dienststatistik ─────────────
  const statRange = () => {
    const now = new Date(), r = S.statRange || 'week', sod = d => { const x = new Date(d); x.setHours(0, 0, 0, 0); return x; };
    if (r === 'custom') { const f = S.statFrom ? new Date(S.statFrom + 'T00:00') : sod(now), t = S.statTo ? new Date(S.statTo + 'T23:59:59') : now; return [f, t]; }
    if (r === 'week' || r === 'lastweek') { const m = sod(now); m.setDate(m.getDate() - ((m.getDay() + 6) % 7)); if (r === 'week') return [m, now]; const f = new Date(m); f.setDate(f.getDate() - 7); return [f, m]; }
    if (r === 'month') return [new Date(now.getFullYear(), now.getMonth(), 1), now];
    if (r === 'lastmonth') return [new Date(now.getFullYear(), now.getMonth() - 1, 1), new Date(now.getFullYear(), now.getMonth(), 1)];
    const f = sod(now); f.setDate(f.getDate() - 29); return [f, now];
  };
  async function loadDutyStats() {
    const [f, t] = statRange(), key = f.toISOString() + t.toISOString();
    S.statKey = key; S.dstats = null; renderDutyStats(true);
    try { const rows = await api.dutyStats(f.toISOString(), t.toISOString()); if (S.statKey === key) { S.dstats = rows || []; renderDutyStats(true); } }
    catch (e) { const el = $('#dstats-body'); if (el) el.innerHTML = `<div class="panel"><p class="muted">Statistik konnte nicht geladen werden: ${esc(errMsg(e))}</p></div>`; }
  }
  function renderDutyStats(fromLoad = false) {
    const el = $('#dstats-body'); if (!el) return;
    if (!fromLoad) return loadDutyStats();
    const r = S.statRange || 'week', days = Number(S.statIdle || 14), [f, t] = statRange();
    const opts = [['week', 'Diese Woche'], ['lastweek', 'Letzte Woche'], ['month', 'Dieser Monat'], ['lastmonth', 'Letzter Monat'], ['30', 'Letzte 30 Tage'], ['custom', 'Eigener Zeitraum']];
    const head = `<div class="toolbar wrap-tools rec-tools"><select class="select-box" id="stat-range">${opts.map(([k, l]) => `<option value="${k}" ${k === r ? 'selected' : ''}>${l}</option>`).join('')}</select>${r === 'custom' ? `<input type="date" class="select-box" id="stat-from" value="${esc(S.statFrom || '')}"><input type="date" class="select-box" id="stat-to" value="${esc(S.statTo || '')}">` : ''}<span class="pill muted-pill">${fmt(f.toISOString(), { day: '2-digit', month: '2-digit' })} – ${fmt(new Date(t - 1).toISOString(), { day: '2-digit', month: '2-digit' })}</span></div>`;
    if (!S.dstats) { el.innerHTML = head + '<div class="panel"><p class="muted empty-line">Lade Statistik …</p></div>'; return; }
    const rows = S.dstats.filter(x => profileById(x.user_id)).sort((a, b) => b.seconds - a.seconds || nameOf(a.user_id).localeCompare(nameOf(b.user_id), 'de'));
    const total = rows.reduce((s, x) => s + Number(x.seconds), 0), active = rows.filter(x => x.seconds > 0).length, max = Math.max(1, ...rows.map(x => Number(x.seconds)));
    const h = sec => { const m = Math.round(sec / 60); return `${Math.floor(m / 60)} Std. ${pad(m % 60)} Min.`; };
    const now = Date.now(), idle = rows.filter(x => !isAbsent(profileById(x.user_id)) && (!x.last_duty || now - new Date(x.last_duty) > days * 864e5)).sort((a, b) => (a.last_duty ? new Date(a.last_duty) : 0) - (b.last_duty ? new Date(b.last_duty) : 0));
    el.innerHTML = head + `<div class="admin-user-stats cash-stats"><article class="panel admin-user-stat"><span>Dienstzeit gesamt</span><b>${h(total)}</b></article><article class="panel admin-user-stat"><span>Im Dienst gewesen</span><b>${active} von ${rows.length}</b></article><article class="panel admin-user-stat"><span>Schichten</span><b>${rows.reduce((s, x) => s + x.shifts, 0)}</b></article><article class="panel admin-user-stat"><span>Inaktiv (> ${days} Tage)</span><b class="${idle.length ? 'neg' : ''}">${idle.length}</b></article></div>
      <div class="panel table-panel med-group"><div class="med-group-head"><h3>Dienstzeiten</h3></div><div class="table-wrap"><table class="data-table rec-table stat-table"><thead><tr><th>Mitglied</th><th>Dienstzeit</th><th>Schichten</th><th>Ø je Schicht</th><th>Zuletzt im Dienst</th></tr></thead><tbody>${rows.map(x => { const p = profileById(x.user_id); return `<tr class="${x.seconds ? '' : 'row-done'}"><td data-l=""><button type="button" class="member-name" data-member="${p.id}">${avatar(p)}<span><b>${esc(p.display_name)}</b>${absentHint(p)}</span></button></td><td data-l="Dienstzeit"><div class="stat-bar"><i style="width:${Math.round(Number(x.seconds) / max * 100)}%"></i></div><b>${h(x.seconds)}</b></td><td data-l="Schichten">${x.shifts}</td><td data-l="Ø je Schicht">${x.shifts ? h(x.seconds / x.shifts) : '–'}</td><td data-l="Zuletzt">${x.last_duty ? rel(x.last_duty) : '<span class="muted">noch nie</span>'}</td></tr>`; }).join('') || '<tr><td colspan="5" class="empty-cell">Keine Mitglieder.</td></tr>'}</tbody></table></div></div>
      <div class="panel table-panel med-group"><div class="med-group-head"><h3>Länger nicht im Dienst</h3><select class="select-box" id="stat-idle">${[7, 14, 21, 30].map(n => `<option value="${n}" ${n === days ? 'selected' : ''}>mehr als ${n} Tage</option>`).join('')}</select></div>${idle.length ? `<div class="idle-list">${idle.map(x => { const p = profileById(x.user_id); return `<button type="button" class="duty-person" data-member="${p.id}">${avatar(p)}<span><b>${esc(p.display_name)}</b><small>${x.last_duty ? `zuletzt ${rel(x.last_duty)}` : 'noch nie im Dienst'}${p.tg ? ' · TG ' + esc(p.tg) : ''}</small></span></button>`; }).join('')}</div>` : '<p class="muted empty-line">Alle waren in diesem Zeitraum im Dienst. 👍</p>'}<p class="muted admin-hint">Abgemeldete Mitglieder werden hier nicht aufgeführt.</p></div>`;
  }

  // ───────────── Menü „Zusammenarbeit“ sortieren ─────────────
  // ───────────── Charakterbild ─────────────
  async function pickAvatar() {
    const inp = document.createElement('input'); inp.type = 'file'; inp.accept = 'image/*';
    inp.onchange = async () => {
      const f = inp.files?.[0]; if (!f) return;
      if (!/^image\//.test(f.type)) return toast('Bitte ein Bild auswählen.');
      if (f.size > 15 * 1024 * 1024) return toast('Das Bild ist zu groß (max. 15 MB vor dem Verkleinern).');
      try {
        const img = await new Promise((res, rej) => { const i = new Image(); i.onload = () => res(i); i.onerror = () => rej(new Error('Bild konnte nicht gelesen werden.')); i.src = URL.createObjectURL(f); });
        const S2 = Math.max(320, Math.min(1080, Math.min(img.naturalWidth, img.naturalHeight))), c = document.createElement('canvas'); c.width = S2; c.height = S2; const g = c.getContext('2d'); g.imageSmoothingEnabled = true; g.imageSmoothingQuality = 'high';
        const m = Math.min(img.naturalWidth, img.naturalHeight); g.fillStyle = '#0b1118'; g.fillRect(0, 0, S2, S2);
        g.drawImage(img, (img.naturalWidth - m) / 2, (img.naturalHeight - m) / 2, m, m, 0, 0, S2, S2);
        const blob = await new Promise(r => c.toBlob(r, 'image/jpeg', 0.9));
        const url = await guarded(() => api.uploadAvatar(blob), 'Charakterbild gespeichert ✓'); if (!url) return;
        S.me.avatar_url = url; const pr = profileById(S.me.id); if (pr) pr.avatar_url = url; renderIdentity(); renderPage(S.page);
      } catch (e) { toast(errMsg(e)); }
    };
    inp.click();
  }
  // ───────────── Urkunden ─────────────
  function openCertEditor(uid) {
    const p = profileById(uid); if (!p) return;
    const rk = rankOfP(p), quals = QUALS.filter(([k]) => p[k] && k !== 'oath');
    const kinds = [['promo', `Beförderung${rk ? ' zum ' + rk.name : ''}`], ['oath', 'Ablegung des ärztlichen Eides'], ...quals.map(([k, , l]) => ['q_' + k, 'Fachbereich ' + l]), ['free', 'Eigener Text']];
    modal({ eyebrow: 'URKUNDE', title: 'Urkunde für ' + p.display_name, submit: '🏅 PDF erstellen',
      body: `<label class="field">Anlass<select class="select-box" name="kind">${kinds.map(([k, l]) => `<option value="${k}">${esc(l)}</option>`).join('')}</select></label>
        <label class="field">Rang / Titel <small class="muted">(bei Beförderung)</small><select class="select-box" name="rank">${S.ranks.map(r => `<option value="${esc(r.name)}" ${rk && rk.id === r.id ? 'selected' : ''}>${esc(r.name)}</option>`).join('')}</select></label>
        <label class="field">Eigener Text <small class="muted">(nur bei „Eigener Text“)</small><input name="free" maxlength="140" placeholder="z. B. für außergewöhnlichen Einsatz beim Brand in Valentine"></label>
        <div class="form-grid"><label class="field">Ort<input name="place" maxlength="40" value="Valentine"></label><label class="field">Datum<input name="date" type="date" value="${todayStr()}"></label></div>
        <div class="form-grid"><label class="field">Unterschrift 1<input name="sig1" maxlength="60" value="${esc(S.me.display_name)}"></label><label class="field">Funktion<input name="role1" maxlength="60" value="${esc(roleLabel(S.me))}"></label></div>
        <div class="form-grid"><label class="field">Unterschrift 2 <small class="muted">(optional)</small><input name="sig2" maxlength="60"></label><label class="field">Funktion<input name="role2" maxlength="60" placeholder="z. B. Direktor"></label></div>`,
      onSubmit: async fd => {
        const kind = String(fd.get('kind')), rank = String(fd.get('rank') || ''), q = quals.find(([k]) => 'q_' + k === kind);
        const line = kind === 'promo' ? ['in Anerkennung der geleisteten Dienste', 'zum', rank, 'ernannt wurde.'] : kind === 'oath' ? ['vor den Ärzten Red River', 'den', 'Ärztlichen Eid', 'abgelegt und sich verpflichtet hat, jedem Hilfesuchenden beizustehen.'] : q ? ['die Ausbildung im Fachbereich', '', q[2], 'erfolgreich abgeschlossen hat.'] : ['', 'für', String(fd.get('free') || '').trim() || 'besondere Verdienste', 'ausgezeichnet wurde.'];
        try { await certPdf(p, line, String(fd.get('place') || ''), String(fd.get('date') || todayStr()), [[fd.get('sig1'), fd.get('role1')], [fd.get('sig2'), fd.get('role2')]]); } catch (e) { toast('PDF konnte nicht erstellt werden: ' + errMsg(e)); return false; }
        api.certLog(p.id, (kind === 'promo' ? 'Beförderung: ' + rank : kind === 'oath' ? 'Eid' : q ? 'Fachbereich ' + q[2] : 'Urkunde') ).catch(() => {});
        S.fileData = null; return true;
      } });
  }
  async function certPdf(p, line, place, date, sigs) {
    const JsPDF = await pdfLib(); const doc = new JsPDF({ orientation: 'landscape', unit: 'mm', format: 'a4' });
    const W = 297, H = 210, ink = [52, 36, 20], gold = [150, 112, 48], red = [130, 24, 30];
    doc.setFillColor(244, 233, 207); doc.rect(0, 0, W, H, 'F');
    for (let i = 0; i < 60; i++) { doc.setFillColor(232 + (i % 3) * 3, 218 + (i % 4) * 2, 186); doc.circle((i * 53) % W, (i * 37) % H, 18 + (i % 5) * 4, 'F'); }
    doc.setFillColor(244, 233, 207); doc.rect(14, 14, W - 28, H - 28, 'F');
    doc.setDrawColor(...gold); doc.setLineWidth(1.6); doc.rect(10, 10, W - 20, H - 20); doc.setLineWidth(0.4); doc.rect(14, 14, W - 28, H - 28);
    [[14, 14], [W - 14, 14], [14, H - 14], [W - 14, H - 14]].forEach(([x, y]) => { doc.setFillColor(...gold); doc.circle(x, y, 2.2, 'F'); });
    doc.setTextColor(...gold); doc.setFont('times', 'normal'); doc.setFontSize(11); doc.text('ÄRZTE RED RIVER  ·  NEW HANOVER  ·  GEGRÜNDET 1899', W / 2, 30, { align: 'center' });
    doc.setTextColor(...ink); doc.setFont('times', 'bolditalic'); doc.setFontSize(46); doc.text('Urkunde', W / 2, 52, { align: 'center' });
    doc.setDrawColor(...gold); doc.setLineWidth(0.5); doc.line(W / 2 - 55, 58, W / 2 + 55, 58);
    doc.setFont('times', 'italic'); doc.setFontSize(15); doc.text('Hiermit wird bekundet, dass', W / 2, 72, { align: 'center' });
    doc.setFont('times', 'bold'); doc.setFontSize(30); doc.text(p.display_name, W / 2, 88, { align: 'center' });
    doc.setFont('times', 'italic'); doc.setFontSize(15); if (line[0]) doc.text(line[0], W / 2, 102, { align: 'center' });
    if (line[1]) doc.text(line[1], W / 2, 111, { align: 'center' });
    doc.setFont('times', 'bold'); doc.setFontSize(24); doc.setTextColor(...red); doc.text(doc.splitTextToSize(line[2], W - 80), W / 2, line[1] ? 124 : 118, { align: 'center' });
    doc.setTextColor(...ink); doc.setFont('times', 'italic'); doc.setFontSize(15); if (line[3]) doc.text(doc.splitTextToSize(line[3], W - 80), W / 2, 136, { align: 'center' });
    const dt = new Date(date + 'T12:00:00'); doc.setFontSize(12); doc.text(`${place || 'New Hanover'}, den ${dt.toLocaleDateString('de-DE', { day: 'numeric', month: 'long' })} 1899`, W / 2, 150, { align: 'center' });
    const ss = sigs.filter(([n]) => String(n || '').trim()); const xs = ss.length === 2 ? [80, W - 80] : [W / 2];
    ss.forEach(([n, r], i) => { const x = xs[i]; doc.setDrawColor(...ink); doc.setLineWidth(0.3); doc.line(x - 40, 175, x + 40, 175); doc.setFont('times', 'bolditalic'); doc.setFontSize(16); doc.text(String(n), x, 172, { align: 'center' }); doc.setFont('times', 'normal'); doc.setFontSize(10); doc.text(String(r || ''), x, 181, { align: 'center' }); });
    const sx = ss.length === 2 ? W / 2 : W - 62, sy = 172; doc.setFillColor(...red); doc.circle(sx, sy, 14, 'F'); doc.setDrawColor(240, 210, 150); doc.setLineWidth(0.6); doc.circle(sx, sy, 11.5); doc.setTextColor(250, 230, 190); doc.setFont('times', 'bold'); doc.setFontSize(11); doc.text('ÄRR', sx, sy + 1.5, { align: 'center' }); doc.setFontSize(5.5); doc.text('RED RIVER', sx, sy + 6, { align: 'center' });
    doc.save(`Urkunde_${p.display_name.replace(/[^\wÄÖÜäöüß -]/g, '').replace(/\s+/g, '_')}.pdf`);
  }
  // ───────────── Diagnose-Hilfe ─────────────
  const normTxt = x => String(x || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/ß/g, 'ss');
  const URG = { high: ['🔴', 'Sofort behandeln'], mid: ['🟡', 'Bald behandeln'], low: ['🟢', 'Harmlos'] };
  const DIAG_CHIPS = ['Blutung', 'Schusswunde', 'Bruch', 'Bewusstlos', 'Fieber', 'Husten', 'Vergiftung', 'Schlangenbiss', 'Verbrennung', 'Kopfschmerzen', 'Bauchschmerzen', 'Übelkeit', 'Schwindel', 'Prellung'];
  const DEF_SYN = [['blutung', 'blutet', 'blut', 'bluten', 'blutende'], ['bauchschmerzen', 'bauchweh', 'magenschmerzen', 'bauch'], ['fieber', 'fiebrig', 'temperatur'], ['bewusstlos', 'ohnmacht', 'ohnmachtig', 'bewusstlosigkeit'], ['bruch', 'gebrochen', 'fraktur', 'knochenbruch'], ['schuss', 'schusswunde', 'angeschossen', 'kugel', 'streifschuss']];
  const synGroups = () => { const g = S.settings?.diag_synonyms; return (Array.isArray(g) && g.length ? g : DEF_SYN).map(x => (Array.isArray(x) ? x : []).map(normTxt).filter(Boolean)).filter(x => x.length); };
  const lev = (a, b) => { if (Math.abs(a.length - b.length) > 2) return 9; const d = Array.from({ length: a.length + 1 }, (_, i) => [i, ...Array(b.length).fill(0)]); for (let j = 1; j <= b.length; j++) d[0][j] = j; for (let i = 1; i <= a.length; i++) for (let j = 1; j <= b.length; j++) d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1)); return d[a.length][b.length]; };
  const stemOf = w => w.length > 6 ? w.slice(0, -2) : w.length > 4 ? w.slice(0, -1) : w;
  function wordForms(w) {
    const out = new Set([w, stemOf(w)]);
    synGroups().forEach(g => { if (g.some(x => x === w || stemOf(x) === stemOf(w) || (w.length > 4 && x.startsWith(stemOf(w))))) g.forEach(x => { out.add(x); out.add(stemOf(x)); }); });
    return [...out].filter(x => x.length > 2);
  }
  function fuzzyIn(text, forms) {
    if (forms.some(f => text.includes(f))) return 1;
    const toks = text.split(/[^a-z0-9]+/).filter(t => t.length > 3);
    return forms.some(f => f.length > 4 && toks.some(t => lev(f, t.slice(0, f.length + 1)) <= (f.length > 7 ? 2 : 1))) ? 0.6 : 0;
  }
  function diagnose(q) {
    const words = normTxt(q).split(/[\s,;/+]+/).map(w => w.trim()).filter(w => w.length > 2); if (!words.length) return { words, res: [] };
    const forms = words.map(wordForms);
    const isTierChapter = c => /tier|pferd|hund/i.test(c?.name || '') && !/verletzungen durch tiere|pferdetritt/i.test(c?.name || '');
    const res = S.bookEn.map(e => {
      const sym = normTxt(e.symptoms), tit = normTxt(e.title), rest = normTxt(e.treatment + ' ' + e.aftercare);
      let score = 0, hits = 0;
      forms.forEach(f => { const a = fuzzyIn(sym, f), b = fuzzyIn(tit, f), c = fuzzyIn(rest, f); const sc = Math.max(a * 3, b * 2.5, c * 0.8); if (sc > 0) { score += sc; hits++; } });
      if (S.diagPatient === 'tier' && !isTierChapter(S.bookCh.find(c => c.id === e.chapter_id))) score *= 0.6;
      return { e, score: score + (hits === words.length && words.length > 1 ? 2 : 0) + (e.urgency === 'high' ? 0.5 : 0), hits };
    }).filter(x => x.score > 0.7).sort((a, b) => b.score - a.score || b.hits - a.hits).slice(0, 6);
    const ur = { high: 0, mid: 1, low: 2 };
    res.sort((a, b) => (b.hits - a.hits) || ((ur[a.e.urgency] ?? 1.5) - (ur[b.e.urgency] ?? 1.5)) || b.score - a.score);
    return { words, res };
  }
  const priceFor = name => { const n = normTxt(name).replace(/[^a-z0-9]/g, ''); if (n.length < 3) return null; const ps = recsOf('price').filter(r => (r.data.section || 'Verkauf') !== 'Einkauf'); return ps.find(r => normTxt(r.data.name).replace(/[^a-z0-9]/g, '') === n) || ps.find(r => { const m = normTxt(r.data.name).replace(/[^a-z0-9]/g, ''); return m.length > 3 && (m.includes(n) || n.includes(m)); }) || null; };
  const treatPrice = e => { const ws = normTxt(e.title).split(/[^a-z0-9]+/).filter(w => w.length > 4).map(stemOf); if (!ws.length) return null; return recsOf('price').find(r => (r.data.section || '') === 'Behandlung' && ws.some(w => normTxt(r.data.name).includes(w))) || null; };
  function stepsOf(text) {
    const lines = String(text || '').split('\n').map(l => l.trim()).filter(Boolean); const out = [];
    lines.forEach(l => { if (/^(\d+[.)]|[-•*])\s*/.test(l)) out.push({ t: l.replace(/^(\d+[.)]|[-•*])\s*/, ''), sub: [] }); else if (/^(➔|->|→)/.test(l) && out.length) out[out.length - 1].sub.push(l.replace(/^(➔|->|→)\s*/, '')); else if (!/:$/.test(l)) out.push({ t: l, sub: [] }); });
    return out.slice(0, 20);
  }
  function diagHeadHtml() {
    const pt = S.diagPatient || 'mensch', chips = DIAG_CHIPS.map(c => { const on = normTxt(S.diagQ || '').split(/[\s,]+/).includes(normTxt(c)); return `<button type="button" class="chip-btn ${on ? 'active' : ''}" data-diag-chip="${esc(c)}">${esc(c)}</button>`; }).join('');
    return `<div class="diag-pt">${[['mensch', '🧍 Mensch'], ['native', '🪶 Native'], ['tier', '🐎 Tier']].map(([k, l]) => `<button type="button" class="chip-btn ${pt === k ? 'active' : ''}" data-diag-pt="${k}">${l}</button>`).join('')}${can('book_edit') ? '<button type="button" class="text-action diag-syn" data-diag-syn>Wortliste bearbeiten</button>' : ''}</div><div class="chip-row diag-chips">${chips}</div>`;
  }
  function diagHtml(q) {
    const pt = S.diagPatient || 'mensch', meds = S.meds || [];
    let hint = '';
    if (pt === 'native') { const n = recsOf('notice').find(r => /native/i.test(r.data.title || '') || /native/i.test(r.data.text || '')); hint = `<div class="mr-banner diag-note"><span>🪶 <b>Natives:</b> ${esc(n ? n.data.text : 'Nicht mit einer Spritze aufwecken, sondern mit Riechsalz. Keine Medikation mit Alkohol, sondern Kräutermedizin.')}</span></div>`; }
    if (pt === 'tier') { const vets = S.onDuty.map(d => profileById(d.user_id)).filter(p => p?.qual_vet); hint = `<div class="mr-banner diag-note"><span>🐎 <b>Tierbehandlung</b> nur durch Ärzte mit Fachbereich Tierarzt. ${vets.length ? 'Gerade im Dienst: ' + vets.map(p => esc(p.display_name)).join(', ') : 'Gerade ist kein Tierarzt im Dienst.'}</span></div>`; }
    if (!q.trim()) return hint + '<p class="muted diag-hint">Beschwerden eingeben oder oben anklicken – die passenden Lehrbuch-Einträge erscheinen hier, die dringendsten zuerst.</p>';
    const { words, res } = diagnose(q); if (!res.length) return hint + '<p class="muted diag-hint">Keine passenden Einträge gefunden. Probiere andere Wörter.</p>';
    const canSell = can('psale_edit') && recsOf('price').length;
    return hint + res.map(({ e, hits }) => {
      const ch = S.bookCh.find(c => c.id === e.chapter_id), u = URG[e.urgency];
      let mm = meds.filter(m => m.name && normTxt(e.treatment + ' ' + e.aftercare).includes(normTxt(m.name).split(/[ |]/)[0])).slice(0, 6);
      const medChip = m => { const pr = priceFor(m.name), bad = pt === 'native' && m.natives === 'no', good = pt === 'native' && m.natives === 'yes'; return `<span class="diag-med ${bad ? 'bad' : ''}"><button type="button" class="tag" data-med-view="${m.id}">💊 ${esc(m.name)}${bad ? ' · ✗ nicht für Natives' : good ? ' · ✓ für Natives' : ''}</button>${canSell && pr && !bad ? `<button type="button" class="tag sell-chip" data-sell-pre="${pr.id}" title="Verkauf buchen: ${esc(pr.data.name)} (${money(pr.data.price)})">＄ ${money(pr.data.price)}</button>` : ''}</span>`; };
      if (pt === 'native') mm = mm.sort((a, b) => (a.natives === 'no') - (b.natives === 'no'));
      const tp = canSell ? treatPrice(e) : null, steps = stepsOf(e.treatment), open = S.diagRun === e.id;
      const txt = normTxt(e.treatment + ' ' + e.aftercare), medNames = mm.map(m => normTxt(m.name));
      const extra = canSell ? recsOf('price').filter(r => (r.data.section || 'Verkauf') === 'Verkauf' && r.data.name && normTxt(r.data.name).length > 3 && txt.includes(normTxt(r.data.name).split(/[ (/]/)[0]) && !medNames.some(n => n.includes(normTxt(r.data.name).split(/[ (/]/)[0]))).slice(0, 4) : [];
      return `<div class="diag-card ${e.urgency ? 'u-' + e.urgency : ''}"><div class="diag-top">${u ? `<span class="tag urg-${e.urgency}">${u[0]} ${u[1]}</span>` : ''}<b>${esc(e.title)}</b><span class="tag">${hits}/${words.length} passend</span>${ch ? `<small class="muted">${esc(ch.name)}</small>` : ''}</div>${e.symptoms ? `<p><small class="muted">Symptome:</small> ${esc(e.symptoms)}</p>` : ''}
        ${open ? `<div class="diag-steps"><p class="eyebrow">BEHANDLUNG – ZUM ABHAKEN</p>${steps.map((st, i) => `<label class="check-row diag-step"><input type="checkbox" data-step="${e.id}:${i}" ${(S.diagDone?.[e.id] || []).includes(i) ? 'checked' : ''}><span><b>${esc(st.t)}</b>${st.sub.length ? `<small>${st.sub.map(esc).join('<br>')}</small>` : ''}</span></label>`).join('') || `<p>${esc(e.treatment || 'Keine Behandlung hinterlegt.')}</p>`}${e.aftercare ? `<p><small class="muted">Nachsorge:</small> ${esc(e.aftercare)}</p>` : ''}</div>` : (e.treatment ? `<p><small class="muted">Behandlung:</small> ${esc(e.treatment.length > 260 ? e.treatment.slice(0, 260) + ' …' : e.treatment)}</p>` : '')}
        ${mm.length || extra.length ? `<p class="diag-meds">${mm.map(medChip).join(' ')}${extra.map(r => `<button type="button" class="tag sell-chip" data-sell-pre="${r.id}">＄ ${esc(r.data.name)} · ${money(r.data.price)}</button>`).join(' ')}</p>` : ''}
        <div class="diag-actions"><button type="button" class="button ${open ? 'ghost' : 'primary'} sm-btn" data-diag-run="${e.id}">${open ? 'Checkliste schließen' : '▶ Behandlung starten'}</button>${tp ? `<button type="button" class="button ghost sm-btn" data-sell-pre="${tp.id}">＄ ${esc(tp.data.name)} · ${money(tp.data.price)}</button>` : ''}<button type="button" class="text-action" data-diag-open="${e.id}">Im Lehrbuch öffnen →</button></div></div>`;
    }).join('');
  }
  function renderDiag() { const h = $('#diag-head'); if (h) h.innerHTML = diagHeadHtml(); const b = $('#diag-results'); if (b) b.innerHTML = diagHtml(S.diagQ || ''); }
  function openSynEditor() {
    const txt = synGroups().map(g => g.join(', ')).join('\n');
    modal({ eyebrow: 'DIAGNOSE-HILFE', title: 'Wörter mit gleicher Bedeutung', submit: 'Speichern',
      body: `<p class="muted admin-hint">Eine Zeile pro Gruppe, Wörter mit Komma trennen. Sucht jemand nach einem Wort, werden alle Wörter seiner Gruppe mitgesucht. Beispiel: <i>bauchschmerzen, bauchweh, magenschmerzen</i></p><label class="field"><textarea name="syn" rows="14">${esc(txt)}</textarea></label>`,
      onSubmit: async fd => { const list = String(fd.get('syn') || '').split('\n').map(l => l.split(',').map(w => w.trim().toLowerCase()).filter(Boolean).slice(0, 30)).filter(g => g.length > 1).slice(0, 200); const ok = await guarded(() => api.saveSynonyms(list), 'Wortliste gespeichert ✓'); if (ok === false) return false; S.settings.diag_synonyms = list; renderDiag(); return true; } });
  }
  // ───────────── Inventur ─────────────
  function openInventory() {
    const items = recsOf('pharma_stock').slice().sort((a, b) => String(a.data.name).localeCompare(String(b.data.name), 'de'));
    modal({ eyebrow: 'PHARMAZIE', title: 'Inventur', submit: 'Inventur buchen', wide: true,
      body: `<p class="muted admin-hint">Trage bei jedem gezählten Artikel die tatsächliche Menge ein. Leere Felder werden nicht verändert. Beim Buchen wird der Bestand auf die gezählte Menge gesetzt und die Inventur mit allen Abweichungen gespeichert.</p>
        <label class="search-box"><span>⌕</span><input data-inv-search placeholder="Artikel suchen …"></label>
        <div class="inv-table"><div class="inv-row inv-headr"><span>Artikel</span><span>Bestand</span><span>Gezählt</span><span>Abweichung</span></div>${items.map(r => `<div class="inv-row" data-inv-name="${esc(normTxt(r.data.name))}"><span>${esc(r.data.name)}${r.data.target ? `<small class="muted"> · Soll ${esc(r.data.target)}</small>` : ''}</span><span>${esc(r.data.amount || '0')}</span><span><input class="inv-in" name="inv_${r.id}" inputmode="decimal" data-inv-id="${r.id}" data-inv-before="${esc(r.data.amount || '0')}" autocomplete="off"></span><span class="inv-diff" id="invd_${r.id}"></span></div>`).join('')}</div>
        <label class="field">Notiz <small class="muted">(optional)</small><input name="note" maxlength="500" placeholder="z. B. Monatsinventur Valentine"></label><p class="muted" id="inv-sum">Noch nichts gezählt.</p>`,
      onSubmit: async fd => {
        const its = items.map(r => ({ id: r.id, counted: String(fd.get('inv_' + r.id) || '').trim().replace(',', '.') })).filter(x => x.counted !== '');
        if (!its.length) { toast('Bitte mindestens einen Artikel zählen.'); return false; }
        if (its.some(x => isNaN(Number(x.counted)))) { toast('Bitte nur Zahlen eintragen.'); return false; }
        const ok = await guarded(() => api.inventorySave(its, String(fd.get('note') || '').trim()), `Inventur gebucht: ${its.length} Artikel`); if (ok === false) return false; await reload(); return true;
      } });
  }
  async function showInventories() {
    let list = []; try { list = await api.inventories(); } catch (e) { return toast(errMsg(e)); }
    modal({ eyebrow: 'PHARMAZIE', title: 'Frühere Inventuren', submit: null, wide: true,
      body: list.length ? list.map(iv => { const dev = (iv.items || []).filter(x => Number(x.diff)); return `<details class="inv-hist"><summary><b>${fmt(iv.created_at, { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' })}</b> · ${esc(nameOf(iv.created_by))} · ${(iv.items || []).length} Artikel · <span class="${dev.length ? 'neg' : ''}">${dev.length} Abweichungen</span>${iv.note ? ` · <i>${esc(iv.note)}</i>` : ''}</summary><div class="inv-table">${(iv.items || []).map(x => `<div class="inv-row"><span>${esc(x.name)}</span><span>${esc(x.before ?? '–')}</span><span>${esc(x.counted)}</span><span class="${Number(x.diff) < 0 ? 'neg' : Number(x.diff) > 0 ? 'pos' : 'muted'}">${Number(x.diff) > 0 ? '+' : ''}${Number(x.diff) || '±0'}</span></div>`).join('')}</div></details>`; }).join('') : '<p class="muted">Noch keine Inventur durchgeführt.</p>' });
  }
  // ───────────── Was ist neu? ─────────────
  const NEWS = [
    { v: '2027-01-02', t: 'Neuerungen erneut öffnen 📋', i: ['📋 Unter Einstellungen gibt es „Was ist neu?“: damit öffnest du alle Neuerungen erneut', '🧾 Die Rolle „Mitarbeiter“ darf Bewerber eintragen', '📱 Handy: Trennlinien in den Benachrichtigungen sind ausgerichtet'] },
    { v: '2026-12-31.2', t: 'Menüpunkt „Bewerber“ 📝', i: ['📝 Neuer Menüpunkt „Bewerber“ im Team-Bereich', '👀 Ansehen: Recht „Bewerbungen ansehen“', '➕ Eintragen: neues Recht „Bewerber eintragen“ (Rollen mit Bearbeiten-Recht und die Standardrolle bekommen es automatisch)', '📋 Der Menüpunkt zeigt nur noch den Button „Bewerbung“ zum Anlegen; Liste und Status-Häkchen gibt es in der Verwaltung', '👥 Die Standardrolle „Mitarbeiter“ darf Bewerber eintragen', '✏ Bearbeiten: Recht „Bewerbungen bearbeiten“'] },
    { v: '2026-12-31', t: 'Archiv zurückholen ↩', i: ['↩ Im Archiv-Zeitraum des Dienstprotokolls gibt es „Zurück ins Protokoll“', '📌 Zurückgeholte Einträge bleiben im Hauptprotokoll, auch wenn sie älter als 10 Tage sind'] },
    { v: '2026-12-30.2', t: 'Einführung mit Bildern 📖', i: ['📖 Die Einführung unter Einstellungen ist ausführlicher: 14 Schritte zu Menü, Dienst, Schwarzem Brett, Kalender, Pharmazie, Lehrbuch, Profil und Verwaltung', '🖼 Viele Schritte zeigen einen Screenshot der Seite', '↻ Erneut ansehen: Einstellungen → Einführung starten'] },
    { v: '2026-12-30', t: 'Dienst-Archiv & neue Verwaltung 🗂', i: ['🗂 Dienstzeiten, die älter als 10 Tage sind, wandern automatisch ins Archiv (Zeitraum „Archiv“ im Dienstprotokoll)', '⏱ Neue Gruppe „Dienst“ in der Verwaltung: Jetzt im Dienst und das Dienstprotokoll', '⚙ Einstellungen enthält jetzt nur noch Städte & Abmeldung, Menü und Hinweise', '🧾 „Protokoll“ heißt jetzt „Systemprotokoll“', '✉ Neue Gruppe „Rückmeldungen“: IT-Anliegen und Fehlerberichte', '📊 Aktivität ist jetzt unter Berichte zu finden'] },
    { v: '2026-12-28.3', t: 'Pharmazie: sauberere Buchungen ⚗', i: ['🔗 Zutaten sind jetzt fest mit dem Lagerartikel verknüpft – auch nach dem Umbenennen', '⚠ Herstellen mit Zutaten, die es nicht im Lager gibt, fragt vorher nach (statt still „aus dem Nichts“ zu buchen)', '➕ Steht eine Zutat doppelt im Rezept, wird der Bedarf zusammengerechnet', '↩ Storno bucht nur zurück, was beim Verkauf wirklich abgezogen wurde', '🔒 Verkäufe aus dem Verkaufsfenster und ihre Kassenbuchungen sind gegen Löschen/Ändern geschützt – Korrektur per Storno', '💰 Kassenstand zählt nur bezahlte Buchungen, offene Beträge werden extra angezeigt'] },
    { v: '2026-12-28.2', t: 'Feste Termine verwalten 🔁', i: ['🔁 Im Kalender unter „🔁 Verwalten“: feste Termine anlegen, ändern, pausieren und löschen', '📅 Rhythmus frei wählbar: jede Woche, jeden 1.–5. oder letzten Wochentag im Monat – mit Uhrzeit, Dauer, Ort und Beschreibung', '🚫 Einzelne Tage absagen: „Diesen Termin absagen“ im Termin – der Tag kommt nicht automatisch wieder', '🔐 Neues Recht „Feste Termine verwalten“'] },
    { v: '2026-12-28', t: 'Kündigen per Klick 📝', i: ['📝 Neuer Button „Kündigen“ bei den Mitarbeitern in der Verwaltung und unter Kündigungen „＋ Kündigung“ mit Mitarbeiter-Auswahl', '🔒 Beim Kündigen werden alle Rollen und der Rang entzogen, der Zugang gesperrt und ein laufender Dienst beendet', '🗂 Automatischer Eintrag unter Kündigungen – jetzt auch mit Notizen; das Konto landet im Benutzer-Archiv (wieder aufnehmbar)', '🔄 Live-Aktualisierung jetzt auch für Rollen & Rechte, Umfrage-Stimmen, Lesebestätigungen und IT-Anliegen'] },
    { v: '2026-12-27', t: 'Schneller & stabiler ⚡', i: ['⚡ Schnellerer Start: die Seite zeigt sofort den zuletzt geladenen Stand und aktualisiert im Hintergrund', '📦 Code und Design werden verkleinert und auf dem Gerät zwischengespeichert', '🔄 Live-Aktualisierung schlauer: kein ständiges Neuladen mehr, und nie während du tippst oder ein Fenster offen ist', '🧹 Alte Benachrichtigungen (60 Tage) und Protokolleinträge (180 Tage) werden automatisch aufgeräumt', '🐞 Fehlerberichte: technische Fehler werden gesammelt und sind in der Verwaltung sichtbar', '📱 Kopfzeile am Handy: das Profilbild wird nicht mehr abgeschnitten', '💻 Neuer Bereich IT-Anliegen in der Verwaltung: Vorschläge, Änderungswünsche und Fehler melden, Status In Bearbeitung / Erledigt', '🖼 Auf ein Charakterbild tippen zeigt es groß an', '📕 Unter Verwaltung → Dokumente lassen sich jetzt auch Dateien wie PDFs hochladen', '🗄 Dokumente lassen sich archivieren und wieder zurückholen (mit eigenen Rechten)', '☀ Hellmodus überarbeitet: deutlich bessere Lesbarkeit (Menü, Knöpfe, Dienst-Besetzung, Kalender, Hinweise)'] },
    { v: '2026-12-24.2', t: 'Pharmazie-Paket 💊', i: ['🛒 Verkauf mit Warenkorb: mehrere Produkte auf einmal, Partner-Rabatt, Warnung bei zu wenig Bestand', '↩ Verkäufe stornieren – Lager und Kassenbuch werden automatisch korrigiert', '⏱ Bestandsverlauf je Lagerartikel (wer hat wann wie viel gebucht)', '🧮 Kassenprüfung: gezähltes Geld mit dem Kassenbuch vergleichen', '📒 Kassenbuch & Verkäufe sortierbar, fertige Buchungen wandern ins Archiv', '📊 Verkaufs-Übersicht mit Summen und Bestsellern', '⚗ Rezepte: Kosten automatisch, Gewinn pro Stück, feste Verknüpfung zum Lager', '🎯 Soll-Bestände für alle Artikel auf einen Blick festlegen', '🗄 Archiv auch für Verkäufe (Tage einstellbar)', '🗄 Bewerbungen lassen sich archivieren (und zurückholen)'] },
    { v: '2026-12-24', t: 'Weihnachts-Update 🎄', i: ['📌 Pflicht-Lektüre: wichtige Beiträge im Schwarzen Brett müssen mit „Gelesen ✓“ bestätigt werden', '📊 Umfragen direkt im Schwarzen Brett', '🖼 Eigenes Charakterbild im Profil hochladen', '🩺 Diagnose-Hilfe im Lehrbuch: Symptome eingeben, passende Behandlung finden', '📋 Inventur in der Pharmazie', '🏅 Urkunden als PDF (Leitung, in der Personalakte)', '📈 Wochenrückblick, Aktivitäts-Warnung, automatische Datensicherung und Dokumente (Verwaltung → Berichte)', '✦ Rundschreiben jetzt auch über „＋ Neu“', '🩺 Diagnose-Hilfe erweitert: Symptome zum Anklicken, ähnliche Wörter & Tippfehler, Dringlichkeit 🔴🟡🟢, Mensch/Native/Tier, direkt verkaufen und Behandlung als Checkliste', '🧪 Testkonten: Änderungen eines Testkontos lassen sich in der Verwaltung unter Berichte → Testkonten einzeln oder komplett rückgängig machen', '🛒 Einkaufsliste im Lager: fehlende Artikel automatisch, „Übernehme ich“ und „Eingekauft“ bucht direkt ins Lager', '⏱ Lehrbuch-Versionen: wer was wann geändert hat, frühere Fassungen wiederherstellen'] },
    { v: '2026-12-23', t: 'Personalakte, App & Blacklist', i: ['🗂 Personalakte für jedes Mitglied (Leitung)', '📱 Portal als App installieren + Push-Mitteilungen (Einstellungen)', '⏰ Erinnerung vor Terminen, Zusagen direkt in der Kalender-Liste', '⛔ Blacklist mit Vorschlägen und Freigabe', '☆ Favoriten im Menü, Gruppen einklappbar, Leiste unten am Handy', '＋ Neu-Knopf oben rechts', 'ⓘ Hilfe auf jeder Seite'] },
    { v: '2026-12-22', t: 'Übersicht & Pharmazie', i: ['🧩 Übersicht selbst einrichten (Kacheln, Größe, Reihenfolge)', '⚗ Rezepte & Herstellen, Verkauf buchen', '❗ Wichtige Hinweise und feste Besprechungen im Kalender'] }
  ];
  function showNews(all) {
    const list = all ? NEWS : NEWS.slice(0, 1);
    modal({ eyebrow: 'WAS IST NEU?', title: all ? 'Alle Neuerungen' : list[0].t, submit: null,
      body: list.map(n => `<div class="news-block">${all ? `<p class="eyebrow">${fmtDay(n.v)} · ${esc(n.t)}</p>` : `<p class="eyebrow">${fmtDay(n.v)}</p>`}<ul class="news-list">${n.i.map(x => `<li>${esc(x)}</li>`).join('')}</ul></div>`).join('') + (all ? '' : '<button type="button" class="text-action" data-news-all>Alle früheren Neuerungen ansehen →</button>') });
    try { localStorage.setItem('arr_news_seen', NEWS[0].v); } catch {}
  }
  function maybeNews() { let seen = null; try { seen = localStorage.getItem('arr_news_seen'); } catch { return; } if (!seen) { try { localStorage.setItem('arr_news_seen', NEWS[0].v); } catch {} return; } if (seen < NEWS[0].v) setTimeout(() => { if (!$('#modal').open) showNews(false); }, 1200); }
  // ───────────── Pflicht-Lektüre & Umfragen ─────────────
  function mustReadBanner(p, mine) {
    if (!p.must_read && !(can('must_read') && mine)) return '';
    const seeReads = can('reads_view') || (mine && can('must_read'));
    if (!p.must_read) return '';
    const done = S.myReads.has(p.id);
    return `<div class="mr-banner ${done || mine ? 'done' : ''}"><span>📌 <b>Pflicht-Lektüre</b> – ${mine ? 'alle müssen diesen Beitrag bestätigen.' : done ? 'du hast diesen Beitrag als gelesen bestätigt ✓' : 'bitte lies den Beitrag und bestätige es.'}</span><span class="mr-actions">${!mine && !done ? `<button type="button" class="button primary sm-btn" data-read-confirm="${p.id}">Gelesen ✓</button>` : ''}${seeReads ? `<button type="button" class="button ghost sm-btn" data-read-list="${p.id}">Wer hat gelesen?</button>` : ''}</span></div>`;
  }
  async function showReaders(pid) {
    let r; try { r = await api.postReaders(pid); } catch (e) { return toast(errMsg(e)); }
    modal({ eyebrow: 'PFLICHT-LEKTÜRE', title: `Gelesen: ${r.read.length} von ${r.read.length + r.missing.length}`, submit: null,
      body: `<div class="reads-grid"><div><p class="eyebrow">✓ GELESEN (${r.read.length})</p>${r.read.map(x => `<p class="rd-row"><b>${esc(x.name)}</b><small class="muted">${fmt(x.at, { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' })}</small></p>`).join('') || '<p class="muted">Noch niemand.</p>'}</div><div><p class="eyebrow">⏳ NOCH NICHT (${r.missing.length})</p>${r.missing.map(x => `<p class="rd-row">${esc(x.name)}</p>`).join('') || '<p class="muted">Alle haben gelesen. 🎉</p>'}</div></div><p class="muted admin-hint">Wer noch nicht bestätigt hat, wird eine Woche lang täglich erinnert.</p>` });
  }
  async function renderPoll(p, mine) {
    const box = $('#post-poll'); if (!box) return;
    const has = S.polls.some(x => x.post_id === p.id);
    if (!has) { box.innerHTML = can('polls_create') && (mine || can('moderate')) ? `<button type="button" class="text-action" data-poll-add="${p.id}">📊 Umfrage anhängen</button>` : ''; return; }
    let pl; try { pl = await api.pollGet(p.id); } catch (e) { box.innerHTML = `<p class="muted">${esc(errMsg(e))}</p>`; return; }
    if (!pl || S.arg !== p.id) return;
    const total = pl.counts.reduce((a, b) => a + b, 0), voted = pl.mine.length > 0, show = voted || pl.closed, own = pl.created_by === S.me.id || can('moderate');
    box.innerHTML = `<div class="poll ${pl.closed ? 'closed' : ''}" data-poll-id="${pl.id}"><div class="poll-head"><span>📊</span><div><b>${esc(pl.question)}</b><small class="muted">${pl.multi ? 'Mehrere Antworten möglich' : 'Eine Antwort'} · ${pl.anonymous ? 'anonym' : 'mit Namen'} · ${pl.voters} ${pl.voters === 1 ? 'Stimme' : 'Stimmen'}${pl.closed ? ' · <b>beendet</b>' : pl.ends_at ? ' · endet ' + fmt(pl.ends_at, { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }) : ''}</small></div></div>
      <form class="poll-opts" id="poll-form">${pl.options.map((o, i) => { const c = pl.counts[i] || 0, pc = total ? Math.round(c / total * 100) : 0, me = pl.mine.includes(i); return `<label class="poll-opt ${me ? 'mine' : ''}">${pl.closed ? '' : `<input type="${pl.multi ? 'checkbox' : 'radio'}" name="opt" value="${i}" ${me ? 'checked' : ''}>`}<span class="po-text">${esc(o)}${me ? ' <small>(deine Wahl)</small>' : ''}</span>${show ? `<span class="po-bar"><i style="width:${pc}%"></i></span><span class="po-num">${c} · ${pc} %</span>` : ''}${show && pl.names && pl.names[i]?.length ? `<small class="po-names muted">${pl.names[i].map(esc).join(', ')}</small>` : ''}</label>`; }).join('')}
      <div class="poll-actions">${pl.closed ? '' : `<button type="submit" class="button primary sm-btn">${voted ? 'Stimme ändern' : 'Abstimmen'}</button>`}${!show ? '<small class="muted">Ergebnisse siehst du nach deiner Abstimmung.</small>' : ''}${own && !pl.closed ? `<button type="button" class="text-action" data-poll-close="${pl.id}">Umfrage beenden</button>` : ''}${own ? `<button type="button" class="text-action danger-text" data-poll-del="${pl.id}">Umfrage löschen</button>` : ''}</div></form></div>`;
    $('#poll-form')?.addEventListener('submit', async e => { e.preventDefault(); const sel = [...e.target.querySelectorAll('input[name=opt]:checked')].map(x => Number(x.value)); if (!sel.length) return toast('Bitte wähle eine Antwort.'); if (await guarded(() => api.pollVote(pl.id, sel), 'Stimme gespeichert ✓')) renderPoll(p, mine); });
  }
  const pollFields = () => `<div class="poll-fields"><label class="field">Frage<input name="poll_q" maxlength="200" placeholder="z. B. Welcher Tag passt für die Feldübung?"></label><label class="field">Antworten <small class="muted">(eine pro Zeile, 2–10)</small><textarea name="poll_opts" rows="4" placeholder="Samstag&#10;Sonntag&#10;Egal"></textarea></label><div class="form-grid"><label class="check-row"><input type="checkbox" name="poll_multi">Mehrere Antworten erlaubt</label><label class="check-row"><input type="checkbox" name="poll_anon">Anonym abstimmen</label></div><label class="field">Endet am <small class="muted">(optional)</small><input type="datetime-local" name="poll_ends"></label></div>`;
  const readPoll = fd => { const q = String(fd.get('poll_q') || '').trim(), opts = String(fd.get('poll_opts') || '').split('\n').map(x => x.trim()).filter(Boolean); const en = String(fd.get('poll_ends') || ''); return { q, opts, multi: !!fd.get('poll_multi'), anon: !!fd.get('poll_anon'), ends: en ? new Date(en).toISOString() : null }; };
  function openPollEditor(pid) {
    modal({ eyebrow: 'SCHWARZES BRETT', title: 'Umfrage anhängen', submit: 'Umfrage erstellen', body: pollFields(),
      onSubmit: async fd => { const pq = readPoll(fd); if (pq.q.length < 3) { toast('Bitte eine Frage eingeben.'); return false; } if (pq.opts.length < 2 || pq.opts.length > 10) { toast('Bitte 2 bis 10 Antworten angeben.'); return false; } const ok = await guarded(() => api.pollCreate(pid, pq.q, pq.opts, pq.multi, pq.anon, pq.ends), 'Umfrage erstellt ✓'); if (ok) await reload(); return !!ok; } });
  }
  // ───────────── Verwaltung: Wochenrückblick, Aktivität, Sicherungen, Dokumente ─────────────
  const hrs1 = sec => (Math.round((sec || 0) / 360) / 10).toLocaleString('de-DE') + ' Std.';
  function weeklyHtml(w, title) {
    const d = w || {}, L = (arr, fn, empty) => arr && arr.length ? `<ul class="wk-list">${arr.map(fn).join('')}</ul>` : `<p class="muted empty-line">${empty}</p>`;
    const maxS = Math.max(1, ...(d.duty || []).map(x => x.secs || 0));
    return `<div class="wk"><div class="wk-head"><h3>${esc(title)}</h3><span class="muted">${fmtDay(String(d.from || '').slice(0, 10))} – ${fmtDay(String(d.to || '').slice(0, 10))}</span></div>
      <div class="file-stats wk-stats"><div class="panel file-stat"><small>Dienststunden</small><b>${hrs1(d.duty_total)}</b><span class="muted">${d.duty_count || 0} Dienste</span></div><div class="panel file-stat"><small>Aktive Ärzte</small><b>${(d.duty || []).length}</b></div><div class="panel file-stat"><small>Einnahmen</small><b>${money(d.income || 0)}</b></div><div class="panel file-stat"><small>Ausgaben</small><b>${money(d.expense || 0)}</b><span class="muted">${d.cash_count || 0} Buchungen</span></div><div class="panel file-stat"><small>Herstellungen</small><b>${(d.production || []).length}</b></div><div class="panel file-stat"><small>Unter Soll</small><b>${(d.low_stock || []).length}</b></div></div>
      <div class="wk-grid">
        <article class="panel file-col"><p class="eyebrow">DIENSTZEIT PRO ARZT</p>${(d.duty || []).length ? (d.duty || []).map((x, i) => `<div class="city-bar"><span>${i < 3 ? ['🥇', '🥈', '🥉'][i] + ' ' : ''}${esc(x.name)}</span><i style="--w:${Math.round((x.secs || 0) / maxS * 100)}%"></i><small>${hrs1(x.secs)}</small></div>`).join('') : '<p class="muted empty-line">Keine Dienste.</p>'}</article>
        <article class="panel file-col"><p class="eyebrow">LAGER UNTER SOLL</p>${L(d.low_stock, x => `<li><b>${esc(x.name)}</b> <span class="muted">${esc(x.amount || '0')} / ${esc(x.target)}</span></li>`, 'Alles auf Soll. 👍')}<p class="eyebrow" style="margin-top:14px">HERSTELLUNGEN</p>${L((d.production || []).slice(0, 10), x => `<li>${esc(x.detail || '')} <span class="muted">· ${esc(x.by)}</span></li>`, 'Keine Herstellungen.')}</article>
        <article class="panel file-col"><p class="eyebrow">TEAM</p>${L(d.absences, x => `<li><b>${esc(x.name)}</b> <span class="muted">${fmtDay(x.from)} – ${fmtDay(x.until)}${x.reason ? ' · ' + esc(x.reason) : ''}</span></li>`, 'Keine Abmeldungen.')}${(d.new_members || []).length ? `<p class="eyebrow" style="margin-top:14px">NEU FREIGESCHALTET</p><p>${d.new_members.map(esc).join(', ')}</p>` : ''}<p class="eyebrow" style="margin-top:14px">LÄNGER NICHT IM DIENST</p>${L(d.inactive, x => `<li>${esc(x.name)} <span class="muted">· ${x.days} Tage</span></li>`, 'Niemand. 👍')}</article>
        <article class="panel file-col"><p class="eyebrow">TERMINE DER NÄCHSTEN WOCHE</p>${L(d.events, x => `<li><b>${esc(x.title)}</b> <span class="muted">${fmt(x.starts_at, { weekday: 'short', day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' })}</span></li>`, 'Keine Termine.')}<p class="eyebrow" style="margin-top:14px">BLACKLIST</p><p>${(d.blacklist || []).length} neue Einträge${d.pending_blacklist ? ` · <b>${d.pending_blacklist} offene Vorschläge</b>` : ''}</p></article>
      </div></div>`;
  }
  async function renderAdminWeekly(body) {
    body.innerHTML = '<div class="panel admin-panel"><p class="muted empty-line">Lade Wochenrückblicke …</p></div>';
    let list = [], prev = null;
    try { [list, prev] = await Promise.all([api.weeklyList(), api.weeklyPreview()]); } catch (e) { body.innerHTML = `<div class="panel admin-panel"><p class="muted empty-line">${esc(errMsg(e))}</p></div>`; return; }
    if (S.adminTab !== 'weekly') return;
    const sel = S.weeklySel || 'live', cur = sel === 'live' ? prev : list.find(w => w.id === sel)?.data;
    const st = S.settings || {}, setp = can('alerts_settings');
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">BERICHTE</p><h3>Wochenrückblick</h3></div>${setp ? '<button type="button" class="button ghost sm-btn" data-weekly-now>Jetzt verschicken</button>' : ''}</div>
      <p class="muted admin-hint">Wird jeden Sonntag um 20 Uhr automatisch erstellt und an alle mit dem Recht „Wochenrückblick erhalten“ geschickt (auch als Push). „Letzte 7 Tage“ zeigt den aktuellen Stand.</p>
      ${setp ? `<label class="check-row"><input type="checkbox" data-weekly-post ${st.weekly_post ? 'checked' : ''}>Zusätzlich als Beitrag ins Schwarze Brett stellen (für das ganze Team, ohne Geldbeträge)</label>` : ''}
      <div class="chip-row" style="margin-top:12px"><button type="button" class="chip-btn ${sel === 'live' ? 'active' : ''}" data-weekly-sel="live">Letzte 7 Tage</button>${list.map(w => `<button type="button" class="chip-btn ${sel === w.id ? 'active' : ''}" data-weekly-sel="${w.id}">${fmtDay(w.week_start)} – ${fmtDay(w.week_end)}</button>`).join('')}</div></div>
      ${cur ? weeklyHtml(cur, sel === 'live' ? 'Letzte 7 Tage (aktuell)' : 'Wochenrückblick') : '<div class="panel empty-panel">Noch kein Wochenrückblick vorhanden.</div>'}`;
  }
  async function renderAdminActivity(body) {
    body.innerHTML = '<div class="panel admin-panel"><p class="muted empty-line">Lade …</p></div>';
    let list = []; try { list = await api.inactive(); } catch (e) { body.innerHTML = `<div class="panel admin-panel"><p class="muted empty-line">${esc(errMsg(e))}</p></div>`; return; }
    if (S.adminTab !== 'activity') return;
    S.inactive = list; const days = S.settings?.inactive_days || 14, setp = can('alerts_settings');
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">PERSONAL</p><h3>Länger nicht im Dienst</h3></div><span class="pill">${list.length}</span></div>
      <p class="muted admin-hint">Alle freigeschalteten Mitglieder, die seit mindestens ${days} Tagen nicht eingestempelt waren. Wer gerade abgemeldet oder im Dienst ist, zählt nicht. Die Liste erscheint auch im Wochenrückblick.</p>
      ${setp ? `<form class="alert-form" id="inactive-form"><label class="field">Ab wie vielen Tagen?<input type="number" name="days" min="1" max="365" value="${days}"></label><button class="button primary" type="submit">Speichern</button></form>` : ''}
      <div class="table-wrap"><table class="data-table"><thead><tr><th>Name</th><th>Rang</th><th>Letzter Dienst</th><th>Tage</th><th></th></tr></thead><tbody>${list.map(x => { const p = profileById(x.user_id); return `<tr><td>${p ? avatar(p) : ''} <b>${esc(x.name)}</b></td><td>${p ? roleTag(p) : ''}</td><td>${x.last_duty ? fmt(x.last_duty, { day: '2-digit', month: '2-digit', year: 'numeric' }) : '<span class="muted">noch nie</span>'}</td><td><span class="tag ${x.days >= days * 2 ? 'bl-red' : 'bl-gold'}">${x.days} Tage</span></td><td class="right">${can('file_view') ? `<button type="button" class="button ghost sm-btn" data-file="${x.user_id}">Akte</button>` : `<button type="button" class="button ghost sm-btn" data-member="${x.user_id}">Profil</button>`}</td></tr>`; }).join('') || '<tr><td colspan="5" class="muted">Alle waren in letzter Zeit im Dienst. 👍</td></tr>'}</tbody></table></div></div>`;
    $('#inactive-form')?.addEventListener('submit', async e => { e.preventDefault(); const n = Number(new FormData(e.target).get('days')); if (await guarded(() => api.saveInactiveDays(n), 'Gespeichert ✓')) { S.settings.inactive_days = n; renderAdminActivity(body); } });
  }
  async function renderAdminBackups(body) {
    body.innerHTML = '<div class="panel admin-panel"><p class="muted empty-line">Lade Sicherungen …</p></div>';
    let list = []; try { list = await api.backups(); } catch (e) { body.innerHTML = `<div class="panel admin-panel"><p class="muted empty-line">${esc(errMsg(e))}</p></div>`; return; }
    if (S.adminTab !== 'backups') return;
    const size = b => b ? (b / 1024 / 1024).toLocaleString('de-DE', { maximumFractionDigits: 1 }) + ' MB' : '';
    const when = n => { const m = n.match(/(\d{4})-(\d{2})-(\d{2})_(\d{2})(\d{2})/); return m ? `${m[3]}.${m[2]}.${m[1]}, ${m[4]}:${m[5]} Uhr` : n; };
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">BERICHTE</p><h3>Datensicherungen</h3></div><button type="button" class="button primary sm-btn" data-backup-now>Jetzt sichern</button></div>
      <p class="muted admin-hint">Jeden Sonntag um 3 Uhr wird automatisch eine Excel-Sicherung aller Inhalte erstellt (Mitglieder, Pharmazie, Kassenbuch, Ausrüstung, Blacklist, Dienstzeiten, Protokoll …). Die letzten 8 Sicherungen bleiben erhalten. Nicht enthalten sind Passwörter, E-Mails und private Notizzettel.</p>
      <div class="table-wrap"><table class="data-table"><thead><tr><th>Sicherung</th><th>Größe</th><th></th></tr></thead><tbody>${list.map((f, i) => `<tr><td><b>${when(f.name)}</b>${i === 0 ? ' <span class="tag bl-st-active">neueste</span>' : ''}<br><small class="muted">${esc(f.name)}</small></td><td>${size(f.metadata?.size)}</td><td class="right"><button type="button" class="button ghost sm-btn" data-backup-dl="${esc(f.name)}">⬇ Herunterladen</button></td></tr>`).join('') || '<tr><td colspan="3" class="muted">Noch keine Sicherung vorhanden.</td></tr>'}</tbody></table></div></div>`;
  }
  function renderAdminDocs(body) {
    const every = recsOf('document'), edit = recCan('document', true), canArch = can('docs_archive'), canArchView = can('docs_archive_view');
    const showArch = canArchView && !!S.docArch, nArch = every.filter(r => r.data.archived).length;
    const list = every.filter(r => showArch ? r.data.archived : !r.data.archived);
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">BERICHTE</p><h3>Dokumente</h3></div><span class="doc-add">${canArchView ? `<button type="button" class="button ghost sm-btn ${showArch ? 'active' : ''}" data-doc-archview>🗄 ${showArch ? 'Zurück zu den Dokumenten' : `Archiv (${nArch})`}</button>` : ''}${edit && !showArch ? '<button type="button" class="button primary sm-btn" data-doc-upload>⬆ Datei hochladen</button><button type="button" class="button ghost sm-btn" data-rec-new="document">🔗 Link</button>' : ''}</span></div>
      ${showArch ? '<p class="muted admin-hint">🗄 <b>Archiv:</b> Dokumente, die nicht mehr aktuell sind. Sie bleiben erhalten und lassen sich mit ↺ zurückholen. Das Archiv sehen nur Mitglieder mit dem Recht „Dokumenten-Archiv ansehen“.</p>' : ''}
      <p class="muted admin-hint">Wichtige Dokumente, Dateien und Links an einem Ort, z. B. das Changelog der Webseite oder ein PDF. Hochgeladene Dateien sehen nur Mitglieder mit dem Recht „Dokumente ansehen“ (bis 25 MB: PDF, Bilder, Word, Excel, PowerPoint, Text, ZIP).</p>
      <div class="doc-list">${list.map((r, i) => `<div class="doc-row">${r.data.file_path ? `<span class="doc-ic">${docIcon(r.data.file_name, r.data.file_type)}</span><div class="doc-main"><button type="button" class="doc-link" data-doc-open="${r.id}"><b>${esc(r.data.title || r.data.file_name)}</b></button><small class="muted">${esc(r.data.file_name || '')}${r.data.file_size ? ' · ' + fmtBytes(r.data.file_size) : ''}${r.data.note ? ' · ' + esc(r.data.note) : ''}</small></div><span class="doc-btns"><button type="button" class="button ghost sm-btn" data-doc-open="${r.id}">Öffnen ↗</button><button type="button" class="icon-button small-icon" data-doc-dl="${r.id}" title="Herunterladen" aria-label="Herunterladen">⬇</button></span>` : `<span class="doc-ic">${/docs\.google/.test(r.data.url || '') ? '📄' : /sheets|spreadsheet/.test(r.data.url || '') ? '📊' : '🔗'}</span><div class="doc-main"><a href="${esc(safeUrl(r.data.url))}" target="_blank" rel="noopener noreferrer"><b>${esc(r.data.title || r.data.url)}</b></a>${r.data.note ? `<small class="muted">${esc(r.data.note)}</small>` : ''}</div><a class="button ghost sm-btn" href="${esc(safeUrl(r.data.url))}" target="_blank" rel="noopener noreferrer">Öffnen ↗</a>`}${edit || canArch ? `<span class="row-actions">${canArch ? (r.data.archived ? `<button type="button" class="icon-button small-icon" data-doc-arch="${r.id}" data-arch-on="0" title="Aus dem Archiv zurückholen" aria-label="Zurückholen">↺</button>` : `<button type="button" class="icon-button small-icon" data-doc-arch="${r.id}" data-arch-on="1" title="Archivieren" aria-label="Archivieren">🗄</button>`) : ''}${edit && !showArch ? `<button type="button" class="icon-button small-icon" data-rec-move="-1" data-rec-id="${r.id}" ${i === 0 ? 'disabled' : ''} aria-label="Nach oben">▲</button><button type="button" class="icon-button small-icon" data-rec-move="1" data-rec-id="${r.id}" ${i === list.length - 1 ? 'disabled' : ''} aria-label="Nach unten">▼</button>` : ''}${edit ? `<button type="button" class="icon-button small-icon" data-rec-edit="${r.id}" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-rec-del="${r.id}" aria-label="Löschen">🗑</button>` : ''}</span>` : ''}${r.data.archived && r.data.archived_by ? `<small class="muted doc-arch-by">archiviert von ${esc(r.data.archived_by)}</small>` : ''}</div>`).join('') || `<p class="muted empty-line">${showArch ? 'Das Archiv ist leer.' : 'Noch keine Dokumente.'}</p>`}</div></div>`;
  }
  const fmtBytes = n => { n = Number(n) || 0; return n > 1048576 ? (n / 1048576).toFixed(1).replace('.', ',') + ' MB' : Math.max(1, Math.round(n / 1024)) + ' KB'; };
  const docIcon = (name, type) => { const n = String(name || '').toLowerCase(); return /pdf/.test(type || '') || n.endsWith('.pdf') ? '📕' : /^image\//.test(type || '') ? '🖼' : /\.(docx?|odt)$/.test(n) ? '📝' : /\.(xlsx?|ods|csv)$/.test(n) ? '📊' : /\.(pptx?)$/.test(n) ? '📽' : /\.zip$/.test(n) ? '🗜' : '📎'; };
  const DOC_TYPES = '.pdf,.png,.jpg,.jpeg,.webp,.gif,.txt,.csv,.doc,.docx,.xls,.xlsx,.ppt,.pptx,.odt,.ods,.zip';
  function openDocUpload() {
    modal({ eyebrow: 'DOKUMENTE', title: 'Datei hochladen', submit: 'Hochladen',
      body: `<label class="field">Datei<input type="file" name="file" id="doc-file" required accept="${DOC_TYPES}"></label>
        <label class="field">Titel<input name="title" id="doc-title" maxlength="120" required placeholder="z. B. Dienstanweisung 2027"></label>
        <label class="field">Beschreibung <small class="muted">(optional)</small><input name="note" maxlength="200"></label>
        <p class="muted admin-hint">Bis 25 MB. Erlaubt: PDF, Bilder, Word, Excel, PowerPoint, Text, ZIP.</p>`,
      onSubmit: async fd => {
        const f = fd.get('file'); if (!f || !f.size) { toast('Bitte eine Datei auswählen.'); return false; }
        if (f.size > 25 * 1048576) { toast('Die Datei ist zu groß (max. 25 MB).'); return false; }
        const sb = $('#modal-submit'); if (sb) { sb.disabled = true; sb.textContent = 'Lädt hoch …'; }
        const path = await guarded(() => api.docUpload(f)); if (!path) { if (sb) { sb.disabled = false; sb.textContent = 'Hochladen'; } return false; }
        const data = { title: String(fd.get('title') || '').trim() || f.name, file_path: path, file_name: f.name, file_size: f.size, file_type: f.type || '' }; const note = String(fd.get('note') || '').trim(); if (note) data.note = note;
        const ok = await guarded(() => api.saveRecord('document', null, data), 'Datei hochgeladen ✓'); if (!ok) { api.docDelete(path).catch(() => {}); if (sb) { sb.disabled = false; sb.textContent = 'Hochladen'; } return false; }
        await reload(); renderAdmin(); return true;
      } });
    $('#doc-file')?.addEventListener('change', e => { const f = e.target.files?.[0], t = $('#doc-title'); if (f && t && !t.value) t.value = f.name.replace(/\.[^.]+$/, '').replace(/[_-]+/g, ' '); });
  }
  async function openDoc(rid, download) {
    const r = S.records.find(x => x.id === rid); if (!r?.data.file_path) return;
    const w = download ? null : window.open('', '_blank');
    try { const url = await api.docUrl(r.data.file_path, r.data.file_name, download); if (w) w.location = url; else { const a = document.createElement('a'); a.href = url; a.download = r.data.file_name || ''; document.body.appendChild(a); a.click(); a.remove(); } }
    catch (e) { if (w) w.close(); toast(errMsg(e)); }
  }
  const safeUrl = u => /^https?:\/\//i.test(String(u || '')) ? String(u) : '#';
  // ───────────── Charakterbild groß anzeigen ─────────────
  function openAvatarZoom(uid) {
    const p = profileById(uid); if (!p?.avatar_url) return;
    closeAvatarZoom();
    const rk = rankOfP ? rankOfP(p) : null;
    const el = document.createElement('div'); el.className = 'av-zoom'; el.id = 'av-zoom'; el.setAttribute('role', 'dialog'); el.setAttribute('aria-label', 'Charakterbild von ' + (p.display_name || ''));
    el.innerHTML = `<figure class="av-zoom-fig"><img src="${esc(p.avatar_url)}" alt="${esc(p.display_name || '')}"><figcaption><b>${esc(p.display_name || '')}</b>${rk?.name ? `<small>${esc(rk.name)}</small>` : ''}</figcaption></figure><button type="button" class="av-zoom-x" aria-label="Schließen">×</button>`;
    document.body.appendChild(el); requestAnimationFrame(() => el.classList.add('show'));
    el.addEventListener('click', ev => { ev.stopPropagation(); closeAvatarZoom(); });
  }
  function closeAvatarZoom() { $('#av-zoom')?.remove(); }
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && $('#av-zoom')) { e.stopPropagation(); closeAvatarZoom(); } }, true);
  document.addEventListener('click', e => {
    const a = e.target.closest?.('[data-av-zoom]'); if (!a || !a.dataset.avZoom) return;
    if (a.closest('.identity-card, .top-avatar, #av-zoom')) return;
    e.preventDefault(); e.stopPropagation(); openAvatarZoom(a.dataset.avZoom);
  }, true);
  // ───────────── IT-Anliegen ─────────────
  const IT_KIND = { idea: ['💡', 'Vorschlag'], change: ['✎', 'Änderungswunsch'], bug: ['🐞', 'Fehler'] };
  const IT_PRIO = { high: ['🔴', 'Hoch'], normal: ['🟡', 'Normal'], low: ['🟢', 'Niedrig'] };
  async function renderAdminIT(body) {
    body.innerHTML = '<div class="panel admin-panel"><p class="muted empty-line">Lädt …</p></div>';
    let list = []; try { list = await api.itList() || []; } catch (e) { body.innerHTML = `<div class="panel admin-panel"><p class="muted empty-line">${esc(errMsg(e))}</p></div>`; return; }
    S.itList = list;
    const f = S.itF || 'open', q = normTxt(S.itQ || ''), st = can('it_status'), ed = can('it_edit');
    const cnt = { open: list.filter(t => !t.done && !t.in_progress).length, progress: list.filter(t => t.in_progress && !t.done).length, done: list.filter(t => t.done).length };
    const shown = list.filter(t => (f === 'all' || (f === 'open' ? !t.done : f === 'new' ? !t.done && !t.in_progress : f === 'progress' ? t.in_progress && !t.done : t.done)) && (!q || normTxt(t.title + ' ' + (t.body || '')).includes(q)))
      .sort((a, b) => (a.done - b.done) || ({ high: 0, normal: 1, low: 2 }[a.prio] - { high: 0, normal: 1, low: 2 }[b.prio]) || String(b.created_at).localeCompare(String(a.created_at)));
    const dt = t => t ? esc(fmt(new Date(t), { day: '2-digit', month: '2-digit', year: '2-digit' })) : '';
    const nm = id => esc(profileById(id)?.display_name || 'Unbekannt');
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">VERWALTUNG</p><h3>IT-Anliegen</h3></div>${can('it_create') ? '<button type="button" class="button primary" data-it-new>＋ Neues Anliegen</button>' : ''}</div>
      <p class="muted admin-hint">Vorschläge, Änderungswünsche und Fehler rund um die Webseite. ${st ? 'Hake rechts ab, was in Bearbeitung oder erledigt ist – der Ersteller bekommt dann eine Benachrichtigung.' : 'Den Status (In Bearbeitung / Erledigt) setzt der Owner – du bekommst eine Benachrichtigung, sobald sich bei deinem Anliegen etwas tut.'}</p>
      <div class="it-stats"><button type="button" class="chip-btn ${f === 'open' ? 'active' : ''}" data-it-f="open">Offen <b>${cnt.open + cnt.progress}</b></button><button type="button" class="chip-btn ${f === 'new' ? 'active' : ''}" data-it-f="new">Neu <b>${cnt.open}</b></button><button type="button" class="chip-btn ${f === 'progress' ? 'active' : ''}" data-it-f="progress">In Bearbeitung <b>${cnt.progress}</b></button><button type="button" class="chip-btn ${f === 'done' ? 'active' : ''}" data-it-f="done">Erledigt <b>${cnt.done}</b></button><button type="button" class="chip-btn ${f === 'all' ? 'active' : ''}" data-it-f="all">Alle <b>${list.length}</b></button>
        <label class="search-box it-search"><span>⌕</span><input data-it-q placeholder="Suchen …" value="${esc(S.itQ || '')}"></label></div>
      <div class="it-list">${shown.map(t => { const k = IT_KIND[t.kind] || IT_KIND.idea, pr = IT_PRIO[t.prio] || IT_PRIO.normal;
        return `<article class="it-card ${t.done ? 'is-done' : t.in_progress ? 'is-progress' : ''}"><div class="it-main"><div class="it-top"><span class="tag">${k[0]} ${k[1]}</span><span class="tag" title="Priorität">${pr[0]} ${pr[1]}</span><b class="it-title">${esc(t.title)}</b></div>
          ${t.body ? `<p class="it-body">${esc(t.body).replace(/\n/g, '<br>')}</p>` : ''}
          <small class="muted">von ${nm(t.created_by)} · ${dt(t.created_at)}${t.done && t.done_at ? ` · erledigt am ${dt(t.done_at)}` : t.in_progress && t.status_at ? ` · in Bearbeitung seit ${dt(t.status_at)}` : ''}</small>
          ${t.status_note ? `<p class="it-note">💬 ${esc(t.status_note)}</p>` : ''}</div>
          <div class="it-side"><label class="check-row it-check ${st ? '' : 'ro'}"><input type="checkbox" data-it-ip="${t.id}" ${t.in_progress ? 'checked' : ''} ${st && !t.done ? '' : 'disabled'}>In Bearbeitung</label><label class="check-row it-check ${st ? '' : 'ro'}"><input type="checkbox" data-it-done="${t.id}" ${t.done ? 'checked' : ''} ${st ? '' : 'disabled'}>Erledigt</label>
            <span class="row-actions">${st ? `<button type="button" class="icon-button small-icon" data-it-note="${t.id}" title="Notiz zum Status" aria-label="Notiz">💬</button>` : ''}${ed ? `<button type="button" class="icon-button small-icon" data-it-edit="${t.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-it-del="${t.id}" title="Löschen" aria-label="Löschen">🗑</button>` : ''}</span></div></article>`; }).join('') || `<p class="muted empty-line">${list.length ? 'Nichts in dieser Ansicht.' : 'Noch keine IT-Anliegen.'}</p>`}</div></div>`;
  }
  function openItEditor(tid) {
    const t = tid ? (S.itList || []).find(x => x.id === tid) : null;
    modal({ eyebrow: 'IT-ANLIEGEN', title: t ? 'Anliegen bearbeiten' : 'Neues Anliegen', submit: t ? 'Speichern' : 'Anliegen eröffnen',
      body: `<label class="field">Titel<input name="title" required maxlength="140" value="${esc(t?.title || '')}" placeholder="z. B. Kalender soll Wochenansicht haben"></label>
        <div class="grid-2"><label class="field">Art<select class="select-box" name="kind">${Object.entries(IT_KIND).map(([k, [ic, l]]) => `<option value="${k}" ${(t?.kind || 'idea') === k ? 'selected' : ''}>${ic} ${l}</option>`).join('')}</select></label>
        <label class="field">Priorität<select class="select-box" name="prio">${Object.entries(IT_PRIO).map(([k, [ic, l]]) => `<option value="${k}" ${(t?.prio || 'normal') === k ? 'selected' : ''}>${ic} ${l}</option>`).join('')}</select></label></div>
        <label class="field">Beschreibung<textarea name="body" rows="6" maxlength="4000" placeholder="Was genau soll sich ändern? Wo auf der Seite? Warum?">${esc(t?.body || '')}</textarea></label>`,
      onSubmit: async fd => { const p = { title: String(fd.get('title') || '').trim(), kind: fd.get('kind'), prio: fd.get('prio'), body: String(fd.get('body') || '').trim() }; const ok = await guarded(() => api.itSave(tid, p), t ? 'Gespeichert ✓' : 'Anliegen eröffnet ✓'); if (ok) renderAdmin(); return !!ok; } });
  }
  // ───────────── Fehlerberichte ─────────────
  const APP_VER = (document.querySelector('script[src*="app.js"]')?.src.match(/v=(\d+)/) || [])[1] || '';
  const errSeen = new Set();
  function reportError(msg, stack) {
    try {
      if (!S.user || !msg) return;
      const m = String(msg).slice(0, 500); if (/ResizeObserver|Script error\.?$|Load failed|NetworkError|Failed to fetch|AbortError/i.test(m)) return;
      const key = m + '|' + (S.page || ''); if (errSeen.has(key) || errSeen.size > 40) return; errSeen.add(key);
      api.reportError({ msg: m, stack: String(stack || '').slice(0, 2000), page: (S.page || '') + (S.adminTab && S.page === 'admin' ? '/' + S.adminTab : ''), ua: navigator.userAgent, version: APP_VER }).catch(() => {});
    } catch { }
  }
  window.addEventListener('error', e => reportError(e.message || e.error?.message, e.error?.stack || `${e.filename || ''}:${e.lineno || ''}:${e.colno || ''}`));
  window.addEventListener('unhandledrejection', e => { const r = e.reason; if (r && (r instanceof Error) && /^(TypeError|ReferenceError|RangeError|SyntaxError)$/.test(r.name)) reportError(`${r.name}: ${r.message}`, r.stack); });
  async function renderAdminErrors(body) {
    body.innerHTML = '<div class="panel admin-panel"><p class="muted empty-line">Lädt …</p></div>';
    let list = []; try { list = await api.errorsList() || []; } catch (e) { body.innerHTML = `<div class="panel admin-panel"><p class="muted empty-line">${esc(errMsg(e))}</p></div>`; return; }
    const dt = t => esc(fmt(new Date(t), { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }));
    const dev = ua => /iPhone|iPad/.test(ua) ? '📱 iPhone' : /Android/.test(ua) ? '📱 Android' : /Windows/.test(ua) ? '💻 Windows' : /Mac/.test(ua) ? '💻 Mac' : '💻';
    const total = list.reduce((a, e) => a + (e.count || 1), 0);
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">BERICHTE</p><h3>Fehlerberichte</h3></div>${list.length ? '<button type="button" class="button ghost danger sm-btn" data-err-clear-all>Alle löschen</button>' : ''}</div>
      <p class="muted admin-hint">Technische Fehler, die bei Mitgliedern im Browser aufgetreten sind – automatisch gesammelt. Gleiche Fehler werden zusammengefasst. Einträge älter als 30 Tage verschwinden von selbst. Schick mir die Meldung einfach, dann kann ich den Fehler beheben.</p>
      ${list.length ? `<p class="muted">${list.length} verschiedene Fehler · ${total}× aufgetreten</p><div class="undo-list">${list.map(e => { const p = profileById(e.user_id);
        return `<details class="undo-row err-row"><summary><span class="undo-time">${dt(e.last_at)}</span><span class="undo-main"><b class="err-msg">${esc(e.msg)}</b><small class="muted">${esc(p?.display_name || 'Unbekannt')} · Seite: ${esc(e.page || '–')} · ${dev(e.ua || '')} · ${e.count}× ${e.count > 1 ? `seit ${dt(e.first_at)}` : ''}</small></span><button type="button" class="button ghost sm-btn" data-err-clear="${e.id}">Erledigt</button></summary>
          <pre class="err-stack">${esc([e.msg, e.stack, 'Seite: ' + (e.page || '–'), 'Version: ' + (e.version || '–'), 'Gerät: ' + (e.ua || '–')].filter(Boolean).join('\n'))}</pre><button type="button" class="text-action" data-err-copy="${e.id}">Meldung kopieren</button></details>`; }).join('')}</div>` : '<p class="muted empty-line">Keine Fehler gemeldet. 👍</p>'}</div>`;
    S.errList = list;
  }
  // ───────────── Testkonten & Rückgängig ─────────────
  const UNDO_TBL = { arr_posts: 'Beitrag', arr_replies: 'Antwort', arr_events: 'Termin', arr_event_series: 'Termin-Serie', arr_rsvps: 'Zusage', arr_records: 'Eintrag', arr_medications: 'Medikament', arr_book_entries: 'Lehrbuch-Eintrag', arr_book_chapters: 'Lehrbuch-Kapitel', arr_profiles: 'Profil', arr_member_admin_details: 'Mitglieder-Details', arr_member_roles: 'Rollen-Zuweisung', arr_roles: 'Rolle', arr_ranks: 'Rang', arr_absences: 'Abmeldung', arr_duty: 'Dienstzeit', arr_notifications: 'Benachrichtigung', arr_log: 'Protokoll', arr_settings: 'Einstellungen', arr_blacklist: 'Blacklist', arr_warnings: 'Verwarnung', arr_staff_notes: 'Personalakte', arr_polls: 'Umfrage', arr_poll_votes: 'Umfrage-Stimme', arr_post_reads: 'Lesebestätigung', arr_inventories: 'Inventur', arr_responsibilities: 'Zuständigkeit', arr_cities: 'Stadt', arr_city_alerts: 'Stadt-Hinweis', arr_notes: 'Notiz', arr_access_links: 'Zugangslink', arr_weekly: 'Wochenrückblick' };
  const UNDO_OP = { INSERT: ['＋', 'angelegt', 'op-ins'], UPDATE: ['✎', 'geändert', 'op-upd'], DELETE: ['🗑', 'gelöscht', 'op-del'] };
  const undoItemName = i => { const t = i.tbl === 'arr_records' && i.kind && REC[i.kind] ? REC[i.kind].name : (UNDO_TBL[i.tbl] || i.tbl.replace(/^arr_/, '')); return t; };
  function undoSummary(g) {
    const main = g.items.find(i => !['arr_notifications', 'arr_log'].includes(i.tbl)) || g.items[0]; if (!main) return 'Änderung';
    const op = UNDO_OP[main.op] || ['', main.op];
    return `${undoItemName(main)} ${op[1]}${main.label ? ` – „${esc(String(main.label).slice(0, 60))}“` : ''}`;
  }
  async function renderAdminTestUndo(body) {
    const owner = S.me.is_owner, canUndo = can('test_undo'), tests = S.profiles.filter(p => p.is_test);
    body.innerHTML = '<div class="panel admin-panel"><p class="muted empty-line">Lädt …</p></div>';
    let list = []; if (canUndo) { try { list = await api.undoList() || []; } catch (e) { body.innerHTML = `<div class="panel admin-panel"><p class="muted empty-line">${esc(errMsg(e))}</p></div>`; return; } }
    S.undoList = list;
    const ST_LBL = { active: '', invited: ' – eingeladen, noch nicht aktiviert', pending: ' – wartet auf Freischaltung', banned: ' – gesperrt', left: ' – ausgetreten' };
    const cand = S.profiles.filter(p => !p.is_owner && !p.is_test).sort((a, b) => (a.status !== 'active') - (b.status !== 'active') || String(a.display_name).localeCompare(String(b.display_name)));
    const accs = tests.map(p => { const open = list.filter(g => g.actor === p.id && !g.undone).length, done = list.filter(g => g.actor === p.id && g.undone).length;
      return `<div class="test-acc"><span class="av-wrap">${avatar(p, 'avatar')}</span><div><b>${esc(p.display_name)}</b><small class="muted">${open} offene Änderung${open === 1 ? '' : 'en'}${done ? ` · ${done} zurückgesetzt` : ''}</small></div><span class="row-actions">${canUndo && open ? `<button type="button" class="button primary sm-btn" data-undo-all="${p.id}">↺ Alles rückgängig</button>` : ''}${canUndo && done ? `<button type="button" class="button ghost sm-btn" data-undo-clear="${p.id}">Erledigte leeren</button>` : ''}${owner ? `<button type="button" class="button ghost danger sm-btn" data-test-off="${p.id}">Testkonto aufheben</button>` : ''}</span></div>`; }).join('');
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">BERICHTE</p><h3>Testkonten</h3></div></div>
      <p class="muted admin-hint">Alles, was ein Testkonto ändert, wird mit dem vorherigen Stand gespeichert und kann hier zurückgenommen werden – einzeln je Aktion oder komplett. Mit zurückgenommen werden auch Folgen wie Benachrichtigungen an andere. Nicht zurücknehmen lassen sich bereits verschickte Push-Mitteilungen, hochgeladene Bilder und heruntergeladene PDFs. Hat danach jemand anderes denselben Eintrag geändert, wird nichts überschrieben, sondern ein Konflikt angezeigt.</p>
      ${owner ? `<div class="test-add"><select class="select-box" id="test-pick"><option value="">Mitglied als Testkonto markieren …</option>${cand.map(p => `<option value="${p.id}">${esc(p.display_name)}${esc(ST_LBL[p.status] ?? ' – ' + (p.status || ''))}</option>`).join('')}</select><button type="button" class="button primary sm-btn" data-test-on>🧪 Als Testkonto markieren</button></div>` : '<p class="muted admin-hint">Testkonten kann nur der Owner festlegen.</p>'}
      <div class="test-accs">${accs || '<p class="muted empty-line">Noch kein Testkonto.</p>'}</div></div>
      ${canUndo ? `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">VERLAUF</p><h3>Änderungen der Testkonten</h3></div></div>
      <div class="undo-list">${list.map(g => { const p = profileById(g.actor), extra = g.items.filter(i => i.tbl === 'arr_notifications').length;
        return `<details class="undo-row ${g.undone ? 'is-undone' : ''} ${g.conflict && !g.undone ? 'is-conflict' : ''}"><summary><span class="undo-time">${esc(fmt(new Date(g.at), { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }))}</span><span class="undo-main"><b>${undoSummary(g)}</b><small class="muted">${esc(p?.display_name || 'Unbekannt')} · ${g.count} Änderung${g.count === 1 ? '' : 'en'}${extra ? ` · davon ${extra} Benachrichtigung${extra === 1 ? '' : 'en'}` : ''}</small>${g.conflict && !g.undone ? `<small class="undo-conf">⚠ ${esc(g.conflict)} – bitte von Hand prüfen</small>` : ''}</span>${g.undone ? '<span class="tag">↺ zurückgesetzt</span>' : `<button type="button" class="button ghost sm-btn" data-undo-tx="${g.tx}" data-undo-actor="${g.actor}">↺ Rückgängig</button>`}</summary>
          <ul class="undo-items">${g.items.map(i => { const o = UNDO_OP[i.op] || ['•', i.op, '']; return `<li><span class="undo-op ${o[2]}">${o[0]}</span> ${esc(undoItemName(i))} ${o[1]}${i.label ? `: <i>${esc(String(i.label).slice(0, 80))}</i>` : ''}${i.changed?.length ? ` <small class="muted">(${esc(i.changed.join(', '))})</small>` : ''}</li>`; }).join('')}</ul></details>`; }).join('') || '<p class="muted empty-line">Noch keine Änderungen von Testkonten.</p>'}</div></div>` : ''}`;
  }
  function testBanner() {
    let b = $('#test-banner');
    if (!S.me?.is_test) { b?.remove(); return; }
    if (!b) { b = document.createElement('div'); b.id = 'test-banner'; b.className = 'test-banner'; document.body.appendChild(b); }
    b.innerHTML = '🧪 <b>Testkonto</b> – alles, was du hier änderst, kann der Owner wieder rückgängig machen.';
  }
  // ───────────── Blacklist ─────────────
  const BL_LEVELS = { no_treat: ['⛔', 'Keine Behandlung', 'bl-red'], prepay: ['＄', 'Nur gegen Vorkasse', 'bl-gold'], caution: ['⚠', 'Vorsicht', 'bl-blue'] };
  const blExpired = b => b.valid_until && b.valid_until < todayStr();
  function openBlEditor(bid) {
    const b = bid ? S.blacklist.find(x => x.id === bid) : null, ed = can('blacklist_edit');
    if (!b && !ed && !can('blacklist_suggest')) return;
    modal({ eyebrow: 'BLACKLIST', title: b ? 'Eintrag bearbeiten' : ed ? 'Auf die Blacklist setzen' : 'Für die Blacklist vorschlagen', submit: b ? 'Speichern' : ed ? 'Eintragen' : 'Vorschlag senden',
      body: `${!b && !ed ? '<p class="muted admin-hint">Dein Vorschlag wird erst sichtbar, wenn ihn jemand mit dem Recht „Blacklist bearbeiten“ freigibt. Du bekommst eine Meldung, sobald entschieden wurde.</p>' : ''}
        <label class="field">Name (Charakter)<input name="name" required maxlength="80" value="${esc(b?.name || '')}" placeholder="z. B. Silas Mercer"></label>
        <label class="field">TG-Nummer <small class="muted">(optional)</small><input name="tg" maxlength="20" inputmode="numeric" value="${esc(b?.tg || '')}" placeholder="z. B. 4711"></label>
        <label class="field">Stufe<select class="select-box" name="level">${Object.entries(BL_LEVELS).map(([k, [ic, l]]) => `<option value="${k}" ${(b?.level || 'no_treat') === k ? 'selected' : ''}>${ic} ${l}</option>`).join('')}</select></label>
        <label class="field">Grund<textarea name="reason" required maxlength="1500" rows="3" placeholder="Was ist passiert? Wann und wo?">${esc(b?.reason || '')}</textarea></label>
        <label class="field">Erkennungsmerkmale <small class="muted">(optional)</small><input name="features" maxlength="500" value="${esc(b?.features || '')}" placeholder="z. B. Narbe am Kinn, Bande, Pferd …"></label>
        <label class="field">Gültig bis <small class="muted">(leer = unbefristet)</small><input type="date" name="until" value="${esc(b?.valid_until || '')}"></label>`,
      onSubmit: async fd => { const f = { name: String(fd.get('name') || '').trim(), reason: String(fd.get('reason') || '').trim(), level: fd.get('level'), features: String(fd.get('features') || '').trim(), tg: String(fd.get('tg') || '').trim(), until: fd.get('until') || null };
        const ok = await guarded(() => api.blSave(b?.id, f), b ? 'Gespeichert ✓' : ed ? 'Auf die Blacklist gesetzt' : 'Vorschlag gesendet – wartet auf Freigabe'); if (ok) { await reload(); if (S.page !== 'blacklist') go('blacklist'); } return !!ok; } });
  }
  function decideBl(bid, approve) {
    const b = S.blacklist.find(x => x.id === bid); if (!b) return;
    modal({ eyebrow: 'VORSCHLAG', title: (approve ? 'Freigeben: ' : 'Ablehnen: ') + b.name, submit: approve ? 'Freigeben' : 'Ablehnen', danger: !approve,
      body: `<p class="muted admin-hint">Vorgeschlagen von ${esc(nameOf(b.created_by))}: „${esc(b.reason)}“</p><label class="field">Begründung / Notiz an ${esc(nameOf(b.created_by))} <small class="muted">(optional)</small><input name="note" maxlength="500" placeholder="${approve ? 'z. B. Danke für den Hinweis' : 'z. B. Nicht ausreichend belegt'}"></label>`,
      onSubmit: async fd => { const ok = await guarded(() => api.blDecide(bid, approve, String(fd.get('note') || '').trim()), approve ? 'Freigegeben – steht jetzt auf der Blacklist' : 'Vorschlag abgelehnt'); if (ok) await reload(); return !!ok; } });
  }
  function blCard(b, mode) {
    const [ic, l, cls] = BL_LEVELS[b.level] || BL_LEVELS.no_treat, ed = can('blacklist_edit'), exp = blExpired(b);
    const meta = mode === 'pending' ? `Vorgeschlagen von <b>${esc(nameOf(b.created_by))}</b> · ${rel(b.created_at)}` : mode === 'mine' ? `Eingereicht ${rel(b.created_at)}${b.decision_note ? ' · Notiz: „' + esc(b.decision_note) + '“' : ''}` : `Eingetragen ${fmt(b.decided_at || b.created_at, { day: '2-digit', month: '2-digit', year: 'numeric' })}${b.created_by ? ' · von ' + esc(nameOf(b.created_by)) : ''}${b.decided_by && b.decided_by !== b.created_by ? ' · freigegeben von ' + esc(nameOf(b.decided_by)) : ''}`;
    const status = mode === 'mine' ? `<span class="tag bl-st-${b.status}">${({ pending: '⏳ Wartet auf Freigabe', active: '✓ Freigegeben', rejected: '✗ Abgelehnt' })[b.status]}</span>` : '';
    const actions = mode === 'pending' ? `<button type="button" class="button primary sm-btn" data-bl-ok="${b.id}">✓ Freigeben</button><button type="button" class="button ghost sm-btn" data-bl-edit="${b.id}">Bearbeiten</button><button type="button" class="button ghost sm-btn danger-text" data-bl-no="${b.id}">✗ Ablehnen</button>`
      : mode === 'mine' ? (b.status === 'pending' ? `<button type="button" class="text-action danger-text" data-bl-del="${b.id}">Zurückziehen</button>` : '')
      : ed ? `<button type="button" class="icon-button small-icon" data-bl-edit="${b.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-bl-del="${b.id}" title="Entfernen" aria-label="Entfernen">🗑</button>` : '';
    return `<article class="panel bl-card ${cls} ${exp ? 'bl-expired' : ''}"><div class="bl-level"><span>${ic}</span></div><div class="bl-main"><div class="bl-top"><h3>${esc(b.name)}</h3>${b.tg ? `<span class="tag bl-tg">TG ${esc(b.tg)}</span>` : ''}<span class="tag ${cls}">${l}</span>${exp ? '<span class="tag">abgelaufen</span>' : b.valid_until ? `<span class="tag">bis ${fmtDay(b.valid_until)}</span>` : ''}${status}</div><p>${esc(b.reason)}</p>${b.features ? `<p class="muted bl-feat">Merkmale: ${esc(b.features)}</p>` : ''}<small class="muted">${meta}</small></div>${actions ? `<div class="bl-actions">${actions}</div>` : ''}</article>`;
  }
  function renderBlacklist() {
    const ed = can('blacklist_edit'), view = can('blacklist_view') || ed, sug = can('blacklist_suggest');
    const q = S.blQ.trim().toLowerCase(), match = b => !q || [b.name, b.reason, b.features, b.tg].some(x => (x || '').toLowerCase().includes(q));
    const active = S.blacklist.filter(b => b.status === 'active' && match(b) && (S.blLevel === 'all' || (S.blLevel === 'expired' ? blExpired(b) : b.level === S.blLevel && !blExpired(b))))
      .sort((a, b) => (blExpired(a) - blExpired(b)) || a.name.localeCompare(b.name, 'de'));
    const pending = ed ? S.blacklist.filter(b => b.status === 'pending') : [];
    const mine = !ed ? S.blacklist.filter(b => b.created_by === S.me.id && b.status !== 'active' || (b.created_by === S.me.id && b.status === 'active' && !view)) : [];
    const all = S.blacklist.filter(b => b.status === 'active'), cnt = k => all.filter(b => k === 'expired' ? blExpired(b) : b.level === k && !blExpired(b)).length;
    $('#bl-add').innerHTML = ed ? '＋ Eintragen' : '＋ Vorschlagen'; $('#bl-add').classList.toggle('hidden', !ed && !sug);
    $('#bl-body').innerHTML = `
      ${pending.length ? `<section class="bl-section"><p class="eyebrow">OFFENE VORSCHLÄGE · ${pending.length}</p>${pending.map(b => blCard(b, 'pending')).join('')}</section>` : ''}
      ${mine.length ? `<section class="bl-section"><p class="eyebrow">DEINE VORSCHLÄGE</p>${mine.map(b => blCard(b, 'mine')).join('')}</section>` : ''}
      ${view ? `<section class="bl-section"><div class="toolbar wrap-tools"><label class="search-box wide-search"><span>⌕</span><input data-bl-search value="${esc(S.blQ)}" placeholder="Name, TG, Grund oder Merkmal suchen …"></label></div>
        <div class="chip-row">${[['all', 'Alle', all.length], ['no_treat', '⛔ Keine Behandlung', cnt('no_treat')], ['prepay', '＄ Vorkasse', cnt('prepay')], ['caution', '⚠ Vorsicht', cnt('caution')], ['expired', 'Abgelaufen', cnt('expired')]].filter(([k, , c]) => k === 'all' || c).map(([k, l, c]) => `<button type="button" class="chip-btn ${S.blLevel === k ? 'active' : ''}" data-bl-level="${k}">${l} <span class="nav-count">${c}</span></button>`).join('')}</div>
        ${active.map(b => blCard(b, 'list')).join('') || `<div class="panel empty-panel">${q || S.blLevel !== 'all' ? 'Keine Treffer.' : 'Die Blacklist ist leer. 🎉'}</div>`}</section>`
        : `<div class="panel empty-panel">Du darfst die Blacklist nicht ansehen, kannst aber Personen vorschlagen. Die Leitung entscheidet darüber.</div>`}`;
  }
  // ───────────── Personalakte ─────────────
  const FILE_KINDS = { note: ['📝', 'Notiz'], praise: ['👍', 'Lob'], criticism: ['⚠', 'Kritik'], promotion: ['⬆', 'Beförderung'], talk: ['💬', 'Gespräch'] };
  const hrs = sec => { const h = Math.floor((sec || 0) / 3600), m = Math.round(((sec || 0) % 3600) / 60); return h ? `${h} Std.${m ? ' ' + m + ' Min.' : ''}` : `${m} Min.`; };
  async function renderFile(force) {
    const box = $('#file-body'), p = profileById(S.arg);
    if (!box) return;
    if (!p) { $('#file-title').textContent = 'Personalakte'; box.innerHTML = '<div class="panel empty-panel">Dieses Mitglied gibt es nicht (mehr).</div>'; return; }
    $('#file-title').textContent = p.display_name;
    let f = S.fileData && S.fileData.uid === p.id && Date.now() - S.fileData.t < 60000 && force !== true ? S.fileData.data : null;
    if (!f) {
      if (!box.dataset.uid || box.dataset.uid !== p.id) box.innerHTML = '<p class="muted pad">Lade Personalakte …</p>';
      try { f = await api.staffFile(p.id); } catch (e) { box.innerHTML = `<div class="panel empty-panel">${esc(errMsg(e))}</div>`; return; }
      S.fileData = { uid: p.id, data: f, t: Date.now() };
      if (S.page !== 'file' || S.arg !== p.id) return;
    }
    box.dataset.uid = p.id;
    const du = f.duty || {}, edit = can('file_edit'), dnr = (S.dns || {})[p.id] || '';
    const stat = (l, v, sub = '') => `<div class="panel file-stat"><small>${l}</small><b>${v}</b>${sub ? `<span class="muted">${sub}</span>` : ''}</div>`;
    const list = (arr, fn, empty) => arr && arr.length ? arr.map(fn).join('') : `<p class="muted empty-line">${empty}</p>`;
    box.innerHTML = `
      <article class="panel file-head">${avatar(p, 'profile-avatar')}<div class="file-who"><h2>${esc(p.display_name)}</h2><div>${roleTag(p)}${rolesChips(p)}</div>
        <p class="muted">${dnr ? 'DN ' + esc(dnr) + ' · ' : ''}${p.tg ? 'TG ' + esc(p.tg) + ' · ' : ''}Mitglied seit ${fmt(f.joined, { day: '2-digit', month: '2-digit', year: 'numeric' })}${f.last_seen ? ' · zuletzt gesehen ' + rel(f.last_seen) : ''}</p>
        <p class="q-line">${qualBadges(p) ? QUALS.filter(([k]) => p[k]).map(([k, sh, l]) => `<span class="q-badge q-${k}">${sh}</span> ${l}`).join(' &nbsp; ') : '<span class="muted">Keine Fachbereiche</span>'}</p></div>
        <div class="file-actions">${can('cert_create') ? `<button type="button" class="button ghost sm-btn" data-cert="${p.id}">🏅 Urkunde</button>` : ''}<button type="button" class="button ghost sm-btn" data-member="${p.id}">Profil</button>${canManage(p) && adminTabs().includes('members') ? `<button type="button" class="button ghost sm-btn" data-file-manage="${p.id}">Verwalten</button>` : ''}</div></article>
      <div class="file-stats">${stat('Dienst · 7 Tage', hrs(du.d7))}${stat('Dienst · 30 Tage', hrs(du.d30))}${stat('Dienst gesamt', hrs(du.total), (du.count || 0) + ' Dienste')}${stat('Letzter Dienst', du.last ? rel(du.last) : '–')}${stat('Verwarnungen', String((f.warnings || []).length))}${stat('Abmeldungen', String((f.absences || []).length), (f.absences || []).some(a => a.until >= todayStr()) ? 'aktuell abgemeldet' : '')}</div>
      <div class="file-grid">
        <article class="panel file-col"><div class="panel-head"><div><p class="eyebrow">LEITUNG</p><h3>Notizen &amp; Gespräche</h3></div></div>
          ${edit ? `<form class="file-note-form" id="file-note-form"><div class="seg-row">${Object.entries(FILE_KINDS).map(([k, [ic, l]], i) => `<label class="seg"><input type="radio" name="kind" value="${k}" ${i === 0 ? 'checked' : ''}><span>${ic} ${l}</span></label>`).join('')}</div><textarea name="body" rows="3" maxlength="2000" placeholder="Was soll in der Akte stehen? z. B. Gespräch geführt, Lob vom Sheriff …" required></textarea><div class="form-actions"><button class="button primary" type="submit">Eintragen</button></div></form>` : ''}
          <div class="file-notes">${list(f.notes, n => { const [ic, l] = FILE_KINDS[n.kind] || FILE_KINDS.note; return `<div class="file-note k-${n.kind}"><div class="fn-head"><span class="fn-kind">${ic} ${l}</span><small class="muted">${esc(n.by)} · ${fmt(n.at, { day: '2-digit', month: '2-digit', year: 'numeric' })}, ${fmt(n.at, { hour: '2-digit', minute: '2-digit' })}</small>${edit ? `<button type="button" class="icon-button small-icon danger" data-file-note-del="${n.id}" aria-label="Löschen">🗑</button>` : ''}</div><p>${esc(n.body)}</p></div>`; }, 'Noch keine Einträge.')}</div>
        </article>
        <div class="file-side">
          <article class="panel file-col"><div class="panel-head"><div><p class="eyebrow">VERLAUF</p><h3>Ränge, Rollen &amp; Änderungen</h3></div></div><div class="file-tl">${list(f.history, h => `<div class="tl-row"><span class="tl-dot"></span><div><b>${esc(h.by)}</b> ${esc(h.action.replace(/:$/, ''))}${h.detail ? ': <i>' + esc(h.detail) + '</i>' : ''}<small class="muted">${fmt(h.at, { day: '2-digit', month: '2-digit', year: 'numeric' })}</small></div></div>`, 'Noch nichts protokolliert.')}</div></article>
          <article class="panel file-col"><div class="panel-head"><div><p class="eyebrow">DISZIPLIN</p><h3>Verwarnungen</h3></div></div>${list(f.warnings, w => `<div class="tl-row warn"><span class="tl-dot"></span><div>${esc(w.reason || 'Ohne Begründung')}<small class="muted">${esc(w.by)} · ${fmt(w.at, { day: '2-digit', month: '2-digit', year: 'numeric' })}</small></div></div>`, 'Keine Verwarnungen. 👍')}</article>
          <article class="panel file-col"><div class="panel-head"><div><p class="eyebrow">ABWESENHEIT</p><h3>Abmeldungen</h3></div></div>${list(f.absences, a => `<div class="tl-row ${a.until >= todayStr() && a.from <= todayStr() ? 'now' : ''}"><span class="tl-dot"></span><div>${fmtDay(a.from)} – ${fmtDay(a.until)}${a.reason ? ' · ' + esc(a.reason) : ''}</div></div>`, 'Keine Abmeldungen.')}</article>
          <article class="panel file-col"><div class="panel-head"><div><p class="eyebrow">STEMPELUHR</p><h3>Dienst nach Stadt</h3></div></div>${list(f.cities, c => { const max = Math.max(...f.cities.map(x => x.secs || 0), 1); return `<div class="city-bar"><span>${esc(c.name || '–')}</span><i style="--w:${Math.round((c.secs || 0) / max * 100)}%"></i><small>${hrs(c.secs)}</small></div>`; }, 'Noch keine Dienstzeiten.')}</article>
        </div>
      </div>`;
    $('#file-note-form')?.addEventListener('submit', async e => {
      e.preventDefault(); const fd = new FormData(e.target), body = String(fd.get('body') || '').trim(); if (!body) return;
      const btn = e.target.querySelector('button[type=submit]'); btn.disabled = true;
      if (await guarded(() => api.staffNoteAdd(p.id, fd.get('kind'), body), 'In die Akte eingetragen ✓')) { S.fileData = null; renderFile(true); } else btn.disabled = false;
    });
  }
  // ───────────── App-Installation & Push ─────────────
  let installEvt = null, swReg = null;
  const isStandalone = () => matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
  const isIOS = () => /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const pushSupported = () => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;
  const deviceLabel = () => { const u = navigator.userAgent; return (/iphone|ipad/i.test(u) ? 'iPhone/iPad' : /android/i.test(u) ? 'Android' : /windows/i.test(u) ? 'Windows' : /mac/i.test(u) ? 'Mac' : 'Gerät') + (isStandalone() ? ' (App)' : ''); };
  const b64u = str => { const b = atob((str + '='.repeat((4 - str.length % 4) % 4)).replace(/-/g, '+').replace(/_/g, '/')); return Uint8Array.from(b, c => c.charCodeAt(0)); };
  async function initSW() { if (!('serviceWorker' in navigator) || preview) return; try { swReg = await navigator.serviceWorker.register('sw.js'); } catch (e) { console.warn('SW', e); } }
  async function currentSub() { try { const reg = swReg || await navigator.serviceWorker?.getRegistration(); return reg ? await reg.pushManager.getSubscription() : null; } catch { return null; } }
  window.addEventListener('beforeinstallprompt', e => { e.preventDefault(); installEvt = e; renderAppSettings(); });
  window.addEventListener('appinstalled', () => { installEvt = null; renderAppSettings(); toast('App installiert ✓'); });
  navigator.serviceWorker?.addEventListener('message', e => { if (e.data?.type === 'open' && e.data.link) location.hash = e.data.link; });
  async function renderAppSettings() {
    const sw = $('#push-setting'), st = $('#push-status'), ib = $('#install-app'), is = $('#install-status'); if (!sw) return;
    if (!pushSupported()) { sw.checked = false; sw.disabled = true; st.textContent = isIOS() && !isStandalone() ? 'Auf dem iPhone geht das nur in der installierten App: zuerst in Safari über „Teilen → Zum Home-Bildschirm“ installieren und dann dort einschalten.' : 'Dieser Browser unterstützt keine Push-Mitteilungen.'; }
    else if (Notification.permission === 'denied') { sw.checked = false; sw.disabled = false; st.textContent = 'Mitteilungen sind für diese Seite blockiert. Bitte in den Browser- bzw. Handy-Einstellungen wieder erlauben.'; }
    else { const sub = await currentSub(); sw.disabled = false; sw.checked = !!sub; st.textContent = sub ? 'Eingeschaltet ✓ – du bekommst Meldungen auch, wenn das Portal geschlossen ist.' : 'Meldungen auch bekommen, wenn das Portal geschlossen ist – gilt nur für dieses Gerät.'; }
    if (isStandalone()) { ib.classList.add('hidden'); is.textContent = 'Läuft bereits als App ✓'; }
    else if (installEvt) { ib.classList.remove('hidden'); is.textContent = 'Das Portal wie eine App auf den Startbildschirm bzw. Desktop legen.'; }
    else if (isIOS()) { ib.classList.add('hidden'); is.textContent = 'In Safari unten auf „Teilen“ (□↑) tippen und „Zum Home-Bildschirm“ wählen.'; }
    else { ib.classList.add('hidden'); is.textContent = 'Im Browser-Menü (⋮) „App installieren“ bzw. „Zum Startbildschirm hinzufügen“ wählen.'; }
  }
  async function setPush(on) {
    if (on) {
      if (preview) { toast('In der Vorschau nicht verfügbar.'); return renderAppSettings(); }
      const key = window.APP_CONFIG?.vapidPublicKey; if (!key) { toast('Push ist noch nicht eingerichtet.'); return renderAppSettings(); }
      const perm = await Notification.requestPermission();
      if (perm !== 'granted') {
        const brave = !!navigator.brave;
        modal({ eyebrow: 'PUSH-MITTEILUNGEN', title: 'Mitteilungen sind nicht erlaubt', submit: null,
          body: `<p class="help-text">Der Browser hat die Erlaubnis ${perm === 'denied' ? 'blockiert' : 'nicht erteilt – die Abfrage wurde geschlossen oder automatisch unterdrückt'}. So schaltest du sie frei:</p>
            <ol class="help-steps"><li>Links neben der Adresse auf das <b>Schloss- bzw. Einstellungs-Symbol</b> klicken (am Handy: ⋮ → ⓘ / „Website-Einstellungen“).</li><li>Bei <b>Benachrichtigungen</b> „Zulassen“ wählen.</li><li>Seite neu laden und den Schalter erneut einschalten.</li></ol>
            ${brave ? '<p class="help-text">Du nutzt <b>Brave</b>: Dort zusätzlich unter <i>brave://settings/privacy</i> „Google-Dienste für Push-Nachrichten verwenden“ einschalten und Brave neu starten.</p>' : ''}
            <p class="muted admin-hint">Prüfe außerdem, ob Mitteilungen für den Browser im Betriebssystem erlaubt sind (Windows: Einstellungen → System → Benachrichtigungen; Handy: Einstellungen → Apps → Browser → Benachrichtigungen).</p>` });
        return renderAppSettings();
      }
      try {
        const reg = swReg || await navigator.serviceWorker.register('sw.js'); await navigator.serviceWorker.ready;
        let sub = await reg.pushManager.getSubscription(); if (!sub) sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: b64u(key) });
        await api.pushSubscribe(sub, deviceLabel()); toast('Push-Mitteilungen eingeschaltet ✓');
      } catch (e) { toast('Push konnte nicht eingeschaltet werden: ' + errMsg(e), 5000); }
    } else {
      const sub = await currentSub(); if (sub) { try { await api.pushUnsubscribe(sub.endpoint); } catch {} try { await sub.unsubscribe(); } catch {} }
      toast('Push-Mitteilungen ausgeschaltet');
    }
    renderAppSettings();
  }
  $('#push-setting')?.addEventListener('change', e => setPush(e.target.checked));
  $('#install-app')?.addEventListener('click', async () => { if (!installEvt) return renderAppSettings(); installEvt.prompt(); try { await installEvt.userChoice; } catch {} installEvt = null; renderAppSettings(); });
  initSW();

  // ───────────── Hilfe & Einführung ─────────────
  const PAGE_HELP = {
    overview: 'Deine Startseite. Mit „Übersicht anpassen“ kannst du Kacheln ein- und ausblenden, ihre Breite ändern und sie mit der Maus verschieben. „Wichtige Hinweise“ stehen immer oben.',
    members: 'Alle Mitglieder mit Rang, Fachbereichen und Abmeldungen. Ein Klick auf eine Person zeigt Details.',
    forum: 'Das Schwarze Brett für Neuigkeiten und Absprachen. Neue Beiträge seit deinem letzten Besuch werden gezählt.',
    calendar: 'Alle Termine. Oben zwischen Monat und Liste wechseln. Feste Besprechungen (🔁) werden automatisch eingetragen und lassen sich ausblenden.',
    meds: 'Nachschlagewerk zu Medikamenten: Wirkung, Anwendung, Herstellung und Preis.',
    book: 'Das Lehrbuch mit Kapiteln und Einträgen für die Ausbildung.',
    pharma: 'Bestand: aktueller Lagerbestand; rot = unter Soll. „Bestellliste“ sammelt alles unter Soll zum Kopieren. Rezepte: mit „Herstellen“ werden Zutaten automatisch abgebucht und das Produkt gutgeschrieben. Kassenbuch: Einnahmen und Ausgaben; die Häkchen lassen sich direkt anklicken.',
    prices: 'Die Preisliste. Trage Mengen ein, um eine Summe auszurechnen; mit „Verkauf buchen“ landet der Verkauf direkt in der Pharmazie.',
    equip: 'Pferde, Kutschen und Waffen. „Ausgeben“ trägt ein, wer etwas bekommen hat; „Zurück“ nimmt es wieder an. ⏱ zeigt den Verlauf.',
    contacts: 'Wichtige Ansprechpartner (★ = besonders wichtig) und Kooperationen mit Firmen.',
    quals: 'Wer welche Fachbereiche (Tierarzt, Ausbilder, Pharmazie) und den Eid hat.',
    absences: 'Abmeldungen: Wer ist wann nicht da und warum. Je nach Recht kannst du eigene oder auch fremde Abmeldungen eintragen.',
    blacklist: 'Personen, die nicht oder nur gegen Vorkasse behandelt werden. Wer das Recht hat, trägt direkt ein; alle anderen können Vorschläge machen, die von der Leitung freigegeben oder abgelehnt werden. Abgelaufene Einträge werden grau angezeigt.',
    dstats: 'Dienstzeiten pro Person im gewählten Zeitraum – zusammengerechnet aus der Stempeluhr.',
    notifications: 'Alle Meldungen an dich. Oben nach Art filtern, „Alle als gelesen markieren“ räumt auf.',
    admin: 'Oben den Bereich wählen (Personal, Rechte & Rollen, Einstellungen …), darunter den Reiter. Was du siehst, hängt von deinen Rechten ab.',
    settings: 'Farbschema, Online-Status, Benachrichtigungen und Passwort. Hier kannst du auch die Einführung noch einmal ansehen.'
  };
  const tip = (text, label = '?') => `<span class="tip" tabindex="0" role="button" title="${esc(text)}" data-tip-text="${esc(text)}">${label}</span>`;
  function addPageHelp() {
    Object.entries(PAGE_HELP).forEach(([pg, text]) => { const h = document.querySelector(`#page-${pg} .page-heading h1`); if (h && !h.querySelector('.tip')) h.insertAdjacentHTML('beforeend', ' ' + tip(text, 'ⓘ')); });
  }
  function showTip(el) { const text = el.dataset.tipText || el.getAttribute('title') || ''; if (!text) return; const h = el.closest('h1,h2,h3,h4,th,label')?.cloneNode(true); h?.querySelectorAll('.tip,button').forEach(x => x.remove()); modal({ eyebrow: 'KURZ ERKLÄRT', title: (h?.textContent || 'Hilfe').trim() || 'Hilfe', body: `<p class="help-text">${esc(text)}</p>`, submit: null }); }
  // Einführung: Schritt = [Titel, Text, Bild (optional), Bildunterschrift (optional)]. Bilder: img/tour/ (Beispieldaten)
  const TOUR = [
    ['Willkommen im Ärzteportal 👋', 'In wenigen Schritten zeigen wir dir, wo du was findest. Die Einführung kannst du jederzeit unter Einstellungen noch einmal ansehen.'],
    ['Das Menü', 'Links (am Handy über ☰) findest du alle Bereiche, sortiert in Gruppen wie Team, Wissen und Pharmazie & Ausrüstung. Ein Klick auf die Überschrift klappt eine Gruppe ein. Mit dem ☆ neben einem Eintrag heftest du ihn oben als Favorit an.', 'img/tour/overview.jpg', 'Links das Menü, darunter der Dienst-Knopf.'],
    ['Dienst an- und abmelden', 'Im roten Kasten „Außer Dienst“ wählst du eine Stadt und meldest dich mit „Anmelden“ an. Alle sehen dann, wer gerade im Dienst ist. Wer die Seite schließt, wird nach einer eingestellten Wartezeit automatisch abgemeldet.', 'img/tour/overview.jpg', 'Der rote Kasten zeigt, ob du gerade im Dienst bist.'],
    ['Deine Übersicht', 'Die Startseite richtest du mit „Übersicht anpassen“ selbst ein. „Wichtige Hinweise“ stehen immer ganz oben – bitte lies sie einmal durch, sie gelten für alle.', 'img/tour/overview.jpg', 'Wichtige Hinweise stehen immer oben.'],
    ['Schnell etwas anlegen', 'Mit „＋ Neu“ oben rechts kommst du von überall aus zu Verkauf, Abmeldung, Termin, Beitrag und mehr.'],
    ['Schwarzes Brett', 'Hier stehen Neuigkeiten, Absprachen und Umfragen. Wichtige Beiträge musst du mit „Gelesen ✓“ bestätigen – so weiß die Leitung, dass du sie gesehen hast.', 'img/tour/forum.jpg', 'Beiträge, Umfragen und Pflicht-Lektüre im Schwarzen Brett.'],
    ['Kalender & Zusagen', 'Im Kalender siehst du alle Termine, zwischen Monat und Liste wechselst du oben. Feste Besprechungen (🔁) werden automatisch eingetragen und lassen sich ausblenden. Bei Terminen kannst du zusagen; vor jedem Termin bekommst du eine Erinnerung.', 'img/tour/calendar.jpg', 'Feste Termine lassen sich mit dem Häkchen ausblenden.'],
    ['Benachrichtigungen', 'Alle Meldungen an dich an einer Stelle. Oben filterst du nach Art, und „Alle als gelesen markieren“ räumt auf.', 'img/tour/notifications.jpg', 'Die Zahl am Menü zeigt, wie viele Meldungen offen sind.'],
    ['Abmeldungen', 'Wer ist wann nicht da und warum? Eigene Abmeldungen trägst du hier ein. Je nach Recht kannst du auch für andere Mitglieder eintragen.', 'img/tour/absences.jpg', 'Abmeldungen mit Zeitraum und Grund.'],
    ['Pharmazie & Preisliste', 'Im Bestand siehst du den Lagerbestand; rot heißt: unter Soll. Die „Bestellliste“ sammelt alles, was fehlt. Rezepte stellst du mit „Herstellen“ her, Verkäufe buchst du in der Preisliste mit „Verkauf buchen“. Im Kassenbuch hakst du an, was bezahlt ist.', 'img/tour/pharma.jpg', 'Bestand, Rezepte und Kassenbuch in der Pharmazie.'],
    ['Lehrbuch & Diagnose-Hilfe', 'Das Lehrbuch hat Kapitel und Einträge für die Ausbildung. In der Diagnose-Hilfe wählst du Symptome an und bekommst passende Behandlungen vorgeschlagen.', 'img/tour/book.jpg', 'Kapitel und Einträge im Lehrbuch.'],
    ['Dein Profil', 'Hier pflegst du deinen Charakter und dein Charakterbild. Ein Klick auf ein Charakterbild zeigt es groß.', 'img/tour/profile.jpg', 'Dein Profil mit Charakterbild und Angaben.'],
    ['Verwaltung', 'Wenn du Rechte hast, findest du die Verwaltung im Menü. Oben wählst du den Bereich (z. B. Personal, Dienst, Einstellungen), darunter den Reiter. Was du siehst, hängt von deinen Rechten ab.', 'img/tour/admin.jpg', 'Die Verwaltung mit Bereichen und Reitern.'],
    ['Mitteilungen aufs Handy & Hilfe', 'Unter Einstellungen kannst du „Push-Mitteilungen“ einschalten und das Portal als App installieren. Wo ein ⓘ oder ? steht, bekommst du mit einem Klick eine kurze Erklärung. Viel Spaß im Dienst!'],
  ];
  function startTour(i = 0) {
    const [title, text, img, alt] = TOUR[i], last = i === TOUR.length - 1;
    const fig = img ? `<figure class="tour-fig"><img src="${img}" alt="${esc(alt || title)}" loading="lazy"><figcaption>${esc(alt || '')}</figcaption></figure>` : '';
    modal({ eyebrow: `EINFÜHRUNG · ${i + 1} / ${TOUR.length}`, title, submit: last ? 'Los geht’s' : 'Weiter',
      body: `<p class="help-text">${esc(text)}</p>${fig}<div class="tour-dots">${TOUR.map((_, j) => `<i class="${j === i ? 'on' : ''}"></i>`).join('')}</div>`,
      onSubmit: () => { if (last) { try { localStorage.setItem('arr_tour1_' + (S.me?.id || ''), '1'); } catch {} return true; } setTimeout(() => startTour(i + 1), 0); return false; } });
    $('#modal-cancel').textContent = last ? 'Schließen' : 'Überspringen';
  }
  function maybeTour() { try { if (localStorage.getItem('arr_tour1_' + (S.me?.id || ''))) return; localStorage.setItem('arr_tour1_' + (S.me?.id || ''), '1'); } catch { return; } setTimeout(() => { if (!$('#modal').open) startTour(0); }, 900); }
  // ───────────── Menü: Gruppen, Favoriten ─────────────
  const NAV_GROUPS = [['team', 'Team'], ['wissen', 'Wissen'], ['pharma', 'Pharmazie & Ausrüstung']];
  const NAV_GK = NAV_GROUPS.map(g => g[0]);
  let NAV_DEF = null;
  function navDef() {
    if (NAV_DEF) return NAV_DEF;
    const member = {}, pages = [];
    $$('#nav-sortable .nav-group').forEach(g => g.querySelectorAll('.nav-link[data-page]').forEach(l => { member[l.dataset.page] = g.dataset.group; pages.push(l.dataset.page); }));
    return (NAV_DEF = { member, pages });
  }
  const isMarker = x => typeof x === 'string' && x[0] === 'g' && NAV_GK.includes(x.slice(1));
  function navLayout(saved = S.settings?.nav_order) {
    const def = navDef(), sv = (Array.isArray(saved) ? saved : []).filter(x => typeof x === 'string'), res = [], placed = new Set();
    const getG = k => { let g = res.find(x => x.g === k); if (!g) { g = { g: k, items: [] }; res.push(g); } return g; };
    if (sv.some(isMarker)) {
      let cur = null;
      sv.forEach(x => { if (isMarker(x)) { cur = getG(x.slice(1)); return; } if (!def.member[x] || placed.has(x)) return; (cur || getG(def.member[x])).items.push(x); placed.add(x); });
    } else NAV_GK.forEach(g => { const gi = getG(g); sv.filter(x => def.member[x] === g && !placed.has(x)).forEach(x => { gi.items.push(x); placed.add(x); }); });
    NAV_GK.forEach(getG);
    def.pages.filter(x => !placed.has(x)).forEach(x => getG(def.member[x]).items.push(x));
    return res;
  }
  const navFlat = L => L.flatMap(x => ['g' + x.g, ...x.items]);
  const navDefaultFlat = () => navFlat(NAV_GK.map(g => ({ g, items: navDef().pages.filter(x => navDef().member[x] === g) })));
  const navSrc = k => document.querySelector(`.navigation .nav-link[data-page="${k}"]:not(.fav-link)`);
  function navCollapsed() { try { return new Set(JSON.parse(localStorage.getItem('arr_navc') || '[]')); } catch { return new Set(); } }
  function toggleNavGroup(g) { const c = navCollapsed(); c.has(g) ? c.delete(g) : c.add(g); try { localStorage.setItem('arr_navc', JSON.stringify([...c])); } catch {} updateNavGroups(); }
  function updateNavGroups() {
    const c = navCollapsed();
    $$('.navigation .nav-group').forEach(g => {
      const k = g.dataset.group;
      if (k !== 'fav') g.classList.toggle('hidden', ![...g.querySelectorAll('.nav-link[data-page]')].some(l => !l.classList.contains('hidden')));
      g.classList.toggle('collapsed', c.has(k));
      g.querySelector('.nav-gh')?.setAttribute('aria-expanded', String(!c.has(k)));
    });
  }
  function applyNavOrder() {
    const wrap = $('#nav-sortable'); if (!wrap) return;
    navDef();
    const L = navLayout(), sig = navFlat(L).join(), nav = wrap.closest('.navigation'), top = nav ? nav.scrollTop : 0;
    if (wrap.dataset.sig !== sig) {
      L.forEach(({ g, items }) => { const grp = wrap.querySelector(`.nav-group[data-group="${g}"]`); if (!grp) return; const body = grp.querySelector('.nav-gb'); wrap.appendChild(grp); items.forEach(k => { const l = wrap.querySelector(`.nav-link[data-page="${k}"]`); if (l) body.appendChild(l); }); });
      wrap.dataset.sig = sig;
    }
    updateNavGroups(); renderFavs(); renderBottomBar(); renderNewMenu();
    if (nav) nav.scrollTop = top;
  }
  const favsOf = () => { const e = (Array.isArray(S.dashboard) ? S.dashboard : []).find(x => x && x.id === '_fav'); return (Array.isArray(e?.f) ? e.f : []).filter(k => typeof k === 'string'); };
  const favEntry = () => { const f = favsOf(); return f.length ? [{ id: '_fav', f }] : []; };
  function renderFavs() {
    const box = $('#nav-favs'); if (!box) return;
    const favs = favsOf(), f = favs.filter(k => { const l = navSrc(k); return l && !l.classList.contains('hidden'); });
    box.innerHTML = f.map(k => { const c = navSrc(k).cloneNode(true); c.removeAttribute('id'); c.classList.add('fav-link'); c.querySelectorAll('[id]').forEach(x => x.removeAttribute('id')); c.querySelectorAll('.nav-star').forEach(x => x.remove()); return c.outerHTML; }).join('');
    $('#nav-fav-group')?.classList.toggle('hidden', !f.length);
    $$('.navigation .nav-link[data-page]:not(.fav-link)').forEach(l => {
      let st = l.querySelector('.nav-star'); if (!st) { st = document.createElement('span'); st.className = 'nav-star'; st.setAttribute('role', 'button'); l.appendChild(st); }
      const on = favs.includes(l.dataset.page); st.textContent = on ? '★' : '☆'; st.classList.toggle('on', on); st.title = on ? 'Aus den Favoriten entfernen' : 'Als Favorit anheften'; st.setAttribute('aria-label', st.title); st.dataset.fav = l.dataset.page;
    });
  }
  async function toggleFav(k) {
    const cur = favsOf(), add = !cur.includes(k), next = add ? [...cur, k].slice(-8) : cur.filter(x => x !== k);
    const before = S.dashboard, base = (Array.isArray(S.dashboard) ? S.dashboard : []).filter(x => x && x.id !== '_fav');
    S.dashboard = next.length ? [...base, { id: '_fav', f: next }] : (base.length ? base : null);
    renderFavs(); renderBottomBar();
    if (!await guarded(() => api.saveDashboard(S.dashboard), add ? 'Als Favorit angeheftet ⭐' : 'Favorit entfernt')) { S.dashboard = before; renderFavs(); renderBottomBar(); }
  }
  const navLabel = k => { const l = navSrc(k); if (!l) return { icon: '', name: k }; const c = l.cloneNode(true); c.querySelectorAll('.nav-count,.nav-star').forEach(x => x.remove()); const icon = c.querySelector('.nav-icon')?.textContent || ''; c.querySelector('.nav-icon')?.remove(); return { icon, name: c.textContent.trim() }; };
  function renderAdminNav(body) {
    const flat = navFlat(navLayout()), gl = Object.fromEntries(NAV_GROUPS);
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">MENÜ</p><h3>Gruppen &amp; Reihenfolge</h3></div><button type="button" class="button ghost sm-btn" data-nav-reset>Standard wiederherstellen</button></div>
      <p class="muted admin-hint">Mit der Maus am Griff ⠿ ziehen und loslassen – auch in eine andere Gruppe – oder mit ▲ ▼ verschieben. Gilt sofort für alle. Wer einen Bereich nicht sehen darf, bekommt ihn trotzdem nicht angezeigt; leere Gruppen werden ausgeblendet.</p>
      <ol class="nav-sort" id="nav-sort">${flat.map((k, i) => { if (isMarker(k)) return `<li class="nav-sort-head" data-nav-key="${k}">${esc(gl[k.slice(1)] || k)}</li>`; const { icon, name } = navLabel(k); return `<li class="nav-sort-item" draggable="true" data-nav-key="${k}"><span class="drag-grip" title="Ziehen zum Sortieren">⠿</span><span class="nav-icon">${esc(icon)}</span><b>${esc(name)}</b><span class="mv"><button type="button" class="mvb" data-nav-move="-1" data-nav-k="${k}" aria-label="Nach oben" ${i <= 1 ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-nav-move="1" data-nav-k="${k}" aria-label="Nach unten" ${i === flat.length - 1 ? 'disabled' : ''}>▼</button></span></li>`; }).join('')}</ol></div>`;
    const ol = $('#nav-sort'); let drag = null;
    ol.addEventListener('dragstart', e => { drag = e.target.closest('.nav-sort-item'); if (!drag) return; drag.classList.add('dragging'); e.dataTransfer.effectAllowed = 'move'; try { e.dataTransfer.setData('text/plain', drag.dataset.navKey); } catch {} });
    ol.addEventListener('dragover', e => { if (!drag) return; e.preventDefault(); const over = e.target.closest('.nav-sort-item, .nav-sort-head'); if (!over || over === drag) return; const r = over.getBoundingClientRect(); const after = over.matches('.nav-sort-head') ? true : e.clientY > r.top + r.height / 2; if (!after && over === ol.firstElementChild) return; ol.insertBefore(drag, after ? over.nextSibling : over); });
    ol.addEventListener('drop', e => e.preventDefault());
    ol.addEventListener('dragend', () => { if (!drag) return; drag.classList.remove('dragging'); drag = null; saveNavOrder([...ol.children].map(x => x.dataset.navKey)); });
  }
  async function saveNavOrder(order) {
    const before = S.settings.nav_order;
    if (order.join() === navFlat(navLayout()).join()) return renderAdmin();
    S.settings.nav_order = order; applyNavOrder(); renderAdmin();
    if (!await guarded(() => api.saveNavOrder(order), 'Menü gespeichert ✓')) { S.settings.nav_order = before; applyNavOrder(); renderAdmin(); }
  }
  // ───────────── Handy-Leiste & „＋ Neu“ ─────────────
  function renderBottomBar() {
    const bar = $('#bottom-bar'); if (!bar || !S.me) return;
    const d = myDuty(), favs = favsOf().filter(k => { const l = navSrc(k); return l && !l.classList.contains('hidden') && k !== 'overview' && k !== 'notifications'; });
    const fallback = ['calendar', 'pharma', 'forum', 'members'].filter(k => { const l = navSrc(k); return l && !l.classList.contains('hidden'); });
    const slot = [...favs, ...fallback.filter(k => !favs.includes(k))][0];
    const item = (k, extra = '') => { const { icon, name } = navLabel(k); const cur = (S.page === 'post' ? 'forum' : S.page) === k; return `<button type="button" class="bb-item ${cur ? 'active' : ''}" data-page="${k}"><span class="bb-icon">${esc(icon)}${extra}</span><small>${esc(({ notifications: 'Meldungen', forum: 'Brett', dstats: 'Statistik', absences: 'Abmeldung' })[k] || (name.length > 12 ? name.slice(0, 11) + '…' : name))}</small></button>`; };
    const unread = S.notifications.filter(n => !n.read).length;
    bar.innerHTML = item('overview') + (slot ? item(slot) : '')
      + (d || can('duty_clock') ? `<button type="button" class="bb-duty ${d ? 'on' : ''}" data-bb-duty aria-label="${d ? 'Dienst beenden' : 'In den Dienst'}"><span>${d ? '⏹' : '▶'}</span><small>${d ? 'Im Dienst' : 'Dienst'}</small></button>` : '')
      + item('notifications', unread ? `<i class="bb-pip">${unread > 9 ? '9+' : unread}</i>` : '')
      + '<button type="button" class="bb-item" data-bb-menu><span class="bb-icon">☰</span><small>Menü</small></button>';
  }
  function newActions() {
    const a = [];
    if (can('psale_edit') && recsOf('price').length) a.push(['data-sell-new', '＄', 'Verkauf buchen']);
    if (can('precipe_view') && can('pharma_produce')) a.push(['data-quick="produce"', '⚗', 'Herstellen']);
    if (can('absence_self') || can('absence_others')) a.push(['data-abs-new', '⏏', 'Abmeldung eintragen']);
    if (can('forum_new')) a.push(['data-action="new-post"', '✎', 'Beitrag schreiben']);
    if (can('events_create')) a.push(['data-action="new-event"', '▦', 'Termin planen']);
    if (recCan('notice', true)) a.push(['data-rec-new="notice"', '❗', 'Wichtigen Hinweis']);
    if (can('blacklist_edit') || can('blacklist_suggest')) a.push(['data-bl-add', '⛔', can('blacklist_edit') ? 'Blacklist-Eintrag' : 'Blacklist-Vorschlag']);
    if (recCan('pharma_cash', true)) a.push(['data-rec-new="pharma_cash"', '🧾', 'Kassenbuch-Eintrag']);
    if (recCan('contact', true)) a.push(['data-rec-new="contact"', '✉', 'Kontakt']);
    if (recCanAdd('applicant')) a.push(['data-rec-new="applicant"', '✎', 'Bewerber']);
    if (can('broadcast')) a.push(['data-broadcast-new', '✦', 'Rundschreiben']);
    if (can('invite')) a.push(['data-user-new', '＋', 'Benutzer anlegen']);
    return a;
  }
  function renderNewMenu() {
    const a = newActions(), w = $('#new-wrap'); if (!w) return;
    w.classList.toggle('hidden', !a.length);
    $('#new-menu').innerHTML = `<p class="eyebrow">SCHNELL ANLEGEN</p>` + a.map(([attr, ic, l]) => `<button type="button" class="new-item" role="menuitem" ${attr}><span>${ic}</span>${esc(l)}</button>`).join('');
  }
  function toggleNewMenu(open) { const m = $('#new-menu'); if (!m) return; const on = open ?? m.classList.contains('hidden'); if (on) renderNewMenu(); m.classList.toggle('hidden', !on); $('#new-btn')?.setAttribute('aria-expanded', String(on)); }

  // ───────────── Abmeldungen ─────────────
  const canAbsFor = uid => { const p = profileById(uid); if (!p) return false; if (uid === S.me.id) return can('absence_self') || can('absence_others'); return can('absence_others') && (S.me.is_owner || outranks(p)); };
  function renderAbsences() {
    const el = $('#absences-body'); if (!el) return;
    const t = todayStr(), q = (S.absQ || '').trim().toLowerCase(), showPast = !!S.absPast;
    const list = S.absences.filter(a => profileById(a.user_id)).filter(a => !q || [nameOf(a.user_id), a.reason, tgOf(a.user_id)].join(' ').toLowerCase().includes(q));
    const cur = list.filter(a => a.date_from <= t && a.date_until >= t).sort((a, b) => a.date_until.localeCompare(b.date_until));
    const plan = list.filter(a => a.date_from > t).sort((a, b) => a.date_from.localeCompare(b.date_from));
    const past = list.filter(a => a.date_until < t).sort((a, b) => b.date_until.localeCompare(a.date_until));
    const canNew = can('absence_self') || can('absence_others');
    const days = a => Math.round((new Date(a.date_until) - new Date(a.date_from)) / 864e5) + 1;
    const table = (rows, kind) => rows.length ? `<div class="table-wrap"><table class="data-table rec-table abs-table"><thead><tr><th>Mitglied</th><th>Von</th><th>Bis</th><th>Dauer</th><th>Grund</th><th class="right"></th></tr></thead><tbody>${rows.map(a => { const p = profileById(a.user_id), ed = canAbsFor(a.user_id); return `<tr class="${a.user_id === S.me.id ? 'row-me' : ''}"><td data-l=""><button type="button" class="member-name" data-member="${p.id}">${avatar(p)}<span><b>${esc(p.display_name)}</b>${p.tg ? ` <span class="tg-tag">TG ${esc(p.tg)}</span>` : ''}</span></button></td><td data-l="Von" class="nowrap">${fmtDay(a.date_from)}</td><td data-l="Bis" class="nowrap">${fmtDay(a.date_until)}${kind === 'cur' ? `<br><small class="muted">${a.date_until === t ? 'endet heute' : 'noch ' + (Math.round((new Date(a.date_until) - new Date(t)) / 864e5)) + ' Tag(e)'}</small>` : kind === 'plan' ? `<br><small class="muted">in ${Math.round((new Date(a.date_from) - new Date(t)) / 864e5)} Tag(en)</small>` : ''}</td><td data-l="Dauer" class="nowrap">${days(a)} Tag${days(a) === 1 ? '' : 'e'}</td><td data-l="Grund">${a.reason ? esc(a.reason) : '<span class="muted">–</span>'}</td><td class="right" data-l="">${ed ? `<div class="row-actions">${kind === 'cur' ? `<button type="button" class="button ghost sm-btn" data-abs-end="${a.id}" title="Abmeldung heute beenden">Zurück</button>` : ''}<button type="button" class="icon-button small-icon" data-abs-edit="${a.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-abs-del="${a.id}" title="Löschen" aria-label="Löschen">🗑</button></div>` : ''}</td></tr>`; }).join('')}</tbody></table></div>` : `<p class="muted empty-line">${kind === 'cur' ? 'Gerade ist niemand abgemeldet.' : kind === 'plan' ? 'Keine geplanten Abmeldungen.' : 'Keine vergangenen Abmeldungen.'}</p>`;
    el.innerHTML = `<div class="toolbar wrap-tools rec-tools"><label class="search-box wide-search"><span>⌕</span><input id="abs-search" value="${esc(S.absQ || '')}" placeholder="Name, TG oder Grund suchen …"></label><label class="check-row inline-check"><input type="checkbox" id="abs-past" ${showPast ? 'checked' : ''}>Vergangene zeigen</label>${canNew ? '<button type="button" class="button primary" data-abs-new>＋ Abmeldung eintragen</button>' : ''}</div>
      <div class="panel table-panel med-group"><div class="med-group-head"><h3>Aktuell abgemeldet</h3><span class="pill muted-pill">${cur.length}</span></div>${table(cur, 'cur')}</div>
      <div class="panel table-panel med-group"><div class="med-group-head"><h3>Geplant</h3><span class="pill muted-pill">${plan.length}</span></div>${table(plan, 'plan')}</div>
      ${showPast ? `<div class="panel table-panel med-group"><div class="med-group-head"><h3>Vergangen</h3><span class="pill muted-pill">${past.length}</span></div>${table(past, 'past')}</div>` : ''}
      <p class="muted admin-hint">${can('absence_others') ? 'Du kannst Abmeldungen für dich und für Mitglieder unter deinem Rang eintragen und bearbeiten.' : can('absence_self') ? 'Du kannst deine eigenen Abmeldungen eintragen und bearbeiten.' : 'Abmeldungen eintragen dürfen nur berechtigte Mitglieder.'}${can('absence_view') ? '' : ' Du siehst nur deine eigenen Abmeldungen.'}</p>`;
  }
  function openAbsenceEditor(aid = null) {
    const a = aid ? S.absences.find(x => x.id === aid) : null, t = todayStr();
    const others = can('absence_others');
    const users = S.profiles.filter(p => ['active', 'invited'].includes(p.status) && canAbsFor(p.id)).sort((x, y) => x.display_name.localeCompare(y.display_name, 'de'));
    const uid = a?.user_id || S.me.id;
    const max = (() => { const d = new Date(); d.setDate(d.getDate() + 365); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`; })();
    modal({
      eyebrow: 'ABMELDUNG', title: a ? 'Abmeldung bearbeiten' : 'Abmeldung eintragen', submit: a ? 'Speichern' : 'Eintragen',
      body: `<div class="form-grid">${others ? `<label class="field full-field">Mitglied<select class="select-box" name="user">${users.map(p => `<option value="${p.id}" ${p.id === uid ? 'selected' : ''}>${esc(p.display_name)}${p.id === S.me.id ? ' (ich)' : ''}</option>`).join('')}</select></label>` : `<input type="hidden" name="user" value="${S.me.id}">`}
        <label class="field">Von<input type="date" name="from" required max="${max}" value="${esc(a?.date_from || t)}"></label>
        <label class="field">Bis<input type="date" name="until" required max="${max}" value="${esc(a?.date_until || '')}"></label>
        <label class="field full-field">Grund (optional)<input name="reason" maxlength="200" value="${esc(a?.reason || '')}" placeholder="z. B. Urlaub, Krank, Familie"></label></div>`,
      onSubmit: async fd => {
        const u = String(fd.get('user') || S.me.id), f = String(fd.get('from') || ''), un = String(fd.get('until') || ''), r = String(fd.get('reason') || '').trim();
        if (!f || !un) { toast('Bitte „Von“ und „Bis“ angeben.'); return false; }
        if (un < f) { toast('„Bis“ darf nicht vor „Von“ liegen.'); return false; }
        const ok = await guarded(() => api.saveAbsence(a?.id || null, u, f, un, r), a ? 'Abmeldung gespeichert ✓' : 'Abmeldung eingetragen ✓');
        if (ok) await reload(); return !!ok;
      }
    });
  }
  async function endAbsence(aid) {
    const a = S.absences.find(x => x.id === aid); if (!a) return;
    const t = todayStr(), y = (() => { const d = new Date(); d.setDate(d.getDate() - 1); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`; })();
    const until = a.date_from > y ? null : y;
    const ok = until ? await guarded(() => api.saveAbsence(a.id, a.user_id, a.date_from, until, a.reason), `${nameOf(a.user_id)} ist wieder da ✓`) : await guarded(() => api.deleteAbsence(a.id), `${nameOf(a.user_id)} ist wieder da ✓`);
    if (ok) await reload();
  }
  function askDeleteAbsence(aid) {
    const a = S.absences.find(x => x.id === aid); if (!a) return;
    confirmBox('Abmeldung löschen?', `Die Abmeldung von ${nameOf(a.user_id)} (${fmtDay(a.date_from)} – ${fmtDay(a.date_until)}) wird gelöscht.`, 'Löschen', async () => {
      const ok = await guarded(() => api.deleteAbsence(aid), 'Gelöscht.'); if (ok) await reload(); return ok;
    });
  }

  // ───────────── Datensätze: Adressbuch, Pharmazie, Ausrüstung, Bewerbungen, Kündigungen ─────────────
  const STATUS_EQ = ['Im Stall', 'Im Lager', 'Im Einsatz', 'Bei Rosie', 'Bei Kate', 'In Reparatur', 'Verloren', 'Zerstört', 'Verkauft'];
  const CONTACT_GROUPS = ['Army of the United States', 'Marshals & Sheriffs', 'Justiz', 'Regierung & Sonstiges'];
  const F = (k, l, type = 'text', extra = {}) => ({ k, l, type, ...extra });
  const REC = {
    contact: { name: 'Kontakt', view: 'contacts_view', edit: 'contacts_edit', title: r => r.name, fields: [F('group', 'Bereich', 'select', { opts: CONTACT_GROUPS, req: true }), F('sub', 'Einheit / Ort', 'text', { list: true, ph: 'z. B. Fort Wallace, Sheriff Valentine' }), F('rank', 'Rang / Funktion'), F('name', 'Name', 'text', { req: true }), F('tg', 'TG', 'tg'), F('prio', 'Wichtiger Ansprechpartner ★', 'bool')], cols: ['prio', 'sub', 'rank', 'name', 'tg'] },
    partner: { name: 'Kooperation', view: 'partners_view', edit: 'partners_edit', title: r => r.company, fields: [F('company', 'Firma / Partner', 'text', { req: true }), F('contact', 'Ansprechpartner'), F('tg', 'TG', 'tg'), F('discount', 'Rabatt beim Verkauf (%)', 'text', { ph: 'z. B. 10' }), F('benefits', 'Vorteile / Absprachen', 'area')], cols: ['company', 'contact', 'tg', 'discount', 'benefits'] },
    applicant: { name: 'Bewerbung', view: 'applicants_view', add: 'applicants_add', edit: 'applicants_edit', title: r => r.name, fields: [F('name', 'Name', 'text', { req: true }), F('date', 'Datum', 'text', { ph: 'z. B. 21.12.' }), F('by', 'Angenommen von (Kürzel)', 'text', { ph: 'z. B. K.B.' }), F('tg', 'TG', 'tg'), F('info', 'Infos', 'area'), F('reminded', 'Erinnerung geschickt', 'bool', { mgmt: true }), F('record', 'Führungszeugnis da', 'bool', { mgmt: true }), F('interview_date', 'Gesprächstermin', 'text', { ph: 'z. B. 22.12. 20:00' }), F('interview', 'Gespräch geführt', 'bool', { mgmt: true }), F('hired', 'Eingestellt', 'bool', { mgmt: true })], cols: ['name', 'date', 'by', 'tg', 'info', 'reminded', 'record', 'interview', 'hired'] },
    resignation: { name: 'Kündigung', view: 'resign_view', edit: 'resign_edit', title: r => r.name, fields: [F('date', 'Wann', 'text', { ph: 'z. B. 21.12.' }), F('name', 'Wer', 'text', { req: true }), F('rank', 'Rang'), F('reason', 'Grund', 'area'), F('notes', 'Notizen', 'area')], cols: ['date', 'name', 'rank', 'reason', 'notes'] },
    pharma_stock: { name: 'Lagerartikel', view: 'pstock_view', edit: 'pstock_edit', title: r => r.name, fields: [F('name', 'Artikel', 'text', { req: true }), F('amount', 'Bestand', 'text', { ph: 'z. B. 120' }), F('target', 'Soll-Bestand', 'text', { ph: 'Optional' }), F('note', 'Notiz', 'area')], cols: ['name', 'amount', 'target', 'note'] },
    pharma_sale: { name: 'Verkauf', view: 'psale_view', edit: 'psale_edit', title: r => r.product, fields: [F('date', 'Datum', 'text', { ph: 'z. B. 21.12.' }), F('product', 'Produkt', 'text', { req: true }), F('qty', 'Stückzahl'), F('buyer', 'Käufer'), F('doctor', 'Arzt / Verkäufer'), F('total', 'Betrag ($)', 'money')], cols: ['date', 'product', 'qty', 'buyer', 'doctor', 'total'] },
    pharma_cash: { name: 'Kassenbuch-Eintrag', view: 'pcash_view', edit: 'pcash_edit', title: r => r.item || r.party, fields: [F('date', 'Datum', 'text', { ph: 'z. B. 21.12.' }), F('staff', 'Mitarbeiter'), F('party', 'Geschäftspartner'), F('accepted', 'Angenommen von'), F('item', 'Ware / Leistung', 'area'), F('income', 'Einnahme ($)', 'money'), F('expense', 'Ausgabe ($)', 'money'), F('ordered', 'Bestellt', 'bool'), F('order_date', 'Bestelldatum'), F('delivered', 'Geliefert', 'bool'), F('delivery_date', 'Lieferdatum'), F('stored', 'Eingelagert', 'bool'), F('paid', 'Bezahlt', 'bool')], cols: ['date', 'staff', 'party', 'item', 'ordered', 'delivered', 'stored', 'paid', 'income', 'expense'] },
    pharma_collect: { name: 'Sammelauftrag', view: 'pcollect_view', edit: 'pcollect_edit', title: r => r.item, fields: [F('item', 'Was', 'text', { req: true }), F('amount', 'Menge'), F('who', 'Wer sammelt'), F('done', 'Erledigt', 'bool')], cols: ['item', 'amount', 'who', 'done'] },
    horse: { name: 'Pferd', view: 'horses_view', edit: 'horses_edit', title: r => r.name, fields: [F('name', 'Name', 'text', { req: true }), F('sex', 'Geschlecht', 'select', { opts: ['Stute', 'Hengst', 'Wallach'] }), F('stall', 'Stall-ID'), F('status', 'Status', 'select', { opts: STATUS_EQ }), F('recipient', 'Ausgegeben an'), F('issued_at', 'Ausgabedatum'), F('issued_by', 'Ausgegeben von'), F('info', 'Infos', 'area')], cols: ['name', 'sex', 'stall', 'status', 'recipient', 'issued_at', 'issued_by', 'info'] },
    carriage: { name: 'Kutsche', view: 'carriages_view', edit: 'carriages_edit', title: r => r.name, fields: [F('name', 'Kutsche', 'text', { req: true }), F('status', 'Status', 'select', { opts: STATUS_EQ }), F('recipient', 'Ausgegeben an'), F('issued_at', 'Ausgabedatum'), F('issued_by', 'Ausgegeben von')], cols: ['name', 'status', 'recipient', 'issued_at', 'issued_by'] },
    price: { name: 'Preis', view: 'prices_view', edit: 'prices_edit', title: r => r.name, fields: [F('section', 'Bereich', 'select', { opts: ['Verkauf', 'Behandlung', 'Einkauf'], req: true }), F('name', 'Artikel / Leistung', 'text', { req: true }), F('price', 'Preis ($)', 'money', { req: true }), F('stock_id', 'Lagerartikel', 'stock'), F('note', 'Hinweis', 'text', { ph: 'z. B. Nur von Tierärzten' })], cols: ['name', 'price', 'stock_id', 'note'] },
    document: { name: 'Dokument', view: 'docs_view', edit: 'docs_edit', title: r => r.title, fields: [F('title', 'Titel', 'text', { req: true, ph: 'z. B. RR Ärzte Changelog' }), F('url', 'Link', 'text', { ph: 'https://… (leer lassen bei hochgeladener Datei)' }), F('note', 'Beschreibung', 'text', { ph: 'Optional' })], cols: ['title', 'url', 'note'] },
    notice: { name: 'Hinweis', view: 'notice_view', edit: 'notice_edit', title: r => r.title, fields: [F('title', 'Überschrift', 'text', { req: true, ph: 'z. B. Feldübungen' }), F('text', 'Hinweis', 'area', { req: true })], cols: ['title', 'text'] },
    recipe: { name: 'Rezept', view: 'precipe_view', edit: 'precipe_edit', title: r => r.name, fields: [F('name', 'Produkt', 'text', { req: true })], cols: ['name'] },
    weapon: { name: 'Waffe', view: 'weapons_view', edit: 'weapons_edit', title: r => [r.model, r.serial].filter(Boolean).join(' · ') || 'Waffe', fields: [F('model', 'Modell', 'select', { opts: ['Navy', 'LeMat', 'Cattleman', 'Schofield', 'Volcanic', 'Mauser'], free: true }), F('serial', 'Seriennummer'), F('status', 'Status', 'select', { opts: STATUS_EQ }), F('recipient', 'Ausgegeben an'), F('issued_at', 'Ausgabedatum'), F('approved_by', 'Genehmigt von')], cols: ['model', 'serial', 'status', 'recipient', 'issued_at', 'approved_by'] }
  };
  const recCan = (kind, write) => { const s = REC[kind]; return !!s && can(write ? s.edit : s.view); };
  const recCanAdd = kind => { const s = REC[kind]; return !!s && can(s.add || s.edit); };
  const recsOf = kind => S.records.filter(r => r.kind === kind).sort((a, b) => (a.sort - b.sort) || String(a.created_at).localeCompare(String(b.created_at)));
  const recField = (kind, k) => REC[kind].fields.find(f => f.k === k);
  const money = n => (Number(n) || 0).toLocaleString('de-DE', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' $';
  function statusChip(v) {
    if (!v) return '<span class="muted">–</span>';
    const c = /stall|lager/i.test(v) ? 'ok' : /einsatz/i.test(v) ? 'use' : /zerstört|verloren|verkauft/i.test(v) ? 'bad' : 'unk';
    return `<span class="st-chip ${c}">${esc(v)}</span>`;
  }
  function recCell(kind, r, k) {
    const f = recField(kind, k), v = r.data[k];
    if (f.type === 'bool') {
      const lab = k === 'prio' ? (v ? '★' : '☆') : (v ? '✓' : '');
      return recCan(kind, true) ? `<button type="button" class="rec-check ${v ? 'on' : ''} ${k === 'prio' ? 'star' : ''}" data-rec-toggle="${r.id}" data-rec-key="${k}" title="${esc(f.l)}" aria-label="${esc(f.l)}">${lab}</button>` : (v ? `<span class="rec-check on ${k === 'prio' ? 'star' : ''}">${lab}</span>` : '<span class="muted">–</span>');
    }
    if (kind === 'pharma_stock' && k === 'name') return `${esc(v || '')} <button type="button" class="mini-hist" data-stock-hist="${r.id}" title="Bestandsverlauf" aria-label="Bestandsverlauf">⏱</button>`;
    if (kind === 'pharma_sale' && k === 'product' && r.data.cancelled) return `<s>${esc(v || '')}</s> <span class="tag tag-storno" title="${esc([r.data.cancelled_by, r.data.cancel_reason].filter(Boolean).join(' – '))}">storniert</span>`;
    if (kind === 'pharma_sale' && k === 'total' && r.data.discount && v !== undefined) return `<span class="nowrap">${money(v)}</span> <small class="muted">−${esc(r.data.discount)} %</small>`;
    if (f.type === 'stock') { const st = v && S.records.find(x => x.id === v); return st ? `<span class="tag">📦 ${esc(st.data.name)}</span>` : '<span class="muted">–</span>'; }
    if (kind === 'partner' && k === 'discount' && v) return `${esc(v)} %`;
    if (v === undefined || v === null || v === '') return '<span class="muted">–</span>';
    if (f.type === 'money' && (kind === 'price' || kind === 'pharma_sale')) return `<span class="nowrap">${money(v)}</span>`;
    if (f.type === 'money') return `<span class="nowrap ${k === 'income' ? 'pos' : 'neg'}">${k === 'income' ? '+' : '−'} ${money(v)}</span>`;
    if (f.type === 'tg') return `<span class="tg-tag">${esc(v)}</span>`;
    if (k === 'status') return statusChip(v);
    if (kind === 'applicant' && k === 'interview' && r.data.interview_date) return `${v ? '✓' : ''} <small>${esc(r.data.interview_date)}</small>`;
    return esc(v).replace(/\n/g, '<br>');
  }
  // Tabelle für eine Datensatz-Art (Suche, Sortieren ▲▼, Häkchen direkt anklickbar)
  function hiddenCols(kind) { try { const h = JSON.parse(localStorage.getItem('arr_cols') || '{}'); return new Set(Array.isArray(h[kind]) ? h[kind] : []); } catch { return new Set(); } }
  function setHiddenCols(kind, list) { try { const h = JSON.parse(localStorage.getItem('arr_cols') || '{}'); h[kind] = list; localStorage.setItem('arr_cols', JSON.stringify(h)); } catch {} }
  function openColsEditor(kind) {
    const hid = hiddenCols(kind), cols = REC[kind].cols;
    modal({ eyebrow: 'ANSICHT', title: 'Spalten: ' + REC[kind].name, submit: 'Übernehmen',
      body: `<p class="muted admin-hint">Wähle, welche Spalten in der Tabelle angezeigt werden. Gilt nur auf diesem Gerät; auf dem Handy werden ohnehin alle Angaben als Karte gezeigt.</p><div class="perm-checks">${cols.map(k => `<label class="check-row"><input type="checkbox" name="col" value="${k}" ${hid.has(k) ? '' : 'checked'}>${esc(k === 'prio' ? 'Priorität ★' : recField(kind, k).l)}</label>`).join('')}</div>`,
      onSubmit: fd => { const on = fd.getAll('col'); if (!on.length) { toast('Mindestens eine Spalte muss sichtbar bleiben.'); return false; } setHiddenCols(kind, cols.filter(k => !on.includes(k))); renderPage(S.page); toast('Ansicht gespeichert ✓'); return true; } });
  }
  // Aus dem Verkaufsfenster entstandene Verkäufe & ihre Kassenbuchungen: nur per Storno änderbar
  function recLocked(kind, r) {
    if (kind === 'pharma_sale' && (r.data.items || r.data.cash_id) && !r.data.cancelled) return 'Nur per Storno (↩) änderbar – Lager und Kassenbuch werden dabei korrigiert';
    if (kind === 'pharma_cash' && (r.data.storno_of || recsOf('pharma_sale').some(x => x.data.cash_id === r.id))) return 'Gehört zu einem Verkauf – Betrag und Löschen nur über Storno des Verkaufs';
    return '';
  }
  function recTable(kind, list, { filtered = false, cols = REC[kind].cols, rowCls = () => '', scope = null, noMove = false } = {}) {
    const edit = recCan(kind, true), all = scope || recsOf(kind), mvOn = edit && !noMove;
    { const hid = hiddenCols(kind), vis = cols.filter(k => !hid.has(k)); if (vis.length) cols = vis; }
    if (!list.length) return `<p class="muted empty-line">${all.length ? 'Nichts gefunden.' : 'Noch keine Einträge.'}</p>`;
    return `<div class="table-wrap"><table class="data-table rec-table rec-${kind}"><thead><tr>${mvOn ? '<th class="mv-col"></th>' : ''}${cols.map(k => `<th class="c-${k}">${k === 'prio' ? '★' : esc(recField(kind, k).l.replace(/ \(\$\)$/, ''))}</th>`).join('')}${edit ? '<th class="right"></th>' : ''}</tr></thead><tbody>${list.map(r => {
      const i = all.indexOf(r);
      return `<tr class="${rowCls(r)}">${mvOn ? `<td class="mv-col" data-l=""><span class="mv"><button type="button" class="mvb" data-rec-move="-1" data-rec-id="${r.id}" aria-label="Nach oben" ${i === 0 || filtered ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-rec-move="1" data-rec-id="${r.id}" aria-label="Nach unten" ${i === all.length - 1 || filtered ? 'disabled' : ''}>▼</button></span></td>` : ''}${cols.map((k, ci) => { const f = recField(kind, k), v = r.data[k], empty = f.type !== 'bool' && (v === undefined || v === null || v === ''); return `<td data-l="${k === 'prio' ? 'Priorität' : esc(f.l)}" class="c-${k} t-${f.type}${empty ? ' is-empty' : ''}${ci === cols.findIndex(x => recField(kind, x).type !== 'bool') ? ' c-title' : ''}">${recCell(kind, r, k)}</td>`; }).join('')}${edit ? `<td class="right" data-l=""><div class="row-actions">${EQUIP.includes(kind) ? `${/einsatz/i.test(r.data.status || '') ? `<button type="button" class="button ghost sm-btn" data-eq-back="${r.id}" title="Zurücknehmen">Zurück</button>` : `<button type="button" class="button ghost sm-btn" data-eq-out="${r.id}" title="An jemanden ausgeben">Ausgeben</button>`}<button type="button" class="icon-button small-icon" data-eq-hist="${r.id}" title="Verlauf" aria-label="Verlauf">⏱</button>` : ''}${kind === 'pharma_sale' && !r.data.cancelled ? `<button type="button" class="icon-button small-icon" data-sale-cancel="${r.id}" title="Stornieren" aria-label="Stornieren">↩</button>` : ''}${kind === 'applicant' ? (r.data.archived ? `<button type="button" class="icon-button small-icon" data-app-arch="${r.id}" data-arch-on="0" title="Aus dem Archiv zurückholen" aria-label="Zurückholen">↺</button>` : `<button type="button" class="icon-button small-icon" data-app-arch="${r.id}" data-arch-on="1" title="Archivieren" aria-label="Archivieren">🗄</button>`) : ''}${kind === 'applicant' && can('invite') && !r.data.archived ? `<button type="button" class="icon-button small-icon" data-app-user="${r.id}" title="Als Benutzer anlegen" aria-label="Als Benutzer anlegen">＋</button>` : ''}<button type="button" class="icon-button small-icon" data-rec-edit="${r.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button>${recLocked(kind, r) ? `<span class="icon-button small-icon lock-ico" title="${esc(recLocked(kind, r))}">🔒</span>` : `<button type="button" class="icon-button small-icon danger" data-rec-del="${r.id}" title="Löschen" aria-label="Löschen">🗑</button>`}</div></td>` : ''}</tr>`;
    }).join('')}</tbody></table></div>`;
  }
  const recSearch = (kind, list) => { const q = (S.recQ[kind] || '').trim().toLowerCase(); return q ? list.filter(r => Object.values(r.data).join(' ').toLowerCase().includes(q)) : list; };
  const recTools = (kind, extra = '') => `<div class="toolbar wrap-tools rec-tools"><label class="search-box wide-search"><span>⌕</span><input data-rec-search="${kind}" value="${esc(S.recQ[kind] || '')}" placeholder="Suchen …"></label>${extra}<button type="button" class="button ghost desk-only" data-cols="${kind}" title="Spalten ein- und ausblenden">☷ Spalten${hiddenCols(kind).size ? ` <span class="nav-count">${hiddenCols(kind).size} aus</span>` : ''}</button>${recCanAdd(kind) ? `<button type="button" class="button ${kind === 'pharma_sale' ? 'ghost' : 'primary'}" data-rec-new="${kind}" ${kind === 'pharma_sale' ? 'title="Verkauf ohne Preisliste von Hand eintragen"' : ''}>＋ ${kind === 'pharma_sale' ? 'Von Hand' : esc(REC[kind].name)}</button>` : ''}</div>`;

  function openRecEditor(kind, rid = null, preset = {}) {
    const s = REC[kind], r = rid ? S.records.find(x => x.id === rid) : null, d = r ? r.data : preset;
    const subs = kind === 'contact' ? [...new Set(recsOf('contact').map(x => x.data.sub).filter(Boolean))] : [];
    const field = f => {
      const v = d[f.k];
      if (f.type === 'bool') return `<label class="check-row"><input type="checkbox" name="${f.k}" ${v ? 'checked' : ''}>${esc(f.l)}</label>`;
      if (f.type === 'area') return `<label class="field full-field">${esc(f.l)}<textarea name="${f.k}" rows="3" maxlength="1500">${esc(v || '')}</textarea></label>`;
      if (f.type === 'stock') return `<label class="field">${esc(f.l)} <small class="muted">(wird beim Verkauf abgezogen)</small><select class="select-box" name="${f.k}"><option value="">– kein Lagerartikel –</option>${recsOf('pharma_stock').slice().sort((a, b) => String(a.data.name).localeCompare(String(b.data.name))).map(x => `<option value="${x.id}" ${x.id === v ? 'selected' : ''}>${esc(x.data.name)}</option>`).join('')}</select></label>`;
      if (f.type === 'select' && !f.free) return `<label class="field">${esc(f.l)}<select class="select-box" name="${f.k}">${f.req ? '' : '<option value="">–</option>'}${[...new Set([...(f.opts || []), ...(v && !f.opts.includes(v) ? [v] : [])])].map(o => `<option ${o === v ? 'selected' : ''}>${esc(o)}</option>`).join('')}</select></label>`;
      const list = f.type === 'select' ? f.opts : f.list ? subs : null;
      return `<label class="field">${esc(f.l)}<input name="${f.k}" ${f.type === 'money' ? 'type="number" step="0.01" min="0"' : f.type === 'tg' ? 'inputmode="numeric" maxlength="8"' : 'maxlength="300"'} ${f.req ? 'required' : ''} value="${esc(v ?? '')}" placeholder="${esc(f.ph || '')}" ${list ? `list="dl-${f.k}"` : ''}>${list ? `<datalist id="dl-${f.k}">${list.map(o => `<option value="${esc(o)}">`).join('')}</datalist>` : ''}</label>`;
    };
    // Bewerber neu eintragen (Menüpunkt): Status-Häkchen gibt es nur in der Verwaltung
    const fields = s.fields.filter(f => !(f.mgmt && kind === 'applicant' && !r && S.page === 'applicants'));
    const plain = fields.filter(f => f.type !== 'bool'), bools = fields.filter(f => f.type === 'bool');
    modal({
      eyebrow: s.name.toUpperCase(), title: r ? `${s.name} bearbeiten` : `${s.name} hinzufügen`, submit: r ? 'Speichern' : 'Hinzufügen',
      body: `<div class="form-grid">${plain.map(field).join('')}</div>${bools.length ? `<div class="perm-checks rec-bools">${bools.map(field).join('')}</div>` : ''}`,
      onSubmit: async fd => {
        const data = { ...(r ? r.data : {}) };
        for (const f of fields) {
          delete data[f.k];
          if (f.type === 'bool') { if (fd.get(f.k)) data[f.k] = true; continue; }
          let v = String(fd.get(f.k) ?? '').trim();
          if (f.req && !v) { toast(`Bitte „${f.l}“ ausfüllen.`); return false; }
          if (f.type === 'tg') { v = v.replace(/\s/g, ''); if (v && !/^\d{1,8}$/.test(v)) { toast('Die TG-Nummer darf nur aus 1 bis 8 Ziffern bestehen.'); return false; } }
          if (f.type === 'money') { if (v) data[f.k] = Math.round(Number(v.replace(',', '.')) * 100) / 100; continue; }
          if (v) data[f.k] = v;
        }
        const ok = await guarded(() => api.saveRecord(kind, r?.id || null, data), r ? 'Gespeichert ✓' : 'Hinzugefügt ✓');
        if (ok) await reload();
        return !!ok;
      }
    });
  }
  async function toggleRec(rid, key) {
    const r = S.records.find(x => x.id === rid); if (!r) return;
    const data = { ...r.data }; if (data[key]) delete data[key]; else data[key] = true;
    r.data = data; renderPage(S.page);
    if (!await guarded(() => api.saveRecord(r.kind, rid, data))) await reload();
  }
  async function moveRec(rid, dir) {
    const r = S.records.find(x => x.id === rid); if (!r) return;
    const list = recsOf(r.kind), ids = list.map(x => x.id), i = ids.indexOf(rid);
    const same = x => r.kind === 'contact' ? (x.data.group || '') === (r.data.group || '') : r.kind === 'price' ? (x.data.section || '') === (r.data.section || '') : true;
    let j = i + dir; while (j >= 0 && j < ids.length && !same(list[j])) j += dir;
    if (j < 0 || j >= ids.length) return;
    [ids[i], ids[j]] = [ids[j], ids[i]];
    ids.forEach((x, n) => { S.records.find(y => y.id === x).sort = n + 1; }); renderPage(S.page);
    if (!await guarded(() => api.reorderRecords(r.kind, ids))) await reload();
  }
  function askDeleteRec(rid) {
    const r = S.records.find(x => x.id === rid); if (!r) return;
    const s = REC[r.kind];
    confirmBox(`${s.name} löschen?`, `„${s.title(r.data) || s.name}“ wird gelöscht. Das kann nicht rückgängig gemacht werden.`, 'Löschen', async () => {
      const ok = await guarded(() => api.deleteRecord(rid), 'Gelöscht.'); if (ok && r.kind === 'document' && r.data.file_path) api.docDelete(r.data.file_path).catch(() => {}); if (ok) await reload(); return ok;
    });
  }
  function subTabs(page, tabs) {
    const ok = tabs.filter(t => t[2]);
    if (!ok.some(t => t[0] === S.sub[page])) S.sub[page] = ok[0]?.[0];
    return `<div class="admin-tabs sub-tabs">${ok.map(([k, l]) => `<button type="button" class="${S.sub[page] === k ? 'active' : ''}" data-sub-page="${page}" data-sub="${k}">${l} <span class="nav-count">${recsOf(k).length}</span></button>`).join('')}</div>`;
  }

  // Adressbuch
  function renderContacts() {
    const el = $('#contacts-body'); if (!el) return;
    const tabs = subTabs('contacts', [['contact', 'Kontakte', can('contacts_view')], ['partner', 'Kooperationen', can('partners_view')]]), tab = S.sub.contacts;
    let html = '';
    if (tab === 'contact') {
      const gf = S.recG || '', onlyPrio = !!S.recPrio;
      const list = recSearch('contact', recsOf('contact')).filter(r => (!gf || r.data.group === gf) && (!onlyPrio || r.data.prio));
      const filtered = !!((S.recQ.contact || '').trim() || gf || onlyPrio);
      const groups = [...new Set([...CONTACT_GROUPS, ...recsOf('contact').map(r => r.data.group)])];
      html = recTools('contact', `<select class="select-box" id="rec-group"><option value="">Alle Bereiche</option>${groups.map(g => `<option ${g === gf ? 'selected' : ''}>${esc(g)}</option>`).join('')}</select><label class="check-row inline-check"><input type="checkbox" id="rec-prio" ${onlyPrio ? 'checked' : ''}>Nur ★</label>`)
        + (groups.map(g => { const l = list.filter(r => (r.data.group || 'Regierung & Sonstiges') === g); return l.length ? `<div class="panel table-panel med-group"><div class="med-group-head"><h3>${esc(g)}</h3><span class="pill muted-pill">${l.length}</span></div>${recTable('contact', l, { filtered, scope: recsOf('contact').filter(r => (r.data.group || 'Regierung & Sonstiges') === g) })}</div>` : ''; }).join('') || `<div class="panel"><p class="muted empty-line">${recsOf('contact').length ? 'Kein Kontakt gefunden.' : 'Noch keine Kontakte eingetragen.'}</p></div>`)
        + '<p class="muted admin-hint">★ = wichtiger Ansprechpartner. Tipp: Mit dem Stern lassen sich die wichtigsten Kontakte schnell filtern.</p>';
    } else {
      const list = recSearch('partner', recsOf('partner'));
      html = recTools('partner') + `<div class="panel table-panel">${recTable('partner', list, { filtered: !!(S.recQ.partner || '').trim() })}</div>`;
    }
    el.innerHTML = tabs + html;
  }

  // Pharmazie
  // ───────────── Pharmazie: Datum, Sortierung, Archiv, Statistik ─────────────
  const DAY_MS = 864e5;
  function tsOf(r) {
    if (r.data.ts) { const t = new Date(r.data.ts); if (!isNaN(t)) return t; }
    const m = String(r.data.date || '').match(/^(\d{1,2})\.(\d{1,2})\.?(\d{2,4})?$/);
    if (m) { let y = m[3] ? Number(m[3]) : new Date(r.created_at || Date.now()).getFullYear(); if (y < 100) y += 2000; const t = new Date(y, Number(m[2]) - 1, Number(m[1]), 12); if (!m[3] && t > Date.now() + 2 * DAY_MS) t.setFullYear(y - 1); return t; }
    return new Date(r.created_at || 0);
  }
  const sortDir = kind => { try { return localStorage.getItem('arr_sort_' + kind) || 'desc'; } catch { return 'desc'; } };
  const byDate = (kind, list) => { const dir = sortDir(kind) === 'asc' ? 1 : -1; return list.slice().sort((a, b) => dir * ((tsOf(a) - tsOf(b)) || String(a.created_at).localeCompare(String(b.created_at)))); };
  const sortSel = kind => `<select class="select-box" data-sort-dir="${kind}" title="Sortierung"><option value="desc" ${sortDir(kind) !== 'asc' ? 'selected' : ''}>↓ Neueste zuerst</option><option value="asc" ${sortDir(kind) === 'asc' ? 'selected' : ''}>↑ Älteste zuerst</option></select>`;
  const cashIncomplete = r => !r.data.date || !(Number(r.data.income) || Number(r.data.expense));
  const cashComplete = r => !cashIncomplete(r) && !!r.data.paid && (!r.data.ordered || (r.data.delivered && r.data.stored));
  const cashArchived = r => cashComplete(r) && (Date.now() - tsOf(r)) > (S.settings?.cash_archive_days || 14) * DAY_MS;
  const saleIncomplete = r => !r.data.cancelled && !(Number(r.data.total) > 0);
  const saleArchived = r => !saleIncomplete(r) && (Date.now() - tsOf(r)) > (S.settings?.sale_archive_days || 7) * DAY_MS;
  function salesStatsHtml(all) {
    const ok = all.filter(r => !r.data.cancelled), now = new Date(), sod = new Date(now); sod.setHours(0, 0, 0, 0);
    const wk = new Date(sod); wk.setDate(wk.getDate() - ((wk.getDay() + 6) % 7)); const mo = new Date(now.getFullYear(), now.getMonth(), 1);
    const sum = from => { const l = ok.filter(r => tsOf(r) >= from); return [l.reduce((a, r) => a + (Number(r.data.total) || 0), 0), l.length]; };
    const [t, tn] = sum(sod), [w, wn] = sum(wk), [m, mn] = sum(mo);
    const top = {}; ok.filter(r => tsOf(r) >= mo).forEach(r => { const items = Array.isArray(r.data.items) && r.data.items.length ? r.data.items : [{ name: r.data.product, qty: Number(r.data.qty) || 1, unit: (Number(r.data.total) || 0) / (Number(r.data.qty) || 1) }]; items.forEach(l => { const k = l.name || '?'; top[k] = top[k] || { n: 0, sum: 0 }; top[k].n += Number(l.qty) || 0; top[k].sum += (Number(l.unit) || 0) * (Number(l.qty) || 0) * (1 - (Number(r.data.discount) || 0) / 100); }); });
    const tops = Object.entries(top).sort((a, b) => b[1].n - a[1].n).slice(0, 5);
    return `<div class="admin-user-stats cash-stats"><article class="panel admin-user-stat"><span>Heute</span><b class="pos">${money(t)}</b><small class="muted">${tn} Verkäufe</small></article><article class="panel admin-user-stat"><span>Diese Woche</span><b class="pos">${money(w)}</b><small class="muted">${wn} Verkäufe</small></article><article class="panel admin-user-stat"><span>Dieser Monat</span><b class="pos">${money(m)}</b><small class="muted">${mn} Verkäufe</small></article></div>
      ${tops.length ? `<div class="panel top-sales"><p class="eyebrow">MEISTVERKAUFT DIESEN MONAT</p>${tops.map(([k, v], i) => `<div class="top-row"><span class="top-n">${i + 1}</span><b>${esc(k)}</b><span class="muted">${v.n.toLocaleString('de-DE')} Stück</span><span class="pos">${money(v.sum)}</span></div>`).join('')}</div>` : ''}`;
  }
  async function openStockHistory(sid) {
    const st = S.records.find(x => x.id === sid); if (!st) return;
    let mv = []; try { mv = await api.stockMoves(sid) || []; } catch (e) { return toast(errMsg(e)); }
    const dt = t => esc(fmt(new Date(t), { day: '2-digit', month: '2-digit', year: '2-digit', hour: '2-digit', minute: '2-digit' }));
    modal({ eyebrow: 'BESTANDSVERLAUF', title: st.data.name, submit: '', wide: true,
      body: `<p class="muted admin-hint">Aktueller Bestand: <b>${esc(st.data.amount ?? '–')}</b>${st.data.target ? ` · Soll ${esc(st.data.target)}` : ''}. Jede Änderung – Verkauf, Herstellung, Einkauf, Inventur oder von Hand – wird hier festgehalten (ab dem 24.12.2026).</p>
        ${mv.length ? `<div class="table-wrap"><table class="data-table move-table"><thead><tr><th>Wann</th><th>Wer</th><th>Grund</th><th class="right">Änderung</th><th class="right">Bestand danach</th></tr></thead><tbody>${mv.map(m => { const d = Number(m.delta); return `<tr><td data-l="Wann">${dt(m.at)}</td><td data-l="Wer">${esc(profileById(m.by)?.display_name || (m.by ? 'Unbekannt' : 'System'))}</td><td data-l="Grund">${esc(m.reason || '')}</td><td data-l="Änderung" class="right ${d > 0 ? 'pos' : d < 0 ? 'neg' : ''}">${m.delta === null || m.delta === undefined ? '–' : (d > 0 ? '+' : '') + d.toLocaleString('de-DE')}</td><td data-l="Bestand" class="right"><b>${esc(m.amount ?? '')}</b></td></tr>`; }).join('')}</tbody></table></div>` : '<p class="muted empty-line">Noch keine Änderungen aufgezeichnet.</p>'}`,
      onSubmit: async () => true });
  }
  function openSollEditor() {
    const list = recsOf('pharma_stock').slice().sort((a, b) => String(a.data.name).localeCompare(String(b.data.name)));
    modal({ eyebrow: 'LAGER', title: 'Soll-Bestände festlegen', submit: 'Speichern', wide: true,
      body: `<p class="muted admin-hint">Liegt ein Artikel unter seinem Soll-Bestand, wird er rot markiert und landet automatisch auf der Einkaufsliste. Feld leer lassen = kein Soll.</p>
        <div class="soll-list">${list.map(r => `<label class="soll-row"><span class="soll-name">${esc(r.data.name)}</span><small class="muted">Bestand ${esc(r.data.amount ?? '–')}</small><input type="number" min="0" step="1" inputmode="numeric" data-soll-id="${r.id}" value="${esc(r.data.target ?? '')}" placeholder="–"></label>`).join('')}</div>`,
      onSubmit: async () => {
        const ch = [...document.querySelectorAll('[data-soll-id]')].map(i => ({ r: S.records.find(x => x.id === i.dataset.sollId), v: i.value.trim() })).filter(x => x.r && String(x.r.data.target ?? '') !== x.v);
        if (!ch.length) { toast('Nichts geändert.'); return true; }
        for (const x of ch) { const data = { ...x.r.data }; if (x.v) data.target = x.v; else delete data.target; if (!await guarded(() => api.saveRecord('pharma_stock', x.r.id, data))) return false; }
        toast(`${ch.length} Soll-Bestand${ch.length === 1 ? '' : 'e'} gespeichert ✓`); await reload(); return true;
      } });
  }
  async function openCashCheck() {
    let d; try { d = await api.cashChecks(); } catch (e) { return toast(errMsg(e)); }
    const edit = can('pcash_edit'), dt = t => esc(fmt(new Date(t), { day: '2-digit', month: '2-digit', year: '2-digit', hour: '2-digit', minute: '2-digit' }));
    const diffTxt = v => { const n = Number(v) || 0; return `<span class="${n === 0 ? 'pos' : 'neg'}">${n > 0 ? '+' : ''}${money(n)}</span>`; };
    modal({ eyebrow: 'KASSENBUCH', title: 'Kassenprüfung', submit: edit ? 'Prüfung speichern' : '', wide: true,
      body: `<p>Laut Kassenbuch sollten in der Kasse <b>${money(d.balance)}</b> sein.</p>
        ${edit ? `<div class="grid-2"><label class="field">Tatsächlich gezählt ($)<input type="number" step="0.01" name="counted" id="cc-counted" required placeholder="z. B. ${Math.max(0, Math.round(Number(d.balance) || 0))}"></label><label class="field">Notiz <small class="muted">(optional)</small><input name="note" maxlength="300" placeholder="z. B. Wechselgeld fehlt"></label></div><p class="cc-live muted" id="cc-live">Differenz: –</p>` : ''}
        <p class="eyebrow">FRÜHERE PRÜFUNGEN</p>${d.checks?.length ? `<div class="table-wrap"><table class="data-table move-table"><thead><tr><th>Wann</th><th>Wer</th><th class="right">Laut Buch</th><th class="right">Gezählt</th><th class="right">Differenz</th><th>Notiz</th></tr></thead><tbody>${d.checks.map(c => `<tr><td data-l="Wann">${dt(c.at)}</td><td data-l="Wer">${esc(profileById(c.by)?.display_name || '–')}</td><td data-l="Laut Buch" class="right">${money(c.expected)}</td><td data-l="Gezählt" class="right">${money(c.counted)}</td><td data-l="Differenz" class="right">${diffTxt(c.diff)}</td><td data-l="Notiz">${esc(c.note || '')}</td></tr>`).join('')}</tbody></table></div>` : '<p class="muted empty-line">Noch keine Kassenprüfung.</p>'}`,
      onSubmit: async fd => {
        if (!edit) return true;
        const c = Number(String(fd.get('counted') || '').replace(',', '.')); if (!isFinite(c)) { toast('Bitte den gezählten Betrag eintragen.'); return false; }
        const res = await guarded(() => api.cashCheckAdd(c, String(fd.get('note') || '').trim())); if (!res) return false;
        const df = Number(res.diff) || 0; toast(df === 0 ? 'Kasse stimmt ✓' : `Gespeichert – Differenz ${df > 0 ? '+' : ''}${money(df)}`); return true;
      } });
    $('#cc-counted')?.addEventListener('input', e => { const c = Number(e.target.value), live = $('#cc-live'); if (!live) return; if (e.target.value === '' || !isFinite(c)) { live.textContent = 'Differenz: –'; return; } const df = Math.round((c - Number(d.balance)) * 100) / 100; live.innerHTML = `Differenz: ${diffTxt(df)} ${df === 0 ? '– stimmt ✓' : df < 0 ? '– es fehlt Geld' : '– zu viel in der Kasse'}`; });
  }
  function openSaleCancel(sid) {
    const r = S.records.find(x => x.id === sid); if (!r) return;
    const items = Array.isArray(r.data.items) ? r.data.items : [], back = items.filter(l => l.stock_id && l.taken);
    modal({ eyebrow: 'VERKAUF', title: 'Verkauf stornieren?', submit: 'Stornieren', danger: true,
      body: `<p><b>${esc(r.data.product || 'Verkauf')}</b>${r.data.total ? ` · ${money(r.data.total)}` : ''}${r.data.buyer ? ` · ${esc(r.data.buyer)}` : ''}${r.data.date ? ` · ${esc(r.data.date)}` : ''}</p>
        <ul class="storno-list">${back.length ? back.map(l => `<li>📦 ${esc(String(l.taken))}× ${esc(l.stock_name || l.name)} kommen zurück ins Lager</li>`).join('') : '<li class="muted">Kein Lagerabzug bekannt – der Bestand bleibt unverändert.</li>'}${r.data.cash_id && Number(r.data.total) > 0 ? `<li>📒 Im Kassenbuch wird eine Gegenbuchung über ${money(r.data.total)} eingetragen</li>` : '<li class="muted">Keine Kassenbuchung verknüpft – das Kassenbuch bleibt unverändert.</li>'}</ul>
        <label class="field">Grund <small class="muted">(optional)</small><input name="reason" maxlength="200" placeholder="z. B. Falsche Menge"></label>`,
      onSubmit: async fd => { const ok = await guarded(() => api.saleCancel(sid, String(fd.get('reason') || '').trim()), 'Verkauf storniert ↩'); if (ok) await reload(); return !!ok; } });
  }
  function openArchiveDays() {
    modal({ eyebrow: 'KASSENBUCH', title: 'Archiv einstellen', submit: 'Speichern',
      body: `<label class="field">Fertige Buchungen ins Archiv verschieben nach (Tagen)<input type="number" name="days" min="1" max="365" step="1" required value="${S.settings?.cash_archive_days || 14}"></label><p class="muted admin-hint">Fertig = Datum, Betrag und bezahlt; bei Bestellungen zusätzlich geliefert und eingelagert.</p>`,
      onSubmit: async fd => { const n = Math.floor(Number(fd.get('days'))); const ok = await guarded(() => api.saveCashArchive(n), 'Gespeichert ✓'); if (ok) { S.settings.cash_archive_days = n; renderPharma(); } return !!ok; } });
  }
  function renderPharma() {
    const el = $('#pharma-body'); if (!el) return;
    const tabs = subTabs('pharma', [['pharma_stock', 'Bestand', can('pstock_view')], ['recipe', 'Rezepte', can('precipe_view')], ['pharma_sale', 'Verkäufe', can('psale_view')], ['pharma_cash', 'Kassenbuch', can('pcash_view')], ['pharma_collect', 'Sammelliste', can('pcollect_view')]]);
    const tab = S.sub.pharma, q = !!(S.recQ[tab] || '').trim();
    let html = '';
    if (tab === 'recipe') { el.innerHTML = tabs + recipesHtml(); return; }
    if (tab === 'pharma_stock') {
      const low = r => { const a = parseFloat(String(r.data.amount || '').replace(',', '.')), t = parseFloat(String(r.data.target || '').replace(',', '.')); return !isNaN(t) && !isNaN(a) && a < t; };
      const onlyLow = !!S.recLow, list = recSearch(tab, recsOf(tab)).filter(r => !onlyLow || low(r));
      const nLow = recsOf(tab).filter(low).length;
      html = shopHtml() + recTools(tab, `<label class="check-row inline-check"><input type="checkbox" id="rec-low" ${onlyLow ? 'checked' : ''}>Nur unter Soll (${nLow})</label>${can('inventory') ? '<button type="button" class="button ghost" data-inv-start>📋 Inventur</button>' : ''}${can('pstock_edit') ? '<button type="button" class="button ghost" data-soll-edit>🎯 Soll-Bestände</button>' : ''}${can('inventory') || can('pstock_view') ? '<button type="button" class="button ghost" data-inv-hist title="Frühere Inventuren">⏱</button>' : ''}`) + `<div class="panel table-panel">${recTable(tab, list, { filtered: q || onlyLow, rowCls: r => low(r) ? 'row-low' : '' })}</div><p class="muted admin-hint">Rot markiert = Bestand liegt unter dem Soll-Bestand.</p>`;
    } else if (tab === 'pharma_cash') {
      const all = recsOf(tab), paidL = all.filter(r => r.data.paid), inc = paidL.reduce((s, r) => s + (Number(r.data.income) || 0), 0), exp = paidL.reduce((s, r) => s + (Number(r.data.expense) || 0), 0);
      const openSum = all.filter(r => !r.data.paid).reduce((s, r) => s + (Number(r.data.income) || 0) - (Number(r.data.expense) || 0), 0);
      const open = all.filter(r => r.data.ordered && !r.data.delivered).length, unpaid = all.filter(r => (r.data.expense || r.data.income) && !r.data.paid).length;
      const arch = all.filter(cashArchived), inc0 = all.filter(cashIncomplete).length, showArch = !!S.cashArch;
      const ff = S.cashF || '', base = showArch ? arch : all.filter(r => !cashArchived(r));
      const list = byDate(tab, recSearch(tab, base).filter(r => !ff || (ff === 'open' ? r.data.ordered && !r.data.delivered : ff === 'unpaid' ? (r.data.expense || r.data.income) && !r.data.paid : ff === 'in' ? r.data.income : ff === 'out' ? r.data.expense : ff === 'incomplete' ? cashIncomplete(r) : true)));
      const days = S.settings?.cash_archive_days || 14;
      html = `<div class="admin-user-stats cash-stats"><article class="panel admin-user-stat"><span>Einnahmen</span><b class="pos">${money(inc)}</b></article><article class="panel admin-user-stat"><span>Ausgaben</span><b class="neg">${money(exp)}</b></article><article class="panel admin-user-stat"><span>Kassenstand</span><b class="${inc - exp >= 0 ? 'pos' : 'neg'}">${money(inc - exp)}</b></article><article class="panel admin-user-stat"><span>Offen</span><b>${open} <small>bestellt</small> · ${unpaid} <small>unbezahlt</small></b>${openSum ? `<small class="muted">noch offen: ${money(openSum)}</small>` : ''}</article></div><p class="muted admin-hint">Einnahmen, Ausgaben und Kassenstand zählen nur Buchungen mit Haken bei „Bezahlt“.</p>`
        + (inc0 && ff !== 'incomplete' ? `<div class="mr-banner warn-banner"><span>⚠ <b>${inc0} unvollständige Einträge</b> (ohne Datum oder Betrag)</span><button type="button" class="button ghost sm-btn" data-cash-f="incomplete">Anzeigen</button></div>` : '')
        + recTools(tab, `${sortSel(tab)}<select class="select-box" id="cash-filter"><option value="">Alle Einträge</option><option value="in" ${ff === 'in' ? 'selected' : ''}>Nur Einnahmen</option><option value="out" ${ff === 'out' ? 'selected' : ''}>Nur Ausgaben</option><option value="open" ${ff === 'open' ? 'selected' : ''}>Bestellt, nicht geliefert</option><option value="unpaid" ${ff === 'unpaid' ? 'selected' : ''}>Noch nicht bezahlt</option><option value="incomplete" ${ff === 'incomplete' ? 'selected' : ''}>Unvollständig</option></select><button type="button" class="button ghost ${showArch ? 'active' : ''}" data-cash-arch>🗄 ${showArch ? 'Zurück zur Liste' : `Archiv (${arch.length})`}</button>${can('pcash_view') ? '<button type="button" class="button ghost" data-cash-check>🧮 Kassenprüfung</button>' : ''}`)
        + (showArch ? `<p class="muted admin-hint">🗄 <b>Archiv:</b> fertige Buchungen (Datum, Betrag, bezahlt – bei Bestellungen auch geliefert und eingelagert), die älter als <b>${days} Tage</b> sind. Für den Kassenstand zählen sie weiter mit.${can('pcash_edit') ? ` <button type="button" class="text-action" data-cash-days>Tage ändern</button>` : ''}</p>` : '')
        + `<div class="panel table-panel">${recTable(tab, list, { filtered: true, noMove: true })}</div><p class="muted admin-hint">Die Häkchen (Bestellt, Geliefert, Eingelagert, Bezahlt) lassen sich direkt in der Tabelle anklicken. Fertige Buchungen wandern nach ${days} Tagen automatisch ins Archiv.</p>`;
    } else if (tab === 'pharma_sale') {
      const all = recsOf(tab), sf = S.saleF || '', sArch = all.filter(saleArchived), showSA = !!S.saleArch, sdays = S.settings?.sale_archive_days || 7;
      const list = byDate(tab, recSearch(tab, showSA ? sArch : all.filter(r => !saleArchived(r))).filter(r => !sf || (sf === 'incomplete' ? saleIncomplete(r) : sf === 'cancelled' ? r.data.cancelled : !r.data.cancelled)));
      const inc0 = all.filter(saleIncomplete).length;
      const sellBtn = can('psale_edit') && recsOf('price').length ? '<button type="button" class="button primary" data-sell-new>＄ Verkauf</button>' : '';
      html = salesStatsHtml(all)
        + (inc0 && sf !== 'incomplete' ? `<div class="mr-banner warn-banner"><span>⚠ <b>${inc0} Verkäufe ohne Betrag</b> (meist aus der alten Tabelle übernommen)</span><button type="button" class="button ghost sm-btn" data-sale-f="incomplete">Anzeigen</button></div>` : '')
        + recTools(tab, `${sortSel(tab)}<select class="select-box" id="sale-filter"><option value="">Alle Verkäufe</option><option value="active" ${sf === 'active' ? 'selected' : ''}>Ohne Stornos</option><option value="cancelled" ${sf === 'cancelled' ? 'selected' : ''}>Nur stornierte</option><option value="incomplete" ${sf === 'incomplete' ? 'selected' : ''}>Ohne Betrag</option></select><button type="button" class="button ghost ${showSA ? 'active' : ''}" data-sale-arch>🗄 ${showSA ? 'Zurück zur Liste' : `Archiv (${sArch.length})`}</button>${sellBtn}`)
        + (showSA ? `<p class="muted admin-hint">🗄 <b>Archiv:</b> Verkäufe, die älter als <b>${sdays} Tage</b> sind (auch stornierte). Für Übersicht, Bestseller und Storno zählen sie weiter mit.${can('psale_edit') ? ' <button type="button" class="text-action" data-sale-days>Tage ändern</button>' : ''}</p>` : '')
        + `<div class="panel table-panel">${recTable(tab, list, { filtered: true, noMove: true, rowCls: r => r.data.cancelled ? 'row-cancelled' : '' })}</div><p class="muted admin-hint">Mit ↩ lässt sich ein Verkauf stornieren – Lager und Kassenbuch werden dabei automatisch korrigiert. Verkäufe wandern nach ${sdays} Tagen automatisch ins Archiv.</p>`;
    } else {
      const list = recSearch(tab, recsOf(tab));
      html = recTools(tab) + `<div class="panel table-panel">${recTable(tab, list, { filtered: q, rowCls: r => r.data.done ? 'row-done' : '' })}</div>`;
    }
    el.innerHTML = tabs + html;
  }

  // Pharmazie-Rezepte mit Herstellungsrechner
  const normItem = x => String(x || '').toLowerCase().replace(/ä/g, 'ae').replace(/ö/g, 'oe').replace(/ü/g, 'ue').replace(/ß/g, 'ss').replace(/[^a-z0-9]/g, '');
  const stockOf = item => { const r = stockRec(item); if (!r) return null; const n = parseFloat(String(r.data.amount ?? '').replace(',', '.')); return isNaN(n) ? null : n; };
  const stockRec = item => { if (item && typeof item === 'object') { const l = item.stock_id && recsOf('pharma_stock').find(x => x.id === item.stock_id); return l || stockRec(item.item); } const k = normItem(item); return recsOf('pharma_stock').find(x => normItem(x.data.name) === k) || null; };
  const ingName = x => stockRec(x)?.data.name || x.item;
  function unitCost(item, depth = 0) {
    const st = stockRec(item); if (item && typeof item === 'object') item = st?.data.name || item.item;
    const buy = recsOf('price').filter(p => p.data.section === 'Einkauf');
    const bp = (st && buy.find(p => p.data.stock_id === st.id)) || buy.find(p => normItem(p.data.name) === normItem(item));
    if (bp) return Number(bp.data.price) || 0;
    if (depth < 3) { const rc = recsOf('recipe').find(x => (st && x.data.stock_id === st.id) || normItem(x.data.name) === normItem(item)); if (rc) { const c = recipeCost(rc, depth + 1); if (c.complete) return c.cost / (Number(rc.data.yield) || 1); } }
    return null;
  }
  function recipeCost(r, depth = 0) {
    const ing = Array.isArray(r.data.ingredients) ? r.data.ingredients : []; let cost = 0; const missing = [];
    ing.forEach(x => { const u = unitCost(x, depth); if (u === null) missing.push(ingName(x)); else cost += u * (Number(x.qty) || 0); });
    return { cost: Math.round(cost * 100) / 100, missing, complete: ing.length > 0 && !missing.length };
  }
  function recipeCard(r) {
    const d = r.data, n = Math.max(0, Number(S.recipeN?.[r.id]) || 0), yieldN = Number(d.yield) || 1, edit = recCan('recipe', true);
    const ing = Array.isArray(d.ingredients) ? d.ingredients : [];
    const canSee = recCan('pharma_stock', false);
    let maxBatches = Infinity;
    const rows = ing.map(x => { const need = (Number(x.qty) || 0) * (n || 1), have = canSee ? stockOf(x) : null; if (have !== null && x.qty) maxBatches = Math.min(maxBatches, Math.floor(have / x.qty)); const short = n && have !== null && have < need, missing = canSee && !stockRec(x); return `<li class="${short || missing ? 'short' : ''}"><span class="ing-qty">${need}×</span><span>${esc(ingName(x))}</span>${have !== null ? `<small class="ing-have">${short ? 'nur ' : ''}${have.toLocaleString('de-DE')} im Lager</small>` : missing ? '<small class="ing-have" title="Diese Zutat gibt es nicht im Lager – Herstellen nur nach Bestätigung.">⚠ nicht im Lager</small>' : ''}</li>`; }).join('');
    const cc = recipeCost(r), per = cc.complete ? cc.cost : (Number(d.cost) || 0), cost = per * (n || 1), auto = cc.complete;
    const outSt = d.stock_id ? S.records.find(x => x.id === d.stock_id) : null;
    const sp = recsOf('price').find(p => (p.data.section || 'Verkauf') !== 'Einkauf' && outSt && p.data.stock_id === outSt.id), pieceCost = per / yieldN, profit = sp ? (Number(sp.data.price) || 0) - pieceCost : null;
    const notIn = canSee ? ing.filter(x => !stockRec(x)).map(x => x.item) : [];
    return `<article class="panel recipe-card"><div class="recipe-head"><div><h3>${esc(d.name)}</h3><small class="muted">${yieldN > 1 ? `ergibt ${yieldN} Stück je Herstellung · ` : ''}Kosten ${money(per)}${yieldN > 1 ? ' je Herstellung' : ''}${auto ? ' <span class="tag" title="Aus den Einkaufspreisen der Zutaten berechnet">berechnet</span>' : cc.missing.length && ing.length ? ` <span class="tag" title="Ohne Einkaufspreis: ${esc(cc.missing.join(', '))}">von Hand</span>` : ''}</small>
      ${outSt ? `<small class="recipe-into">→ ins Lager: <b>${esc(outSt.data.name)}</b></small>` : '<small class="recipe-into warn-txt">⚠ Kein Lagerartikel verknüpft</small>'}
      ${sp ? `<small class="recipe-profit">Verkauf ${money(sp.data.price)} · Kosten ${money(pieceCost)} je Stück · <b class="${profit >= 0 ? 'pos' : 'neg'}">Gewinn ${money(profit)}</b></small>` : ''}</div>${edit ? `<div class="row-actions"><button type="button" class="icon-button small-icon" data-recipe-edit="${r.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-rec-del="${r.id}" title="Löschen" aria-label="Löschen">🗑</button></div>` : ''}</div>
      <ul class="ing-list">${rows || '<li class="muted">Keine Zutaten eingetragen.</li>'}</ul>${d.note ? `<p class="recipe-note">${esc(d.note)}</p>` : ''}
      <div class="recipe-calc"><label>Herstellungen <input class="qty-input" type="number" min="0" max="9999" step="1" data-recipe-n="${r.id}" value="${n || ''}" placeholder="1"></label>${can('pharma_produce') ? `<button type="button" class="button primary sm-btn" data-produce="${r.id}">Herstellen${n > 1 ? ` (${n}×)` : ''}</button>` : ''}<span class="recipe-out">${n ? `= <b>${(n * yieldN).toLocaleString('de-DE')} Stück</b> · Kosten <b>${money(cost)}</b>` : ''}</span>${canSee && ing.length && isFinite(maxBatches) ? `<small class="muted recipe-max">Mit dem Lager möglich: ${maxBatches.toLocaleString('de-DE')}×</small>` : ''}</div></article>`;
  }
  function recipesHtml() {
    const q = (S.recQ.recipe || '').trim().toLowerCase();
    const list = recsOf('recipe').filter(r => !q || [r.data.name, ...(r.data.ingredients || []).map(x => x.item + ' ' + ingName(x))].join(' ').toLowerCase().includes(q));
    return `<div class="toolbar wrap-tools rec-tools"><label class="search-box wide-search"><span>⌕</span><input data-rec-search="recipe" value="${esc(S.recQ.recipe || '')}" placeholder="Produkt oder Zutat suchen …"></label>${S.recipeN && Object.values(S.recipeN).some(Boolean) ? '<button type="button" class="button ghost" data-recipe-reset>Rechner zurücksetzen</button>' : ''}${recCan('recipe', true) ? '<button type="button" class="button primary" data-recipe-new>＋ Rezept</button>' : ''}</div>
      <p class="muted admin-hint">Trage ein, wie oft du etwas herstellen willst – die nötigen Zutaten und Kosten werden ausgerechnet${recCan('pharma_stock', false) ? ' und mit dem Lagerbestand verglichen (rot = reicht nicht)' : ''}.</p>
      ${list.length ? `<div class="recipe-grid">${list.map(recipeCard).join('')}</div>` : `<div class="panel"><p class="muted empty-line">${recsOf('recipe').length ? 'Nichts gefunden.' : 'Noch keine Rezepte eingetragen.'}</p></div>`}`;
  }
  function openRecipeEditor(rid = null) {
    const r = rid ? S.records.find(x => x.id === rid) : null, d = r?.data || { yield: 1, ingredients: [] };
    const stock = recsOf('pharma_stock').map(x => x.data.name).filter(Boolean);
    modal({
      eyebrow: 'REZEPT', title: r ? 'Rezept bearbeiten' : 'Rezept hinzufügen', submit: r ? 'Speichern' : 'Hinzufügen',
      body: `<div class="form-grid"><label class="field full-field">Produkt<input name="name" required maxlength="80" value="${esc(d.name || '')}" placeholder="z. B. Hustensaft"></label>
        <label class="field">Stück je Herstellung<input name="yield" type="number" min="1" max="100" step="1" value="${esc(d.yield || 1)}"></label>
        <label class="field">Einkaufskosten je Herstellung ($) <small class="muted">(nur nötig, wenn Zutaten keinen Einkaufspreis haben)</small><input name="cost" type="number" min="0" step="0.01" value="${esc(d.cost ?? '')}"></label>
        <label class="field full-field">Fertiges Produkt kommt ins Lager als<select class="select-box" name="stock_id"><option value="">– neuen Lagerartikel mit dem Produktnamen anlegen –</option>${recsOf('pharma_stock').slice().sort((a, b) => String(a.data.name).localeCompare(String(b.data.name))).map(x => `<option value="${x.id}" ${x.id === d.stock_id ? 'selected' : ''}>${esc(x.data.name)}</option>`).join('')}</select></label>
        <label class="field full-field">Zutaten – eine pro Zeile, z. B. „2x Kamille“<textarea name="ing" rows="6" maxlength="1500" placeholder="1x Sauberes Trinkwasser&#10;2x Kamille">${esc((d.ingredients || []).map(x => `${x.qty}x ${ingName(x)}`).join('\n'))}</textarea></label>
        <label class="field full-field">Hinweis (optional)<input name="note" maxlength="200" value="${esc(d.note || '')}"></label></div>
        ${stock.length ? `<p class="muted admin-hint">Tipp: Schreib die Zutaten so wie im Bestand (z. B. ${stock.slice(0, 4).map(esc).join(', ')}). Beim Speichern werden sie fest mit dem Lagerartikel verknüpft – die Verknüpfung bleibt auch, wenn der Artikel später umbenannt wird.</p>` : ''}`,
      onSubmit: async fd => {
        const name = String(fd.get('name') || '').trim(); if (!name) { toast('Bitte einen Produktnamen angeben.'); return false; }
        const ingredients = []; let bad = '';
        String(fd.get('ing') || '').split('\n').map(l => l.trim()).filter(Boolean).forEach(l => { const m = l.match(/^(\d+)\s*[x×]?\s+(.+)$/i); if (m) ingredients.push({ qty: Number(m[1]), item: m[2].trim() }); else if (/^\d/.test(l)) bad = l; else ingredients.push({ qty: 1, item: l }); });
        if (bad) { toast(`Zeile „${bad}“ nicht verstanden – bitte wie „2x Kamille“ schreiben.`); return false; }
        const prev = d.ingredients || [];
        ingredients.forEach(x => { const old = prev.find(o => normItem(ingName(o)) === normItem(x.item) || normItem(o.item) === normItem(x.item)); const st = stockRec(x.item) || (old ? stockRec(old) : null); if (st) { x.stock_id = st.id; x.item = st.data.name; } });
        const notIn = ingredients.filter(x => !x.stock_id).map(x => x.item);
        const data = { name, yield: Math.max(1, Math.floor(Number(fd.get('yield')) || 1)), ingredients }; const sl = String(fd.get('stock_id') || ''); if (sl) data.stock_id = sl;
        const c = String(fd.get('cost') || '').trim(); if (c) data.cost = Math.round(Number(c.replace(',', '.')) * 100) / 100;
        const note = String(fd.get('note') || '').trim(); if (note) data.note = note;
        const ok = await guarded(() => api.saveRecord('recipe', r?.id || null, data), (r ? 'Gespeichert ✓' : 'Hinzugefügt ✓') + (notIn.length ? ` – ⚠ nicht im Lager: ${notIn.join(', ')}` : ''));
        if (ok) await reload(); return !!ok;
      }
    });
  }

  // Ausrüstung
  function renderEquip() {
    const el = $('#equip-body'); if (!el) return;
    const tabs = subTabs('equip', [['horse', 'Pferde', can('horses_view')], ['carriage', 'Kutschen', can('carriages_view')], ['weapon', 'Waffen', can('weapons_view')]]);
    const tab = S.sub.equip, all = recsOf(tab), sf = S.eqStatus?.[tab] || '';
    const stats = [...new Set(all.map(r => r.data.status).filter(Boolean))];
    const list = recSearch(tab, all).filter(r => !sf || r.data.status === sf);
    const counts = stats.map(s => `${statusChip(s)} <b>${all.filter(r => r.data.status === s).length}</b>`).join(' ');
    el.innerHTML = tabs + recTools(tab, `<select class="select-box" id="eq-status"><option value="">Status: alle</option>${stats.map(s => `<option ${s === sf ? 'selected' : ''}>${esc(s)}</option>`).join('')}</select>`)
      + (counts ? `<div class="med-legend">${counts}</div>` : '')
      + `<div class="panel table-panel">${recTable(tab, list, { filtered: !!((S.recQ[tab] || '').trim() || sf) })}</div>`;
  }

  // Seite „Bewerber“ für Mitglieder mit Recht: gleiche Liste wie in der Verwaltung, Rechte je Aktion
  // Menüpunkt Bewerber: nur zum Anlegen eines Bewerbers (Liste & Status stehen in der Verwaltung)
  function renderApplicants() {
    const el = $('#applicants-body'); if (!el) return;
    el.innerHTML = recCanAdd('applicant')
      ? `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">BEWERBUNG</p><h3>Neuen Bewerber eintragen</h3></div></div><button type="button" class="button primary" data-rec-new="applicant">＋ Bewerbung</button></div>`
      : '<p class="muted empty-line">Du hast kein Recht, Bewerber einzutragen.</p>';
  }
  // Verwaltung: Bewerbungen & Kündigungen
  function renderAdminRecords(body, kind) {
    const every = recsOf(kind), hf = S.appF || '', isApp = kind === 'applicant', showArch = isApp && !!S.appArch, nArch = isApp ? every.filter(r => r.data.archived).length : 0;
    const all = isApp ? every.filter(r => showArch ? r.data.archived : !r.data.archived) : every;
    const list = recSearch(kind, all).filter(r => kind !== 'applicant' || !hf || (hf === 'open' ? !r.data.hired : r.data.hired));
    const extra = isApp ? `<select class="select-box" id="app-filter"><option value="">Alle Bewerbungen</option><option value="open" ${hf === 'open' ? 'selected' : ''}>Noch offen</option><option value="hired" ${hf === 'hired' ? 'selected' : ''}>Eingestellt</option></select><button type="button" class="button ghost ${showArch ? 'active' : ''}" data-app-archview>🗄 ${showArch ? 'Zurück zur Liste' : `Archiv (${nArch})`}</button>` : '';
    body.innerHTML = `<div class="panel admin-panel"><div class="panel-head"><div><p class="eyebrow">${kind === 'applicant' ? 'BEWERBUNGEN' : 'KÜNDIGUNGEN'}</p><h3>${kind === 'applicant' ? 'Bewerber &amp; Einstellungen' : 'Kündigungen'}</h3></div><span class="pill muted-pill">${all.length}</span></div>
      ${kind === 'applicant' ? (showArch ? '<p class="muted admin-hint">🗄 <b>Archiv:</b> abgeschlossene oder abgelehnte Bewerbungen. Mit ↺ holst du eine Bewerbung zurück in die Liste.</p>' : '<p class="muted admin-hint">Häkchen direkt anklicken. Mit ＋ legst du aus einer Bewerbung einen Benutzer an (Name und TG werden übernommen). Mit 🗄 kommt eine erledigte Bewerbung ins Archiv.</p>') : '<p class="muted admin-hint">Wer hat wann mit welchem Rang gekündigt – und warum.</p>'}
      ${recTools(kind, extra)}${recTable(kind, list, { filtered: !!((S.recQ[kind] || '').trim() || hf), rowCls: r => r.data.hired ? 'row-done' : '' })}</div>`;
  }

  // Reiter „Fachbereiche“: alle Benutzer, Häkchen direkt setzen
  const canQualOf = p => can('quals_edit') && !!p && (S.me.is_owner || p.id === S.me.id || outranks(p));
  function renderQuals() {
    const el = $('#quals-body'); if (!el) return;
    const q = (S.qualQ || '').trim().toLowerCase(), qf = S.qualF || '';
    const all = S.profiles.filter(p => ['active', 'invited'].includes(p.status)).sort((a, b) => (rankOf(b) - rankOf(a)) || a.display_name.localeCompare(b.display_name, 'de'));
    const list = all.filter(p => (!q || [p.display_name, p.tg, roleLabel(p)].join(' ').toLowerCase().includes(q)) && (!qf || (qf === 'none' ? !QUALS.some(([k]) => p[k]) : p[qf])));
    const head = QUALS.map(([k, sh, l]) => `<th class="q-col" title="${l}"><span class="q-badge q-${k}">${sh}</span><small>${l}</small><b>${all.filter(p => p[k]).length}</b></th>`).join('');
    el.innerHTML = `<div class="toolbar wrap-tools rec-tools"><label class="search-box wide-search"><span>⌕</span><input id="qual-search" value="${esc(S.qualQ || '')}" placeholder="Name oder TG suchen …"></label><select class="select-box" id="qual-filter"><option value="">Alle Benutzer</option>${QUALS.map(([k, sh, l]) => `<option value="${k}" ${qf === k ? 'selected' : ''}>Nur ${l}</option>`).join('')}<option value="none" ${qf === 'none' ? 'selected' : ''}>Ohne Fachbereich</option></select><span class="pill muted-pill">${list.length} von ${all.length}</span></div>
      <div class="panel table-panel"><div class="table-wrap"><table class="data-table quals-table"><thead><tr><th>Name</th><th>Rang</th>${head}</tr></thead><tbody>${list.map(p => {
        const ed = canQualOf(p), rk = p.status === 'active' ? rankOfP(p) : null;
        return `<tr><td data-l=""><button type="button" class="member-name" data-member="${p.id}">${avatar(p)}<span><b>${esc(p.display_name)}</b>${p.tg ? ` <span class="tg-tag">TG ${esc(p.tg)}</span>` : ''}${p.status === 'invited' ? ' <span class="muted">(eingeladen)</span>' : ''}</span></button></td><td data-l="Rang">${rk ? `<span class="rank-pill" style="--c:${rk.color}"><i></i>${esc(rk.name)}</span>` : '<span class="muted">–</span>'}</td>${QUALS.map(([k, sh, l]) => `<td class="q-col" data-l="${l}">${ed ? `<button type="button" class="rec-check ${p[k] ? 'on' : ''}" data-qual-user="${p.id}" data-qual-key="${k}" title="${l}: ${p[k] ? 'ja – zum Entfernen tippen' : 'nein – zum Vergeben tippen'}" aria-label="${l} für ${esc(p.display_name)}">${p[k] ? '✓' : ''}</button>` : (p[k] ? '<span class="rec-check on">✓</span>' : '<span class="muted">–</span>')}</td>`).join('')}</tr>`;
      }).join('') || '<tr><td colspan="6" class="empty-cell">Niemand gefunden.</td></tr>'}</tbody></table></div></div>
      <p class="muted admin-hint">${can('quals_edit') ? 'Tippe auf ein Kästchen, um einen Fachbereich zu vergeben oder zu entfernen. Bearbeiten kannst du nur Benutzer unter deinem eigenen Rang (und dich selbst).' : 'Fachbereiche vergibt die Leitung.'}</p>`;
  }
  async function toggleQual(uid, key) {
    const p = profileById(uid); if (!p || !canQualOf(p)) return;
    const q = Object.fromEntries(QUALS.map(([k]) => [k, !!p[k]])); q[key] = !q[key];
    const old = p[key]; p[key] = q[key]; renderPage(S.page);
    const lab = QUALS.find(x => x[0] === key)[2];
    if (!await guarded(() => api.setQuals(uid, q), `${lab} ${q[key] ? 'vergeben an' : 'entfernt bei'} ${p.display_name} ✓`)) { p[key] = old; renderPage(S.page); }
  }

  // Preisliste mit Rechner (Mengen werden nicht gespeichert)
  const PRICE_SECTIONS = [['Verkauf', 'Verkaufspreise der Pharmazie'], ['Behandlung', 'Behandlungskosten'], ['Einkauf', 'Einkaufspreise für Rohstoffe']];
  function renderPrices() {
    const el = $('#prices-body'); if (!el) return;
    S.priceQty = S.priceQty || {};
    const q = (S.recQ.price || '').trim().toLowerCase(), edit = recCan('price', true), all = recsOf('price');
    const secs = [...PRICE_SECTIONS, ...[...new Set(all.map(r => r.data.section))].filter(x => x && !PRICE_SECTIONS.some(s => s[0] === x)).map(x => [x, x])];
    el.innerHTML = recTools('price') + `<div class="panel price-hint"><b>Wichtig:</b> Alle Verkäufe werden nur von Pharmazeuten oder Tierärzten getätigt. Tierarztprodukte werden nur von Tierärzten verkauft!</div>`
      + `<div class="price-grid">${secs.map(([sec, sub]) => {
        const scope = all.filter(r => (r.data.section || 'Verkauf') === sec), list = scope.filter(r => !q || [r.data.name, r.data.note].join(' ').toLowerCase().includes(q));
        if (!list.length && (q || !scope.length)) return '';
        return `<div class="panel table-panel med-group price-group"><div class="med-group-head"><h3>${esc(sec)}</h3><span class="muted price-sub">${esc(sub)}</span></div><div class="table-wrap"><table class="data-table price-table"><thead><tr>${edit ? '<th class="mv-col"></th>' : ''}<th>Artikel / Leistung</th><th class="right">Preis</th><th class="right">Menge</th><th class="right">Summe</th>${edit ? '<th></th>' : ''}</tr></thead><tbody>${list.map(r => {
          const i = scope.indexOf(r), qty = S.priceQty[r.id] || '';
          return `<tr>${edit ? `<td class="mv-col"><span class="mv"><button type="button" class="mvb" data-rec-move="-1" data-rec-id="${r.id}" aria-label="Nach oben" ${i === 0 || q ? 'disabled' : ''}>▲</button><button type="button" class="mvb" data-rec-move="1" data-rec-id="${r.id}" aria-label="Nach unten" ${i === scope.length - 1 || q ? 'disabled' : ''}>▼</button></span></td>` : ''}<td><b>${esc(r.data.name)}</b>${r.data.note ? `<small class="price-note">${esc(r.data.note)}</small>` : ''}</td><td class="right nowrap">${money(r.data.price)}</td><td class="right"><input class="qty-input" type="number" min="0" step="1" inputmode="numeric" data-price-qty="${r.id}" value="${esc(qty)}" placeholder="0" aria-label="Menge ${esc(r.data.name)}"></td><td class="right nowrap" data-price-sum="${r.id}">${qty ? money(qty * (Number(r.data.price) || 0)) : '<span class="muted">–</span>'}</td>${edit ? `<td class="right"><div class="row-actions"><button type="button" class="icon-button small-icon" data-rec-edit="${r.id}" title="Bearbeiten" aria-label="Bearbeiten">✎</button><button type="button" class="icon-button small-icon danger" data-rec-del="${r.id}" title="Löschen" aria-label="Löschen">🗑</button></div></td>` : ''}</tr>`;
        }).join('')}</tbody><tfoot><tr>${edit ? '<td></td>' : ''}<td colspan="3" class="right"><b>Gesamt ${esc(sec)}</b></td><td class="right nowrap"><b data-price-total="${esc(sec)}">${money(priceTotal(sec))}</b></td>${edit ? '<td></td>' : ''}</tr></tfoot></table></div></div>`;
      }).join('') || `<div class="panel"><p class="muted empty-line">${all.length ? 'Nichts gefunden.' : 'Noch keine Preise eingetragen.'}</p></div>`}</div>
      <div class="price-actions"><button type="button" class="button ghost" data-price-reset>Rechner zurücksetzen</button><span class="muted admin-hint">Die Mengen sind nur ein Rechner und werden nicht gespeichert.</span></div>`;
  }
  function priceTotal(sec) { return recsOf('price').filter(r => (r.data.section || 'Verkauf') === sec).reduce((t, r) => t + (Number(S.priceQty?.[r.id]) || 0) * (Number(r.data.price) || 0), 0); }

  // Abwesenheit & Fachbereiche
  const todayStr = () => { const d = new Date(); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`; };
  const curAbs = uid => { const t = todayStr(); return S.absences.filter(a => a.user_id === uid && a.date_from <= t && a.date_until >= t).sort((a, b) => b.date_until.localeCompare(a.date_until))[0] || null; };
  const nextAbs = uid => { const t = todayStr(); return S.absences.filter(a => a.user_id === uid && a.date_from > t).sort((a, b) => a.date_from.localeCompare(b.date_from))[0] || null; };
  const isAbsent = p => !!curAbs(p?.id);
  const fmtDay = s => fmt(String(s).slice(0, 10) + 'T12:00:00', { day: '2-digit', month: '2-digit', year: 'numeric' });
  const QUALS = [['qual_vet', 'Vet.', 'Veterinär'], ['qual_aus', 'Aus.', 'Ausbilder'], ['qual_pha', 'Pha.', 'Pharmazie'], ['oath', 'Eid', 'Eid abgelegt']];
  const qualBadges = p => QUALS.filter(([k]) => p?.[k]).map(([k, s, l]) => `<span class="q-badge q-${k}" title="${l}">${s}</span>`).join('');
  const absentHint = p => { const a = curAbs(p?.id); return a ? `<span class="absent-tag" title="${esc(a.reason || 'Abgemeldet')}">Abgemeldet bis ${fmtDay(a.date_until)}${a.reason ? ' · ' + esc(a.reason) : ''}</span>` : ''; };

  // ───────────── Modal ─────────────
  let modalSubmit = null;
  function modal({ eyebrow = 'ÄRR PORTAL', title, body, submit = 'Speichern', onSubmit, danger = false, wide = false }) {
    $('#modal').classList.toggle('modal-wide', !!wide);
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
  $('#modal').addEventListener('close', () => { if ($('#modal').open) return; modalSubmit = null; $('#modal-fields').innerHTML = ''; const t = $('#toast'); if (t.parentNode !== document.body) document.body.appendChild(t); });

  // ───────────── Formulare: Beitrag & Termin ─────────────
  function openPostEditor(pid) {
    const p = pid ? S.posts.find(x => x.id === pid) : { title: '', body: '', category: S.forumCat !== 'all' && (S.forumCat !== 'announcements' || can('announce')) ? S.forumCat : 'general' };
    const cats = Object.entries(CATS).filter(([k]) => k !== 'announcements' || can('announce') || p.category === 'announcements');
    modal({
      eyebrow: 'SCHWARZES BRETT', title: pid ? 'Beitrag bearbeiten' : 'Beitrag erstellen', submit: pid ? 'Speichern' : 'Veröffentlichen',
      body: `<label class="field">Titel<input name="title" minlength="3" maxlength="120" required value="${esc(p.title)}" placeholder="Worum geht es?"></label><label class="field">Bereich<select name="category" class="select-box">${cats.map(([k, v]) => `<option value="${k}" ${p.category === k ? 'selected' : ''}>${v.label}</option>`).join('')}</select></label><label class="field">Nachricht<textarea name="body" rows="7" maxlength="6000" required placeholder="Schreibe deine Nachricht …">${esc(p.body)}</textarea></label>${can('must_read') ? `<label class="check-row"><input type="checkbox" name="must_read" ${p.must_read ? 'checked' : ''}>📌 Pflicht-Lektüre – alle müssen den Beitrag als gelesen bestätigen</label>` : ''}${!pid && can('polls_create') ? `<details class="poll-details"><summary>📊 Umfrage anhängen</summary>${pollFields()}</details>` : ''}`,
      onSubmit: async fd => {
        const row = { title: String(fd.get('title')).trim(), body: String(fd.get('body')).trim(), category: String(fd.get('category')) };
        if (can('must_read')) row.must_read = !!fd.get('must_read');
        const pq = !pid && can('polls_create') ? readPoll(fd) : null;
        if (pq && (pq.q || pq.opts.length) && (pq.q.length < 3 || pq.opts.length < 2 || pq.opts.length > 10)) { toast('Umfrage: bitte Frage und 2 bis 10 Antworten angeben – oder die Felder leer lassen.'); return false; }
        if (row.title.length < 3) { toast('Der Titel braucht mindestens 3 Zeichen.'); return false; }
        if (!row.body) { toast('Bitte schreib eine Nachricht.'); return false; }
        const res = await guarded(() => pid ? api.updatePost(pid, row) : api.createPost(row), pid ? 'Beitrag gespeichert.' : 'Beitrag veröffentlicht.');
        if (!res) return false;
        if (pq && pq.q && res?.id) await guarded(() => api.pollCreate(res.id, pq.q, pq.opts, pq.multi, pq.anon, pq.ends), 'Umfrage angehängt ✓');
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
    const t = e.target.closest('button, [data-day], [data-med-view], [data-book-toggle]'); if (!t) return;
    const d = t.dataset;
    if (t.closest('#auth-view, #pending-view')) return;
    if (!t.closest('.new-wrap')) toggleNewMenu(false);
    if (t.id === 'new-btn') return toggleNewMenu();
    if (t.closest('#new-menu')) toggleNewMenu(false);
    if (d.bbDuty !== undefined) return toggleDuty();
    if (d.bbMenu !== undefined) { $('#sidebar').classList.add('open'); $('#sidebar-backdrop').classList.add('show'); return; }
    if (d.ovAdminTab) S.adminTab = d.ovAdminTab;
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
      if (evs.length > 1) return modal({ eyebrow: 'ÄRR KALENDER', title: fmt(dayDate, { weekday: 'long', day: '2-digit', month: 'long' }), submit: can('events_create') ? '＋ Termin an diesem Tag' : null,
        body: evs.map(x => `<button type="button" class="event-row" data-event="${x.id}"><div class="event-info"><b>${esc(x.title)}</b><span>${fmt(x.starts_at, { hour: '2-digit', minute: '2-digit' })} Uhr · ${esc(x.location || 'Ort folgt')}</span></div></button>`).join(''),
        onSubmit: () => { setTimeout(() => openEventEditor(null, d.day), 0); return true; } });
      if (can('events_create')) openEventEditor(null, d.day);
      return;
    }
    if (d.category) { S.forumCat = d.category; return renderForum(); }
    if (d.view) { S.calView = d.view; try { localStorage.setItem('arr_cal_view', d.view); } catch {} return renderCalendar(); }
    if (d.tab) { S.adminTab = d.tab; return renderAdmin(); }
    // Beiträge
    if (d.postEdit) return openPostEditor(d.postEdit);
    if (d.postPin) { const p = S.posts.find(x => x.id === d.postPin); if (await guarded(() => api.pin(p.id, !p.pinned), p.pinned ? 'Beitrag gelöst.' : 'Beitrag angepinnt.')) await reload(); return; }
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
      if (await guarded(() => api.setRsvp(ev, next), next ? `Gespeichert: ${RSVP[next]}` : 'Antwort zurückgenommen.')) { const inModal = !!t.closest('#modal'); await reload(); if (inModal) openEvent(ev); }
      return;
    }
    if (d.eventEdit) return openEventEditor(d.eventEdit);
    if (t.id === 'series-manage' || 'seriesManage' in d) { if ($('#modal').open) $('#modal').close(); return setTimeout(openSeriesManager, 0); }
    if (d.seriesEdit) { $('#modal').close(); return setTimeout(() => openSeriesEditor(d.seriesEdit), 0); }
    if (d.seriesDel) { $('#modal').close(); return setTimeout(() => openSeriesDelete(d.seriesDel), 0); }
    if (d.seriesToggle) { const x = (S.seriesList || []).find(y => y.id === d.seriesToggle); if (!x) return; $('#modal').close(); if (await guarded(() => api.seriesActive(x.id, !x.active), x.active ? 'Fester Termin pausiert – kommende Termine entfernt.' : 'Fester Termin fortgesetzt.')) await reload(); return setTimeout(openSeriesManager, 0); }
    if (d.eventDelete && S.events.find(x => x.id === d.eventDelete)?.series_id) return confirmBox('Diesen Termin absagen?', 'Nur dieser eine Tag wird abgesagt (inkl. Zusagen). Der feste Termin bleibt bestehen und dieser Tag wird nicht wieder angelegt.', 'Absagen', async () => { const ok = await guarded(() => api.deleteEvent(d.eventDelete), 'Termin abgesagt.'); if (ok) await reload(); return ok; });
    if (d.eventDelete) return confirmBox('Termin löschen?', 'Der Termin und alle Zusagen werden gelöscht.', 'Löschen', async () => { const ok = await guarded(() => api.deleteEvent(d.eventDelete), 'Termin gelöscht.'); if (ok) await reload(); return ok; });
    // Benachrichtigungen
    if (d.notif) {
      const n = S.notifications.find(x => x.id === d.notif); if (!n) return;
      if (!n.read) { n.read = true; api.markRead([n.id]).catch(() => {}); renderBadges(); renderNotifications(); }
      const [kind, ref] = String(n.link || '').split(':');
      if (kind === 'post' && ref) return go('post', ref);
      if (kind === 'event' && ref) { const ev = S.events.find(x => x.id === ref); if (ev) S.calDate = firstOfMonth(new Date(ev.starts_at)); go('calendar'); return setTimeout(() => openEvent(ref), 50); }
      if (kind === 'admin') { S.adminTab = ref && (ref !== 'it' || adminTabs().includes('it')) ? ref : 'requests'; return go('admin'); }
      if (PAGE_NAMES[kind]) return go(kind);
      return;
    }
    if (d.notifDelete) { if (await guarded(() => api.deleteNotifications([d.notifDelete]))) { S.notifications = S.notifications.filter(n => n.id !== d.notifDelete); renderNotifications(); renderBadges(); } return; }
    // Verwaltung: Benutzer-Tabelle
    if (d.userNew !== undefined) return openAdminUserEditor();
    if (d.qualUser) return toggleQual(d.qualUser, d.qualKey);
    if (d.absNew !== undefined) return openAbsenceEditor();
    if (d.ovEdit !== undefined) return ovStartEdit();
    if (d.quick === 'duty') return $('#duty-btn')?.click();
    if (d.quick === 'produce') { S.sub.pharma = 'recipe'; return go('pharma'); }
    if (d.ovDone !== undefined) return ovDone();
    if (d.ovReset !== undefined) return ovReset();
    if (d.ovW) { ovItem(d.ovId).w = Number(d.ovW); return applyLayout(); }
    if (d.ovTall) { const x = ovItem(d.ovTall); x.t = x.t ? 0 : 1; return applyLayout(); }
    if (d.ovHide) { const x = ovItem(d.ovHide); x.h = x.h ? 0 : 1; return applyLayout(); }
    if (d.ovMove) { const grid = $('#ov-grid'), vis = S.ovDraft.filter(y => { const e = grid.querySelector(`.ov-tile[data-tile="${y.id}"]`); return e && (!e.dataset.tileNeed || can(e.dataset.tileNeed)); }); const i = vis.findIndex(y => y.id === d.ovId), j = i + Number(d.ovMove); if (j < 0 || j >= vis.length) return; const a = S.ovDraft.indexOf(vis[i]), b = S.ovDraft.indexOf(vis[j]); [S.ovDraft[a], S.ovDraft[b]] = [S.ovDraft[b], S.ovDraft[a]]; return applyLayout(); }
    if (d.eqOut) return openEquipOut(d.eqOut);
    if (d.orderList !== undefined) return openOrderList();
    if (d.reportPdf !== undefined) return exportMonthPdf(t);
    if (d.gs) return pickSearch(Number(d.gs));
    if (d.eqBack) return equipBack(d.eqBack);
    if (d.eqHist) return showEquipHist(d.eqHist);
    if (d.produce) return doProduce(d.produce);
    if (d.sellNew !== undefined) return openSell();
    if (d.navMove) { const o = navFlat(navLayout()), i = o.indexOf(d.navK), j = i + Number(d.navMove); if (i < 0 || j < 1 || j >= o.length) return; [o[i], o[j]] = [o[j], o[i]]; return saveNavOrder(o); }
    if (d.navReset !== undefined) return saveNavOrder(navDefaultFlat());
    if (d.absEdit) return openAbsenceEditor(d.absEdit);
    if (d.absDel) return askDeleteAbsence(d.absDel);
    if (d.absEnd) return endAbsence(d.absEnd);
    if (d.recipeNew !== undefined) return openRecipeEditor();
    if (d.recipeEdit) return openRecipeEditor(d.recipeEdit);
    if (d.recipeReset !== undefined) { S.recipeN = {}; return renderPage(S.page); }
    if (d.priceReset !== undefined) { S.priceQty = {}; return renderPrices(); }
    if (d.recNew === 'resignation' && can('members_dismiss')) return openDismiss(null);
    if (d.recNew) return openRecEditor(d.recNew);
    if (d.recEdit) { const r = S.records.find(x => x.id === d.recEdit); return r && openRecEditor(r.kind, r.id); }
    if (d.recDel) return askDeleteRec(d.recDel);
    if (d.recToggle) return toggleRec(d.recToggle, d.recKey);
    if (d.recMove) return moveRec(d.recId, Number(d.recMove));
    if (d.subPage) { S.sub[d.subPage] = d.sub; return renderPage(S.page); }
    if (d.appUser) { const r = S.records.find(x => x.id === d.appUser); if (!r) return; S.adminTab = 'users'; return openAdminUserEditor(null, { display_name: r.data.name, tg: /^\d{1,8}$/.test(r.data.tg || '') ? r.data.tg : '', appId: r.id }); }
    if (d.userLink) return makeUserLink(d.userLink);
    if (d.userPurge) return askPurgeUser(d.userPurge);
    if (d.bookCh) { S.bookSel = d.bookCh; S.bookQ = ''; S.bookOpen = null; S.bookOpenAll = false; renderBook(); $('#book-main')?.scrollIntoView({ block: 'start', behavior: 'smooth' }); return; }
    if (d.bookAll !== undefined) { S.bookOpenAll = !S.bookOpenAll; S.bookOpen = null; return renderBook(); }
    if (d.bookNewCh !== undefined) return openBookChapterEditor(null);
    if (d.bookNewEn !== undefined) return openBookEntryEditor(null);
    if (d.bookChEdit) return openBookChapterEditor(d.bookChEdit);
    if (d.bookChDel) return askDeleteBookChapter(d.bookChDel);
    if (d.bookEnEdit) return openBookEntryEditor(d.bookEnEdit);
    if (d.bookEnDel) { if (!armed(t, '✓?')) return; if (await guarded(() => api.deleteBookEntry(d.bookEnDel), 'Eintrag gelöscht.')) await reload(); return; }
    if (d.bcMove) { const list = bookChapters(), i = list.findIndex(c => c.id === d.bcId), j = i + Number(d.bcMove); if (i < 0 || j < 0 || j >= list.length) return; const ids = list.map(c => c.id); [ids[i], ids[j]] = [ids[j], ids[i]]; if (await guarded(() => api.reorderBookChapters(ids))) await reload(); return; }
    if (d.beMove) { const e = S.bookEn.find(x => x.id === d.beId); if (!e) return; const list = bookEntries(e.chapter_id), i = list.indexOf(e), j = i + Number(d.beMove); if (j < 0 || j >= list.length) return; const ids = list.map(x => x.id); [ids[i], ids[j]] = [ids[j], ids[i]]; if (await guarded(() => api.reorderBookEntries(e.chapter_id, ids))) await reload(); return; }
    if (d.bookToggle) { if (S.bookOpenAll) { S.bookOpenAll = false; S.bookOpen = null; } else S.bookOpen = S.bookOpen === d.bookToggle ? null : d.bookToggle; const card = t.closest('.bk-card'); if (card && !(S.bookQ || '').trim()) { renderBook(); document.querySelector(`[data-entry="${d.bookToggle}"]`)?.scrollIntoView({ block: 'nearest' }); } else card?.classList.toggle('open'); return; }
    if (d.respNew !== undefined) return openRespEditor(null);
    if (d.respEdit) return openRespEditor(d.respEdit);
    if (d.respDel) { if (!armed(t, '✓?')) return; if (await guarded(() => api.deleteResp(d.respDel), 'Gelöscht.')) await reload(); return; }
    if (d.rsMove) { const all = respSorted(), r = all.find(x => x.id === d.rsId); if (!r) return; const same = all.filter(x => x.grp === r.grp), k = same.indexOf(r), o = same[k + Number(d.rsMove)]; if (!o) return; const ids = all.map(x => x.id), a = ids.indexOf(r.id), b = ids.indexOf(o.id); [ids[a], ids[b]] = [ids[b], ids[a]]; if (await guarded(() => api.reorderResp(ids))) await reload(); return; }
    if (d.medNew !== undefined) return openMedEditor(null);
    if (d.medEdit) return openMedEditor(d.medEdit);
    if (d.medView) return openMedView(d.medView);
    if (d.medDel) { if (!armed(t, '✓?')) return; const m = S.meds.find(x => x.id === d.medDel); if (await guarded(() => api.deleteMed(d.medDel), `„${m?.name}“ gelöscht.`)) await reload(); return; }
    if (d.mdMove) {
      const list = medsSorted(), i = list.findIndex(m => m.id === d.mdId);
      const cat = list[i]?.category || '', same = list.map((m, k) => [m, k]).filter(([m]) => (m.category || '') === cat).map(([, k]) => k);
      const pos = same.indexOf(i), j = same[pos + Number(d.mdMove)];
      if (i < 0 || j === undefined) return;
      const ids = list.map(m => m.id); [ids[i], ids[j]] = [ids[j], ids[i]];
      $('#meds-groups')?.classList.add('busy');
      if (await guarded(() => api.reorderMeds(ids))) await reload(); else renderMeds();
      return;
    }
    if (d.copyLink !== undefined) return copyText(S.lastLink || $('#link-copy-input')?.value || '', t);
    if (d.userView) return openMember(d.userView);
    if (d.userEdit) return openAdminUserEditor(d.userEdit);
    if (d.userBlock) return confirmBox('Benutzer entfernen?', 'Der Login bleibt erhalten, aber der Zugang zum Portal wird gesperrt.', 'Entfernen', async () => { const ok = await guarded(() => api.setMember(d.userBlock, 'blocked', null), 'Benutzer entfernt.'); if (ok) { await reload(); loadAdminUsers(); } return ok; });
    if (d.userUnblock) { if (await guarded(() => api.setMember(d.userUnblock, 'pending', null), 'Wieder in die Anfragen gesetzt.')) { await reload(); loadAdminUsers(); } return; }
    // Verwaltung: Mitglieder
    if (d.dismiss) return openDismiss(d.dismiss);
    if ('dismissManual' in d) { $('#modal').close(); setTimeout(() => openRecEditor('resignation'), 0); return; }
    if (d.rm) { if (!armed(t, 'Sicher?')) return; const p = profileById(d.rm); if (await guarded(() => api.setMember(d.rm, 'blocked', null), p?.status === 'pending' ? 'Anfrage abgelehnt.' : 'Mitglied entfernt.')) await reload(); return; }
    if (d.unblock) { if (await guarded(() => api.setMember(d.unblock, 'pending', null), 'Wieder aufgenommen – wartet auf Freischaltung.')) await reload(); return; }
    if (d.warn) return openWarn(d.warn);
    if (d.to) return openTimeout(d.to);
    if (d.tooff) { if (await guarded(() => api.timeout(d.tooff, 0, null), 'Timeout aufgehoben.')) await reload(); return; }
    if (d.wdel) { if (!armed(t, '✓?')) return; if (await guarded(() => api.deleteWarning(d.wdel), 'Verwarnung gelöscht.')) await reload(); return; }
    // Verwaltung: Ränge & Rollen
    if (d.rolesFor) return openRolesPicker(d.rolesFor);
    if (d.rkMove) {
      const list = sortedRanks(), mine = rankOf(S.me), locked = S.me.is_owner ? 0 : list.filter(r => r.number >= mine).length;
      const i = list.findIndex(r => r.id === d.rkId), j = i + Number(d.rkMove);
      if (i < locked || j < locked || j < 0 || j >= list.length) return;
      const ids = list.map(r => r.id); [ids[i], ids[j]] = [ids[j], ids[i]];
      return applyRankOrder(ids, list[i].name);
    }
    if (t.id === 'duty-btn') return toggleDuty();
    if (d.dutyPdf !== undefined) return exportDutyPdf(t);
    if (d.dutyClear !== undefined) return askDutyClear(false);
    if (d.dutyUnarchive !== undefined) return askDutyUnarchive();
    if (d.dutyEdit) return openDutyEditor(d.dutyEdit);
    if (d.dutyDel) { if (!armed(t, '✓?')) return; if (await guarded(() => api.dutyDelete(d.dutyDel), 'Dienstzeit gelöscht.')) { S.dutyLog = null; await reload(); } return; }
    if (d.cityNew !== undefined) return openCityEditor(null);
    if (d.cityEdit) return openCityEditor(d.cityEdit);
    if (d.cityDel) { if (!armed(t, '✓?')) return; const c = S.cities.find(x => x.id === d.cityDel); if (await guarded(() => api.deleteCity(d.cityDel), `Stadt „${c?.name}“ gelöscht.`)) await reload(); return; }
    if (d.ctMove) {
      const list = S.cities, i = list.findIndex(c => c.id === d.ctId), j = i + Number(d.ctMove);
      if (i < 0 || j < 0 || j >= list.length) return;
      const ids = list.map(c => c.id); [ids[i], ids[j]] = [ids[j], ids[i]];
      $('#city-table')?.classList.add('busy');
      if (await guarded(() => api.reorderCities(ids))) await reload(); else renderAdmin();
      return;
    }
    if (d.rankNew !== undefined) return openRankEditor(null);
    if (d.rankEdit) return openRankEditor(d.rankEdit);
    if (d.rankDel) { if (!armed(t, '✓?')) return; const r = rankById(d.rankDel); if (await guarded(() => api.deleteRank(d.rankDel), `Rang „${r?.name}“ gelöscht.`)) await reload(); return; }
    if (d.rlMove) {
      const list = sortedRoleList(), i = list.findIndex(r => r.id === d.rlId), j = i + Number(d.rlMove);
      if (i < 0 || j < 0 || j >= list.length) return;
      const ids = list.map(r => r.id); [ids[i], ids[j]] = [ids[j], ids[i]];
      return applyRoleOrder(ids, list[i].name);
    }
    if (d.roleNew !== undefined) return openRoleEditor(null);
    if (d.roleEdit) return openRoleEditor(d.roleEdit);
    if (d.roleDel) { if (!armed(t, '✓?')) return; const r = roleById(d.roleDel); if (await guarded(() => api.deleteRole(d.roleDel), `Rolle „${r?.name}“ gelöscht.`)) await reload(); return; }
    if (d.pickColor) { const inp = t.closest('form')?.querySelector('input[name=color]'); if (inp) inp.value = d.pickColor; return; }
    if (d.notifF) { S.notifF = d.notifF; return renderNotifications(); }
    if (d.memberReset !== undefined) return resetMemberFilters();
    if (d.avatarPick !== undefined) return pickAvatar();
    if (d.avatarRemove !== undefined) { if (await guarded(() => api.removeAvatar(S.me.id), 'Bild entfernt')) { S.me.avatar_url = null; await reload(); renderIdentity(); } return; }
    if (d.avatarDel) { const uid = d.avatarDel; return confirmBox('Charakterbild entfernen?', `Das Bild von ${nameOf(uid)} wird entfernt.`, 'Entfernen', async () => { const ok = await guarded(() => api.removeAvatar(uid), 'Bild entfernt'); if (ok !== false) await reload(); return ok !== false; }); }
    if (d.cert) return openCertEditor(d.cert);
    if (d.invStart !== undefined) return openInventory();
    if (d.invHist !== undefined) return showInventories();
    if (d.newsAll !== undefined) return showNews(true);
    if (t.id === 'news-open') return showNews(true);
    if (d.testOn !== undefined) { const uid = $('#test-pick')?.value; if (!uid) return toast('Bitte zuerst ein Mitglied auswählen.'); const p = profileById(uid);
      return confirmBox('Als Testkonto markieren?', `Ab jetzt werden alle Änderungen von ${p?.display_name || 'diesem Mitglied'} aufgezeichnet und können rückgängig gemacht werden.`, 'Markieren', async () => { if (await guarded(() => api.setTest(uid, true), 'Testkonto festgelegt 🧪')) { await reload(); renderAdmin(); } }); }
    if (d.testOff) { const p = profileById(d.testOff); return confirmBox('Testkonto aufheben?', `Änderungen von ${p?.display_name || 'diesem Mitglied'} werden danach nicht mehr aufgezeichnet. Bisherige Einträge bleiben in der Liste und können weiter rückgängig gemacht werden.`, 'Aufheben', async () => { if (await guarded(() => api.setTest(d.testOff, false), 'Testkonto aufgehoben')) { await reload(); renderAdmin(); } }); }
    if (d.undoTx) { const tx = Number(d.undoTx), actor = d.undoActor, g = (S.undoList || []).find(x => x.tx === tx && x.actor === actor);
      return confirmBox('Diese Aktion rückgängig machen?', `${g ? undoSummary(g).replace(/<[^>]+>/g, '') : 'Aktion'} – ${g?.count || 1} Änderung(en) werden auf den vorherigen Stand zurückgesetzt.`, 'Rückgängig', async () => { try { const r = await api.undoTx(tx, actor); toast(r?.ok === false ? '⚠ Konflikt – jemand hat den Eintrag danach geändert. Nichts wurde überschrieben.' : 'Rückgängig gemacht ↺'); await reload(); renderAdmin(); } catch (e) { toast(errMsg(e)); } }); }
    if (d.undoAll) { const p = profileById(d.undoAll), n = (S.undoList || []).filter(g => g.actor === d.undoAll && !g.undone).length;
      return confirmBox('Alle Änderungen rückgängig machen?', `Alle ${n} offenen Aktionen von ${p?.display_name || 'diesem Testkonto'} werden – von der neuesten bis zur ältesten – auf den Stand vor dem Test zurückgesetzt.`, 'Alles rückgängig', async () => { try { const r = await api.undoAll(d.undoAll); toast(`↺ ${r?.ok || 0} Aktion(en) zurückgesetzt${r?.conflicts ? ` · ⚠ ${r.conflicts} Konflikt(e) – bitte prüfen` : ''}`); await reload(); renderAdmin(); } catch (e) { toast(errMsg(e)); } }); }
    if (d.undoClear) return guarded(() => api.undoClear(d.undoClear), 'Erledigte Einträge entfernt').then(ok => ok && renderAdmin());
    if (d.bookHist) { e.stopPropagation(); return openBookHistory(d.bookHist); }
    if (d.bookRestore) { const vid = d.bookRestore; return confirmBox('Diese Fassung wiederherstellen?', 'Der Eintrag wird auf diese frühere Fassung zurückgesetzt. Die aktuelle Fassung bleibt in den Versionen erhalten.', 'Wiederherstellen', async () => { if (await guarded(() => api.bookRestore(vid), 'Fassung wiederhergestellt ↺')) await reload(); }); }
    if (d.stockHist) { e.stopPropagation(); return openStockHistory(d.stockHist); }
    if (d.sollEdit !== undefined) return openSollEditor();
    if (d.cashCheck !== undefined) return openCashCheck();
    if (d.cashDays !== undefined) return openArchiveDays();
    if (d.docUpload !== undefined) return openDocUpload();
    if (d.docArchview !== undefined) { S.docArch = !S.docArch; return renderAdmin(); }
    if (d.docArch) { const r = S.records.find(x => x.id === d.docArch), on = d.archOn === '1'; return guarded(() => api.docArchive(d.docArch, on), on ? `„${r?.data.title || 'Dokument'}“ archiviert 🗄` : `„${r?.data.title || 'Dokument'}“ zurückgeholt ↺`).then(async ok => { if (ok) { await reload(); renderAdmin(); } }); }
    if (d.docOpen) return openDoc(d.docOpen, false);
    if (d.docDl) return openDoc(d.docDl, true);
    if (d.itNew !== undefined) return openItEditor(null);
    if (d.itEdit) return openItEditor(d.itEdit);
    if (d.itF) { S.itF = d.itF; return renderAdmin(); }
    if (d.itDel) { const t = (S.itList || []).find(x => x.id === d.itDel); return confirmBox('Anliegen löschen?', `„${t?.title || ''}“ wird endgültig gelöscht.`, 'Löschen', async () => { if (await guarded(() => api.itDelete(d.itDel), 'Gelöscht')) renderAdmin(); }); }
    if (d.itNote) { const t = (S.itList || []).find(x => x.id === d.itNote); return modal({ eyebrow: 'IT-ANLIEGEN', title: 'Notiz zum Status', submit: 'Speichern', body: `<p class="muted">${esc(t?.title || '')}</p><label class="field">Notiz <small class="muted">(sehen alle, die IT-Anliegen sehen)</small><textarea name="note" rows="3" maxlength="500" placeholder="z. B. Kommt mit dem nächsten Update">${esc(t?.status_note || '')}</textarea></label>`, onSubmit: async fd => { const ok = await guarded(() => api.itStatus(d.itNote, null, null, String(fd.get('note') || '').trim()), 'Notiz gespeichert'); if (ok) renderAdmin(); return !!ok; } }); }
    if (d.errClear) return guarded(() => api.errorsClear([d.errClear]), 'Als erledigt entfernt').then(ok => ok && renderAdmin());
    if (d.errClearAll !== undefined) return confirmBox('Alle Fehlerberichte löschen?', 'Die Liste wird geleert. Neue Fehler werden weiter gesammelt.', 'Alle löschen', async () => { if (await guarded(() => api.errorsClear(null), 'Fehlerberichte gelöscht')) renderAdmin(); });
    if (d.errCopy) { const er = (S.errList || []).find(x => x.id === d.errCopy); if (!er) return; const txt = [er.msg, er.stack, 'Seite: ' + (er.page || '–'), 'Version: ' + (er.version || '–'), 'Gerät: ' + (er.ua || '–'), `${er.count}× · zuletzt ${er.last_at}`].join('\n'); return (navigator.clipboard?.writeText ? navigator.clipboard.writeText(txt) : Promise.reject()).then(() => toast('Kopiert ✓'), () => toast('Kopieren nicht möglich.')); }
    if (d.appArchview !== undefined) { S.appArch = !S.appArch; return renderAdmin(); }
    if (d.appArch) { const r = S.records.find(x => x.id === d.appArch); if (!r) return; const on = d.archOn === '1', data = { ...r.data }; if (on) Object.assign(data, { archived: true, archived_at: new Date().toISOString(), archived_by: S.me.display_name }); else { delete data.archived; delete data.archived_at; delete data.archived_by; }
      return guarded(() => api.saveRecord('applicant', r.id, data), on ? `${r.data.name} archiviert 🗄` : `${r.data.name} zurückgeholt ↺`).then(async ok => { if (ok) { await reload(); renderAdmin(); } }); }
    if (d.saleArch !== undefined) { S.saleArch = !S.saleArch; return renderPharma(); }
    if (d.saleDays !== undefined) return modal({ eyebrow: 'VERKÄUFE', title: 'Archiv einstellen', submit: 'Speichern',
      body: `<label class="field">Verkäufe ins Archiv verschieben nach (Tagen)<input type="number" name="days" min="1" max="365" step="1" required value="${S.settings?.sale_archive_days || 7}"></label><p class="muted admin-hint">Verkäufe ohne Betrag bleiben in der normalen Liste, bis sie nachgetragen sind.</p>`,
      onSubmit: async fd => { const n = Math.floor(Number(fd.get('days'))); const ok = await guarded(() => api.saveSaleArchive(n), 'Gespeichert ✓'); if (ok !== false) { S.settings.sale_archive_days = n; renderPharma(); } return ok !== false; } });
    if (d.cashArch !== undefined) { S.cashArch = !S.cashArch; return renderPharma(); }
    if (d.cashF) { S.cashF = d.cashF; S.cashArch = false; return renderPharma(); }
    if (d.saleF) { S.saleF = d.saleF; S.saleArch = false; return renderPharma(); }
    if (d.saleCancel) return openSaleCancel(d.saleCancel);
    if (d.shopGo !== undefined) { S.sub.pharma = 'pharma_stock'; S.shopOpen = true; return go('pharma'); }
    if (d.shopClaim) return shopClaim(d.shopClaim, true);
    if (d.shopUnclaim) return shopClaim(d.shopUnclaim, false);
    if (d.shopBought) return openShopBought(d.shopBought);
    if (d.shopCopy !== undefined) { e.preventDefault(); const txt = 'Einkaufsliste:\n' + shopItems().map(x => `${x.miss}x ${x.r.data.name}${x.r.data.buyer ? ' (' + x.r.data.buyer.name + ')' : ''}`).join('\n'); return (navigator.clipboard?.writeText ? navigator.clipboard.writeText(txt) : Promise.reject()).then(() => toast('Einkaufsliste kopiert ✓'), () => toast('Kopieren nicht möglich.')); }
    if (d.diagChip) { const parts = (S.diagQ || '').split(/[\s,]+/).filter(Boolean), n = normTxt(d.diagChip), has = parts.some(x => normTxt(x) === n); S.diagQ = (has ? parts.filter(x => normTxt(x) !== n) : [...parts, d.diagChip]).join(' '); const inp = $('[data-diag]'); if (inp) inp.value = S.diagQ; S.diagRun = null; return renderDiag(); }
    if (d.diagPt) { S.diagPatient = d.diagPt; return renderDiag(); }
    if (d.diagRun) { S.diagRun = S.diagRun === d.diagRun ? null : d.diagRun; return renderDiag(); }
    if (d.diagSyn !== undefined) return openSynEditor();
    if (d.sellPre) return openSell(d.sellPre);
    if (d.diagOpen) { const e = S.bookEn.find(x => x.id === d.diagOpen); if (e) { S.bookSel = e.chapter_id; S.bookOpen = e.id; S.diagQ = ''; renderBook(); setTimeout(() => document.querySelector(`[data-be-id="${e.id}"], [data-book-entry="${e.id}"]`)?.scrollIntoView({ behavior: 'smooth', block: 'center' }), 80); } return; }
    if (d.broadcastNew !== undefined) {
      const n = S.profiles.filter(p => p.status === 'active').length;
      return modal({ eyebrow: 'RUNDSCHREIBEN', title: 'Nachricht an alle Mitglieder', submit: `An alle ${n} senden`,
        body: `<p class="muted admin-hint">Erscheint bei allen ${n} freigeschalteten Mitgliedern unter Benachrichtigungen – auch bei denen, die Hinweise ausgeschaltet haben – und kommt bei eingeschalteten Push-Mitteilungen aufs Handy.</p><label class="field">Betreff<input name="title" required minlength="3" maxlength="120" placeholder="z. B. Wichtige Info zur Besprechung"></label><label class="field">Nachricht<textarea name="body" rows="5" maxlength="1000" placeholder="Was sollen alle wissen?"></textarea></label>`,
        onSubmit: async fd => { const ti = String(fd.get('title') || '').trim(); if (ti.length < 3) { toast('Bitte einen Betreff angeben.'); return false; } const r = await guarded(() => api.broadcast(ti, String(fd.get('body') || '').trim())); if (r === false) return false; toast(`Rundschreiben an ${r} Mitglieder gesendet.`); await reload(); return true; } });
    }
    if (d.readConfirm) { const pid = d.readConfirm; if (await guarded(() => api.confirmRead(pid), 'Danke – als gelesen bestätigt ✓')) { S.myReads.add(pid); renderPage(S.page); renderBadges(); } return; }
    if (d.readList) return showReaders(d.readList);
    if (d.pollAdd) return openPollEditor(d.pollAdd);
    if (d.pollClose) { const pid = d.pollClose; return confirmBox('Umfrage beenden?', 'Danach kann niemand mehr abstimmen. Die Ergebnisse bleiben sichtbar.', 'Beenden', async () => { const ok = await guarded(() => api.pollClose(pid), 'Umfrage beendet'); if (ok) { await reload(); } return !!ok; }); }
    if (d.pollDel) { const pid = d.pollDel; return confirmBox('Umfrage löschen?', 'Die Umfrage und alle Stimmen werden gelöscht.', 'Löschen', async () => { const ok = await guarded(() => api.pollDelete(pid), 'Umfrage gelöscht'); if (ok) await reload(); return !!ok; }); }
    if (d.weeklySel) { S.weeklySel = d.weeklySel; return renderAdmin(); }
    if (d.weeklyNow !== undefined) { if (await guarded(() => api.weeklyNow(), 'Wochenrückblick erstellt und verschickt')) { S.weeklySel = null; renderAdmin(); } return; }
    if (d.backupNow !== undefined) { t.disabled = true; t.textContent = 'Wird erstellt …'; const r = await guarded(() => api.backupNow(), 'Sicherung erstellt ✓'); if (S.adminTab === 'backups') renderAdmin(); return; }
    if (d.backupDl) { try { const url = await api.backupUrl(d.backupDl); if (url && url !== '#') location.href = url; else toast('In der Vorschau nicht verfügbar.'); } catch (err) { toast(errMsg(err)); } return; }
    if (d.blAdd !== undefined) return openBlEditor(null);
    if (d.blEdit) return openBlEditor(d.blEdit);
    if (d.blOk) return decideBl(d.blOk, true);
    if (d.blNo) return decideBl(d.blNo, false);
    if (d.blLevel) { S.blLevel = d.blLevel; return renderBlacklist(); }
    if (d.blDel) { const b = S.blacklist.find(x => x.id === d.blDel); if (!b) return; const own = b.status === 'pending' && b.created_by === S.me.id && !can('blacklist_edit'); return confirmBox(own ? 'Vorschlag zurückziehen?' : 'Von der Blacklist entfernen?', `„${b.name}“ wird ${own ? 'zurückgezogen' : 'entfernt'}.`, own ? 'Zurückziehen' : 'Entfernen', async () => { const ok = await guarded(() => api.blDelete(b.id), own ? 'Vorschlag zurückgezogen' : 'Von der Blacklist entfernt'); if (ok) await reload(); return !!ok; }); }
    if (d.fileManage) { S.adminTab = 'members'; S.memQ = profileById(d.fileManage)?.display_name || ''; return go('admin'); }
    if (d.file) { $('#modal').open && $('#modal').close(); return go('file', d.file); }
    if (d.fileNoteDel) { const nid = d.fileNoteDel; return confirmBox('Eintrag löschen?', 'Der Eintrag wird aus der Personalakte entfernt.', 'Löschen', async () => { const ok = await guarded(() => api.staffNoteDelete(nid), 'Eintrag gelöscht'); if (ok) { S.fileData = null; renderFile(true); } return ok; }); }
    if (d.cols) return openColsEditor(d.cols);
    if (t.id === 'tour-again') return startTour(0);
    if (t.id === 'news-again') return showNews(true);
    if (d.permGroup !== undefined) { const box = t.closest('.perms'), ins = [...box.querySelectorAll('input[name=perm]:not([disabled])')]; const on = !ins.every(i => i.checked); ins.forEach(i => { i.checked = on; }); return; }
    if (d.permAll) { const on = d.permAll === '1'; t.closest('form')?.querySelectorAll('input[name=perm]:not([disabled])').forEach(i => { i.checked = on; }); return; }
  });

  // Rollen ziehen (am ⠿)
  (() => {
    let from = null; const box = $('#admin-body');
    const clear = () => box.querySelectorAll('[data-rl].dragging,[data-rl].dropb,[data-rl].dropa').forEach(x => x.classList.remove('dragging', 'dropb', 'dropa'));
    box.addEventListener('dragstart', e => { const it = e.target.closest?.('.grip')?.closest('[data-rl]'); if (!it) { from = null; return; } from = it.dataset.rl; it.classList.add('dragging'); e.dataTransfer.effectAllowed = 'move'; try { e.dataTransfer.setData('text/plain', from); e.dataTransfer.setDragImage(it, 20, 20); } catch {} });
    box.addEventListener('dragover', e => { if (!from) return; const it = e.target.closest('[data-rl]'); if (!it) return; e.preventDefault(); box.querySelectorAll('[data-rl].dropb,[data-rl].dropa').forEach(x => x.classList.remove('dropb', 'dropa')); if (it.dataset.rl === from) return; const rc = it.getBoundingClientRect(); it.classList.add(e.clientY < rc.top + rc.height / 2 ? 'dropb' : 'dropa'); });
    box.addEventListener('drop', e => {
      if (!from) return; e.preventDefault();
      const it = e.target.closest('[data-rl]'), list = sortedRoleList(), ids = list.map(r => r.id), i = ids.indexOf(from);
      if (it && i >= 0 && it.dataset.rl !== from) {
        const rc = it.getBoundingClientRect(), before = e.clientY < rc.top + rc.height / 2;
        ids.splice(i, 1); let j = ids.indexOf(it.dataset.rl); if (!before) j++;
        ids.splice(j, 0, from); applyRoleOrder(ids, list[i].name);
      }
      from = null; clear();
    });
    box.addEventListener('dragend', () => { from = null; clear(); });
  })();

  // Ränge ziehen (am ⠿)
  (() => {
    let from = null; const box = $('#admin-body');
    const clear = () => box.querySelectorAll('.dragging,.dropb,.dropa').forEach(x => x.classList.remove('dragging', 'dropb', 'dropa'));
    box.addEventListener('dragstart', e => { const it = e.target.closest?.('.grip')?.closest('[data-rk]'); if (!it || it.classList.contains('locked')) { from = null; return; } from = it.dataset.rk; it.classList.add('dragging'); e.dataTransfer.effectAllowed = 'move'; try { e.dataTransfer.setData('text/plain', from); e.dataTransfer.setDragImage(it, 20, 20); } catch {} });
    box.addEventListener('dragover', e => { if (!from) return; const it = e.target.closest('[data-rk]'); if (!it) return; e.preventDefault(); box.querySelectorAll('.dropb,.dropa').forEach(x => x.classList.remove('dropb', 'dropa')); if (it.dataset.rk === from) return; const rc = it.getBoundingClientRect(); it.classList.add(e.clientY < rc.top + rc.height / 2 ? 'dropb' : 'dropa'); });
    box.addEventListener('drop', e => {
      if (!from) return; e.preventDefault();
      const it = e.target.closest('[data-rk]'), list = sortedRanks(), ids = list.map(r => r.id), i = ids.indexOf(from);
      const mine = rankOf(S.me), locked = S.me.is_owner ? 0 : list.filter(r => r.number >= mine).length;
      if (it && i >= 0 && it.dataset.rk !== from) {
        const rc = it.getBoundingClientRect(), before = e.clientY < rc.top + rc.height / 2;
        ids.splice(i, 1); let j = ids.indexOf(it.dataset.rk); if (!before) j++;
        if (j < locked) toast('Ränge auf oder über deiner Stufe kannst du nicht verschieben.');
        else { ids.splice(j, 0, from); applyRankOrder(ids, list[i].name); }
      }
      from = null; clear();
    });
    box.addEventListener('dragend', () => { from = null; clear(); });
  })();

  document.addEventListener('change', async e => {
    const t = e.target;
    if (t.matches?.('[data-weekly-post]')) { const on = t.checked; if (await guarded(() => api.saveWeeklyPost(on), on ? 'Wird ab jetzt auch ins Schwarze Brett gestellt' : 'Nur noch an die Leitung')) S.settings.weekly_post = on; else t.checked = !on; return; }
    if (t.dataset?.itIp || t.dataset?.itDone) { const isDone = !!t.dataset.itDone, tid = t.dataset.itIp || t.dataset.itDone; t.disabled = true; const ok = await guarded(() => api.itStatus(tid, isDone ? null : t.checked, isDone ? t.checked : null, null), isDone ? (t.checked ? 'Als erledigt markiert ✓' : 'Wieder geöffnet') : (t.checked ? 'In Bearbeitung' : 'Nicht mehr in Bearbeitung')); if (!ok) t.checked = !t.checked; return renderAdmin(); }
    if (t.matches?.('[data-step]')) { const [eid, i] = t.dataset.step.split(':'); S.diagDone = S.diagDone || {}; const arr = new Set(S.diagDone[eid] || []); t.checked ? arr.add(Number(i)) : arr.delete(Number(i)); S.diagDone[eid] = [...arr]; t.closest('.diag-step')?.classList.toggle('done', t.checked); return; }
    if (t.id === 'cal-series') { try { localStorage.setItem('arr_cal_series', t.checked ? '1' : '0'); } catch {} return renderCalendar(); }
    if (t.dataset.a) {
      const uid = t.dataset.a, p = profileById(uid), was = p?.status;
      const ok = t.value
        ? await guarded(() => api.setMember(uid, 'active', t.value), was === 'pending' ? `${nameOf(uid)} ist freigeschaltet ✓` : `Rang von ${nameOf(uid)} geändert ✓`)
        : await guarded(() => api.setMember(uid, 'pending', null), `Freischaltung von ${nameOf(uid)} entzogen.`);
      if (ok) await reload(); else renderAdmin();
      return;
    }
    if (t.id === 'mem-filter') { S.memF = t.value; return renderAdmin(); }
    if (t.dataset.cityMin) { const n = Math.max(0, Math.min(20, Math.floor(Number(t.value) || 0))); const c = S.cities.find(x => x.id === t.dataset.cityMin); if (c && (c.min_staff || 0) !== n) { guarded(() => api.setCityMin(c.id, n), `Mindestbesetzung ${c.name}: ${n || 'keine'} ✓`).then(ok => ok ? reload() : renderAdmin()); } return; }
    if (t.id === 'stat-range') { S.statRange = t.value; return renderDutyStats(); }
    if (t.id === 'stat-from' || t.id === 'stat-to') { S[t.id === 'stat-from' ? 'statFrom' : 'statTo'] = t.value; return renderDutyStats(); }
    if (t.id === 'stat-idle') { S.statIdle = t.value; return renderDutyStats(true); }
    if (t.id === 'abs-past') { S.absPast = t.checked; return renderPage(S.page); }
    if (t.id === 'qual-filter') { S.qualF = t.value; return renderPage(S.page); }
    if (t.id === 'rec-group') { S.recG = t.value; return renderPage(S.page); }
    if (t.id === 'rec-prio') { S.recPrio = t.checked; return renderPage(S.page); }
    if (t.id === 'rec-low') { S.recLow = t.checked; return renderPage(S.page); }
    if (t.id === 'cash-filter') { S.cashF = t.value; return renderPage(S.page); }
    if (t.id === 'sale-filter') { S.saleF = t.value; return renderPage(S.page); }
    if (t.dataset?.sortDir) { try { localStorage.setItem('arr_sort_' + t.dataset.sortDir, t.value); } catch { } return renderPage(S.page); }
    if (t.id === 'app-filter') { S.appF = t.value; return renderPage(S.page); }
    if (t.id === 'eq-status') { S.eqStatus = { ...(S.eqStatus || {}), [S.sub.equip]: t.value }; return renderPage(S.page); }
    if (t.id === 'w-old') { S.wOld = t.checked; return renderAdmin(); }
    if (t.id === 'med-cat' || t.id === 'med-nat') { S[t.id === 'med-cat' ? 'medCat' : 'medNat'] = t.value; return renderMedRows(); }
    if (t.id === 'duty-user' || t.id === 'duty-city' || t.id === 'duty-range') { S[t.id] = t.value; return renderDutyLog(); }
    if (t.id === 'duty-auto' || t.id === 'duty-min') {
      const on = $('#duty-auto').checked, min = Number($('#duty-min').value) || 10;
      if (await guarded(() => api.saveDutySettings(on, min), on ? `Automatische Abmeldung nach ${min} Minuten ✓` : 'Automatische Abmeldung ausgeschaltet.')) await reload(); else renderAdmin();
      return;
    }
  });
  document.addEventListener('input', e => {
    const t = e.target;
    if (t.matches?.('[data-inv-id]')) { const b = Number(String(t.dataset.invBefore).replace(',', '.')) || 0, v = t.value.trim().replace(',', '.'), el = $('#invd_' + t.dataset.invId); if (el) { if (v === '') { el.textContent = ''; el.className = 'inv-diff'; } else if (isNaN(Number(v))) { el.textContent = 'keine Zahl'; el.className = 'inv-diff neg'; } else { const df = Number(v) - b; el.textContent = df > 0 ? '+' + df : df === 0 ? '±0' : String(df); el.className = 'inv-diff ' + (df < 0 ? 'neg' : df > 0 ? 'pos' : 'muted'); } } const all = [...document.querySelectorAll('[data-inv-id]')], n = all.filter(x => x.value.trim()).length, dv = all.filter(x => x.value.trim() && Number(x.value.replace(',', '.')) !== (Number(String(x.dataset.invBefore).replace(',', '.')) || 0)).length; const sm = $('#inv-sum'); if (sm) sm.textContent = n ? `${n} Artikel gezählt · ${dv} Abweichungen` : 'Noch nichts gezählt.'; return; }
    if (t.matches?.('[data-inv-search]')) { const q = normTxt(t.value); document.querySelectorAll('.inv-row[data-inv-name]').forEach(r => r.classList.toggle('hidden', !!q && !r.dataset.invName.includes(q))); return; }
    if (t.matches?.('[data-it-q]')) { S.itQ = t.value; clearTimeout(S.itQT); S.itQT = setTimeout(() => { const pos = t.selectionStart; renderAdmin(); setTimeout(() => { const i = $('[data-it-q]'); if (i) { i.focus(); try { i.setSelectionRange(pos, pos); } catch { } } }, 30); }, 350); return; }
    if (t.matches?.('[data-diag]')) { S.diagQ = t.value; S.diagRun = null; renderDiag(); return; }
    if (t.matches?.('[data-bl-search]')) { S.blQ = t.value; const pos = t.selectionStart; renderBlacklist(); const n = $('[data-bl-search]'); if (n) { n.focus(); try { n.setSelectionRange(pos, pos); } catch {} } return; }
    if (t.matches?.('[data-perm-search]')) { const q = t.value.trim().toLowerCase(), root = t.closest('form') || document; root.querySelectorAll('.pgroups .perms').forEach(g => { const gm = g.querySelector('h4 span')?.textContent.toLowerCase().includes(q); let any = false; g.querySelectorAll('label').forEach(l => { const hit = !q || gm || l.textContent.toLowerCase().includes(q); l.classList.toggle('p-hide', !hit); any = any || hit; }); g.classList.toggle('p-hide', !any); }); return; }
    if (t.id === 'mem-search') { S.memQ = t.value; renderAdmin(); }
    if (t.id === 'w-search') { S.wQ = t.value; renderAdmin(); }
    if (t.id === 'log-search') { S.logQ = t.value; renderLog(); }
    if (t.id === 'med-search') { S.medQ = t.value; renderMedRows(); }
    if (t.id === 'gsearch') renderSearch();
    if (t.id === 'ov-note-text') noteChanged(t);
    if (t.dataset.recipeN) { S.recipeN = S.recipeN || {}; S.recipeN[t.dataset.recipeN] = Math.max(0, Math.min(9999, Math.floor(Number(t.value) || 0))); const id = t.dataset.recipeN, pos = t.selectionStart; renderPage(S.page); const i = $(`[data-recipe-n="${id}"]`); i?.focus(); try { i?.setSelectionRange(pos, pos); } catch {} return; }
    if (t.dataset.priceQty) {
      const r = S.records.find(x => x.id === t.dataset.priceQty); if (!r) return;
      const n = Math.max(0, Math.floor(Number(t.value) || 0)); S.priceQty[r.id] = n || '';
      const c = $(`[data-price-sum="${r.id}"]`); if (c) c.innerHTML = n ? money(n * (Number(r.data.price) || 0)) : '<span class="muted">–</span>';
      const sec = r.data.section || 'Verkauf', tot = $(`[data-price-total="${sec}"]`); if (tot) tot.textContent = money(priceTotal(sec));
    }
    if (t.id === 'abs-search') { const pos = t.selectionStart; S.absQ = t.value; renderAbsences(); const i = $('#abs-search'); i?.focus(); try { i?.setSelectionRange(pos, pos); } catch {} }
    if (t.id === 'qual-search') { const pos = t.selectionStart; S.qualQ = t.value; renderQuals(); const i = $('#qual-search'); i?.focus(); try { i?.setSelectionRange(pos, pos); } catch {} }
    if (t.dataset.recSearch) { const k = t.dataset.recSearch, pos = t.selectionStart; S.recQ[k] = t.value; renderPage(S.page); const i = $(`[data-rec-search="${k}"]`); i?.focus(); try { i?.setSelectionRange(pos, pos); } catch {} }
    if (t.id === 'book-search') { S.bookQ = t.value; const pos = t.selectionStart; renderBook(); const i = $('#book-search'); i?.focus(); i?.setSelectionRange(pos, pos); }
    if (t.id === 'ue-user') t.dataset.touched = '1';
    if (t.id === 'ue-name' && $('#ue-user') && !$('#ue-user').dataset.touched && !$('#ue-user').dataset.fixed) $('#ue-user').value = t.value.toLowerCase().replace(/^dr\.\s*/, '').replace(/ä/g, 'ae').replace(/ö/g, 'oe').replace(/ü/g, 'ue').replace(/ß/g, 'ss').trim().replace(/\s+/g, '.').replace(/[^a-z0-9._-]/g, '').slice(0, 30);
  });
  document.addEventListener('submit', async e => {
    if (e.target.id === 'warncfg-form') {
      e.preventDefault(); const fd = new FormData(e.target);
      const v = [Math.max(0, Math.min(20, Number(fd.get('limit')) || 0)), Number(fd.get('hours')) || 24, Math.max(0, Math.min(3650, Number(fd.get('days')) || 0))];
      if (await guarded(() => api.saveSettings(...v), 'Gespeichert ✓')) await reload();
      return;
    }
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
  $('#sidebar').addEventListener('click', e => {
    const st = e.target.closest('.nav-star'); if (st) { e.preventDefault(); e.stopPropagation(); toggleFav(st.dataset.fav); return; }
    const gh = e.target.closest('.nav-gh'); if (gh) { e.preventDefault(); e.stopPropagation(); toggleNavGroup(gh.dataset.navGroup); }
  }, true);
  document.addEventListener('keydown', e => { if (e.key === 'Escape') toggleNewMenu(false); if ((e.key === 'Enter' || e.key === ' ') && e.target.classList?.contains('tip')) { e.preventDefault(); showTip(e.target); } });
  document.addEventListener('click', e => { const tp = e.target.closest('.tip'); if (tp && !tp.closest('#modal')) { e.preventDefault(); e.stopPropagation(); showTip(tp); } }, true);
  $('#member-search').addEventListener('input', renderMembers);
  $('#member-filter').addEventListener('change', renderMembers);
  ['#member-role-filter', '#member-rank-filter', '#member-qual-filter', '#member-sort'].forEach(sel => $(sel).addEventListener('change', renderMembers));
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
    const patch = { display_name: $('#profile-name').value.trim(), discord_name: $('#profile-discord').value.trim() || null, bio: $('#profile-bio').value.trim() || null };
    if (!patch.display_name) { toast('Bitte einen Charakternamen angeben.'); return; }
    const tg = $('#profile-tg').value.replace(/\s/g, '');
    if (tg && !/^\d{1,8}$/.test(tg)) { toast('Die TG-Nummer darf nur aus 1 bis 8 Ziffern bestehen.'); return; }
    if (!await guarded(() => api.updateMe(patch))) return;
    if ((S.me.tg || '') !== tg && !await guarded(() => api.setTg(S.me.id, tg))) return;
    toast('Profil gespeichert.'); Object.assign(S.me, patch, { tg: tg || null }); renderIdentity(); await reload();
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

  // ───────────── Anmeldung (nur Benutzername/E-Mail + Passwort; Zugänge per Einladungslink) ─────────────
  const authError = msg => { const el = $('#auth-error'); el.textContent = msg || ''; el.classList.toggle('hidden', !msg); };
  async function callAccess(body) {
    const { data, error } = await db.functions.invoke('arr-access', { body });
    if (error) {
      let msg = error.message;
      try { const j = await error.context?.json?.(); if (j?.error) msg = j.error; } catch {}
      throw new Error(msg);
    }
    if (data?.error) throw new Error(data.error);
    return data;
  }
  $('#auth-forgot').addEventListener('click', () => $('#auth-forgot-note').classList.toggle('hidden'));
  $('#auth-form').addEventListener('submit', async e => {
    e.preventDefault();
    if (!db) { toast('Die Datenbank ist noch nicht verbunden. Nutze ?preview=1 für die Vorschau.'); return; }
    const login = $('#auth-login').value.trim(), password = $('#auth-password').value;
    if (!login || !password) return;
    const btn = $('#auth-submit'), label = btn.textContent; btn.disabled = true; btn.textContent = 'Einen Moment …'; authError('');
    try {
      const s = await callAccess({ action: 'login', login, password });
      await run(db.auth.setSession({ access_token: s.access_token, refresh_token: s.refresh_token }));
    } catch (err) { authError(errMsg(err)); }
    finally { btn.disabled = false; btn.textContent = label; }
  });

  // Einladungs- / Passwort-Link (#link=…)
  const linkToken = (location.hash.match(/^#link=([A-Za-z0-9_-]{20,100})/) || [])[1] || null;
  function showLinkView() {
    showOnly('#auth-view');
    $('#auth-form').classList.add('hidden'); $('#link-form').classList.remove('hidden');
  }
  function linkFail(msg) {
    $('#link-title').textContent = 'Link nicht gültig';
    $('#link-subtitle').textContent = msg;
    $('#link-fields').classList.add('hidden'); $('#link-back').classList.remove('hidden');
  }
  async function startLinkFlow() {
    showLinkView();
    try { await db.auth.signOut({ scope: 'local' }); } catch {}
    try {
      const info = await callAccess({ action: 'check', token: linkToken });
      const invite = info.kind === 'invite';
      $('#link-title').textContent = invite ? `Willkommen, ${info.display_name}!` : 'Neues Passwort festlegen';
      $('#link-subtitle').textContent = invite
        ? 'Lege jetzt dein Passwort fest. Damit wird dein Zugang zum Ärzteportal freigeschaltet.'
        : `Hallo ${info.display_name}, lege hier dein neues Passwort fest.`;
      $('#link-username').textContent = info.username || '–';
      $('#link-submit').textContent = invite ? 'Passwort festlegen' : 'Neues Passwort speichern';
      $('#link-fields').classList.remove('hidden');
      setTimeout(() => $('#link-pw').focus(), 50);
    } catch (e) { linkFail(errMsg(e)); }
  }
  $('#link-back').addEventListener('click', () => { history.replaceState(null, '', location.pathname); location.reload(); });
  $('#link-form').addEventListener('submit', async e => {
    e.preventDefault();
    const pw = $('#link-pw').value, pw2 = $('#link-pw2').value;
    if (pw.length < 8) { toast('Das Passwort muss mindestens 8 Zeichen haben.'); return; }
    if (pw !== pw2) { toast('Die Passwörter stimmen nicht überein.'); return; }
    const btn = $('#link-submit'), label = btn.textContent; btn.disabled = true; btn.textContent = 'Einen Moment …';
    try {
      const r = await callAccess({ action: 'set_password', token: linkToken, password: pw });
      history.replaceState(null, '', location.pathname);
      await run(db.auth.signInWithPassword({ email: r.email, password: pw }));
      toast('Passwort gespeichert ✓ Willkommen im Ärzteportal!', 5000);
      location.reload();
    } catch (err) { toast(errMsg(err), 6000); btn.disabled = false; btn.textContent = label; }
  });
  async function logout() {
    try { const sub = await currentSub(); if (sub) { await api.pushUnsubscribe(sub.endpoint).catch(() => {}); await sub.unsubscribe().catch(() => {}); } } catch {}
    clearInterval(heartbeatTimer); clearInterval(pendingTimer);
    try { if (presenceChannel) await presenceChannel.untrack(); } catch {}
    dropSnap(S.user?.id);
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
    $('#pending-discord').value = me.discord_name || '';
    $$('#pending-view .field, #pending-save').forEach(el => el.classList.toggle('hidden', blocked));
    clearInterval(pendingTimer);
    pendingTimer = setInterval(async () => {
      try { const p = await api.join(); if (p.status === 'active') { clearInterval(pendingTimer); S.me = p; await enterApp(); } } catch {}
    }, 15000);
  }
  $('#pending-save').addEventListener('click', async () => {
    const patch = { display_name: $('#pending-name').value.trim() || S.me.display_name, discord_name: $('#pending-discord').value.trim() || null };
    if (await guarded(() => api.updateMe(patch), 'Gespeichert. Die Leitung sieht jetzt deine Angaben.')) Object.assign(S.me, patch);
  });

  // ───────────── Start ─────────────
  async function boot(authUser) {
    S.user = authUser;
    const snap = !preview && authUser?.id ? readSnap(authUser.id) : null;
    if (snap) { try { paintSnap(snap); } catch (e) { console.warn(e); S.fromSnap = false; } }
    try {
      S.me = await api.join(authUser?.user_metadata?.display_name || null);
    } catch (e) {
      console.error(e);
      const msg = errMsg(e);
      if (/Kein Zugang/.test(msg) && db) { try { await db.auth.signOut({ scope: 'local' }); } catch {} dropSnap(authUser?.id); }
      if (S.fromSnap && !/Kein Zugang/.test(msg)) { toast('Keine Verbindung – du siehst den zuletzt gespeicherten Stand.', 6000); return; }
      showOnly('#auth-view'); authError(/Kein Zugang/.test(msg) ? msg : 'Profil konnte nicht geladen werden: ' + msg); return;
    }
    if (S.me.status !== 'active') { dropSnap(authUser?.id); return showPending(); }
    try { await enterApp(); } catch (e) { console.error(e); if (S.fromSnap) toast('Daten konnten nicht aktualisiert werden – du siehst den zuletzt gespeicherten Stand.', 6000); else throw e; }
  }
  function paintSnap(snap) {
    const d = { ...snap }; delete d._at; delete d._v;
    Object.assign(S, d); S.myReads = new Set(d.myReads || []);
    const me = profileById(S.user.id); if (!me || me.status !== 'active') return;
    S.me = me; S.fromSnap = true;
    try { S.lastVisit = Number(localStorage.getItem('arr-last-visit-' + S.user.id) || 0) || Date.now() - 3 * 864e5; } catch { S.lastVisit = Date.now() - 3 * 864e5; }
    showOnly('#app-shell');
    $('#today-label').textContent = fmt(new Date(), { weekday: 'short', day: '2-digit', month: 'short' });
    $('#connection-label').textContent = 'Aktualisiere …';
    renderIdentity(); renderBadges(); fromHash();
  }
  async function enterApp() {
    try {
      const stored = Number(localStorage.getItem('arr-last-visit-' + S.user.id) || 0);
      S.lastVisit = stored || Date.now() - 3 * 86400e3;
      setTimeout(() => { try { localStorage.setItem('arr-last-visit-' + S.user.id, String(Date.now())); } catch {} }, 4000);
    } catch { S.lastVisit = Date.now() - 3 * 86400e3; }
    await api.dutyPing().catch(() => {});
    const fresh = await api.loadAll(); saveSnap(fresh);
    Object.assign(S, fresh); S.fromSnap = false;
    if (!(S.myReads instanceof Set)) S.myReads = new Set(S.myReads || []);
    S.me = profileById(S.user.id) || S.me;
    S.entered = true;
    showOnly('#app-shell');
    $('#today-label').textContent = fmt(new Date(), { weekday: 'short', day: '2-digit', month: 'short' });
    renderIdentity(); renderBadges(); testBanner();
    if (preview) { $('#connection-label').textContent = 'Vorschau-Modus'; S.online = new Set(['u1', 'u2', 'u3', 'u4']); }
    else startRealtime();
    renderPresence();
    fromHash();
    addPageHelp();
    maybeTour();
    maybeNews();
    currentSub().then(sub => { if (sub && !preview) api.pushSubscribe(sub, deviceLabel()).catch(() => {}); });
  }

  document.addEventListener('toggle', e => { if (e.target?.id === 'shop-panel') S.shopOpen = e.target.open; }, true);

  if (preview) {
    boot({ id: ME, email: 'vorschau@aerr.local', user_metadata: {} });
  } else if (db && linkToken) {
    startLinkFlow();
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
