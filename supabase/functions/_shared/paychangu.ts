import { hmacHex } from "./util.ts";

const BASE = "https://api.paychangu.com";

function secretKey(): string {
  const k = Deno.env.get("PAYCHANGU_SECRET_KEY");
  if (!k) throw new Error("PAYCHANGU_SECRET_KEY is not set");
  return k;
}

async function call(path: string, init: RequestInit = {}) {
  const res = await fetch(`${BASE}${path}`, {
    ...init,
    headers: {
      Accept: "application/json",
      "Content-Type": "application/json",
      Authorization: `Bearer ${secretKey()}`,
      ...(init.headers ?? {}),
    },
  });
  let body: any = null;
  try {
    body = await res.json();
  } catch { /* non JSON */ }
  return { ok: res.ok, status: res.status, body };
}

export async function listOperators(): Promise<{ ref_id: string; name: string }[]> {
  const r = await call("/mobile-money");
  if (!r.ok) throw new Error(`PayChangu operators ${r.status}`);
  const rows = Array.isArray(r.body?.data) ? r.body.data : [];
  return rows.map((o: any) => ({ ref_id: String(o.ref_id), name: String(o.name ?? o.short_code ?? "Mobile money") }));
}

export async function initiateCharge(args: {
  operatorRefId: string; mobile: string; amount: number; chargeId: string; email?: string;
}) {
  const r = await call("/mobile-money/payments/initialize", {
    method: "POST",
    body: JSON.stringify({
      mobile_money_operator_ref_id: args.operatorRefId,
      mobile: args.mobile,
      amount: args.amount,
      charge_id: args.chargeId,
      ...(args.email ? { email: args.email } : {}),
    }),
  });
  return r;
}

export type ChargeState = { state: "success" | "failed" | "pending"; amount?: number; providerRef?: string; reason?: string };

/** Always ask PayChangu directly. Webhook bodies and client claims are never trusted on their own. */
export async function verifyCharge(chargeId: string): Promise<ChargeState> {
  const r = await call(`/mobile-money/payments/${encodeURIComponent(chargeId)}/verify`);
  if (!r.ok) return { state: "pending" };
  const data = r.body?.data ?? {};
  const raw = String(data.status ?? "").toLowerCase();
  const amount = data.amount !== undefined ? Number(data.amount) : undefined;
  const providerRef = data.trans_id ?? data.ref_id ?? data.transaction_id ?? undefined;
  if (raw === "success" || raw === "successful") return { state: "success", amount, providerRef: providerRef ? String(providerRef) : undefined };
  if (raw === "failed" || raw === "cancelled" || raw === "canceled" || raw === "declined") {
    return { state: "failed", reason: String(data.message ?? raw) };
  }
  return { state: "pending" };
}

export async function webhookSignatureValid(rawBody: string, header: string | null): Promise<boolean> {
  const secret = Deno.env.get("PAYCHANGU_WEBHOOK_SECRET");
  if (!secret || !header) return false;
  const expected = await hmacHex(secret, rawBody);
  const given = header.trim().toLowerCase().replace(/^sha256=/, "");
  if (expected.length !== given.length) return false;
  let diff = 0;
  for (let i = 0; i < expected.length; i++) diff |= expected.charCodeAt(i) ^ given.charCodeAt(i);
  return diff === 0;
}

/** Settles a pending payment from PayChangu's own answer. Safe to call repeatedly. */
export async function settlePayment(db: any, payment: { id: string; charge_id: string; amount_mwk: number; status: string }) {
  if (payment.status === "success") return "success";
  const v = await verifyCharge(payment.charge_id);
  if (v.state === "success") {
    if (v.amount !== undefined && Math.round(v.amount) < payment.amount_mwk) {
      await db.rpc("fail_payment", { p_payment: payment.id, p_reason: "Amount mismatch" });
      return "failed";
    }
    if (v.providerRef) await db.from("payments").update({ provider_ref: v.providerRef }).eq("id", payment.id);
    await db.rpc("activate_subscription", { p_payment: payment.id });
    return "success";
  }
  if (v.state === "failed") {
    await db.rpc("fail_payment", { p_payment: payment.id, p_reason: v.reason ?? "Declined" });
    return "failed";
  }
  return "pending";
}
