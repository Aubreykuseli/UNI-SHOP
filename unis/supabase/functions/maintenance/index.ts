import { admin, fail, json, safeEqual } from "../_shared/util.ts";
import { captureError } from "../_shared/sentry.ts";
import { emailConfigured, notificationEmail, sendEmail } from "../_shared/email.ts";

// Hourly job: expire plans, queue reminders, expire stale charges, delete orphaned photos, send billing emails.
// Invoke with the service role key as the bearer token (Supabase Cron does this).
Deno.serve(async (req) => {
  try {
    const bearer = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "") ?? "";
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    if (!service || !safeEqual(bearer, service)) return fail("unauthorized", 401);

    const db = admin();
    const { data: subs, error } = await db.rpc("run_subscription_maintenance");
    if (error) throw error;

    let removed = 0;
    const { data: orphans } = await db.rpc("orphan_listing_files");
    const names = (orphans as string[] | null) ?? [];
    for (let i = 0; i < names.length; i += 100) {
      const { data } = await db.storage.from("listings").remove(names.slice(i, i + 100));
      removed += data?.length ?? 0;
    }
    // Billing and reminder emails for notifications created since the last run.
    let emailed = 0;
    // Skipped (and left queued) until the Gmail secrets are set.
    const { data: pending } = emailConfigured() ? await db.rpc("pending_billing_emails") : { data: null };
    const sent: string[] = [];
    for (const row of (pending as { id: string; email: string; title: string; body: string | null }[] | null) ?? []) {
      try {
        const m = notificationEmail(row.title, row.body);
        await sendEmail(row.email, m.subject, m.text, m.html);
        sent.push(row.id);
      } catch (e) {
        await captureError("maintenance:email", e); // try again next hour
      }
    }
    if (sent.length) {
      await db.rpc("mark_notifications_emailed", { p_ids: sent });
      emailed = sent.length;
    }

    return json({ ok: true, subscriptions: subs, orphan_files_removed: removed, emails_sent: emailed });
  } catch (e) {
    await captureError("maintenance", e);
    return fail("server_error", 500);
  }
});
