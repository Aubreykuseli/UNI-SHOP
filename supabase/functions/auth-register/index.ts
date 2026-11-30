import { admin, corsHeaders, EMAIL_RE, fail, json, log, normEmail, passwordOk, pepper, readBody, sha256Hex, UUID_RE } from "../_shared/util.ts";
import { sendEmail, welcomeEmail } from "../_shared/email.ts";
import { captureError } from "../_shared/sentry.ts";

const USERNAME_RE = /^[a-z0-9_]{3,20}$/;
const PHONE_RE = /^\+265[89][0-9]{8}$/;
const NAME_RE = /^\p{L}[\p{L} .'\-]{1,59}$/u;

const GENDERS = ["male", "female", "other", "prefer_not_to_say"];
const MIN_AGE = 16;

/** yyyy-MM-dd, a real date, in the past, and at least MIN_AGE years ago. */
function dobOk(v: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(v)) return false;
  const d = new Date(`${v}T00:00:00Z`);
  if (Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== v) return false;
  const limit = new Date();
  limit.setUTCFullYear(limit.getUTCFullYear() - MIN_AGE);
  return d.getUTCFullYear() >= 1900 && d.getTime() <= limit.getTime();
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail("method_not_allowed", 405);

  try {
    const b = await readBody(req);
    if (!b) return fail("invalid_request");

    const email = normEmail(b.email);
    const proof = typeof b.proof === "string" ? b.proof : "";
    const password = b.password;
    const fullName = typeof b.fullName === "string" ? b.fullName.trim() : "";
    const username = typeof b.username === "string" ? b.username.trim().toLowerCase() : "";
    const phone = typeof b.phone === "string" ? b.phone : "";
    const collegeId = typeof b.collegeId === "string" ? b.collegeId : "";
    const campusId = typeof b.campusId === "string" ? b.campusId : "";
    const role = b.role;
    const gender = typeof b.gender === "string" ? b.gender : "";
    const dob = typeof b.dateOfBirth === "string" ? b.dateOfBirth : "";
    const bio = typeof b.bio === "string" && b.bio.trim() ? b.bio.trim() : null;
    const seller = (b.seller && typeof b.seller === "object") ? b.seller as Record<string, unknown> : null;

    if (!EMAIL_RE.test(email) || proof.length < 32) return fail("invalid_request");
    if (!passwordOk(password)) return fail("weak_password");
    if (!NAME_RE.test(fullName) || !USERNAME_RE.test(username) || !PHONE_RE.test(phone)) return fail("invalid_request");
    if (!UUID_RE.test(collegeId) || !UUID_RE.test(campusId)) return fail("invalid_request");
    if (role !== "buyer" && role !== "seller") return fail("invalid_request");
    if (bio && bio.length > 300) return fail("invalid_request");
    if (!GENDERS.includes(gender)) return fail("invalid_request");
    if (!dobOk(dob)) return fail("invalid_request");

    let sellerCols: Record<string, unknown> = {};
    if (role === "seller") {
      const displayName = typeof seller?.displayName === "string" ? seller.displayName.trim() : "";
      const whatsapp = typeof seller?.whatsapp === "string" ? seller.whatsapp : "";
      const area = typeof seller?.meetingArea === "string" && seller.meetingArea.trim() ? seller.meetingArea.trim() : null;
      const cats = Array.isArray(seller?.categoryIds) ? seller!.categoryIds as unknown[] : [];
      if (displayName.length < 2 || displayName.length > 40 || !PHONE_RE.test(whatsapp)) return fail("invalid_request");
      if (cats.length < 1 || cats.length > 12 || !cats.every((c) => typeof c === "string" && UUID_RE.test(c))) return fail("invalid_request");
      if (area && area.length > 80) return fail("invalid_request");
      sellerCols = {
        seller_display_name: displayName,
        seller_whatsapp: whatsapp,
        seller_meeting_area: area,
        seller_category_ids: cats,
        seller_setup_completed: true,
      };
    }

    const db = admin();

    // The email must have been verified with a code, and the proof must be this caller's.
    const proofHash = await sha256Hex(`${email}:proof:${proof}:${pepper()}`);
    const { data: row } = await db.from("auth_codes").select("id, proof_expires_at")
      .eq("email", email).eq("purpose", "signup").eq("proof_hash", proofHash).is("consumed_at", null).maybeSingle();
    if (!row || !row.proof_expires_at || new Date(row.proof_expires_at).getTime() < Date.now()) {
      return fail("invalid_proof", 401);
    }

    const { data: campus } = await db.from("campuses").select("id").eq("id", campusId).eq("college_id", collegeId).maybeSingle();
    if (!campus) return fail("invalid_request");

    const { data: free } = await db.rpc("username_available", { p_username: username });
    if (!free) return fail("username_taken", 409);

    const { data: created, error: createErr } = await db.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: fullName },
    });
    if (createErr || !created?.user) {
      if (String(createErr?.message ?? "").toLowerCase().includes("already")) return fail("email_taken", 409);
      throw createErr ?? new Error("createUser returned no user");
    }
    const userId = created.user.id;

    const { error: profileErr } = await db.from("profiles").update({
      username,
      full_name: fullName,
      phone,
      gender,
      date_of_birth: dob,
      bio,
      role,
      college_id: collegeId,
      campus_id: campusId,
      profile_completed: true,
      ...sellerCols,
    }).eq("id", userId);

    if (profileErr) {
      await db.auth.admin.deleteUser(userId); // roll back so the person can retry cleanly
      const msg = profileErr.message ?? "";
      if (msg.includes("content_not_allowed")) return fail("content_not_allowed", 422);
      if (profileErr.code === "23505") return fail("username_taken", 409);
      throw profileErr;
    }

    await db.from("auth_codes").update({ consumed_at: new Date().toISOString() }).eq("id", row.id);
    await db.from("audit_log").insert({ actor_id: userId, action: "account_created", entity: "profiles", entity_id: userId, meta: { role } });
    log("auth-register", "created", { role });

    try {
      const mail = welcomeEmail(fullName);
      await sendEmail(email, mail.subject, mail.text, mail.html);
    } catch (e) {
      await captureError("auth-register:welcome-email", e); // never fail sign up over a welcome email
    }

    return json({ ok: true });
  } catch (e) {
    await captureError("auth-register", e);
    return fail("server_error", 500);
  }
});
