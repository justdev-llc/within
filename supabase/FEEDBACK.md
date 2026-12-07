# Feedback

People can send feedback from the app (account icon → **Send feedback**), or
ask for a tradition or quotes to be added (the same screen, or **Don't see
yours? Ask us to add it** at the bottom of "Choose your teachings"). It's
saved in the `feedback` table. Only you can read it; the app can send it but
never read it back.

## Setup (once)

1. **Run the migration.** Dashboard → SQL Editor → paste and run
   `migrations/20261207000000_feedback.sql`.

2. **Email me new feedback (optional, recommended).** This reuses the
   `report-alert` function from `MODERATION.md`:
   - Edge Functions → `report-alert` → update its code with the latest
     `functions/report-alert/index.ts` and deploy. (It still handles reports
     exactly as before.)
   - Database → Webhooks → Create a new hook: table `feedback`, event
     **Insert**, type **Supabase Edge Functions**, function `report-alert`,
     method POST, and an HTTP header `x-webhook-secret` with the same value
     as the `WEBHOOK_SECRET` secret (the one the reports webhook uses).
   - If you haven't set up report emails yet, do steps 2–4 of
     `MODERATION.md` first (Resend key and secrets).

3. **Test it.** In the app, send some feedback. It should appear in the
   inbox below straight away, and in your email within a minute (check
   Edge Functions → report-alert → Logs if not).

## Reading it

SQL Editor:

```sql
select * from feedback_inbox;
```

Newest first, unread ones on top, with the sender's name and email so you can
reply. `kind` is `feedback` or `tradition` (a request for a tradition or
quotes). You can also browse Table Editor → `feedback`.

Mark one as dealt with (it moves to the bottom):

```sql
update feedback set read_at = now() where id = '…';
```

## Notes

- Each person can send up to 20 a day.
- If someone deletes their account, their feedback stays, without their name
  (the Privacy Policy says so).
- App Store Connect → App Privacy: add **Other User Content** (or
  **Customer Support**), linked to the user, used for **App Functionality**,
  not for tracking.
