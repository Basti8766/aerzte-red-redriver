-- ÄRR Portal — initial Supabase schema
-- Apply in Supabase SQL Editor. Role names and fine-grained permissions are intentionally not defined yet.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Mitglied' check (char_length(display_name) between 1 and 40),
  discord_name text check (discord_name is null or char_length(discord_name) <= 40),
  character_name text check (character_name is null or char_length(character_name) <= 60),
  bio text check (bio is null or char_length(bio) <= 400),
  is_approved boolean not null default false,
  is_admin boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.member_presence (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  last_seen_at timestamptz not null default now()
);

create table if not exists public.forum_posts (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 3 and 120),
  body text not null check (char_length(body) between 1 and 6000),
  category text not null default 'general' check (category in ('announcements','general','questions')),
  author_id uuid not null references public.profiles(id) on delete cascade,
  pinned boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.calendar_events (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 3 and 120),
  description text check (description is null or char_length(description) <= 3000),
  location text check (location is null or char_length(location) <= 120),
  starts_at timestamptz not null,
  ends_at timestamptz,
  created_by uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  check (ends_at is null or ends_at >= starts_at)
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  body text not null default '' check (char_length(body) <= 1000),
  read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists forum_posts_created_at_idx on public.forum_posts(created_at desc);
create index if not exists calendar_events_starts_at_idx on public.calendar_events(starts_at);
create index if not exists notifications_user_created_idx on public.notifications(user_id, created_at desc);

do $$ declare t text; begin
  foreach t in array array['profiles','member_presence','forum_posts','calendar_events','notifications'] loop
    execute format('alter table public.%I enable row level security',t);
  end loop;
end $$;

-- Keep approval and administrator flags out of self-service profile updates.
create or replace function public.guard_profile_privileges()
returns trigger language plpgsql set search_path = '' as $$
begin
  if auth.uid() is not null then
    new.is_approved := old.is_approved;
    new.is_admin := old.is_admin;
  end if;
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists profiles_guard_privileges on public.profiles;
create trigger profiles_guard_privileges before update on public.profiles
for each row execute function public.guard_profile_privileges();

create or replace function public.create_profile_for_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles(id, display_name)
  values (new.id, coalesce(nullif(new.raw_user_meta_data ->> 'display_name',''), nullif(split_part(new.email,'@',1),''), 'Mitglied'))
  on conflict (id) do nothing;
  return new;
end;
$$;
revoke all on function public.create_profile_for_new_user() from public, anon, authenticated;
drop trigger if exists auth_user_profile on auth.users;
create trigger auth_user_profile after insert on auth.users
for each row execute function public.create_profile_for_new_user();

-- Stable membership check used by RLS. It reads only the server-controlled approval flag.
create or replace function public.is_approved_member()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.is_approved = true)
$$;
revoke all on function public.is_approved_member() from public, anon;
grant execute on function public.is_approved_member() to authenticated;

-- Profiles: members can see approved teammates. A pending user may read their own approval state.
drop policy if exists "profiles read self or approved team" on public.profiles;
create policy "profiles read self or approved team" on public.profiles for select to authenticated
using (id = (select auth.uid()) or (select public.is_approved_member()));
drop policy if exists "profiles update own public fields" on public.profiles;
create policy "profiles update own public fields" on public.profiles for update to authenticated
using (id = (select auth.uid()) and (select public.is_approved_member()))
with check (id = (select auth.uid()) and (select public.is_approved_member()));

-- Presence can only be written by its owner and is readable by approved members.
drop policy if exists "presence read approved team" on public.member_presence;
create policy "presence read approved team" on public.member_presence for select to authenticated using ((select public.is_approved_member()));
drop policy if exists "presence self write" on public.member_presence;
create policy "presence self write" on public.member_presence for insert to authenticated with check (user_id = (select auth.uid()) and (select public.is_approved_member()));
drop policy if exists "presence self update" on public.member_presence;
create policy "presence self update" on public.member_presence for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Forum: approved members read and publish; authors can edit/delete only their own posts.
drop policy if exists "forum read approved" on public.forum_posts;
create policy "forum read approved" on public.forum_posts for select to authenticated using ((select public.is_approved_member()));
drop policy if exists "forum create own" on public.forum_posts;
create policy "forum create own" on public.forum_posts for insert to authenticated with check (author_id = (select auth.uid()) and (select public.is_approved_member()));
drop policy if exists "forum update own" on public.forum_posts;
create policy "forum update own" on public.forum_posts for update to authenticated using (author_id = (select auth.uid()) and (select public.is_approved_member())) with check (author_id = (select auth.uid()) and (select public.is_approved_member()));
drop policy if exists "forum delete own" on public.forum_posts;
create policy "forum delete own" on public.forum_posts for delete to authenticated using (author_id = (select auth.uid()) and (select public.is_approved_member()));

-- Events: visible to approved team; creator controls edits.
drop policy if exists "events read approved" on public.calendar_events;
create policy "events read approved" on public.calendar_events for select to authenticated using ((select public.is_approved_member()));
drop policy if exists "events create own" on public.calendar_events;
create policy "events create own" on public.calendar_events for insert to authenticated with check (created_by = (select auth.uid()) and (select public.is_approved_member()));
drop policy if exists "events update own" on public.calendar_events;
create policy "events update own" on public.calendar_events for update to authenticated using (created_by = (select auth.uid()) and (select public.is_approved_member())) with check (created_by = (select auth.uid()) and (select public.is_approved_member()));
drop policy if exists "events delete own" on public.calendar_events;
create policy "events delete own" on public.calendar_events for delete to authenticated using (created_by = (select auth.uid()) and (select public.is_approved_member()));

-- Notifications: users only see/mark their own messages. No client-side notification creation.
drop policy if exists "notifications read own" on public.notifications;
create policy "notifications read own" on public.notifications for select to authenticated using (user_id = (select auth.uid()) and (select public.is_approved_member()));
drop policy if exists "notifications mark own read" on public.notifications;
create policy "notifications mark own read" on public.notifications for update to authenticated using (user_id = (select auth.uid()) and (select public.is_approved_member())) with check (user_id = (select auth.uid()) and (select public.is_approved_member()));

grant select, update on public.profiles to authenticated;
grant select, insert, update on public.member_presence to authenticated;
grant select, insert, update, delete on public.forum_posts to authenticated;
grant select, insert, update, delete on public.calendar_events to authenticated;
grant select, update on public.notifications to authenticated;
