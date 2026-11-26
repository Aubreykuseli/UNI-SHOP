import { admin, fail, json, readBody, safeEqual, UUID_RE } from "../_shared/util.ts";
import { captureError } from "../_shared/sentry.ts";

// Reviewer endpoint (no admin app yet). Call with the header x-review-secret.
//   {"request_id": "...", "decision": "signed_urls"}  -> 10 minute links to the ID and selfie
//   {"request_id": "...", "decision": "verified"}
//   {"request_id": "...", "decision": "rejected", "reason": "ID is blurry"}
// The database trigger syncs the profile badge, writes the audit log and notifies the user.
Deno.serve(async (req) => {
  if (req.method !== "POST") return fail("method_not_allowed", 405);
  try {
    const secret = Deno.env.get("REVIEW_SECRET") ?? "";
    if (!secret || !safeEqual(req.headers.get("x-review-secret") ?? "", secret)) return fail("unauthorized", 401);

    const b = await readBody(req);
    const id = typeof b?.request_id === "string" ? b.request_id : "";
    const decision = b?.decision;
    if (!UUID_RE.test(id) || !["signed_urls", "verified", "rejected"].includes(String(decision))) return fail("invalid_request");

    const db = admin();
    const { data: row } = await db.from("verification_requests").select("*").eq("id", id).maybeSingle();
    if (!row) return fail("not_found", 404);

    if (decision === "signed_urls") {
      const storage = db.storage.from("verification");
      const [a, s] = await Promise.all([storage.createSignedUrl(row.id_image_path, 600), storage.createSignedUrl(row.selfie_path, 600)]);
      return json({ id_url: a.data?.signedUrl, selfie_url: s.data?.signedUrl, status: row.status });
    }

    if (row.status !== "pending") return fail("already_reviewed", 409);
    const reason = typeof b?.reason === "string" ? b.reason.slice(0, 200) : null;
    if (decision === "rejected" && !reason) return fail("reason_required");
    const { error } = await db.from("verification_requests").update({ status: decision, reason }).eq("id", id);
    if (error) throw error;
    return json({ ok: true });
  } catch (e) {
    await captureError("verification-review", e);
    return fail("server_error", 500);
  }
});
