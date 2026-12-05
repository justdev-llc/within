// Emails the moderator whenever someone reports a note, so reports are
// reviewed within 24 hours (App Store guideline 1.2).
//
// Called by a Database Webhook on inserts into public.reports. Setup and the
// secrets it needs are in supabase/MODERATION.md.

type Report = {
  id: string;
  created_at: string;
  reporter_id: string;
  reported_id: string;
  message_body: string | null;
  reason: string | null;
};

type WebhookPayload = {
  type: "INSERT" | "UPDATE" | "DELETE";
  table: string;
  record: Report | null;
};

function env(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Missing secret ${name}`);
  return value;
}

Deno.serve(async (request) => {
  // The webhook sends this header; anyone else calling the function is turned
  // away before it sends any email.
  if (request.headers.get("x-webhook-secret") !== env("WEBHOOK_SECRET")) {
    return new Response("Forbidden", { status: 403 });
  }

  const payload = (await request.json()) as WebhookPayload;
  const report = payload.record;
  if (payload.type !== "INSERT" || payload.table !== "reports" || !report) {
    return new Response("Ignored");
  }

  // e.g. https://abcd1234.supabase.co → abcd1234
  const projectRef = new URL(env("SUPABASE_URL")).hostname.split(".")[0];
  const dashboard = `https://supabase.com/dashboard/project/${projectRef}`;

  const text = [
    "Someone reported a note on Within. Please review it within 24 hours.",
    "",
    `Reported note: ${report.message_body ?? "(no note attached)"}`,
    `Reason: ${report.reason ?? "(none given)"}`,
    `Reported user: ${report.reported_id}`,
    `Reported by: ${report.reporter_id}`,
    `Reported at: ${report.created_at}`,
    `Report ID: ${report.id}`,
    "",
    "Review it: open the SQL Editor and run",
    "  select * from reports_to_review;",
    "",
    `Dashboard: ${dashboard}/sql/new`,
    "",
    "Steps for acting on a report are in supabase/MODERATION.md.",
  ].join("\n");

  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${env("RESEND_API_KEY")}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      from: Deno.env.get("REPORT_FROM") ?? "Within <onboarding@resend.dev>",
      to: [env("REPORT_TO")],
      subject: "New report on Within: review within 24 hours",
      text,
    }),
  });

  if (!response.ok) {
    console.error("Resend failed", response.status, await response.text());
    return new Response("Email failed", { status: 502 });
  }
  return new Response("Sent");
});
