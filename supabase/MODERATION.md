# Moderation

Apple requires apps where people send each other content to act on reports
within 24 hours (App Store guideline 1.2). Within emails you about each new
report; this is how to set that up and what to do with one.

## Setup (once)

1. **Run the migration.** In the Supabase dashboard, open the SQL Editor and
   run `migrations/20261202000000_accounts_and_moderation.sql`. It adds
   account deletion, `reports_to_review` and a daily cleanup job.

2. **Get a Resend API key.** Sign up at [resend.com](https://resend.com)
   (free up to 100 emails a day), then create an API key under API Keys.
   - Until you verify a domain, Resend only sends *to the address you signed up
     with*, from `onboarding@resend.dev`. Sign up with the address that should
     get reports.
   - To send from your own domain (e.g. `reports@justdev.me`), add the domain
     under Domains, add the DNS records it shows, and set `REPORT_FROM` below.

3. **Create the function.** Dashboard → Edge Functions → Deploy a new function
   → Via Editor. Name it `report-alert`, paste in
   `functions/report-alert/index.ts`, and deploy. Then open the function's
   Details and turn **off** "Enforce JWT verification"; the function checks
   its own secret instead.

4. **Add its secrets.** Edge Functions → Secrets:

   | Name | Value |
   | --- | --- |
   | `RESEND_API_KEY` | the key from step 2 |
   | `REPORT_TO` | where reports go, e.g. `contact@justdev.me` |
   | `WEBHOOK_SECRET` | a long random string, e.g. from `openssl rand -hex 32` |
   | `REPORT_FROM` | optional, e.g. `Within <reports@justdev.me>` |

5. **Connect it to new reports.** Database → Webhooks → Create a new hook:
   - Table `reports`, event **Insert**.
   - Type **Supabase Edge Functions**, function `report-alert`, method POST.
   - Add an HTTP header `x-webhook-secret` with the same value as
     `WEBHOOK_SECRET`.

6. **Test it.** Report a note in the app. The email should arrive within a
   minute. If it doesn't, check Edge Functions → report-alert → Logs.

## Reviewing a report

1. In the SQL Editor, run:

   ```sql
   select * from reports_to_review;
   ```

   Each row shows the reported note, who sent it (`reported_id`,
   `reported_name`) and how many times they've been reported in total.

2. Decide:
   - **Breaks the rules** (see the Terms of Use): remove the account.
     Authentication → Users → find `reported_id` → Delete user. That also
     deletes their notes and friendships. For a repeat or serious case you can
     instead ban them there so they can't sign back in.
   - **Doesn't break the rules:** no action. The note is already off the
     reporter's widget, and they can block the sender.

3. Mark it reviewed:

   ```sql
   update reports
   set reviewed_at = now(), review_note = 'Deleted account'  -- or 'No action'
   where id = '<report id>';
   ```

Reviewed reports are deleted automatically a year later.
