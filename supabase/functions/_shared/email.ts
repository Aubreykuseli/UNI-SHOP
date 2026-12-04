import { SMTPClient } from "https://deno.land/x/denomailer@1.6.0/mod.ts";

/**
 * Billing and reminder emails sent by the maintenance job, through Gmail SMTP.
 * Secrets: GMAIL_USER, GMAIL_APP_PASSWORD, optional EMAIL_FROM_NAME.
 * Sign up and password reset emails do NOT use this: Supabase Auth sends those with the SMTP
 * settings saved in the dashboard.
 */
export function emailConfigured(): boolean {
  return Boolean(Deno.env.get("GMAIL_USER") && Deno.env.get("GMAIL_APP_PASSWORD"));
}

export async function sendEmail(to: string, subject: string, text: string, html: string): Promise<void> {
  const user = Deno.env.get("GMAIL_USER");
  const pass = Deno.env.get("GMAIL_APP_PASSWORD");
  if (!user || !pass) throw new Error("Email provider secrets are not configured");
  const name = Deno.env.get("EMAIL_FROM_NAME") ?? "UNI-SHOP";
  const client = new SMTPClient({
    connection: { hostname: "smtp.gmail.com", port: 465, tls: true, auth: { username: user, password: pass } },
  });
  try {
    await client.send({ from: `${name} <${user}>`, to, subject, content: text, html });
  } finally {
    try {
      await client.close();
    } catch (_) {/* ignore */}
  }
}

const shell = (body: string) => `<!doctype html><html><body style="margin:0;background:#ffffff;font-family:Arial,Helvetica,sans-serif;color:#142033">
<div style="max-width:480px;margin:0 auto;padding:32px 24px">
<div style="font-size:26px;font-weight:800;letter-spacing:-0.4px"><span style="color:#142033">Uni</span><span style="color:#FF7A00">-Shop</span></div>
${body}
<p style="margin-top:32px;font-size:12px;color:#566376">Powered By MTech Systems</p>
</div></body></html>`;

export function notificationEmail(title: string, body: string | null) {
  const text = `${title}\n\n${body ?? ""}\n\nOpen the UNI-SHOP app to manage your plan. You can turn these emails off in Alert settings.\n\nPowered By MTech Systems`;
  const safe = (s: string) => s.replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" }[c]!));
  const html = shell(`<h1 style="font-size:22px;margin:24px 0 8px">${safe(title)}</h1>
<p style="font-size:15px;line-height:1.5">${safe(body ?? "")}</p>
<p style="font-size:15px;line-height:1.5">Open the UNI-SHOP app and go to Profile, then Billing and plans.</p>
<p style="font-size:12px;color:#566376">You can turn these emails off in Alert settings.</p>`);
  return { subject: title, text, html };
}
