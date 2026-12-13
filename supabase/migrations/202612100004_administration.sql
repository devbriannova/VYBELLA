begin;
create function public.administrator_operation(op text,data jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid;t uuid;r public.reports;result jsonb;reason text;begin
 u=private.require_admin();perform private.rate_limit('admin',60);t=nullif(data->>'targetId','')::uuid;
 case op
 when 'statistics' then
 select jsonb_build_object('totalUsers',(select count(*) from auth.users),
 'activeUsers',(select count(distinct user_id) from public.user_sessions where last_seen_at>now()-interval '30 days'),
 'newToday',(select count(*) from auth.users where created_at>=date_trunc('day',now())),
 'newWeek',(select count(*) from auth.users where created_at>now()-interval '7 days'),
 'newMonth',(select count(*) from auth.users where created_at>now()-interval '30 days'),
 'posts',(select count(*) from public.posts where not removed),'comments',(select count(*) from public.comments where not removed),
 'likes',(select count(*) from public.likes),'stories',(select count(*) from public.stories where not removed and expires_at>now()),
 'conversations',(select count(*) from public.conversations),'messages',(select count(*) from public.messages where not deleted),
 'pendingReports',(select count(*) from public.reports where status='pending'),
 'pendingPush',(select count(*) from private.push_outbox where sent_at is null),
 'pendingCleanup',(select count(*) from private.media_cleanup_queue),
 'growth',coalesce((select jsonb_agg(jsonb_build_object('date',d.day::date,'registrations',(select count(*) from auth.users where created_at>=d.day and created_at<d.day+interval '1 day'),
 'posts',(select count(*) from public.posts where created_at>=d.day and created_at<d.day+interval '1 day'),
 'comments',(select count(*) from public.comments where created_at>=d.day and created_at<d.day+interval '1 day'),
 'likes',(select count(*) from public.likes where created_at>=d.day and created_at<d.day+interval '1 day')) order by d.day)
 from generate_series(date_trunc('day',now())-interval '29 days',date_trunc('day',now()),interval '1 day') d(day)),'[]')) into result;
 when 'users' then select jsonb_build_object('items',coalesce(jsonb_agg(to_jsonb(q)),'[]')) into result from (
 select p.id,p.name,p.username,a.email,s.status,s.reason,p.created_at,(select max(last_seen_at) from public.user_sessions where user_id=p.id) as last_seen_at,
 (select count(*) from public.reports where target_id=p.id and status='pending') as pending_reports
 from public.profiles p join auth.users a on a.id=p.id join public.account_status s on s.user_id=p.id
 where coalesce(data->>'search','')='' or p.username ilike '%'||left(data->>'search',100)||'%' or p.name ilike '%'||left(data->>'search',100)||'%' or a.email ilike '%'||left(data->>'search',100)||'%'
 order by p.created_at desc,p.id desc limit 50 offset least(greatest(coalesce((data->>'offset')::integer,0),0),100000))q;
 when 'suspend','restore' then
 reason=btrim(coalesce(data->>'reason',''));if length(reason) not between 1 and 500 then raise exception 'A reason is required';end if;
 if exists(select 1 from private.administrator_allowlist where bound_user_id=t) then raise exception 'Founder accounts require operator-controlled role and status changes';end if;
 update public.account_status set status=case when op='suspend' then 'suspended' else 'active' end,reason=reason,updated_at=now() where user_id=t;
 if not found then raise exception 'Account not found';end if;
 insert into public.moderation_actions(administrator_id,target_id,action,reason) values(u,t,op,reason);result='{}';
 when 'reports' then select jsonb_build_object('items',coalesce(jsonb_agg(to_jsonb(q)),'[]')) into result from (
 select r.*,p.text as post_text,c.text as comment_text,s.text as story_text from public.reports r
 left join public.posts p on p.id=r.post_id left join public.comments c on c.id=r.comment_id left join public.stories s on s.id=r.story_id
 where r.status=coalesce(data->>'status','pending') order by r.created_at limit 50 offset least(greatest(coalesce((data->>'offset')::int,0),0),100000))q;
 when 'resolveReport' then
 select * into r from public.reports where id=(data->>'reportId')::uuid and status='pending' for update;
 if not found then raise exception 'Pending report not found';end if;
 reason=btrim(coalesce(data->>'note',''));if length(reason) not between 1 and 500 then raise exception 'Moderation reason required';end if;
 if data->>'action'='remove' then
 update public.posts set removed=true where id=r.post_id;update public.comments set removed=true where id=r.comment_id;update public.stories set removed=true where id=r.story_id;
 -- Only the specifically reported message is actionable. No administrator-wide message SELECT bypass.
 update public.messages set deleted=true,text='' where id=r.message_id;
 update public.reports set status='resolved' where id=r.id;
 elsif data->>'action'='dismiss' then update public.reports set status='dismissed' where id=r.id;
 else raise exception 'Invalid report decision';end if;
 insert into public.content_moderation(report_id,administrator_id,action,reason) values(r.id,u,data->>'action',reason);
 t=r.id;result='{}';
 when 'announcement' then
 insert into public.platform_announcements(administrator_id,text) values(u,btrim(data->>'text')) returning id into t;
 insert into public.notifications(user_id,actor_id,type,text) select id,u,'system',btrim(data->>'text') from public.profiles p
 where exists(select 1 from public.account_status where user_id=p.id and status='active') and not exists(select 1 from public.notification_preferences where user_id=p.id and preferences->>'system'='false');result=jsonb_build_object('id',t);
 when 'configuration' then
 if data->>'key' not in ('maintenance_notice','community_guidelines_url','support_url') then raise exception 'Setting is not client-manageable';end if;
 if length((data->'value')::text)>2000 then raise exception 'Setting too large';end if;
 insert into public.application_configuration(key,value) values(data->>'key',data->'value') on conflict(key) do update set value=excluded.value,updated_at=now();result='{}';
 when 'audit' then select jsonb_build_object('items',coalesce(jsonb_agg(to_jsonb(q)),'[]')) into result from(select * from public.administrator_audit_logs order by created_at desc limit 100)q;
 else raise exception 'Unknown administrator operation';end case;
 insert into public.administrator_audit_logs(administrator_id,action,target_id,details) values(u,op,t,jsonb_build_object('reason',data->>'reason','note',data->>'note','key',data->>'key','reportId',data->>'reportId'));
 return result;end$$;
revoke all on function public.administrator_operation(text,jsonb) from public,anon;
grant execute on function public.administrator_operation(text,jsonb) to authenticated;
commit;
