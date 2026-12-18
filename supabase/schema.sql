-- All-in-One Free Tools: Supabase database schema
-- Run this entire file in Supabase Dashboard -> SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.leads (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 80),
  email text not null check (char_length(email) between 5 and 120),
  phone text not null check (char_length(phone) between 8 and 20),
  plan text not null default 'waitlist' check (plan in ('waitlist','plus','pro','biz')),
  created_at timestamptz not null default now()
);
create index if not exists leads_created_at_idx on public.leads(created_at desc);
create unique index if not exists leads_email_plan_uq on public.leads(lower(email), plan);

create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  event_key text not null check (char_length(event_key) between 1 and 80),
  created_at timestamptz not null default now()
);
create index if not exists events_created_at_idx on public.events(created_at desc);

create table if not exists public.app_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.daily_usage (
  ip_hash text not null,
  usage_date date not null,
  actions integer not null default 0 check (actions >= 0),
  primary key (ip_hash, usage_date)
);

alter table public.leads enable row level security;
alter table public.events enable row level security;
alter table public.app_admins enable row level security;
alter table public.daily_usage enable row level security;

-- Public users may register for a plan waitlist; they cannot read or delete leads.
drop policy if exists "public can register waitlist" on public.leads;
create policy "public can register waitlist" on public.leads for insert to anon, authenticated with check (true);
drop policy if exists "admins read waitlist" on public.leads;
create policy "admins read waitlist" on public.leads for select to authenticated
using (exists (select 1 from public.app_admins a where a.user_id = auth.uid()));

-- Public usage events are insert-only. Only approved admins can inspect them.
drop policy if exists "public can log events" on public.events;
create policy "public can log events" on public.events for insert to anon, authenticated with check (true);
drop policy if exists "admins read events" on public.events;
create policy "admins read events" on public.events for select to authenticated
using (exists (select 1 from public.app_admins a where a.user_id = auth.uid()));

-- Admin membership is never self-service. Add the owner manually using SQL below.
drop policy if exists "admins can view own membership" on public.app_admins;
create policy "admins can view own membership" on public.app_admins for select to authenticated using (user_id = auth.uid());

-- Quota table is private: no anon/authenticated table access.
revoke all on public.daily_usage from anon, authenticated;
revoke all on public.app_admins from anon;
revoke all on public.leads from anon;
revoke all on public.events from anon;
grant insert on public.leads to anon, authenticated;
grant select on public.leads to authenticated;
grant insert on public.events to anon, authenticated;
grant select on public.events to authenticated;
grant select on public.app_admins to authenticated;

-- Atomic quota operation. Only the Edge Function service role may execute it.
create or replace function public.consume_daily_action(p_ip_hash text, p_usage_date date, p_count integer)
returns table(allowed boolean, remaining integer)
language plpgsql security definer set search_path = public
as $$
declare current_actions integer;
begin
  if p_ip_hash is null or length(p_ip_hash) <> 64 or p_count is null or p_count < 1 or p_count > 5 then
    raise exception 'Invalid quota request';
  end if;
  delete from public.daily_usage where usage_date < p_usage_date - 7;
  insert into public.daily_usage(ip_hash, usage_date, actions)
  values (p_ip_hash, p_usage_date, p_count)
  on conflict (ip_hash, usage_date) do update
    set actions = public.daily_usage.actions + excluded.actions
    where public.daily_usage.actions + excluded.actions <= 5
  returning actions into current_actions;
  if found then
    return query select true, greatest(0, 5-current_actions);
  else
    select actions into current_actions from public.daily_usage
      where ip_hash=p_ip_hash and usage_date=p_usage_date;
    return query select false, greatest(0, 5-coalesce(current_actions,0));
  end if;
end; $$;
revoke all on function public.consume_daily_action(text,date,integer) from public, anon, authenticated;
grant execute on function public.consume_daily_action(text,date,integer) to service_role;

-- ADMIN SETUP: after creating the owner account in Authentication -> Users,
-- copy that user's UUID and run the following (replace the UUID):
-- insert into public.app_admins(user_id) values ('YOUR_AUTH_USER_UUID');
