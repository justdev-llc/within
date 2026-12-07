// Emails the moderator whenever someone reports a note, so reports are
// reviewed within 24 hours (App Store guideline 1.2), and whenever someone
// sends feedback or asks for a tradition or quotes to be added.
//
// Called by Database Webhooks on inserts into public.reports and
// public.feedback. Setup and the secrets it needs are in
// supabase/MODERATION.md and supabase/FEEDBACK.md.

type Report = {
  id: string;
  created_at: string;
  reporter_id: string;
  reported_id: string;
  message_body: string | null;
  reason: string | null;
};

type Feedback = {
  id: string;
  created_at: string;
  user_id: string | null;
  kind: "feedback" | "tradition";
  message: string;
};

type WebhookPayload = {
  type: "INSERT" | "UPDATE" | "DELETE";
  table: string;
  record: Record<string, unknown> | null;
};

type Email = { subject: string; text: string };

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
  if (payload.type !== "INSERT" || !payload.record) {
    return new Response("Ignored");
  }

  // e.g. https://abcd1234.supabase.co → abcd1234
  const projectRef = new URL(env("SUPABASE_URL")).hostname.split(".")[0];
  const dashboard = `https://supabase.com/dashboard/project/${projectRef}`;

  let email: Email;
  if (payload.table === "reports") {
    email = reportEmail(payload.record as Report, dashboard);
  } else if (payload.table === "feedback") {
    email = feedbackEmail(payload.record as Feedback, dashboard);
  } else {
    return new Response("Ignored");
  }

  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${env("RESEND_API_KEY")}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      from: Deno.env.get("REPORT_FROM") ?? "Within <onboarding@resend.dev>",
      to: [env("REPORT_TO")],
      subject: email.subject,
      text: email.text,
    }),
  });

  if (!response.ok) {
    console.error("Resend failed", response.status, await response.text());
    return new Response("Email failed", { status: 502 });
  }
  return new Response("Sent");
});

function reportEmail(report: Report, dashboard: string): Email {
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
  return { subject: "New report on Within: review within 24 hours", text };
}

function feedbackEmail(feedback: Feedback, dashboard: string): Email {
  const request = feedback.kind === "tradition";
  const text = [
    request
      ? "Someone asked for a tradition or quotes to be added to Within:"
      : "Someone sent feedback on Within:",
    "",
    feedback.message,
    "",
    `From user: ${feedback.user_id ?? "(deleted account)"}`,
    `Sent at: ${feedback.created_at}`,
    "",
    "To see who sent it (name and email, to reply), open the SQL Editor and",
    "run",
    "  select * from feedback_inbox;",
    "",
    `Dashboard: ${dashboard}/sql/new`,
  ].join("\n");
  return {
    subject: request
      ? "Within: request for a tradition or quotes"
      : "Within: new feedback",
    text,
  };
}
