import { admin, corsHeaders, EMAIL_RE, fail, json, normEmail, pepper, randomToken, readBody, safeEqual, sha256Hex } from "../_shared/util.ts";
import { captureError } from "../_shared/sentry.ts";

const MAX_ATTEMPTS = 5;
const PROOF_TTL_MS = 30 * 60_000;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail("method_not_allowed", 405);

  try {
    const body = await readBody(req);
    const email = normEmail(body?.email);
    const purpose = body?.purpose;
    const code = typeof body?.code === "string" ? body.code.trim() : "";
    if (!EMAIL_RE.test(email) || (purpose !== "signup" && purpose !== "reset") || !/^\d{6}$/.test(code)) {
      return fail("invalid_request");
    }

    const db = admin();
    const { data: row } = await db.from("auth_codes").select("*")
      .eq("email", email).eq("purpose", purpose)
      .is("consumed_at", null).is("verified_at", null)
      .order("created_at", { ascending: false }).limit(1).maybeSingle();

    if (!row) return fail("invalid_code");
    if (new Date(row.expires_at).getTime() < Date.now()) return fail("code_expired");

    // Count the attempt first, atomically, so parallel guesses cannot beat the cap.
    const { data: attempts } = await db.rpc("auth_code_attempt", { p_id: row.id });
    if ((attempts ?? MAX_ATTEMPTS + 1) > MAX_ATTEMPTS) return fail("too_many_attempts", 429);

    const hash = await sha256Hex(`${email}:${purpose}:${code}:${pepper()}`);
    if (!safeEqual(hash, row.code_hash)) return fail("invalid_code");

    const proof = randomToken();
    const proofHash = await sha256Hex(`${email}:proof:${proof}:${pepper()}`);
    const { error } = await db.from("auth_codes").update({
      verified_at: new Date().toISOString(),
      proof_hash: proofHash,
      proof_expires_at: new Date(Date.now() + PROOF_TTL_MS).toISOString(),
    }).eq("id", row.id);
    if (error) throw error;

    return json({ proof });
  } catch (e) {
    await captureError("auth-verify-code", e);
    return fail("server_error", 500);
  }
});
