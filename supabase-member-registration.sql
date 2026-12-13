-- PENSAWATICO member self-registration migration
-- Run once in Supabase SQL Editor after supabase-setup.sql.
create table if not exists public.pensawatico_member_registrations (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (length(trim(full_name)) > 0),
  email text not null,
  phone text not null default '',
  ministry text not null default '',
  notes text not null default '',
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  submitted_at timestamptz not null default now()
);

alter table public.pensawatico_member_registrations enable row level security;
revoke all on public.pensawatico_member_registrations from anon, authenticated;
grant select, insert, update on public.pensawatico_member_registrations to authenticated;

drop policy if exists "Applicants can submit their own registration" on public.pensawatico_member_registrations;
create policy "Applicants can submit their own registration"
  on public.pensawatico_member_registrations for insert to authenticated
  with check ((select auth.uid()) = user_id and status = 'pending');

drop policy if exists "Applicants and admins can view registrations" on public.pensawatico_member_registrations;
create policy "Applicants and admins can view registrations"
  on public.pensawatico_member_registrations for select to authenticated
  using ((select auth.uid()) = user_id or (select public.pensawatico_is_admin()));

drop policy if exists "Church admins can review registrations" on public.pensawatico_member_registrations;
create policy "Church admins can review registrations"
  on public.pensawatico_member_registrations for update to authenticated
  using ((select public.pensawatico_is_admin()))
  with check ((select public.pensawatico_is_admin()));

create index if not exists pensawatico_registrations_status_submitted_idx
  on public.pensawatico_member_registrations (status, submitted_at);

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'pensawatico_member_registrations'
  ) then
    alter publication supabase_realtime add table public.pensawatico_member_registrations;
  end if;
end $$;

notify pgrst, 'reload schema';
