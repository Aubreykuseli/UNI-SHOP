import { admin, fail, json } from "../_shared/util.ts";
import { settlePayment, webhookSignatureValid } from "../_shared/paychangu.ts";
import { captureError } from "../_shared/sentry.ts";

// Deploy with --no-verify-jwt: PayChangu calls this, not the app.
Deno.serve(async (req) => {
  if (req.method !== "POST") return fail("method_not_allowed", 405);
  try {
    const raw = await req.text();
    const sig = req.headers.get("signature") ?? req.headers.get("x-paychangu-signature");
    if (!(await webhookSignatureValid(raw, sig))) return fail("invalid_signature", 401);

    let payload: any;
    try { payload = JSON.parse(raw); } catch { return fail("invalid_request"); }
    const chargeId = String(payload?.charge_id ?? payload?.data?.charge_id ?? payload?.tx_ref ?? "");
    if (!chargeId) return json({ ok: true }); // nothing we recognise; acknowledge so it is not retried forever

    const db = admin();
    const { data: pay } = await db.from("payments").select("id, charge_id, amount_mwk, status").eq("charge_id", chargeId).maybeSingle();
    if (!pay) return json({ ok: true });

    // Idempotent: a repeated webhook finds the payment already settled.
    const status = await settlePayment(db, pay);
    return json({ ok: true, status });
  } catch (e) {
    await captureError("paychangu-webhook", e);
    return fail("server_error", 500); // PayChangu will retry
  }
});
