begin;
create function public.is_active() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.account_status s join auth.users u on u.id=s.user_id where s.user_id=auth.uid() and s.status='active' and u.email_confirmed_at is not null)$$;
create function public.is_administrator() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_active() and exists(select 1 from public.user_roles r join private.administrator_allowlist a on a.bound_user_id=r.user_id where r.user_id=auth.uid() and r.role='super_admin')$$;
create function public.is_blocked(a uuid,b uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.blocked_users where (user_id=a and target_id=b) or(user_id=b and target_id=a))$$;
create function public.can_view_content(owner uuid,audience text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_active() and not public.is_blocked(owner,auth.uid()) and (owner=auth.uid() or audience='public' or (audience='followers' and exists(select 1 from public.follows where follower_id=auth.uid() and following_id=owner and status='accepted')))$$;
create function public.can_view_post(p uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.posts where id=p and not removed and public.can_view_content(author_id,audience))$$;
create function public.can_view_story(s uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.stories where id=s and not removed and expires_at>now() and public.can_view_content(author_id,audience))$$;
create function public.is_member(c uuid) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_active() and exists(select 1 from public.conversation_members where conversation_id=c and user_id=auth.uid())$$;
create function public.can_view_asset(a uuid) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_active() and exists(select 1 from public.asset_objects o where o.id=a and (
 o.owner_id=auth.uid() or exists(select 1 from public.post_media m where m.asset_id=o.id and public.can_view_post(m.post_id))
 or exists(select 1 from public.story_media m where m.asset_id=o.id and public.can_view_story(m.story_id))
 or exists(select 1 from public.message_media mm join public.messages m on m.id=mm.message_id where mm.asset_id=o.id and not m.deleted and public.is_member(m.conversation_id))
 or exists(select 1 from public.profiles p where (p.photo_url='sb://' ||o.bucket||'/'||o.path or p.cover_url='sb://'||o.bucket||'/'||o.path) and not public.is_blocked(p.id,auth.uid()))))$$;
create function private.require_active() returns uuid language plpgsql security definer set search_path='' as $$begin
 if not public.is_active() then raise exception 'Verified active account required' using errcode='42501';end if;return auth.uid();end$$;
create function private.require_admin() returns uuid language plpgsql security definer set search_path='' as $$begin
 if not public.is_administrator() then raise exception 'Administrator authorization required' using errcode='42501';end if;return auth.uid();end$$;
create function private.rate_limit(op text,max_count integer) returns void language plpgsql security definer set search_path='' as $$declare v integer;begin
 insert into private.operation_limits values(auth.uid(),op,date_trunc('minute',now()),1)
 on conflict(user_id,action,window_start) do update set n=private.operation_limits.n+1 returning n into v;
 if v>max_count then raise exception 'Rate limit exceeded';end if;end$$;
-- Default-deny all application tables. Clients never receive unrestricted table writes.
revoke all on all tables in schema public from anon,authenticated;
do $$declare t text;begin for t in select tablename from pg_tables where schemaname='public' loop
 execute format('alter table public.%I enable row level security',t);
 execute format('grant select on public.%I to authenticated',t);
 end loop;end$$;
create policy read_profiles on public.profiles for select to authenticated using(public.is_active() and not public.is_blocked(id,auth.uid()));
create policy own_settings on public.user_settings for select to authenticated using(user_id=auth.uid() and public.is_active());
create policy own_role on public.user_roles for select to authenticated using(user_id=auth.uid() and public.is_active());
create policy read_interests on public.user_interests for select to authenticated using(public.is_active() and not public.is_blocked(user_id,auth.uid()));
create policy own_status on public.account_status for select to authenticated using(user_id=auth.uid() or public.is_administrator());
create policy own_sessions on public.user_sessions for select to authenticated using(user_id=auth.uid() and public.is_active());
create policy read_posts on public.posts for select to authenticated using(not removed and public.can_view_content(author_id,audience));
create policy read_post_media on public.post_media for select to authenticated using(public.can_view_post(post_id));
create policy read_assets on public.asset_objects for select to authenticated using(public.can_view_asset(id));
create policy read_likes on public.likes for select to authenticated using(public.can_view_post(post_id));
create policy read_comments on public.comments for select to authenticated using(not removed and public.can_view_post(post_id));
create policy read_comment_likes on public.comment_likes for select to authenticated using(exists(select 1 from public.comments c where c.id=comment_id));
create policy read_reposts on public.reposts for select to authenticated using(public.can_view_post(post_id));
create policy own_bookmarks on public.bookmarks for select to authenticated using(user_id=auth.uid() and public.can_view_post(post_id));
create policy read_follows on public.follows for select to authenticated using(public.is_active() and not public.is_blocked(follower_id,auth.uid()) and not public.is_blocked(following_id,auth.uid()) and (status='accepted' or follower_id=auth.uid() or following_id=auth.uid()));
create policy read_hashtags on public.hashtags for select to authenticated using(public.is_active());
create policy read_post_hashtags on public.post_hashtags for select to authenticated using(public.can_view_post(post_id));
create policy read_mentions on public.mentions for select to authenticated using(public.can_view_post(post_id));
create policy read_stories on public.stories for select to authenticated using(public.can_view_story(id));
create policy read_story_media on public.story_media for select to authenticated using(public.can_view_story(story_id));
create policy read_story_views on public.story_views for select to authenticated using(public.can_view_story(story_id) and (user_id=auth.uid() or exists(select 1 from public.stories s where s.id=story_id and s.author_id=auth.uid())));
create policy read_story_reactions on public.story_reactions for select to authenticated using(public.can_view_story(story_id));
create policy read_conversations on public.conversations for select to authenticated using(public.is_member(id));
create policy read_members on public.conversation_members for select to authenticated using(public.is_member(conversation_id));
create policy read_messages on public.messages for select to authenticated using(public.is_member(conversation_id));
create policy read_message_media on public.message_media for select to authenticated using(exists(select 1 from public.messages m where m.id=message_id and not m.deleted));
create policy read_message_reactions on public.message_reactions for select to authenticated using(exists(select 1 from public.messages m where m.id=message_id));
create policy read_receipts on public.message_read_receipts for select to authenticated using(exists(select 1 from public.messages m where m.id=message_id));
create policy own_notifications on public.notifications for select to authenticated using(user_id=auth.uid() and public.is_active());
create policy own_notification_preferences on public.notification_preferences for select to authenticated using(user_id=auth.uid() and public.is_active());
create policy own_device_tokens on public.device_tokens for select to authenticated using(user_id=auth.uid() and public.is_active());
create policy own_search_history on public.search_history for select to authenticated using(user_id=auth.uid() and public.is_active());
create policy read_reports on public.reports for select to authenticated using(public.is_active() and (reporter_id=auth.uid() or public.is_administrator()));
create policy own_blocks on public.blocked_users for select to authenticated using(user_id=auth.uid() and public.is_active());
create policy own_mutes on public.muted_users for select to authenticated using(user_id=auth.uid() and public.is_active());
create policy admin_moderation on public.content_moderation for select to authenticated using(public.is_administrator());
create policy admin_actions on public.moderation_actions for select to authenticated using(public.is_administrator());
create policy admin_audit on public.administrator_audit_logs for select to authenticated using(public.is_administrator());
create policy read_configuration on public.application_configuration for select to authenticated using(public.is_active());
create policy read_announcements on public.platform_announcements for select to authenticated using(public.is_active());
create function private.immutable_audit() returns trigger language plpgsql set search_path='' as $$begin raise exception 'Audit entries are append-only';end$$;
create trigger audit_immutable before update or delete on public.administrator_audit_logs for each row execute function private.immutable_audit();
create function private.provision_founders() returns jsonb language plpgsql security definer set search_path='' as $$
declare a record;u record;n integer:=0;begin
 for a in select * from private.administrator_allowlist for update loop
 select id,email_confirmed_at into u from auth.users where lower(email)=a.email;
 if found and u.email_confirmed_at is not null then
 if a.bound_user_id is not null and a.bound_user_id<>u.id then raise exception 'Founder identity already bound; manual identity review required';end if;
 update private.administrator_allowlist set bound_user_id=u.id where email=a.email;
 insert into public.user_roles(user_id,role) values(u.id,'super_admin') on conflict do nothing;
 insert into public.administrator_audit_logs(administrator_id,action,target_id,details)
 select null,'founder_provisioned',u.id,jsonb_build_object('identity',a.display_name) where a.bound_user_id is null;n:=n+1;
 end if;end loop;return jsonb_build_object('verified_bound_founders',n);end$$;
-- Invoke ONLY from the database owner SQL editor or a trusted backend process.
revoke all on function private.provision_founders() from public,anon,authenticated;
grant usage on schema private to service_role;
grant execute on function private.provision_founders() to service_role;
revoke all on all functions in schema private from public,anon,authenticated;
-- Safe boolean authorization helpers, not privileged mutation entry points.
revoke all on all functions in schema public from public,anon;
grant execute on function public.is_active(),public.is_administrator(),public.is_blocked(uuid,uuid),public.can_view_content(uuid,text),public.can_view_post(uuid),public.can_view_story(uuid),public.is_member(uuid),public.can_view_asset(uuid) to authenticated;
commit;
