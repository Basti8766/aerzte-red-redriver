// Öffentliche Supabase-Einstellungen. Hier gehört nur der publishable key hin – niemals ein service_role- oder Secret-Key.
// Das Ärzteportal nutzt dasselbe Supabase-Projekt wie Squad Hub, aber eigene Tabellen (Präfix arr_).
window.APP_CONFIG = {
  supabaseUrl: 'https://wlnimmedzesyddaunahm.supabase.co',
  supabasePublishableKey: 'sb_publishable_Eg00q6--X1MH3IjNJ4zaLw_vk7wITIS',
  redirectUrl: window.location.origin + window.location.pathname
};
