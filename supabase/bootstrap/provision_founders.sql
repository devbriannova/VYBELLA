-- Run as the project database owner AFTER the two accounts have registered and verified email.
-- Idempotent, binds immutable Auth UUIDs; no password/account creation and no client role choice.
begin;
select private.provision_founders();
select a.display_name,a.founder_title,a.bound_user_id,u.email_confirmed_at,r.role
from private.administrator_allowlist a left join auth.users u on u.id=a.bound_user_id
left join public.user_roles r on r.user_id=a.bound_user_id;
commit;
