import { admin, fail, json, safeEqual } from "../_shared/util.ts";
import { captureError } from "../_shared/sentry.ts";

// Database webhook on INSERT into public.notifications. Deploy with --no-verify-jwt and send
// the header x-webhook-secret. Sends the push through Firebase Cloud Messaging (HTTP v1).
let cached: { token: string; exp: number } | null = null;

const b64url = (data: ArrayBuffer | string) => {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  let s = "";
  bytes.forEach((b) => (s += String.fromCharCode(b)));
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

async function accessToken(sa: any): Promise<string> {
  if (cached && cached.exp > Date.now() + 60_000) return cached.token;
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${b64url(JSON.stringify({
    iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600,
  }))}`;
  const pem = String(sa.private_key).replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: `${unsigned}.${b64url(sig)}` }),
  });
  const j = await res.json();
  if (!res.ok) throw new Error("Could not get a Firebase access token");
  cached = { token: j.access_token, exp: Date.now() + (j.expires_in ?? 3600) * 1000 };
  return cached.token;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return fail("method_not_allowed", 405);
  try {
    const secret = Deno.env.get("NOTIFY_WEBHOOK_SECRET") ?? "";
    if (!secret || !safeEqual(req.headers.get("x-webhook-secret") ?? "", secret)) return fail("unauthorized", 401);

    const payload = await req.json();
    const n = payload?.record;
    if (!n?.user_id || payload?.type !== "INSERT") return json({ ok: true });

    const db = admin();
    // Read the settings now, not when the alert was created: the person may have switched something off since.
    const { data: pref } = await db.from("notification_preferences").select("push_enabled, messages, billing, verification").eq("user_id", n.user_id).maybeSingle();
    if (pref && pref.push_enabled === false) return json({ ok: true, skipped: "push_disabled" });
    const off = pref && (
      (n.type === "message" && pref.messages === false) ||
      ((n.type === "billing" || n.type === "reminder") && pref.billing === false) ||
      (n.type === "verification" && pref.verification === false)
    );
    if (off) return json({ ok: true, skipped: "type_disabled" });

    const { data: tokens } = await db.from("device_tokens").select("token").eq("user_id", n.user_id);
    if (!tokens?.length) return json({ ok: true, sent: 0 });

    const raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
    if (!raw) throw new Error("FIREBASE_SERVICE_ACCOUNT is not set");
    const sa = JSON.parse(raw);
    const at = await accessToken(sa);

    const data: Record<string, string> = { notification_id: String(n.id), type: String(n.type) };
    for (const [k, v] of Object.entries(n.data ?? {})) data[k] = String(v);

    let sent = 0;
    for (const { token } of tokens) {
      const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST",
        headers: { Authorization: `Bearer ${at}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token,
            notification: { title: n.title, body: n.body ?? "" },
            data,
            android: { priority: "HIGH" },
          },
        }),
      });
      if (res.ok) {
        sent++;
      } else if (res.status === 404 || res.status === 400) {
        await db.from("device_tokens").delete().eq("token", token); // stale token
      }
    }
    return json({ ok: true, sent });
  } catch (e) {
    await captureError("notification-dispatch", e);
    return fail("server_error", 500);
  }
});
