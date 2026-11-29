// Complète une fiche : vidéo YouTube, tuto YouTube, tempo (Deezer).
// La clé YouTube reste côté serveur (secret YOUTUBE_KEY). L'appli enregistre elle-même le résultat.
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const clean = (t: string) => t.replace(/\s+-\s+.*$/, "").replace(/\s*\(.*\)\s*$/, "");
async function yt(q: string, key: string) {
  const u = "https://www.googleapis.com/youtube/v3/search?part=snippet&type=video&videoEmbeddable=true&maxResults=1&q=" + encodeURIComponent(q) + "&key=" + key;
  const r = await fetch(u); if (!r.ok) return null; const j = await r.json(); const it = (j.items || [])[0];
  return it ? { id: it.id.videoId, channel: it.snippet.channelTitle } : null;
}
async function bpm(a: string, t: string) {
  try {
    const j = await (await fetch("https://api.deezer.com/search?q=" + encodeURIComponent(`artist:"${a}" track:"${clean(t)}"`))).json();
    const id = j.data?.[0]?.id; if (!id) return null;
    const d = await (await fetch("https://api.deezer.com/track/" + id)).json(); return d.bpm ? Math.round(d.bpm) : null;
  } catch { return null }
}
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    const { a, t, need } = await req.json();
    if (!a || !t) return new Response(JSON.stringify({ error: "a et t requis" }), { status: 400, headers: CORS });
    const key = Deno.env.get("YOUTUBE_KEY"); const n = need || ["video", "tuto", "bpm"]; const out: Record<string, unknown> = { youtube: !!key };
    if (key && n.includes("video")) { const v = await yt(`${a} ${clean(t)} official`, key); if (v) out.video = v.id }
    if (key && n.includes("tuto")) { const v = await yt(`${a} ${clean(t)} guitar lesson tutorial`, key); if (v) out.tuto = { yt: v.id, l: v.channel } }
    if (n.includes("bpm")) { const b = await bpm(a, t); if (b) out.bpm = b }
    return new Response(JSON.stringify(out), { headers: { ...CORS, "Content-Type": "application/json" } });
  } catch (e) { return new Response(JSON.stringify({ error: String(e) }), { status: 500, headers: CORS }) }
});
