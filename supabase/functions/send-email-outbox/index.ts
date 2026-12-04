// Sends the queued emails in public.email_outbox through Resend.
// It only drains the queue (rows are queued by SQL, e.g. queue_daily_summaries),
// so calling it can never create an email by itself; JWT checking is off so the
// database can call it from pg_cron through pg_net.
import { createClient } from "npm:@supabase/supabase-js@2";

const FROM = "APCL Manager <alerts@notify.abujaprecast.com>";
const REPLY_TO = "amaliyu@abujaprecast.com";
const BATCH = 20;
const MAX_ROUNDS = 5;
const PAUSE_MS = 600; // Resend allows a few requests per second

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

function serviceKey(): string {
  const legacy = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  const raw = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (raw) {
    try {
      const parsed = JSON.parse(raw);
      const first = Array.isArray(parsed) ? parsed[0] : Object.values(parsed)[0];
      if (typeof first === "string") return first;
    } catch (_) { /* fall through */ }
  }
  throw new Error("No service key available");
}

type Row = { id: string; to_email: string; subject: string; body_html: string; body_text: string; idempotency_key: string | null };

Deno.serve(async () => {
  const resendKey = Deno.env.get("RESEND_API_KEY");
  if (!resendKey) return json({ error: "RESEND_API_KEY is not set" }, 500);
  const db = createClient(Deno.env.get("SUPABASE_URL")!, serviceKey(), { auth: { persistSession: false } });

  let sent = 0, failed = 0;
  for (let round = 0; round < MAX_ROUNDS; round++) {
    const { data, error } = await db.rpc("claim_email_batch", { p_limit: BATCH });
    if (error) return json({ error: error.message, sent, failed }, 500);
    const rows = (data ?? []) as Row[];
    if (rows.length === 0) break;
    for (const row of rows) {
      let ok = false, providerId: string | null = null, problem: string | null = null;
      try {
        const res = await fetch("https://api.resend.com/emails", {
          method: "POST",
          headers: {
            Authorization: `Bearer ${resendKey}`,
            "Content-Type": "application/json",
            "Idempotency-Key": (row.idempotency_key ?? row.id).slice(0, 256),
          },
          body: JSON.stringify({
            from: FROM, to: [row.to_email], reply_to: REPLY_TO,
            subject: row.subject, html: row.body_html, text: row.body_text,
          }),
        });
        const body = await res.json().catch(() => ({}));
        ok = res.ok;
        providerId = ok ? (body?.id ?? null) : null;
        problem = ok ? null : `${res.status} ${JSON.stringify(body).slice(0, 800)}`;
      } catch (e) {
        problem = String(e);
      }
      await db.rpc("mark_email_result", { p_id: row.id, p_ok: ok, p_provider_id: providerId, p_error: problem });
      if (ok) sent++; else failed++;
      await new Promise((resolve) => setTimeout(resolve, PAUSE_MS));
    }
  }
  return json({ sent, failed });
});
