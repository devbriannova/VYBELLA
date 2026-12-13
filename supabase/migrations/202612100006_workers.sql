begin;
-- Queue access only for trusted Edge workers. No secret-bearing configuration in public tables.
create function public.worker_jobs(kind text) returns jsonb language plpgsql security definer set search_path='' as $$declare result jsonb;begin
 if auth.role()<>'service_role' then raise exception 'Service worker required';end if;
 if kind='push' then select coalesce(jsonb_agg(jsonb_build_object('jobId',o.id,'notification',to_jsonb(n))),'[]') into result from (select * from private.push_outbox where sent_at is null and attempts<5 order by created_at limit 50)o join public.notifications n on n.id=o.notification_id;
 elsif kind='cleanup' then
 delete from public.asset_objects a where (a.state='pending' and a.created_at<now()-interval '24 hours') or
 (a.state='attached' and not exists(select 1 from public.post_media where asset_id=a.id) and not exists(select 1 from public.story_media where asset_id=a.id) and not exists(select 1 from public.message_media where asset_id=a.id) and not exists(select 1 from public.profiles where photo_url='sb://'||a.bucket||'/'||a.path or cover_url='sb://'||a.bucket||'/'||a.path));
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select * from private.media_cleanup_queue order by created_at limit 100)q;
 elsif kind='deletions' then select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select * from private.account_deletion_queue limit 20)q;
 else raise exception 'Invalid worker';end if;return result;end$$;
create function public.worker_ack(kind text,job_id uuid,error_text text default null) returns void language plpgsql security definer set search_path='' as $$begin
 if auth.role()<>'service_role' then raise exception 'Service worker required';end if;
 if kind='push' then update private.push_outbox set attempts=attempts+1,last_error=left(error_text,300),sent_at=case when error_text is null then now() else null end where id=job_id;
 elsif kind='cleanup' then if error_text is null then delete from private.media_cleanup_queue where id=job_id;end if;
 elsif kind='deletions' then if error_text is null then delete from private.account_deletion_queue where user_id=job_id;end if;
 end if;end$$;
-- Expired and removed story/message attachments become cleanup candidates; never delete linked active media.
create function public.worker_expire_content() returns void language plpgsql security definer set search_path='' as $$begin
 if auth.role()<>'service_role' then raise exception 'Service worker required';end if;
 delete from public.story_media where story_id in(select id from public.stories where expires_at<now() or removed);
 delete from public.post_media where post_id in(select id from public.posts where removed);
 delete from public.message_media where message_id in(select id from public.messages where deleted);
 delete from private.operation_limits where window_start<now()-interval '1 day';end$$;
revoke all on function public.worker_jobs(text),public.worker_ack(text,uuid,text),public.worker_expire_content() from public,anon,authenticated;
grant execute on function public.worker_jobs(text),public.worker_ack(text,uuid,text),public.worker_expire_content() to service_role;
grant all on all tables in schema public to service_role;
grant usage on schema public,private to service_role;
commit;
