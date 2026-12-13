begin;
-- All buckets private. Public-audience posts are accessible to authorized signed-in users, not the open internet.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('avatars','avatars',false,5242880,array['image/jpeg','image/png','image/webp']),
 ('covers','covers',false,5242880,array['image/jpeg','image/png','image/webp']),
 ('post-images','post-images',false,10485760,array['image/jpeg','image/png','image/webp']),
 ('post-videos','post-videos',false,26214400,array['video/mp4','video/webm','video/quicktime']),
 ('stories','stories',false,26214400,array['image/jpeg','image/png','image/webp','video/mp4','video/webm','video/quicktime']),
 ('chat-attachments','chat-attachments',false,26214400,array['image/jpeg','image/png','image/webp','video/mp4','video/webm','video/quicktime'])
 on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
create function public.prepare_upload(bucket_name text,object_path text,mime_type text,byte_count bigint) returns uuid language plpgsql security definer set search_path='' as $$declare u uuid;a uuid;b storage.buckets;begin
 u=private.require_active();perform private.rate_limit('upload',20);
 select * into b from storage.buckets where id=bucket_name and id in ('avatars','covers','post-images','post-videos','stories','chat-attachments');
 if not found or byte_count<1 or byte_count>b.file_size_limit or not(mime_type=any(b.allowed_mime_types)) then raise exception 'Unsupported file type or size';end if;
 if split_part(object_path,'/',1)<>u::text or object_path !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.[a-z0-9]+$' then raise exception 'Invalid owned storage path';end if;
 insert into public.asset_objects(owner_id,bucket,path,mime,bytes) values(u,bucket_name,object_path,mime_type,byte_count) returning id into a;return a;end$$;
create function public.cancel_upload(bucket_name text,object_path text) returns void language plpgsql security definer set search_path='' as $$begin
 perform private.require_active();delete from public.asset_objects where owner_id=auth.uid() and bucket=bucket_name and path=object_path and state='pending';end$$;
create policy owned_pending_upload on storage.objects for insert to authenticated with check(public.is_active() and exists(select 1 from public.asset_objects a where a.bucket=bucket_id and a.path=name and a.owner_id=auth.uid() and a.state='pending'));
create policy authorized_media_download on storage.objects for select to authenticated using(exists(select 1 from public.asset_objects a where a.bucket=bucket_id and a.path=name and public.can_view_asset(a.id)));
-- No client overwrite or delete policy. Deletion uses a trusted cleanup worker after detached DB references.
create function public.can_join_channel(topic text) returns boolean language sql stable security definer set search_path='' as $$
 select case when topic like 'conversation:%' and substring(topic from 14) ~ '^[0-9a-f-]{36}$' then public.is_member(substring(topic from 14)::uuid) when topic like 'watch:%' then public.is_active() and split_part(topic,':',2)=auth.uid()::text else false end$$;
create policy conversation_realtime_read on realtime.messages for select to authenticated using(public.can_join_channel(realtime.topic()));
create policy conversation_realtime_send on realtime.messages for insert to authenticated with check(public.can_join_channel(realtime.topic()));
-- Presence and typing are ephemeral channel events, not authority for membership or read status.
do $$declare t text;begin foreach t in array array['profiles','posts','likes','comments','follows','stories','story_views','story_reactions','conversations','conversation_members','messages','message_reactions','message_read_receipts','notifications','user_roles','account_status','platform_announcements'] loop
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename=t) then execute format('alter publication supabase_realtime add table public.%I',t);end if;
 end loop;end$$;
revoke all on function public.prepare_upload(text,text,text,bigint),public.cancel_upload(text,text),public.can_join_channel(text) from public,anon;
grant execute on function public.prepare_upload(text,text,text,bigint),public.cancel_upload(text,text),public.can_join_channel(text) to authenticated;
commit;
