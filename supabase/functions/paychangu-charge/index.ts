import { admin, authedUser, corsHeaders, fail, json, readBody } from "../_shared/util.ts";
import { initiateCharge, listOperators, settlePayment } from "../_shared/paychangu.ts";
import { captureError } from "../_shared/sentry.ts";

// Signed-in users only. Actions: operators, charge, verify.
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail("method_not_allowed", 405);

  try {
    const user = await authedUser(req);
    if (!user) return fail("unauthorized", 401);
    const b = await readBody(req);
    const action = b?.action;
    const db = admin();

    if (action === "operators") {
      return json({ operators: await listOperators() });
    }

    if (action === "verify") {
      const id = typeof b?.payment_id === "string" ? b.payment_id : "";
      const { data: pay } = await db.from("payments").select("id, charge_id, amount_mwk, status, user_id").eq("id", id).maybeSingle();
      if (!pay || pay.user_id !== user.id) return fail("not_found", 404);
      const status = await settlePayment(db, pay);
      return json({ status });
    }

    if (action === "charge") {
      const planId = typeof b?.plan_id === "string" ? b.plan_id : "";
      const operatorRef = typeof b?.operator_ref_id === "string" ? b.operator_ref_id : "";
      const operatorName = typeof b?.operator_name === "string" ? b.operator_name.slice(0, 40) : null;
      const rawMobile = typeof b?.mobile === "string" ? b.mobile.replace(/[\s\-()]/g, "") : "";
      const m = rawMobile.match(/^(?:\+265|265|0)?([89]\d{8})$/);
      // Each check has its own code so the app (and the function logs) say exactly what was wrong.
      if (!m) return fail("invalid_mobile");
      if (!operatorRef) return fail("invalid_operator");
      if (!planId) return fail("plan_unavailable");

      const { data: plan, error: planErr } = await db.from("plans").select("id, price_mwk").eq("id", planId).eq("is_active", true).maybeSingle();
      if (planErr) throw planErr;
      if (!plan) return fail("plan_unavailable");

      // Block double charges while a prompt is still on the phone.
      const { data: pending } = await db.from("payments").select("id, status, created_at")
        .eq("user_id", user.id).eq("status", "pending").gte("created_at", new Date(Date.now() - 3 * 60_000).toISOString())
        .order("created_at", { ascending: false }).limit(1).maybeSingle();
      if (pending) return json({ payment_id: pending.id, status: "pending", reused: true });

      const { error: rlErr } = await db.rpc("rate_limit_hit", { p_key: `charge:${user.id}`, p_max: 6, p_window_seconds: 3600 });
      if (rlErr) return fail("rate_limited", 429);

      const chargeId = crypto.randomUUID().replace(/-/g, "");
      const { data: row, error: insErr } = await db.from("payments").insert({
        user_id: user.id, plan_id: plan.id, amount_mwk: plan.price_mwk, charge_id: chargeId,
        operator_name: operatorName, mobile_last4: m[1].slice(-4),
      }).select("id").single();
      if (insErr) throw insErr;

      const res = await initiateCharge({ operatorRefId: operatorRef, mobile: m[1], amount: plan.price_mwk, chargeId, email: user.email });
      if (!res.ok) {
        await db.rpc("fail_payment", { p_payment: row.id, p_reason: `Provider ${res.status}` });
        await captureError("paychangu-charge", new Error(`initialize responded ${res.status}`));
        return fail("charge_failed", 502);
      }
      return json({ payment_id: row.id, status: "pending" });
    }

    return fail("invalid_request");
  } catch (e) {
    await captureError("paychangu-charge", e);
    return fail("server_error", 500);
  }
});
