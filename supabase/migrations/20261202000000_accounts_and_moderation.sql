-- Deleting accounts (App Store guideline 5.1.1(v)), reviewing reports
-- (guideline 1.2: act on them within 24 hours), and clearing out old data so
-- the privacy policy's retention promises hold. Moderation steps are in
-- supabase/MODERATION.md.

-- ---------------------------------------------------------------------------
-- Delete my account. Removing the login cascades through profiles to my
-- friendships, notes (sent and received), invites, blocks, widget keys and
-- reports.
-- ---------------------------------------------------------------------------

create function public.delete_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'not_signed_in' using errcode = 'P0001';
  end if;
  delete from auth.users where id = me;
end;
$$;

revoke execute on function public.delete_account() from public, anon, authenticated;
grant execute on function public.delete_account() to authenticated;

-- ---------------------------------------------------------------------------
-- Report review. Mark a report done by setting reviewed_at (and a note on
-- what was done). reports_to_review lists the open ones, oldest first; it's
-- for the dashboard only, not the app.
-- ---------------------------------------------------------------------------

alter table public.reports
  add column reviewed_at timestamptz,
  add column review_note text check (char_length(review_note) <= 500);

create view public.reports_to_review
with (security_invoker = true)
as
select
  r.id,
  r.created_at,
  r.message_body,
  r.reason,
  r.reported_id,
  p.display_name as reported_name,
  (
    select count(*) from public.reports earlier
    where earlier.reported_id = r.reported_id
  ) as reports_against_them,
  r.reporter_id
from public.reports r
left join public.profiles p on p.id = r.reported_id
where r.reviewed_at is null
order by r.created_at;

revoke all on public.reports_to_review from anon, authenticated;

-- ---------------------------------------------------------------------------
-- Daily cleanup, at 03:17 UTC:
-- - notes, a day after they expire (so within 3 days of being sent; reports
--   keep their own copy of the text)
-- - invites, 30 days after they expire
-- - reports, a year after they're reviewed
-- ---------------------------------------------------------------------------

create extension if not exists pg_cron with schema pg_catalog;

select cron.schedule(
  'within-daily-cleanup',
  '17 3 * * *',
  $$
    delete from public.messages where expires_at < now() - interval '1 day';
    delete from public.invites where expires_at < now() - interval '30 days';
    delete from public.reports where reviewed_at < now() - interval '1 year';
  $$
);
