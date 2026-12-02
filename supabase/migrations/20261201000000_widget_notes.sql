-- Notes on the widget: the widget extension fetches the newest note sent to
-- me without the app running. It can't share the app's login (refreshing it
-- from two processes would sign the app out), so each install gets its own
-- random widget key that can do exactly one thing: read my current note.

-- ---------------------------------------------------------------------------
-- Widget keys. Only hashes are stored, so a database leak reveals no keys.
-- No policies or grants: the functions below are the only way in.
-- ---------------------------------------------------------------------------

create table public.widget_keys (
  key_hash bytea primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);

create index widget_keys_user_id_idx on public.widget_keys (user_id, created_at desc);

alter table public.widget_keys enable row level security;
revoke all on public.widget_keys from anon, authenticated;

-- The note my widget should show: the newest unexpired, unhidden note from a
-- friend I still allow on my widget. Unfriending and blocking remove the
-- friendship, so they hide notes too.
create function public.current_note(recipient uuid)
returns table (
  id uuid,
  sender_id uuid,
  sender_name text,
  body text,
  created_at timestamptz,
  expires_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select m.id, m.sender_id, p.display_name, m.body, m.created_at, m.expires_at
  from public.messages m
  join public.friendships f
    on f.user_id = m.recipient_id and f.friend_id = m.sender_id and f.show_on_widget
  join public.profiles p on p.id = m.sender_id
  where m.recipient_id = recipient
    and m.expires_at > now()
    and m.hidden_at is null
  order by m.created_at desc
  limit 1;
$$;

-- For the app.
create function public.my_note()
returns table (
  id uuid,
  sender_id uuid,
  sender_name text,
  body text,
  created_at timestamptz,
  expires_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select * from public.current_note(auth.uid());
$$;

-- For the widget, which has no login, only its key.
create function public.widget_note(widget_key text)
returns table (
  id uuid,
  sender_id uuid,
  sender_name text,
  body text,
  created_at timestamptz,
  expires_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select n.*
  from public.widget_keys k
  cross join lateral public.current_note(k.user_id) n
  where k.key_hash = extensions.digest(widget_key, 'sha256');
$$;

-- Returns a new 64-character key for this install. Keeps the five newest per
-- person (roughly one per device), so old installs stop working over time.
create function public.create_widget_key()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  new_key text := encode(extensions.gen_random_bytes(32), 'hex');
begin
  if me is null then
    raise exception 'not_signed_in' using errcode = 'P0001';
  end if;
  insert into public.widget_keys (key_hash, user_id)
  values (extensions.digest(new_key, 'sha256'), me);
  delete from public.widget_keys
  where user_id = me
    and key_hash not in (
      select key_hash from public.widget_keys
      where user_id = me
      order by created_at desc
      limit 5
    );
  return new_key;
end;
$$;

-- Called on sign out, so the widget stops showing my notes.
create function public.delete_widget_key(widget_key text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.widget_keys
  where key_hash = extensions.digest(widget_key, 'sha256')
    and user_id = auth.uid();
$$;

-- ---------------------------------------------------------------------------
-- A friend can send me at most 10 notes a day, so nobody can flood a widget.
-- ---------------------------------------------------------------------------

create function public.limit_notes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (
    select count(*) from public.messages
    where sender_id = new.sender_id
      and recipient_id = new.recipient_id
      and created_at > now() - interval '24 hours'
  ) >= 10 then
    raise exception 'too_many_notes' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger limit_notes
before insert on public.messages
for each row execute function public.limit_notes();

-- ---------------------------------------------------------------------------
-- Who can call what.
-- ---------------------------------------------------------------------------

revoke execute on function
  public.current_note(uuid), public.my_note(), public.widget_note(text),
  public.create_widget_key(), public.delete_widget_key(text), public.limit_notes()
from public, anon, authenticated;

grant execute on function
  public.my_note(), public.create_widget_key(), public.delete_widget_key(text)
to authenticated;

-- The widget calls this with only the publishable key; the widget key is the
-- secret.
grant execute on function public.widget_note(text) to anon, authenticated;
