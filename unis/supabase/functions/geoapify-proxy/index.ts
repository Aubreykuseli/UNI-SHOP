import { admin, clientIp, corsHeaders, fail, json } from "../_shared/util.ts";
import { captureError } from "../_shared/sentry.ts";

// Keeps the Geoapify key on the server. Tiles, routes, geocoding and reverse geocoding.
const key = () => {
  const k = Deno.env.get("GEOAPIFY_API_KEY");
  if (!k) throw new Error("GEOAPIFY_API_KEY is not set");
  return k;
};
const num = (v: string | null) => (v !== null && v !== "" && Number.isFinite(Number(v)) ? Number(v) : NaN);
const latlon = (v: string | null): [number, number] | null => {
  const m = (v ?? "").match(/^(-?\d{1,2}(?:\.\d+)?),(-?\d{1,3}(?:\.\d+)?)$/);
  if (!m) return null;
  const a = Number(m[1]), b = Number(m[2]);
  return Math.abs(a) <= 90 && Math.abs(b) <= 180 ? [a, b] : null;
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "GET") return fail("method_not_allowed", 405);
  try {
    const url = new URL(req.url);
    const t = url.searchParams.get("t");

    if (t === "tile") {
      const z = num(url.searchParams.get("z")), x = num(url.searchParams.get("x")), y = num(url.searchParams.get("y"));
      if (![z, x, y].every(Number.isInteger) || z < 0 || z > 18 || x < 0 || y < 0 || x >= 2 ** z || y >= 2 ** z) return fail("invalid_request");
      const up = await fetch(`https://maps.geoapify.com/v1/tile/osm-bright/${z}/${x}/${y}.png?apiKey=${key()}`);
      if (!up.ok) return fail("upstream_error", 502);
      return new Response(up.body, {
        headers: { ...corsHeaders, "Content-Type": up.headers.get("Content-Type") ?? "image/png", "Cache-Control": "public, max-age=604800, immutable" },
      });
    }

    const ip = clientIp(req) ?? "anon";
    const { error: rl } = await admin().rpc("rate_limit_hit", { p_key: `geo:${ip}`, p_max: 90, p_window_seconds: 60 });
    if (rl) return fail("rate_limited", 429);

    if (t === "route") {
      const from = latlon(url.searchParams.get("from")), to = latlon(url.searchParams.get("to"));
      const mode = url.searchParams.get("mode") ?? "drive";
      if (!from || !to || !["drive", "walk", "bicycle"].includes(mode)) return fail("invalid_request");
      const up = await fetch(`https://api.geoapify.com/v1/routing?waypoints=${from[0]},${from[1]}|${to[0]},${to[1]}&mode=${mode}&apiKey=${key()}`);
      if (!up.ok) return fail("upstream_error", 502);
      const j = await up.json();
      const f = j?.features?.[0];
      if (!f) return fail("no_route", 404);
      const lines: number[][][] = f.geometry?.type === "MultiLineString" ? f.geometry.coordinates : [f.geometry?.coordinates ?? []];
      let pts: number[][] = lines.flat().map((c: number[]) => [c[1], c[0]]);
      if (pts.length > 400) {
        const step = Math.ceil(pts.length / 400);
        pts = pts.filter((_, i) => i % step === 0 || i === pts.length - 1);
      }
      return new Response(JSON.stringify({ distance_m: f.properties?.distance, time_s: f.properties?.time, points: pts }), {
        headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "private, max-age=300" },
      });
    }

    if (t === "geocode") {
      const text = (url.searchParams.get("text") ?? "").trim().slice(0, 100);
      if (text.length < 2) return fail("invalid_request");
      const up = await fetch(`https://api.geoapify.com/v1/geocode/search?text=${encodeURIComponent(text)}&filter=countrycode:mw&limit=5&format=json&apiKey=${key()}`);
      if (!up.ok) return fail("upstream_error", 502);
      const j = await up.json();
      return json({ results: (j.results ?? []).map((r: any) => ({ label: r.formatted, lat: r.lat, lon: r.lon })) });
    }

    if (t === "reverse") {
      const p = latlon(`${url.searchParams.get("lat")},${url.searchParams.get("lon")}`);
      if (!p) return fail("invalid_request");
      const up = await fetch(`https://api.geoapify.com/v1/geocode/reverse?lat=${p[0]}&lon=${p[1]}&format=json&apiKey=${key()}`);
      if (!up.ok) return fail("upstream_error", 502);
      const j = await up.json();
      return json({ label: j.results?.[0]?.formatted ?? null });
    }

    return fail("invalid_request");
  } catch (e) {
    await captureError("geoapify-proxy", e);
    return fail("server_error", 500);
  }
});
