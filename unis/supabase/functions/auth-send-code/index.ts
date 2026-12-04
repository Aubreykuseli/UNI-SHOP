import { admin, clientIp, corsHeaders, EMAIL_RE, fail, json, normEmail, pepper, randomCode, readBody, sha256Hex } from "../_shared/util.ts";
import { codeEmail, sendEmail } from "../_shared/email.ts";
import { captureError } from "../_shared/sentry.ts";

const CODE_TTL_MS = 10 * 60_000;
const COOLDOWN_MS = 60_000;
const MAX_PER_EMAIL_PER_HOUR = 5;
const MAX_PER_IP_PER_HOUR = 20;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail("method_not_allowed", 405);

  try {
    const body = await readBody(req);
    const email = normEmail(body?.email);
    const purpose = body?.purpose;
    if (!EMAIL_RE.test(email) || (purpose !== "signup" && purpose !== "reset")) return fail("invalid_request");

    const db = admin();
    const ip = clientIp(req);
    const now = Date.now();
    const hourAgo = new Date(now - 3_600_000).toISOString();

    const { count: perEmail } = await db.from("auth_codes").select("id", { count: "exact", head: true })
      .eq("email", email).eq("purpose", purpose).gte("created_at", hourAgo);
    if ((perEmail ?? 0) >= MAX_PER_EMAIL_PER_HOUR) return fail("rate_limited", 429);

    if (ip) {
      const { count: perIp } = await db.from("auth_codes").select("id", { count: "exact", head: true })
        .eq("ip", ip).gte("created_at", hourAgo);
      if ((perIp ?? 0) >= MAX_PER_IP_PER_HOUR) return fail("rate_limited", 429);
    }

    const { data: last } = await db.from("auth_codes").select("created_at")
      .eq("email", email).eq("purpose", purpose).order("created_at", { ascending: false }).limit(1).maybeSingle();
    if (last && now - new Date(last.created_at).getTime() < COOLDOWN_MS) return fail("cooldown", 429);

    const { data: exists } = await db.rpc("auth_email_exists", { p_email: email });
    if (purpose === "signup" && exists) return fail("email_taken", 409);
    // Do not reveal whether an account exists for password reset.
    if (purpose === "reset" && !exists) return json({ ok: true });

    const code = randomCode();
    const codeHash = await sha256Hex(`${email}:${purpose}:${code}:${pepper()}`);

    await db.from("auth_codes").update({ consumed_at: new Date().toISOString() })
      .eq("email", email).eq("purpose", purpose).is("consumed_at", null);

    const { error } = await db.from("auth_codes").insert({
      email,
      purpose,
      code_hash: codeHash,
      ip,
      expires_at: new Date(now + CODE_TTL_MS).toISOString(),
    });
    if (error) throw error;

    const mail = codeEmail(code, purpose);
    await sendEmail(email, mail.subject, mail.text, mail.html);
    return json({ ok: true });
  } catch (e) {
    await captureError("auth-send-code", e);
    return fail("server_error", 500);
  }
});
