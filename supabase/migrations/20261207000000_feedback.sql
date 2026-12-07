-- Feedback from the app: ideas and problems, and requests for traditions or
-- quotes to add. Anyone signed in can send it; only the project owner can
-- read it (dashboard, SQL Editor, or the emails from report-alert).
--
-- Read it: select * from feedback_inbox;
-- Mark one done: update feedback set read_at = now() where id = '…';

create table public.feedback (
  id uuid primary key default gen_random_uuid(),
  -- Kept, without the name, if the account is deleted.
  user_id uuid default auth.uid()
    references public.profiles (id) on delete set null,
  kind text not null check (kind in ('feedback', 'tradition')),
  message text not null
    check (char_length(btrim(message)) between 1 and 2000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create index feedback_unread_idx on public.feedback (created_at)
  where read_at is null;

alter table public.feedback enable row level security;

-- Send only, as yourself. Nobody can read feedback back through the API:
-- there's no select policy, so the app can't list anyone's, even their own.
revoke all on public.feedback from anon, authenticated;
grant insert (kind, message) on public.feedback to authenticated;

create policy "Send feedback as yourself"
on public.feedback for insert to authenticated
with check (user_id = (select auth.uid()));

-- A generous cap, so a stuck button (or anyone scripting it) can't flood the
-- inbox: 20 a day per person.
create function public.limit_feedback()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (
    select count(*) from public.feedback f
    where f.user_id = new.user_id
      and f.created_at > now() - interval '1 day'
  ) >= 20 then
    raise exception 'feedback_limit';
  end if;
  return new;
end;
$$;

revoke all on function public.limit_feedback() from public, anon, authenticated;

create trigger limit_feedback
before insert on public.feedback
for each row execute function public.limit_feedback();

-- Newest first, with who sent it so you can reply.
create view public.feedback_inbox
with (security_invoker = true)
as
select
  f.created_at,
  f.kind,
  f.message,
  p.display_name as from_name,
  u.email as from_email,
  f.read_at,
  f.id
from public.feedback f
left join public.profiles p on p.id = f.user_id
left join auth.users u on u.id = f.user_id
order by f.read_at is not null, f.created_at desc;

revoke all on public.feedback_inbox from anon, authenticated;
