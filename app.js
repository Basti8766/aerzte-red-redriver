(() => {
  const $ = (s, root = document) => root.querySelector(s);
  const $$ = (s, root = document) => [...root.querySelectorAll(s)];
  const preview = new URLSearchParams(location.search).has('preview');
  const cfg = window.APP_CONFIG || {};
  const configured = !!(cfg.supabaseUrl && cfg.supabasePublishableKey && !cfg.supabasePublishableKey.includes('PASTE_'));
  const db = configured && window.supabase ? window.supabase.createClient(cfg.supabaseUrl, cfg.supabasePublishableKey, { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true } }) : null;
  const sampleMembers = [
    ['Mary-Beth', 'Leitende Ärztin', 'MB', true, 'Koordiniert die medizinische Versorgung in Valentine.'],
    ['Elias Crowe', 'Feldarzt', 'EC', true, 'Unterwegs zwischen Valentine und Strawberry.'],
    ['Jonah Reed', 'Sanitäter', 'JR', true, 'Bereitschaft und Erstversorgung.'],
    ['Clara Whitmore', 'Ärztin', 'CW', true, 'Sprechstunde in Saint Denis.'],
    ['Arthur Bell', 'Sanitäter', 'AB', false, 'Neu im Team der Red Redriver.'],
    ['Samuel Pike', 'Mitglied', 'SP', false, ''],
    ['Rose Carter', 'Mitglied', 'RC', false, ''],
    ['Nora Wells', 'Mitglied', 'NW', false, '']
  ];
  let user = null, profile = null, presenceChannel = null, authMode = 'login', toastTimer = 0;
  let calendarDate = new Date(2026, 11, 1);
  const samplePosts = [
    {title:'Willkommen im neuen Ärzteportal',body:'Hier findet ihr künftig Diensttermine, Neuigkeiten und wichtige Absprachen. Schaut euch gern um und ergänzt euer Profil.',category:'announcements',author:'Mary-Beth',created_at:'2026-12-19T10:00:00Z',replies:4,pinned:true},
    {title:'Winterlicher Bereitschaftsdienst',body:'Tragt bitte eure Verfügbarkeit für die kommenden Tage im Kalender ein, damit wir die Versorgung verlässlich planen können.',category:'announcements',author:'Mary-Beth',created_at:'2026-12-18T16:30:00Z',replies:2,pinned:false},
    {title:'Neue Vorräte in Valentine',body:'Medizinische Ausrüstung wurde am Bahnhof eingelagert. Bitte gebt kurz Bescheid, wenn etwas entnommen wird.',category:'general',author:'Elias Crowe',created_at:'2026-12-17T12:15:00Z',replies:3,pinned:false},
    {title:'Wer kann am Sonntag die Schicht übernehmen?',body:'Ich suche noch Unterstützung für den Bereitschaftsdienst ab 14 Uhr in Saint Denis.',category:'questions',author:'Jonah Reed',created_at:'2026-12-16T18:00:00Z',replies:1,pinned:false},
    {title:'Neue Sprechstundenzeiten',body:'Die Praxis in Valentine ist ab dieser Woche zusätzlich am Dienstagabend geöffnet.',category:'general',author:'Clara Whitmore',created_at:'2026-12-15T10:30:00Z',replies:6,pinned:false}
  ];
  const sampleEvents = [
    {title:'Dienstbesprechung',description:'Kurze Lagebesprechung und Wochenplanung.',location:'Valentine · Praxis',starts_at:'2026-12-19T18:00:00'},
    {title:'Bereitschaftsdienst',description:'Ärztliche Bereitschaft in Saint Denis.',location:'Saint Denis',starts_at:'2026-12-21T14:00:00'},
    {title:'Versorgungsritt',description:'Medizinische Vorräte zu den Außenposten bringen.',location:'Valentine',starts_at:'2026-12-23T12:00:00'}
  ];
  const sampleNotifications = [
    {title:'Neuer Beitrag im Schwarzen Brett',body:'Mary-Beth hat „Winterlicher Bereitschaftsdienst“ veröffentlicht.',created_at:'2026-12-19T12:00:00Z',read:false},
    {title:'Terminerinnerung',body:'Die Dienstbesprechung beginnt heute um 18:00 Uhr.',created_at:'2026-12-19T10:00:00Z',read:false},
    {title:'Willkommen bei den Ärzte Red Redriver',body:'Richte dein Profil ein und trage deinen Charakter ein.',created_at:'2026-12-18T12:00:00Z',read:true}
  ];
  let posts = [...samplePosts], events = [...sampleEvents], notifications = [...sampleNotifications];

  function toast(message) { const el = $('#toast'); el.textContent = message; el.classList.add('show'); clearTimeout(toastTimer); toastTimer = setTimeout(() => el.classList.remove('show'), 2800); }
  function initials(name='RR') { return name.split(/\s+/).filter(Boolean).slice(0,2).map(p=>p[0]).join('').toUpperCase() || 'RR'; }
  function safe(s='') { return String(s).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])); }
  function dateLabel(date, options={day:'2-digit',month:'short'}) { return new Intl.DateTimeFormat('de-DE',options).format(new Date(date)); }
  function setIdentity(name,email='') {
    const n=name || (email ? email.split('@')[0] : 'Mitglied');
    $('#side-name').textContent=n; $('#welcome-name').textContent=n.split(' ')[0];
    $('#side-avatar').textContent=initials(n); $('#top-avatar').textContent=initials(n); $('#profile-avatar').textContent=initials(n);
    $('#settings-email').textContent=email || 'Vorschau';
  }
  function setModeLabel() { const light=document.body.classList.contains('light'); $('#theme-toggle').textContent=light?'☀':'☾'; $('#theme-setting').textContent=light?'Hellmodus':'Dunkelmodus'; }
  function showAuth() { $('#auth-view').classList.remove('hidden'); $('#app-shell').classList.add('hidden'); }
  function showApp() { $('#auth-view').classList.add('hidden'); $('#app-shell').classList.remove('hidden'); }
  function setAuthMode(mode) {
    authMode=mode; const signup=mode==='signup';
    $('#auth-title').textContent=signup?'Konto erstellen':'Willkommen zurück';
    $('#auth-subtitle').textContent=signup?'Erstelle deinen Zugang zum Ärzteportal.':'Melde dich mit deinem Konto an.';
    $('#name-wrap').classList.toggle('hidden',!signup); $('#auth-name').required=signup;
    $('#auth-password').autocomplete=signup?'new-password':'current-password';
    $('#auth-submit').textContent=signup?'Registrieren':'Anmelden';
    $('#auth-switch-text').textContent=signup?'Du hast schon ein Konto?':'Noch kein Konto?';
    $('#auth-switch').textContent=signup?'Anmelden':'Registrieren';
  }
  async function loadProfile() {
    if (!db || !user) return null;
    const {data,error}=await db.from('profiles').select('id,display_name,discord_name,character_name,bio,is_approved,is_admin,created_at').eq('id',user.id).maybeSingle();
    if (error) console.warn('Profil konnte nicht geladen werden:',error.message);
    profile=data; return data;
  }
  async function enterApp(authUser) {
    user=authUser || null;
    await loadProfile();
    const name=profile?.display_name || user?.user_metadata?.display_name || user?.user_metadata?.full_name || user?.email?.split('@')[0] || 'Mitglied';
    setIdentity(name,user?.email || '');
    $('#side-role').textContent=profile?.is_admin?'Administration':'Mitglied';
    $('#admin-nav').classList.toggle('hidden',!profile?.is_admin);
    $('#connection-label').textContent=preview?'Vorschau-Modus':(db?'Supabase verbunden':'Nicht verbunden');
    if (!preview && profile && !profile.is_approved) {
      showApp(); toast('Dein Zugang wartet auf die Freigabe durch die Leitung.');
      $$('.nav-link[data-page]').forEach(x=>{ if(x.dataset.page!=='profile'&&x.dataset.page!=='settings') x.disabled=true; });
    } else {
      $$('.nav-link[data-page]').forEach(x=>x.disabled=false);
      showApp();
      if(db) { await loadRemoteData(); startPresence(); }
    }
    fillProfile(); updateToday(); renderMembers(sampleMembers); renderForum(); renderCalendar(); renderNotifications();
  }
  function fillProfile() {
    $('#profile-name').value=profile?.display_name || user?.user_metadata?.display_name || user?.email?.split('@')[0] || 'Mitglied';
    $('#profile-email').value=user?.email || 'Vorschau-Modus';
    $('#profile-discord').value=profile?.discord_name || '';
    $('#profile-character').value=profile?.character_name || '';
    $('#profile-bio').value=profile?.bio || '';
    $('#member-since').textContent=profile?.created_at?dateLabel(profile.created_at,{day:'2-digit',month:'long',year:'numeric'}):'Heute';
    $('#profile-role').textContent=profile?.is_admin?'Portal-Administration':'Mitglied der Ärzte Red Redriver';
  }
  function updateToday() { $('#today-label').textContent=new Intl.DateTimeFormat('de-DE',{weekday:'short',day:'2-digit',month:'short'}).format(new Date()); }
  function go(page) {
    const target=$(`#page-${page}`); if(!target) return;
    $$('.page-view').forEach(p=>p.classList.remove('active')); target.classList.add('active');
    $$('.nav-link[data-page]').forEach(n=>n.classList.toggle('active',n.dataset.page===page));
    $('#crumb-current').textContent=({overview:'Übersicht',members:'Mitglieder',forum:'Schwarzes Brett',calendar:'Kalender',notifications:'Benachrichtigungen',profile:'Mein Profil',settings:'Einstellungen',admin:'Administration'})[page]||page;
    $('#sidebar').classList.remove('open'); if(page==='calendar')renderCalendar(); if(page==='notifications')renderNotifications();
    window.scrollTo({top:0,behavior:'smooth'});
  }
  async function loadRemoteData() {
    if (!db || !user) return;
    const [p,e,n]=await Promise.all([
      db.from('forum_posts').select('id,title,body,category,created_at,author_id,pinned').order('created_at',{ascending:false}).limit(40),
      db.from('calendar_events').select('id,title,description,location,starts_at,created_by').order('starts_at',{ascending:true}).limit(80),
      db.from('notifications').select('id,title,body,created_at,read').eq('user_id',user.id).order('created_at',{ascending:false}).limit(30)
    ]);
    if(p.data){posts=p.data.map(x=>({...x,author: x.author_id===user.id?(profile?.display_name||'Du'):'ÄRR Mitglied',replies:0}));renderForum();}
    if(e.data){events=e.data;renderCalendar();}
    if(n.data){notifications=n.data;renderNotifications();}
    const {data:members}=await db.from('profiles').select('id,display_name,discord_name,character_name,bio,is_admin,created_at').eq('is_approved',true).order('display_name');
    if(members){const onlineIds=new Set();renderMembers(members.map(m=>[m.display_name||'Mitglied',m.is_admin?'Administration':'Mitglied',initials(m.display_name),onlineIds.has(m.id),m.bio||'']));}
  }
  function startPresence() {
    if(!db||!user) return;
    presenceChannel=db.channel('arr-online',{config:{presence:{key:user.id}}});
    presenceChannel.on('presence',{event:'sync'},()=>{
      const count=Object.keys(presenceChannel.presenceState()).length;
      $('#online-count').textContent=`${count} ${count===1?'Mitglied':'Mitglieder'} online`; $('#stat-online').textContent=String(count);
    }).subscribe(async status=>{ if(status==='SUBSCRIBED') await presenceChannel.track({name:profile?.display_name||user.email,online_at:new Date().toISOString()}); });
    const heartbeat=()=>db.from('member_presence').upsert({user_id:user.id,last_seen_at:new Date().toISOString()},{onConflict:'user_id'});
    heartbeat(); setInterval(heartbeat,60000);
  }
  function renderMembers(list) {
    const query=($('#member-search')?.value||'').toLowerCase(); const onlyOnline=$('#member-filter')?.value==='online';
    const filtered=list.filter(m=>(!query||`${m[0]} ${m[1]} ${m[4]}`.toLowerCase().includes(query))&&(!onlyOnline||m[3]));
    $('#members-grid').innerHTML=filtered.map(m=>`<article class="panel member-card"><div class="member-avatar">${safe(m[2])}</div><div class="member-copy"><h3>${safe(m[0])}</h3><p>${safe(m[1])}</p>${m[4]?`<p class="muted">${safe(m[4])}</p>`:''}</div><span class="member-state"><i class="status-dot" style="background:${m[3]?'#6eca95':'#60726c'};box-shadow:none"></i>${m[3]?'Online':'Offline'}</span></article>`).join('') || '<div class="panel" style="padding:20px;color:var(--muted)">Keine Mitglieder gefunden.</div>';
  }
  function renderForum(category='all') {
    const list=category==='all'?posts:posts.filter(p=>p.category===category);
    $('#forum-list').innerHTML=list.map(p=>`<article class="panel forum-item"><div class="forum-symbol">${p.pinned?'⚑':'▤'}</div><div class="forum-content"><span class="tag ${p.category==='announcements'?'tag-gold':p.category==='questions'?'tag-blue':'tag-green'}">${p.category==='announcements'?'BEKANNTMACHUNG':p.category==='questions'?'FRAGE':'ALLGEMEINES'}</span><h3>${safe(p.title)}</h3><p>${safe(p.body)}</p><div class="forum-meta"><b>${safe(p.author||'ÄRR Mitglied')}</b> · ${dateLabel(p.created_at,{day:'2-digit',month:'short'})}</div></div><div class="forum-stats">◌ ${p.replies||0}</div></article>`).join('')||'<div class="panel" style="padding:20px;color:var(--muted)">In diesem Bereich gibt es noch keine Beiträge.</div>';
  }
  function renderCalendar() {
    const year=calendarDate.getFullYear(),month=calendarDate.getMonth();
    $('#month-title').textContent=new Intl.DateTimeFormat('de-DE',{month:'long',year:'numeric'}).format(calendarDate);
    $('#agenda-title').textContent=`Im ${new Intl.DateTimeFormat('de-DE',{month:'long'}).format(calendarDate)}`;
    const headers=['MO','DI','MI','DO','FR','SA','SO']; const first=new Date(year,month,1); let start=(first.getDay()+6)%7; const days=new Date(year,month+1,0).getDate(); const prevDays=new Date(year,month,0).getDate();
    let html=headers.map(h=>`<div class="cal-weekday">${h}</div>`).join('');
    for(let i=0;i<42;i++){let day=i-start+1, outside=false,dt;if(day<1){day=prevDays+day;outside=true;dt=new Date(year,month-1,day)}else if(day>days){day-=days;outside=true;dt=new Date(year,month+1,day)}else dt=new Date(year,month,day);const today=new Date();const istoday=dt.toDateString()===today.toDateString();const same=events.filter(e=>new Date(e.starts_at).toDateString()===dt.toDateString());html+=`<div class="cal-day ${outside?'outside':''} ${istoday?'today':''}"><span>${day}</span>${same.slice(0,2).map((e,j)=>`<span class="cal-event ${j?'gold-event':''}">${safe(e.title)}</span>`).join('')}</div>`;}
    $('#calendar-grid').innerHTML=html;
    const thisMonth=events.filter(e=>{const d=new Date(e.starts_at);return d.getMonth()===month&&d.getFullYear()===year}).sort((a,b)=>new Date(a.starts_at)-new Date(b.starts_at));
    $('#agenda-list').innerHTML=thisMonth.map(e=>`<div class="agenda-entry"><span class="agenda-time">${new Intl.DateTimeFormat('de-DE',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'}).format(new Date(e.starts_at))}</span><div><b>${safe(e.title)}</b><small>${safe(e.location||e.description||'ÄRR Termin')}</small></div></div>`).join('')||'<p class="muted" style="font-size:10px">Keine Termine eingetragen.</p>';
  }
  function renderNotifications() {
    $('#notification-list').innerHTML=notifications.map((n,i)=>`<article class="notification-item ${!n.read?'unread':''}"><div class="notification-icon">${i===1?'▦':'▤'}</div><div><h3>${safe(n.title)}</h3><p>${safe(n.body)}</p><small>${dateLabel(n.created_at,{day:'2-digit',month:'long',hour:'2-digit',minute:'2-digit'})}</small></div></article>`).join('')||'<p class="muted" style="padding:20px">Keine Benachrichtigungen.</p>';
    const unread=notifications.filter(n=>!n.read).length; $$('.unread-count').forEach(x=>{x.textContent=String(unread);x.classList.toggle('hidden',!unread)}); $('.notification-pip').classList.toggle('hidden',!unread);
  }
  function modalField(label,name,placeholder,type='text',required=true) { return `<label class="field">${label}<input name="${name}" type="${type}" placeholder="${placeholder}" ${required?'required':''}></label>`; }
  function openModal(kind) {
    const fields=$('#modal-fields'); const title=$('#modal-title'); const eyebrow=$('#modal-eyebrow'); const submit=$('#modal-submit');
    if(kind==='post') { eyebrow.textContent='SCHWARZES BRETT';title.textContent='Beitrag erstellen';submit.textContent='Veröffentlichen';fields.innerHTML=modalField('Titel','title','Worum geht es?')+`<label class="field">Bereich<select name="category" class="select-box"><option value="general">Allgemeines</option><option value="announcements">Bekanntmachungen</option><option value="questions">Fragen & Hilfe</option></select></label><label class="field">Nachricht<textarea name="body" rows="5" placeholder="Schreibe deine Nachricht …" required></textarea></label>`; }
    else {eyebrow.textContent='ÄRR KALENDER';title.textContent='Termin erstellen';submit.textContent='Termin speichern';fields.innerHTML=modalField('Titel','title','Zum Beispiel: Dienstbesprechung')+modalField('Datum und Uhrzeit','starts_at','','datetime-local')+modalField('Ort','location','Zum Beispiel: Valentine')+`<label class="field">Beschreibung<textarea name="description" rows="3" placeholder="Weitere Informationen …"></textarea></label>`;}
    $('#modal').showModal();
  }
  async function saveModal(e) {
    e.preventDefault(); const f=new FormData($('#modal-form')); const title=String(f.get('title')||'').trim(); if(!title)return;
    const isPost=$('#modal-title').textContent==='Beitrag erstellen';
    if(isPost){const row={title,body:String(f.get('body')||''),category:String(f.get('category')||'general'),author:profile?.display_name||user?.email?.split('@')[0]||'Du',created_at:new Date().toISOString(),replies:0,pinned:false};if(db&&user){const {error}=await db.from('forum_posts').insert({title:row.title,body:row.body,category:row.category,author_id:user.id});if(error){toast(error.message);return;}await loadRemoteData();}else{posts.unshift(row);renderForum();}toast('Beitrag veröffentlicht.');}
    else {const row={title,description:String(f.get('description')||''),location:String(f.get('location')||''),starts_at:String(f.get('starts_at'))};if(!row.starts_at){toast('Bitte Datum und Uhrzeit angeben.');return;}if(db&&user){const {error}=await db.from('calendar_events').insert({...row,created_by:user.id});if(error){toast(error.message);return;}await loadRemoteData();}else{events.push(row);renderCalendar();}toast('Termin wurde gespeichert.');}
    $('#modal').close();$('#modal-form').reset();
  }

  // Theme and navigation
  if(localStorage.getItem('arr-theme')==='light')document.body.classList.add('light'); setModeLabel();
  $('#theme-toggle').addEventListener('click',()=>{document.body.classList.toggle('light');localStorage.setItem('arr-theme',document.body.classList.contains('light')?'light':'dark');setModeLabel();});
  $('#theme-setting').addEventListener('click',()=>$('#theme-toggle').click());
  $$('[data-page]').forEach(el=>el.addEventListener('click',()=>go(el.dataset.page)));
  $('#menu-toggle').addEventListener('click',()=>$('#sidebar').classList.add('open')); $('#mobile-close').addEventListener('click',()=>$('#sidebar').classList.remove('open'));
  $('#auth-switch').addEventListener('click',()=>setAuthMode(authMode==='login'?'signup':'login'));
  $('#auth-form').addEventListener('submit',async e=>{e.preventDefault();if(!db){toast('Supabase ist noch nicht verbunden. Nutze ?preview=1 für die Vorschau.');return;}const email=$('#auth-email').value.trim(),password=$('#auth-password').value;const btn=$('#auth-submit');btn.disabled=true;btn.textContent='Einen Moment …';let result;if(authMode==='signup'){result=await db.auth.signUp({email,password,options:{data:{display_name:$('#auth-name').value.trim()},emailRedirectTo:cfg.discordRedirectUrl}});if(!result.error)toast(result.data.session?'Konto erstellt.':'Bitte bestätige deine E-Mail-Adresse.');}else result=await db.auth.signInWithPassword({email,password});btn.disabled=false;btn.textContent=authMode==='signup'?'Registrieren':'Anmelden';if(result.error){toast(result.error.message);return;}if(result.data.user){user=result.data.user;if(result.data.session)await enterApp(user);}});
  $('#discord-login').addEventListener('click',async()=>{if(!db){toast('Supabase ist noch nicht verbunden.');return;}const {error}=await db.auth.signInWithOAuth({provider:'discord',options:{redirectTo:cfg.discordRedirectUrl,scopes:'identify email'}});if(error)toast(error.message);});
  async function logout(){if(db)await db.auth.signOut();if(presenceChannel)db.removeChannel(presenceChannel);user=null;profile=null;showAuth();setAuthMode('login');}
  $('#logout').addEventListener('click',logout);$('#settings-logout').addEventListener('click',logout);
  $('#profile-form').addEventListener('submit',async e=>{e.preventDefault();const patch={display_name:$('#profile-name').value.trim(),discord_name:$('#profile-discord').value.trim()||null,character_name:$('#profile-character').value.trim()||null,bio:$('#profile-bio').value.trim()||null};if(db&&user){const {error}=await db.from('profiles').update(patch).eq('id',user.id);if(error){toast(error.message);return;}profile={...profile,...patch};}setIdentity(patch.display_name,user?.email||'');toast('Profil gespeichert.');});
  $('#member-search').addEventListener('input',()=>renderMembers(sampleMembers));$('#member-filter').addEventListener('change',()=>renderMembers(sampleMembers));
  $$('.category-button').forEach(b=>b.addEventListener('click',()=>{$$('.category-button').forEach(x=>x.classList.toggle('active',x===b));renderForum(b.dataset.category);}));
  $('#new-post').addEventListener('click',()=>openModal('post'));$('#new-event').addEventListener('click',()=>openModal('event'));$('#modal-form').addEventListener('submit',saveModal);
  $('#prev-month').addEventListener('click',()=>{calendarDate.setMonth(calendarDate.getMonth()-1);renderCalendar();});$('#next-month').addEventListener('click',()=>{calendarDate.setMonth(calendarDate.getMonth()+1);renderCalendar();});$('#go-today').addEventListener('click',()=>{calendarDate=new Date();calendarDate.setDate(1);renderCalendar();});
  $('#mark-read').addEventListener('click',async()=>{if(db&&user){const {error}=await db.from('notifications').update({read:true}).eq('user_id',user.id).eq('read',false);if(error){toast(error.message);return;}}notifications=notifications.map(n=>({...n,read:true}));renderNotifications();toast('Alle Benachrichtigungen als gelesen markiert.');});
  $('#presence-setting').addEventListener('change',e=>{if(presenceChannel){presenceChannel.track({name:profile?.display_name||'Mitglied',online_at:new Date().toISOString(),hidden:!e.target.checked});}toast(e.target.checked?'Online-Status aktiviert.':'Online-Status pausiert.');});
  $('#notify-setting').addEventListener('change',e=>toast(e.target.checked?'Benachrichtigungen aktiviert.':'Benachrichtigungen pausiert.'));
  $$('.view-switch button').forEach(btn=>btn.addEventListener('click',()=>{$$('.view-switch button').forEach(x=>x.classList.toggle('active',x===btn));toast(btn.textContent==='Liste'?'Listenansicht kommt als nächster Ausbauschritt.':'Monatsansicht');}));

  updateToday();
  if(preview){$('#connection-label').textContent='Vorschau-Modus';$('#auth-view').classList.add('hidden');showApp();setIdentity('Mary-Beth','Vorschau');$('#side-role').textContent='Leitende Ärztin';renderMembers(sampleMembers);renderForum();renderCalendar();renderNotifications();}
  else if(db){db.auth.getSession().then(({data})=>{if(data.session)enterApp(data.session.user);else showAuth();});db.auth.onAuthStateChange((_event,session)=>{if(session&&!user)enterApp(session.user);else if(!session&&user){user=null;showAuth();}});}
  else showAuth();
})();
