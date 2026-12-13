-- Apply after the six previously deployed migrations. Does not alter profiles or role bindings.
begin;
create or replace function public.is_active() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.account_status s join auth.users u on u.id=s.user_id
 where s.user_id=auth.uid() and s.status='active' and (u.email_confirmed_at is not null or u.phone_confirmed_at is not null))$$;
revoke all on function public.is_active() from public,anon;
grant execute on function public.is_active() to authenticated;
-- Founder provisioning still requires the approved verified email and immutable UUID.
-- Phone verification cannot create a role or change administrator_allowlist.
commit;
