begin;
create function public.administrator_badge(u uuid) returns text language sql stable security definer set search_path='' as $$
 select a.founder_title from private.administrator_allowlist a join public.user_roles r on r.user_id=a.bound_user_id where a.bound_user_id=u and public.is_active()$$;
create function public.profile_json(p public.profiles) returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object('id',p.id,'username',coalesce(p.username,'member'),'name',p.name,'bio',p.bio,'photoUrl',p.photo_url,'coverUrl',p.cover_url,
 'private',p.private,'discoverable',p.discoverable,'onboardingComplete',p.onboarding_complete,'profileComplete',p.profile_complete,
 'createdAt',p.created_at,'updatedAt',p.updated_at,'administratorTitle',public.administrator_badge(p.id),
 'interests',coalesce((select jsonb_agg(interest) from public.user_interests where user_id=p.id),'[]'),
 'notificationPrefs',coalesce((select preferences from public.notification_preferences where user_id=p.id),'{}'),
 'postCount',(select count(*) from public.posts where author_id=p.id),
 'followerCount',(select count(*) from public.follows where following_id=p.id and status='accepted'),
 'followingCount',(select count(*) from public.follows where follower_id=p.id and status='accepted'))$$;
create function public.media_json(a public.asset_objects,t text) returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object('url','sb://'||a.bucket||'/'||a.path,'type',t,'contentType',a.mime,'assetId',a.id)$$;
create function public.post_json(p public.posts) returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object('id',p.id,'authorId',p.author_id,'text',p.text,'audience',p.audience,'createdAt',p.created_at,
 'createdAtMs',floor(extract(epoch from p.created_at)*1000)::bigint,'updatedAt',p.updated_at,
 'likeCount',(select count(*) from public.likes where post_id=p.id),'commentCount',(select count(*) from public.comments where post_id=p.id),
 'repostCount',(select count(*) from public.reposts where post_id=p.id),'tags',coalesce((select jsonb_agg(h.tag) from public.post_hashtags ph join public.hashtags h on h.id=ph.hashtag_id where ph.post_id=p.id),'[]'),
 'media',coalesce((select jsonb_agg(public.media_json(a,m.type)||jsonb_build_object('postId',p.id) order by m.position) from public.post_media m join public.asset_objects a on a.id=m.asset_id where m.post_id=p.id),'[]'))$$;
create function public.social_read(kind text,args jsonb default '{}') returns jsonb language plpgsql security invoker set search_path='' as $$
declare result jsonb;u uuid:=auth.uid();c uuid;begin
 if not public.is_active() then raise exception 'Verified active account required' using errcode='42501';end if;
 case kind
 when 'profile' then select public.profile_json(p) into result from public.profiles p where id=(args->>'id')::uuid;return result;
 when 'users' then select coalesce(jsonb_agg(public.profile_json(p)),'[]') into result from (select * from public.profiles where discoverable and profile_complete and (coalesce(args->>'search','')='' or username ilike replace(replace(args->>'search','%',''), '_','\_')||'%') order by username limit 30) p;
 when 'posts','timeline' then select coalesce(jsonb_agg(public.post_json(p) order by p.created_at desc,p.id desc),'[]') into result from (
 select p.* from public.posts p where (args->>'author' is null or author_id=(args->>'author')::uuid)
 and (args->>'tag' is null or exists(select 1 from public.post_hashtags ph join public.hashtags h on h.id=ph.hashtag_id where ph.post_id=p.id and h.tag=lower(args->>'tag')))
 and (coalesce((args->>'following')::boolean,false)=false or author_id=u or exists(select 1 from public.follows where follower_id=u and following_id=author_id and status='accepted'))
 and not exists(select 1 from public.muted_users where user_id=u and target_id=author_id)
 order by created_at desc,id desc limit 30) p;
 when 'stories' then select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'authorId',s.author_id,'text',s.text,'audience',s.audience,'createdAt',s.created_at,'expiresAt',s.expires_at,
 'media',coalesce((select jsonb_agg(public.media_json(a,m.type)||jsonb_build_object('storyId',s.id) order by m.position) from public.story_media m join public.asset_objects a on a.id=m.asset_id where m.story_id=s.id),'[]')) order by s.created_at desc),'[]') into result from public.stories s;
 when 'conversations' then select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'title',c.title,'kind',c.kind,'updatedAt',c.updated_at,
 'members',coalesce((select jsonb_agg(user_id) from public.conversation_members where conversation_id=c.id),'[]'),
 'deliveredAt',coalesce((select jsonb_object_agg(user_id,delivered_at) from public.conversation_members where conversation_id=c.id and delivered_at is not null),'{}'),
 'readAt',coalesce((select jsonb_object_agg(user_id,read_at) from public.conversation_members where conversation_id=c.id and read_at is not null),'{}'),
 'lastText',coalesce((select case when deleted then 'Message deleted' else text end from public.messages where conversation_id=c.id order by created_at desc limit 1),'')) order by c.updated_at desc),'[]') into result from public.conversations c;
 when 'messages' then c=(args->>'conversationId')::uuid;
 select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'authorId',m.author_id,'conversationId',m.conversation_id,'text',case when m.deleted then 'Message deleted' else m.text end,'deleted',m.deleted,'createdAt',m.created_at,
 'media',(select public.media_json(a,mm.type)||jsonb_build_object('conversationId',c) from public.message_media mm join public.asset_objects a on a.id=mm.asset_id where mm.message_id=m.id limit 1)) order by m.created_at desc,m.id desc),'[]') into result from (select * from public.messages where conversation_id=c order by created_at desc,id desc limit 100) m;
 when 'comments' then select coalesce(jsonb_agg(jsonb_build_object('id',id,'authorId',author_id,'text',text,'createdAt',created_at) order by created_at),'[]') into result from public.comments where post_id=(args->>'postId')::uuid;
 when 'likes' then select coalesce(jsonb_agg(jsonb_build_object('id',user_id)),'[]') into result from public.likes where post_id=(args->>'postId')::uuid;
 when 'following','followers','followRequests' then
 select coalesce(jsonb_agg(jsonb_build_object('id',case when kind='following' then following_id else follower_id end)),'[]') into result from public.follows where
 (case when kind='following' then follower_id=(args->>'userId')::uuid else following_id=(args->>'userId')::uuid end) and status=case when kind='followRequests' then 'pending' else 'accepted' end;
 when 'bookmarks' then if (args->>'userId')::uuid<>u then raise exception 'Forbidden';end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',b.post_id,'text',p.text)),'[]') into result from public.bookmarks b join public.posts p on p.id=b.post_id where b.user_id=u;
 when 'blocked' then select coalesce(jsonb_agg(jsonb_build_object('id',target_id)),'[]') into result from public.blocked_users where user_id=u;
 when 'muted' then select coalesce(jsonb_agg(jsonb_build_object('id',target_id)),'[]') into result from public.muted_users where user_id=u;
 when 'notifications' then select coalesce(jsonb_agg(to_jsonb(n)||jsonb_build_object('actorId',n.actor_id,'postId',n.post_id,'storyId',n.story_id,'conversationId',n.conversation_id,'createdAt',n.created_at) order by created_at desc),'[]') into result from (select * from public.notifications where user_id=u order by created_at desc limit 100) n;
 else raise exception 'Unknown read operation';end case;return result;end$$;
create function private.notify(recipient uuid,actor uuid,kind text,body text,p uuid default null,s uuid default null,c uuid default null) returns void language plpgsql security definer set search_path='' as $$begin
 if recipient=actor or public.is_blocked(recipient,actor) or exists(select 1 from public.notification_preferences where user_id=recipient and preferences->>kind='false') then return;end if;
 insert into public.notifications(user_id,actor_id,type,text,post_id,story_id,conversation_id) values(recipient,actor,kind,body,p,s,c);end$$;
create function private.enqueue_push() returns trigger language plpgsql security definer set search_path='' as $$begin
 insert into private.push_outbox(notification_id) values(new.id);return new;end$$;
create trigger notification_push after insert on public.notifications for each row execute function private.enqueue_push();
create function private.queue_asset_cleanup() returns trigger language plpgsql security definer set search_path='' as $$begin
 insert into private.media_cleanup_queue(bucket,path) values(old.bucket,old.path) on conflict do nothing;return old;end$$;
create trigger asset_cleanup after delete on public.asset_objects for each row execute function private.queue_asset_cleanup();
create function private.attach_media(owner uuid,media jsonb,p uuid default null,s uuid default null,m uuid default null) returns void language plpgsql security definer set search_path='' as $$
declare item jsonb;a public.asset_objects;i integer:=0;begin
 if jsonb_typeof(media)<>'array' or jsonb_array_length(media)>6 then raise exception 'Invalid media';end if;
 for item in select value from jsonb_array_elements(media) loop
 select * into a from public.asset_objects where 'sb://'||bucket||'/'||path=item->>'url' and owner_id=owner and state='pending' and verified for update;
 if not found then raise exception 'Media must be an owned pending upload';end if;
 if item->>'type' not in ('image','video') or (item->>'type'='image' and a.mime not like 'image/%') or(item->>'type'='video' and a.mime not like 'video/%') then raise exception 'Media type mismatch';end if;
 if p is not null then insert into public.post_media(post_id,asset_id,position,type) values(p,a.id,i,item->>'type');
 elsif s is not null then insert into public.story_media(story_id,asset_id,position,type) values(s,a.id,i,item->>'type');
 else insert into public.message_media(message_id,asset_id,type) values(m,a.id,item->>'type');end if;
 update public.asset_objects set state='attached' where id=a.id;i:=i+1;end loop;end$$;
create function private.validate_profile_media(owner uuid,ref text) returns void language plpgsql security definer set search_path='' as $$begin
 if ref='' then return;end if;
 if not exists(select 1 from public.asset_objects where owner_id=owner and verified and 'sb://'||bucket||'/'||path=ref and mime like 'image/%') then raise exception 'Profile media must be an owned image';end if;
 update public.asset_objects set state='attached' where owner_id=owner and 'sb://'||bucket||'/'||path=ref;end$$;
create function public.social_command(op text,data jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid;p uuid;s uuid;c uuid;t uuid;m uuid;x uuid;row record;item jsonb;result jsonb;aud text;txt text;rec uuid;begin
 u=private.require_active();perform private.rate_limit(op,60);
 p=nullif(data->>'postId','')::uuid;s=nullif(data->>'storyId','')::uuid;c=nullif(data->>'conversationId','')::uuid;t=nullif(data->>'targetId','')::uuid;m=nullif(data->>'messageId','')::uuid;
 case op
 when 'completeOnboarding','updateProfile','changeUsername','finishOnboarding' then
 if data ? 'photoUrl' then perform private.validate_profile_media(u,data->>'photoUrl');end if;
 if data ? 'coverUrl' then perform private.validate_profile_media(u,data->>'coverUrl');end if;
 if op='completeOnboarding' and (data->>'dob' is null or (data->>'dob')::date>current_date-interval '13 years') then raise exception 'Minimum age is 13';end if;
 update public.profiles set name=coalesce(data->>'name',profiles.name),username=coalesce(lower(data->>'username'),username),bio=coalesce(data->>'bio',bio),
 photo_url=coalesce(data->>'photoUrl',photo_url),cover_url=coalesce(data->>'coverUrl',cover_url),private=coalesce((data->>'private')::boolean,private),discoverable=coalesce((data->>'discoverable')::boolean,discoverable),
 profile_complete=profile_complete or op='completeOnboarding',onboarding_complete=onboarding_complete or op='finishOnboarding' where id=u;
 if op='completeOnboarding' then update public.user_settings set dob=(data->>'dob')::date,gender=coalesce(data->>'gender','') where user_id=u;end if;
 if data ? 'interests' then
 if jsonb_array_length(data->'interests')>20 then raise exception 'Too many interests';end if;
 delete from public.user_interests where user_id=u;insert into public.user_interests select u,value,now() from jsonb_array_elements_text(data->'interests') on conflict do nothing;end if;
 if data ? 'notificationPrefs' then update public.notification_preferences set preferences=data->'notificationPrefs' where user_id=u;end if;
 if op='finishOnboarding' then for txt in select value from jsonb_array_elements_text(coalesce(data->'followIds','[]')) limit 30 loop
 perform public.social_command('toggleFollow',jsonb_build_object('targetId',txt));end loop;end if;
 return '{}';
 when 'createPost','createStory' then
 perform private.rate_limit('publish',10);txt=btrim(coalesce(data->>'text',''));aud=coalesce(data->>'audience','public');
 if txt='' and jsonb_array_length(coalesce(data->'media','[]'))=0 then raise exception 'Add text or media';end if;
 if op='createPost' then
 insert into public.posts(author_id,text,audience) values(u,txt,aud) returning id into p;
 perform private.attach_media(u,coalesce(data->'media','[]'),p);
 for row in select distinct lower(match[1]) as tag from regexp_matches(txt,'#([a-zA-Z0-9_]{1,60})','g') as match loop
 insert into public.hashtags(tag) values(row.tag) on conflict(tag) do update set tag=excluded.tag returning id into x;
 insert into public.post_hashtags values(p,x,now()) on conflict do nothing;end loop;
 for row in select distinct pr.id from regexp_matches(txt,'@([a-zA-Z0-9_]{3,24})','g') as match join public.profiles pr on pr.username=lower(match[1]) loop
 insert into public.mentions(post_id,user_id) values(p,row.id) on conflict do nothing;
 perform private.notify(row.id,u,'mention','You were mentioned in a post',p);end loop;
 return jsonb_build_object('id',p);
 else insert into public.stories(author_id,text,audience) values(u,txt,aud) returning id into s;perform private.attach_media(u,coalesce(data->'media','[]'),null,s);return jsonb_build_object('id',s);end if;
 when 'deletePost' then delete from public.posts where id=p and author_id=u;return '{}';
 when 'deleteStory' then delete from public.stories where id=s and author_id=u;return '{}';
 when 'getPost' then if not public.can_view_post(p) then raise exception 'Post unavailable' using errcode='42501';end if;
 -- Serialization below is definer-context; visibility explicitly verified above.
 select public.post_json(po) into result from public.posts po where id=p;return result;
 when 'toggleLike','toggleBookmark','repost','comment' then
 if not public.can_view_post(p) then raise exception 'Post unavailable' using errcode='42501';end if;
 select author_id into rec from public.posts where id=p;
 if op='toggleLike' then delete from public.likes where user_id=u and post_id=p;if not found then insert into public.likes values(u,p,now());perform private.notify(rec,u,'like','Someone liked your post',p);end if;
 elsif op='toggleBookmark' then delete from public.bookmarks where user_id=u and post_id=p;if not found then insert into public.bookmarks values(u,p,now());end if;
 elsif op='repost' then insert into public.reposts values(u,p,now()) on conflict do nothing;
 else insert into public.comments(post_id,author_id,text) values(p,u,btrim(data->>'text'));perform private.notify(rec,u,'comment','A new comment on your post',p);end if;return '{}';
 when 'deleteComment' then delete from public.comments where id=(data->>'commentId')::uuid and author_id=u;return '{}';
 when 'toggleCommentLike' then x=(data->>'commentId')::uuid;
 if not exists(select 1 from public.comments where id=x and not removed and public.can_view_post(post_id)) then raise exception 'Comment unavailable';end if;
 delete from public.comment_likes where user_id=u and comment_id=x;if not found then insert into public.comment_likes values(u,x,now());end if;return '{}';
 when 'toggleFollow' then
 if t=u or not exists(select 1 from public.profiles where id=t) or public.is_blocked(u,t) then raise exception 'Cannot follow account';end if;
 delete from public.follows where follower_id=u and following_id=t;
 if not found then insert into public.follows(follower_id,following_id,status) select u,t,case when private then 'pending' else 'accepted' end from public.profiles where id=t;perform private.notify(t,u,'follow','A new follow or follow request');end if;return '{}';
 when 'respondFollow' then
 if (data->>'accept')::boolean then update public.follows set status='accepted' where follower_id=t and following_id=u and status='pending';
 else delete from public.follows where follower_id=t and following_id=u and status='pending';end if;return '{}';
 when 'toggleBlock' then
 if t=u then raise exception 'Cannot block yourself';end if;
 delete from public.blocked_users where user_id=u and target_id=t;if not found then insert into public.blocked_users values(u,t,now());delete from public.follows where (follower_id=u and following_id=t) or(follower_id=t and following_id=u);end if;return '{}';
 when 'toggleMute' then delete from public.muted_users where user_id=u and target_id=t;if not found then insert into public.muted_users values(u,t,now());end if;return '{}';
 when 'viewStory','reactStory' then if not public.can_view_story(s) then raise exception 'Story unavailable';end if;
 if op='viewStory' then insert into public.story_views values(s,u,now()) on conflict do nothing;
 else insert into public.story_reactions values(s,u,data->>'reaction',now()) on conflict(story_id,user_id) do update set reaction=excluded.reaction;
 select author_id into rec from public.stories where id=s;perform private.notify(rec,u,'story','Someone reacted to your story',null,s);end if;return '{}';
 when 'createConversation' then
 if jsonb_array_length(data->'members') not between 1 and 49 then raise exception 'Choose 1 to 49 members';end if;
 if exists(select 1 from jsonb_array_elements_text(data->'members') v where not exists(select 1 from public.profiles where id=v.value::uuid) or public.is_blocked(u,v.value::uuid)) then raise exception 'Invalid or blocked member';end if;
 insert into public.conversations(title,kind,created_by) values(coalesce(nullif(data->>'title',''),'Conversation'),case when jsonb_array_length(data->'members')=1 then 'direct' else 'group' end,u) returning id into c;
 insert into public.conversation_members(conversation_id,user_id,member_role) values(c,u,'owner');
 insert into public.conversation_members(conversation_id,user_id) select distinct c,value::uuid from jsonb_array_elements_text(data->'members') where value::uuid<>u on conflict do nothing;
 return jsonb_build_object('id',c);
 when 'sendMessage','readConversation','deliverConversation','leaveConversation','deleteMessage','reactMessage','addMember','removeMember' then
 if not public.is_member(c) then raise exception 'Conversation membership required' using errcode='42501';end if;
 if op='sendMessage' then
 if exists(select 1 from public.conversation_members where conversation_id=c and public.is_blocked(u,user_id)) then raise exception 'Messaging blocked';end if;
 txt=btrim(coalesce(data->>'text',''));if txt='' and coalesce(data->'media','null')='null'::jsonb then raise exception 'Empty message';end if;
 insert into public.messages(conversation_id,author_id,text) values(c,u,txt) returning id into m;
 if coalesce(data->'media','null')<>'null'::jsonb then perform private.attach_media(u,jsonb_build_array(data->'media'),null,null,m);end if;
 update public.conversations set updated_at=now() where id=c;
 for rec in select user_id from public.conversation_members where conversation_id=c and user_id<>u loop perform private.notify(rec,u,'message','New message',null,null,c);end loop;
 elsif op='deliverConversation' then update public.conversation_members set delivered_at=now() where conversation_id=c and user_id=u;
 insert into public.message_read_receipts(message_id,user_id) select id,u from public.messages where conversation_id=c and author_id<>u on conflict do nothing;
 elsif op='readConversation' then update public.conversation_members set read_at=now() where conversation_id=c and user_id=u;
 insert into public.message_read_receipts(message_id,user_id,read_at) select id,u,now() from public.messages where conversation_id=c and author_id<>u on conflict(message_id,user_id) do update set read_at=excluded.read_at;
 elsif op='leaveConversation' then delete from public.conversation_members where conversation_id=c and user_id=u;
 elsif op='deleteMessage' then update public.messages set deleted=true,text='' where id=m and conversation_id=c and author_id=u;
 elsif op='reactMessage' then
 if not exists(select 1 from public.messages where id=m and conversation_id=c and not deleted) then raise exception 'Message unavailable';end if;
 insert into public.message_reactions values(m,u,data->>'reaction',now()) on conflict(message_id,user_id) do update set reaction=excluded.reaction;
 else
 if not exists(select 1 from public.conversation_members where conversation_id=c and user_id=u and member_role='owner') or not exists(select 1 from public.conversations where id=c and kind='group') then raise exception 'Group owner required';end if;
 if op='addMember' then if public.is_blocked(u,t) then raise exception 'Blocked';end if;insert into public.conversation_members(conversation_id,user_id) values(c,t) on conflict do nothing;
 elsif t<>u then delete from public.conversation_members where conversation_id=c and user_id=t;end if;end if;return '{}';
 when 'report','reportStory','reportComment','reportMessage' then
 if p is not null and not public.can_view_post(p) then raise exception 'Post unavailable';end if;
 if s is not null and not public.can_view_story(s) then raise exception 'Story unavailable';end if;
 x=nullif(data->>'commentId','')::uuid;
 if x is not null and not exists(select 1 from public.comments where id=x and public.can_view_post(post_id)) then raise exception 'Comment unavailable';end if;
 if m is not null then select * into row from public.messages where id=m and public.is_member(conversation_id);if not found then raise exception 'Message unavailable';end if;end if;
 if num_nonnulls(p,s,t,m,x)<>1 then raise exception 'Select exactly one report target';end if;
 insert into public.reports(reporter_id,post_id,story_id,target_id,comment_id,message_id,reason,note,evidence)
 values(u,p,s,t,x,m,data->>'reason',coalesce(data->>'note',''),case when m is not null then jsonb_build_object('text',row.text,'authorId',row.author_id,'createdAt',row.created_at) else '{}' end);return '{}';
 when 'markNotification' then update public.notifications set read=true where id=(data->>'id')::uuid and user_id=u;return '{}';
 when 'saveToken' then insert into public.device_tokens(user_id,token) values(u,data->>'token') on conflict(user_id,provider,token) do update set updated_at=now();return '{}';
 when 'clearTokens' then delete from public.device_tokens where user_id=u;return '{}';
 when 'heartbeat' then insert into public.user_sessions(user_id,device_label) values(u,coalesce(data->>'device','flutter')) on conflict(user_id,device_label) do update set last_seen_at=now();return '{}';
 when 'deleteAccount' then
 if exists(select 1 from private.administrator_allowlist where bound_user_id=u) then raise exception 'Founder account deletion requires an operator-approved identity succession process';end if;
 insert into private.account_deletion_queue values(u,now()) on conflict do nothing;update public.account_status set status='deletion_pending' where user_id=u;return '{}';
 else raise exception 'Unknown command %',op;end case;end$$;
-- Page operations serialize under caller RLS, never a definer-wide visibility bypass.
create function public.feed_page(following boolean default false,search_term text default '',cursor uuid default null) returns jsonb language sql stable security invoker set search_path='' as $$
 with page as(select p.* from public.posts p where
 (not following or author_id=auth.uid() or exists(select 1 from public.follows where follower_id=auth.uid() and following_id=author_id and status='accepted'))
 and not exists(select 1 from public.muted_users where user_id=auth.uid() and target_id=author_id)
 and (search_term='' or to_tsvector('simple',p.text)@@plainto_tsquery('simple',left(search_term,100)))
 and (cursor is null or (p.created_at,p.id)<(select created_at,id from public.posts where id=cursor))
 order by created_at desc,id desc limit 31),shown as(select * from page order by created_at desc,id desc limit 30)
 select jsonb_build_object('items',coalesce((select jsonb_agg(public.post_json(shown) order by created_at desc,id desc) from shown),'[]'),
 'nextCursor',case when (select count(*) from page)>30 then (select id from shown order by created_at,id limit 1) else null end)$$;
create function public.discovery(kind text) returns jsonb language plpgsql stable security invoker set search_path='' as $$declare result jsonb;begin
 if not public.is_active() then raise exception 'Verified active account required';end if;
 if kind='popularCreators' then select coalesce(jsonb_agg(public.profile_json(p)),'[]') into result from (select p.* from public.profiles p where discoverable and profile_complete order by (select count(*) from public.follows where following_id=p.id and status='accepted') desc limit 20)p;
 return jsonb_build_object('items',result);
 else select coalesce(jsonb_agg(to_jsonb(t)),'[]') into result from(select h.tag,count(*) as count from public.hashtags h join public.post_hashtags ph on ph.hashtag_id=h.id join public.posts p on p.id=ph.post_id where p.audience='public' and p.created_at>now()-interval '7 days' group by h.tag order by count(*) desc limit 30)t;
 return jsonb_build_object('items',result,'sampleSize',(select count(*) from public.posts where audience='public' and created_at>now()-interval '7 days'));end if;end$$;
revoke all on all functions in schema private from public,anon,authenticated;
revoke all on function public.administrator_badge(uuid),public.profile_json(public.profiles),public.media_json(public.asset_objects,text),public.post_json(public.posts),public.social_read(text,jsonb),public.social_command(text,jsonb),public.feed_page(boolean,text,uuid),public.discovery(text) from public,anon;
grant execute on function public.administrator_badge(uuid),public.profile_json(public.profiles),public.media_json(public.asset_objects,text),public.post_json(public.posts),public.social_read(text,jsonb),public.social_command(text,jsonb),public.feed_page(boolean,text,uuid),public.discovery(text) to authenticated;
commit;
