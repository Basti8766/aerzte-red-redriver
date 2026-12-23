// Öffentliche Supabase-Einstellungen. Hier gehört nur der publishable key hin – niemals ein service_role- oder Secret-Key.
// Das Ärzteportal nutzt dasselbe Supabase-Projekt wie Squad Hub, aber eigene Tabellen (Präfix arr_).
window.APP_CONFIG = {
  supabaseUrl: 'https://wlnimmedzesyddaunahm.supabase.co',
  supabasePublishableKey: 'sb_publishable_Eg00q6--X1MH3IjNJ4zaLw_vk7wITIS',
  // Öffentlicher VAPID-Schlüssel für Push-Mitteilungen (darf öffentlich sein).
  vapidPublicKey: 'BKabsw90pf9Wq5cCfWKaEyWbX0SGJtECP_e6iDXHk7o6p1LZl-5-3228zTfrZ7QhDaeeSG3iyAAMl8ZQJ3CI_gY',
  redirectUrl: window.location.origin + window.location.pathname
};
