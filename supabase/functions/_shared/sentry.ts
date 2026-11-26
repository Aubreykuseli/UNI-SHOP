/** Minimal Sentry reporter for edge functions. Set the SENTRY_DSN secret to enable. */
export async function captureError(fn: string, err: unknown): Promise<void> {
  console.error(JSON.stringify({ fn, error: String((err as Error)?.message ?? err) }));
  const dsn = Deno.env.get("SENTRY_DSN");
  if (!dsn) return;
  try {
    const u = new URL(dsn);
    const projectId = u.pathname.replace("/", "");
    const url = `${u.protocol}//${u.host}/api/${projectId}/store/?sentry_key=${u.username}&sentry_version=7`;
    await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        message: String((err as Error)?.message ?? err),
        level: "error",
        platform: "javascript",
        server_name: "supabase-edge",
        tags: { function: fn },
        release: Deno.env.get("RELEASE") ?? "unishop@0.1.0",
      }),
    });
  } catch {
    // Reporting must never break the request.
  }
}
