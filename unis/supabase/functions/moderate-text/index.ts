import { admin, clientIp, corsHeaders, fail, json, readBody } from "../_shared/util.ts";
import { captureError } from "../_shared/sentry.ts";

// Content moderation API. The same rules the database triggers use (public.text_is_clean).
//   {"action":"check","texts":["...", "..."],"context":"listing_title"} -> {"results":[{"clean":true}, ...]}
//   {"action":"terms"} -> the maintained word list, so the app can refresh its local filter
// Flagged attempts are written to the audit log (context only, never the text itself).
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail("method_not_allowed", 405);
  try {
    const b = await readBody(req);
    const db = admin();

    const { error: rl } = await db.rpc("rate_limit_hit", { p_key: `moderate:${clientIp(req) ?? "anon"}`, p_max: 120, p_window_seconds: 60 });
    if (rl) return fail("rate_limited", 429);

    if (b?.action === "terms") {
      const { data, error } = await db.from("blocked_terms").select("term, match_type");
      if (error) throw error;
      return new Response(JSON.stringify({ terms: data }), {
        headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "public, max-age=3600" },
      });
    }

    if (b?.action === "check") {
      const texts = Array.isArray(b.texts) ? b.texts : [];
      if (texts.length < 1 || texts.length > 20 || !texts.every((t) => typeof t === "string" && t.length <= 5000)) return fail("invalid_request");
      const results: { clean: boolean }[] = [];
      let flagged = 0;
      for (const t of texts as string[]) {
        const { data, error } = await db.rpc("text_is_clean", { t });
        if (error) throw error;
        const clean = data === true;
        if (!clean) flagged++;
        results.push({ clean });
      }
      if (flagged > 0) {
        const auth = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
        const { data: u } = auth ? await db.auth.getUser(auth) : { data: { user: null } };
        await db.from("audit_log").insert({
          actor_id: u?.user?.id ?? null,
          action: "moderation_blocked",
          entity: String(b.context ?? "unknown").slice(0, 40),
          meta: { count: flagged },
        });
      }
      return json({ results });
    }

    return fail("invalid_request");
  } catch (e) {
    await captureError("moderate-text", e);
    return fail("server_error", 500);
  }
});
