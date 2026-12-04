import { admin, corsHeaders, EMAIL_RE, fail, json, normEmail, passwordOk, pepper, readBody, sha256Hex } from "../_shared/util.ts";
import { captureError } from "../_shared/sentry.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail("method_not_allowed", 405);

  try {
    const b = await readBody(req);
    const email = normEmail(b?.email);
    const proof = typeof b?.proof === "string" ? b.proof : "";
    const password = b?.password;
    if (!EMAIL_RE.test(email) || proof.length < 32) return fail("invalid_request");
    if (!passwordOk(password)) return fail("weak_password");

    const db = admin();
    const proofHash = await sha256Hex(`${email}:proof:${proof}:${pepper()}`);
    const { data: row } = await db.from("auth_codes").select("id, proof_expires_at")
      .eq("email", email).eq("purpose", "reset").eq("proof_hash", proofHash).is("consumed_at", null).maybeSingle();
    if (!row || !row.proof_expires_at || new Date(row.proof_expires_at).getTime() < Date.now()) {
      return fail("invalid_proof", 401);
    }

    const { data: userId } = await db.rpc("auth_user_id_by_email", { p_email: email });
    if (!userId) return fail("invalid_proof", 401);

    const { error } = await db.auth.admin.updateUserById(userId as string, { password });
    if (error) throw error;

    await db.from("auth_codes").update({ consumed_at: new Date().toISOString() }).eq("id", row.id);
    await db.from("audit_log").insert({ actor_id: userId as string, action: "password_reset", entity: "auth.users", entity_id: userId as string });
    return json({ ok: true });
  } catch (e) {
    await captureError("auth-reset-password", e);
    return fail("server_error", 500);
  }
});
