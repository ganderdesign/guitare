// Complète une fiche : vidéo YouTube, tuto YouTube, tempo (Deezer).
// La clé YouTube reste côté serveur (secret YOUTUBE_KEY). L'appli enregistre elle-même le résultat.
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const clean = (t: string) => t.replace(/\s+-\s+.*$/, "").replace(/\s*\(.*\)\s*$/, "");
async function ytList(q: string, key: string, n = 1) {
  const u = "https://www.googleapis.com/youtube/v3/search?part=snippet&type=video&videoEmbeddable=true&maxResults=" + n + "&q=" + encodeURIComponent(q) + "&key=" + key;
  const r = await fetch(u); if (!r.ok) return []; const j = await r.json();
  return (j.items || []).map((it: any) => ({ id: it.id.videoId, title: it.snippet.title.replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/&amp;/g, "&"), channel: it.snippet.channelTitle }));
}
async function yt(q: string, key: string) { return (await ytList(q, key, 1))[0] || null }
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
    const { a, t, need, q } = await req.json();
    if (q) { const key0 = Deno.env.get("YOUTUBE_KEY"); const found = key0 ? await ytList(String(q).slice(0, 120), key0, 3) : []; return new Response(JSON.stringify({ youtube: !!key0, found }), { headers: { ...CORS, "Content-Type": "application/json" } }) }
    if (!a || !t) return new Response(JSON.stringify({ error: "a et t requis" }), { status: 400, headers: CORS });
    const key = Deno.env.get("YOUTUBE_KEY"); const n = need || ["video", "tuto", "bpm"]; const out: Record<string, unknown> = { youtube: !!key };
    if (key && n.includes("video")) { const v = await yt(`${a} ${clean(t)} official`, key); if (v) out.video = v.id }
    if (key && n.includes("tuto")) { const v = await yt(`${a} ${clean(t)} guitar lesson tutorial`, key); if (v) out.tuto = { yt: v.id, l: v.channel } }
    if (key && n.includes("versions")) {
      const seen = new Set<string>(); const list: unknown[] = [];
      for (const q of [`${clean(t)} ${a} acoustic cover`, `${clean(t)} ${a} live`]) for (const v of await ytList(q, key, 4)) if (!seen.has(v.id)) { seen.add(v.id); list.push(v) }
      out.versions = list.slice(0, 6);
    }
    if (n.includes("bpm")) { const b = await bpm(a, t); if (b) out.bpm = b }
    return new Response(JSON.stringify(out), { headers: { ...CORS, "Content-Type": "application/json" } });
  } catch (e) { return new Response(JSON.stringify({ error: String(e) }), { status: 500, headers: CORS }) }
});
