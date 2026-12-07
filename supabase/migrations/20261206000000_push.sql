-- Instant notes: phones register for push notifications, and the note-push
-- Edge Function (supabase/functions/note-push) notifies the recipient when a
-- note arrives, which also refreshes their widget. Setup is in
-- supabase/PUSH.md.

-- ---------------------------------------------------------------------------
-- One row per phone. Nobody reads or writes this table directly; the app goes
-- through the functions below, the Edge Function through the service role.
-- ---------------------------------------------------------------------------

create table public.push_tokens (
  -- The phone's APNs device token, as hex.
  token text primary key check (token ~ '^[0-9a-f]{32,200}$'),
  user_id uuid not null references public.profiles (id) on delete cascade,
  -- Development builds use Apple's sandbox servers.
  sandbox boolean not null default false,
  updated_at timestamptz not null default now()
);

create index push_tokens_user_id_idx on public.push_tokens (user_id);

alter table public.push_tokens enable row level security;
revoke all on public.push_tokens from anon, authenticated;

-- Called by the app on each launch. A phone's token moves to whoever is
-- signed in on it, so a shared phone only gets the current person's notes.
create function public.register_push_token(token text, sandbox boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;

  insert into public.push_tokens (token, user_id, sandbox)
  values (lower(register_push_token.token), auth.uid(), register_push_token.sandbox)
  on conflict on constraint push_tokens_pkey do update
    set user_id = auth.uid(),
        sandbox = excluded.sandbox,
        updated_at = now();

  -- Old phones that were never signed out: keep the 10 most recent.
  delete from public.push_tokens t
  where t.user_id = auth.uid()
    and t.token not in (
      select k.token from public.push_tokens k
      where k.user_id = auth.uid()
      order by k.updated_at desc
      limit 10
    );
end;
$$;

-- Called by the app when signing out.
create function public.delete_push_token(token text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.push_tokens t
  where t.token = lower(delete_push_token.token) and t.user_id = auth.uid();
$$;

revoke execute on function public.register_push_token(text, boolean) from public, anon;
revoke execute on function public.delete_push_token(text) from public, anon;
grant execute on function public.register_push_token(text, boolean) to authenticated;
grant execute on function public.delete_push_token(text) to authenticated;

-- ---------------------------------------------------------------------------
-- For the Edge Function only: who to notify about a note, and what to say.
-- Nothing is returned if the recipient muted the sender, or the note has
-- already been hidden or expired.
-- ---------------------------------------------------------------------------

create function public.note_push_targets(message_id uuid)
returns table (token text, sandbox boolean, sender_name text, body text)
language sql
stable
security definer
set search_path = ''
as $$
  select t.token, t.sandbox, p.display_name, m.body
  from public.messages m
  join public.friendships f
    on f.user_id = m.recipient_id and f.friend_id = m.sender_id and not f.muted
  join public.profiles p on p.id = m.sender_id
  join public.push_tokens t on t.user_id = m.recipient_id
  where m.id = note_push_targets.message_id
    and m.hidden_at is null
    and m.expires_at > now();
$$;

-- Tokens Apple says are no longer valid (the app was deleted, say).
create function public.forget_push_tokens(tokens text[])
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.push_tokens t where t.token = any (forget_push_tokens.tokens);
$$;

revoke execute on function public.note_push_targets(uuid) from public, anon, authenticated;
revoke execute on function public.forget_push_tokens(text[]) from public, anon, authenticated;
grant execute on function public.note_push_targets(uuid) to service_role;
grant execute on function public.forget_push_tokens(text[]) to service_role;
