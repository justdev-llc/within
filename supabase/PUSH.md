# Instant notes (push notifications)

When a friend sends a note, Within notifies the recipient straight away. The
same push wakes the app in the background so the widget shows the note within
seconds, instead of at its next 15-minute check.

How it fits together:

1. The app registers the phone with Apple and saves its push token
   (`register_push_token`).
2. A note is inserted into `messages`, and a Database Webhook calls the
   `note-push` Edge Function.
3. The function looks up the recipient's phones (`note_push_targets`, which
   skips friends they've muted) and sends each one a notification through
   Apple's push service (APNs).

## Setup (once)

1. **Run the migration.** In the Supabase dashboard, open the SQL Editor and
   run `migrations/20261206000000_push.sql`.

2. **Create an APNs key at Apple.**
   [developer.apple.com](https://developer.apple.com/account/resources/authkeys/list)
   → Certificates, Identifiers & Profiles → Keys → **+**.
   - Name it `Within Push`, tick **Apple Push Notifications service (APNs)**,
     and pick **Sandbox & Production** if asked.
   - Download the `.p8` file. Apple only lets you download it once, so keep
     it somewhere safe (not in this repo).
   - Note the **Key ID** shown for the key, and your **Team ID** (top right
     of the developer site, or Membership details).

3. **Turn on Push Notifications for the app.** Still on the developer site:
   Identifiers → `com.justdev.within` → tick **Push Notifications** → Save.
   (Xcode usually does this itself when it next signs the app; this makes
   sure.)

4. **Create the function.** Dashboard → Edge Functions → Deploy a new
   function → Via Editor. Name it `note-push`, paste in
   `functions/note-push/index.ts`, and deploy. Then open its Details and turn
   **off** "Enforce JWT verification"; the function checks its own secret.

5. **Add its secrets.** Edge Functions → Secrets:

   | Name | Value |
   | --- | --- |
   | `APNS_KEY` | the whole contents of the `.p8` file, including the `BEGIN` and `END` lines |
   | `APNS_KEY_ID` | the Key ID from step 2 |
   | `APNS_TEAM_ID` | your Team ID |
   | `WEBHOOK_SECRET` | a long random string, e.g. from `openssl rand -hex 32` (if you set up report emails, reuse the same one) |

   The function uses the project's service role key, which Supabase provides
   automatically. If the logs say the key was rejected (projects with the
   legacy keys turned off), also add `SERVICE_KEY` with a secret key from
   Project Settings → API Keys.

6. **Connect it to new notes.** Database → Webhooks → Create a new hook:
   - Table `messages`, event **Insert**.
   - Type **Supabase Edge Functions**, function `note-push`, method POST.
   - Add an HTTP header `x-webhook-secret` with the same value as
     `WEBHOOK_SECRET`.

7. **Test it.** Install the new build on two phones signed in as friends,
   allow notifications on the receiving one, and send a note. It should
   arrive within a few seconds. If it doesn't, check Edge Functions →
   note-push → Logs.

## Notes

- People choose in iOS whether to allow notifications; the app asks once, the
  first time they open it signed in. Without them, notes still reach the
  widget at its regular check.
- Each person can mute a friend (Friends → tap them → Mute notifications).
  Muted friends' notes still show on the widget.
- Builds run from Xcode use Apple's sandbox servers; TestFlight and App Store
  builds use production. The function tries the other one if Apple says a
  token belongs there, so both work.
