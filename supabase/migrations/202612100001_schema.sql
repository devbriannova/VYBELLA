begin;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
-- gen_random_uuid() is built in to PostgreSQL 13+.
create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 username text unique check(username ~ '^[a-z0-9_]{3,24}$'),
 name text not null default 'Member' check(char_length(name) between 1 and 60),
 bio text not null default '' check(char_length(bio)<=240),
 photo_url text not null default '', cover_url text not null default '',
 private boolean not null default false, discoverable boolean not null default true,
 onboarding_complete boolean not null default false, profile_complete boolean not null default false,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.user_settings (user_id uuid primary key references public.profiles on delete cascade,
 dob date check(dob<=current_date-interval '13 years'), gender text check(length(gender)<=80),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table public.user_roles (user_id uuid primary key references public.profiles on delete cascade,
 role text not null check(role='super_admin'), granted_at timestamptz not null default now());
create table private.administrator_allowlist (email text primary key, display_name text not null,
 founder_title text not null, bound_user_id uuid unique references auth.users(id) on delete restrict,
 check(email=lower(email)));
insert into private.administrator_allowlist(email,display_name,founder_title) values
 ('devbriannova@gmail.com','Dev Brian','Founder / Super Administrator'),
 ('achiengnancy65@gmail.com','Dev Nancy','Co-Founder / Super Administrator');
create table public.user_interests (user_id uuid references public.profiles on delete cascade,
 interest text check(length(interest) between 1 and 40), primary key(user_id,interest), created_at timestamptz not null default now());
create table public.account_status (user_id uuid primary key references public.profiles on delete cascade,
 status text not null default 'active' check(status in ('active','suspended','deletion_pending')),
 reason text not null default '', updated_at timestamptz not null default now());
-- Auth owns durable sessions. These rows record app activity, never refresh/access tokens.
create table public.user_sessions (id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles on delete cascade,
 device_label text check(length(device_label)<=80), last_seen_at timestamptz not null default now(),
 created_at timestamptz not null default now(), unique(user_id,device_label));
create table public.posts (id uuid primary key default gen_random_uuid(), author_id uuid not null references public.profiles on delete cascade,
 text text not null default '' check(length(text)<=2200), audience text not null default 'public' check(audience in ('public','followers','private')),
 removed boolean not null default false, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table public.asset_objects (id uuid primary key default gen_random_uuid(), owner_id uuid not null references public.profiles on delete cascade,
 bucket text not null, path text not null, mime text not null, bytes bigint not null check(bytes between 1 and 26214400),
 verified boolean not null default false, state text not null default 'pending' check(state in ('pending','attached')), created_at timestamptz not null default now(), unique(bucket,path));
create table public.post_media (id uuid primary key default gen_random_uuid(), post_id uuid not null references public.posts on delete cascade,
 asset_id uuid not null references public.asset_objects on delete restrict, position smallint not null check(position between 0 and 5),
 type text not null check(type in ('image','video')), created_at timestamptz not null default now(),unique(post_id,position));
create table public.likes (user_id uuid references public.profiles on delete cascade, post_id uuid references public.posts on delete cascade,
 created_at timestamptz not null default now(), primary key(user_id,post_id));
create table public.comments (id uuid primary key default gen_random_uuid(), post_id uuid not null references public.posts on delete cascade,
 author_id uuid not null references public.profiles on delete cascade, text text not null check(length(btrim(text)) between 1 and 1000),
 removed boolean not null default false, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table public.comment_likes (user_id uuid references public.profiles on delete cascade,comment_id uuid references public.comments on delete cascade,
 created_at timestamptz not null default now(),primary key(user_id,comment_id));
create table public.reposts (user_id uuid references public.profiles on delete cascade, post_id uuid references public.posts on delete cascade,
 created_at timestamptz not null default now(),primary key(user_id,post_id));
create table public.bookmarks (user_id uuid references public.profiles on delete cascade,post_id uuid references public.posts on delete cascade,
 created_at timestamptz not null default now(),primary key(user_id,post_id));
create table public.follows (follower_id uuid references public.profiles on delete cascade,following_id uuid references public.profiles on delete cascade,
 status text not null check(status in ('pending','accepted')),created_at timestamptz not null default now(),
 primary key(follower_id,following_id),check(follower_id<>following_id));
create table public.hashtags (id uuid primary key default gen_random_uuid(),tag text unique not null check(tag ~ '^[a-z0-9_]{1,60}$'),created_at timestamptz not null default now());
create table public.post_hashtags (post_id uuid references public.posts on delete cascade,hashtag_id uuid references public.hashtags on delete cascade,
 primary key(post_id,hashtag_id),created_at timestamptz not null default now());
create table public.mentions (id uuid primary key default gen_random_uuid(),post_id uuid references public.posts on delete cascade,
 user_id uuid references public.profiles on delete cascade,created_at timestamptz not null default now(),unique(post_id,user_id));
create table public.stories (id uuid primary key default gen_random_uuid(),author_id uuid not null references public.profiles on delete cascade,
 text text not null default '' check(length(text)<=2200),audience text not null check(audience in ('public','followers','private')),
 removed boolean not null default false,expires_at timestamptz not null default now()+interval '24 hours',created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.story_media (id uuid primary key default gen_random_uuid(),story_id uuid references public.stories on delete cascade,
 asset_id uuid not null references public.asset_objects on delete restrict,position smallint check(position between 0 and 5),type text check(type in ('image','video')),created_at timestamptz not null default now(),unique(story_id,position));
create table public.story_views (story_id uuid references public.stories on delete cascade,user_id uuid references public.profiles on delete cascade,
 created_at timestamptz not null default now(),primary key(story_id,user_id));
create table public.story_reactions (story_id uuid references public.stories on delete cascade,user_id uuid references public.profiles on delete cascade,
 reaction text check(length(reaction) between 1 and 32),created_at timestamptz not null default now(),primary key(story_id,user_id));
create table public.conversations (id uuid primary key default gen_random_uuid(),title text not null default 'Conversation' check(length(title)<=60),
 kind text not null check(kind in ('direct','group')),created_by uuid references public.profiles on delete set null,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.conversation_members (conversation_id uuid references public.conversations on delete cascade,user_id uuid references public.profiles on delete cascade,
 member_role text not null default 'member' check(member_role in ('owner','member')),read_at timestamptz,delivered_at timestamptz,created_at timestamptz not null default now(),primary key(conversation_id,user_id));
create table public.messages (id uuid primary key default gen_random_uuid(),conversation_id uuid not null references public.conversations on delete cascade,
 author_id uuid references public.profiles on delete set null,text text not null default '' check(length(text)<=4000),deleted boolean not null default false,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.message_media (id uuid primary key default gen_random_uuid(),message_id uuid references public.messages on delete cascade,
 asset_id uuid not null references public.asset_objects on delete restrict,type text check(type in ('image','video')),created_at timestamptz not null default now());
create table public.message_reactions (message_id uuid references public.messages on delete cascade,user_id uuid references public.profiles on delete cascade,
 reaction text check(length(reaction) between 1 and 32),created_at timestamptz not null default now(),primary key(message_id,user_id));
create table public.message_read_receipts (message_id uuid references public.messages on delete cascade,user_id uuid references public.profiles on delete cascade,
 delivered_at timestamptz not null default now(),read_at timestamptz,primary key(message_id,user_id));
create table public.notifications (id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles on delete cascade,
 actor_id uuid references public.profiles on delete set null,type text not null,text text not null check(length(text)<=500),
 post_id uuid references public.posts on delete cascade,story_id uuid references public.stories on delete cascade,conversation_id uuid references public.conversations on delete cascade,
 read boolean not null default false,created_at timestamptz not null default now());
create table public.notification_preferences (user_id uuid primary key references public.profiles on delete cascade,
 preferences jsonb not null default '{}',created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.device_tokens (id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles on delete cascade,
 provider text not null default 'onesignal' check(provider='onesignal'),token text not null check(length(token) between 1 and 300),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),unique(user_id,provider,token));
create table public.search_history (id uuid primary key default gen_random_uuid(),user_id uuid references public.profiles on delete cascade,
 query text check(length(query) between 1 and 100),created_at timestamptz not null default now());
create table public.reports (id uuid primary key default gen_random_uuid(),reporter_id uuid references public.profiles on delete set null,
 post_id uuid references public.posts on delete set null,comment_id uuid references public.comments on delete set null,
 story_id uuid references public.stories on delete set null,target_id uuid references public.profiles on delete set null,
 message_id uuid references public.messages on delete set null,
 reason text not null check(length(reason) between 1 and 120),note text not null default '' check(length(note)<=500),
 evidence jsonb not null default '{}',status text not null default 'pending' check(status in ('pending','dismissed','resolved')),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.blocked_users (user_id uuid references public.profiles on delete cascade,target_id uuid references public.profiles on delete cascade,
 created_at timestamptz not null default now(),primary key(user_id,target_id),check(user_id<>target_id));
create table public.muted_users (user_id uuid references public.profiles on delete cascade,target_id uuid references public.profiles on delete cascade,
 created_at timestamptz not null default now(),primary key(user_id,target_id),check(user_id<>target_id));
create table public.content_moderation (id uuid primary key default gen_random_uuid(),report_id uuid references public.reports on delete restrict,
 administrator_id uuid references public.profiles on delete set null,action text not null,reason text not null,
 created_at timestamptz not null default now());
create table public.moderation_actions (id uuid primary key default gen_random_uuid(),administrator_id uuid references public.profiles on delete set null,
 target_id uuid,action text not null,reason text not null check(length(reason) between 1 and 500),created_at timestamptz not null default now());
create table public.administrator_audit_logs (id uuid primary key default gen_random_uuid(),administrator_id uuid,
 action text not null,target_id uuid,details jsonb not null default '{}',created_at timestamptz not null default now());
create table public.application_configuration (key text primary key,value jsonb not null,updated_at timestamptz not null default now());
create table public.platform_announcements (id uuid primary key default gen_random_uuid(),administrator_id uuid references public.profiles on delete set null,
 text text not null check(length(text) between 1 and 500),created_at timestamptz not null default now());
create table private.operation_limits(user_id uuid not null,action text not null,window_start timestamptz not null,n integer not null,primary key(user_id,action,window_start));
create table private.media_cleanup_queue(id uuid primary key default gen_random_uuid(),bucket text not null,path text not null,created_at timestamptz not null default now(),unique(bucket,path));
create table private.push_outbox(id uuid primary key default gen_random_uuid(),notification_id uuid unique references public.notifications on delete cascade,
 sent_at timestamptz,attempts integer not null default 0,last_error text,created_at timestamptz not null default now());
create table private.account_deletion_queue(user_id uuid primary key,created_at timestamptz not null default now());
create index posts_feed_idx on public.posts(created_at desc,id desc) where not removed;
create index posts_author_idx on public.posts(author_id,created_at desc,id desc);
create index posts_search_idx on public.posts using gin(to_tsvector('simple',text));
create index comments_post_idx on public.comments(post_id,created_at,id);
create index follows_target_idx on public.follows(following_id,status,follower_id);
create index messages_page_idx on public.messages(conversation_id,created_at desc,id desc);
create index members_user_idx on public.conversation_members(user_id,conversation_id);
create index notifications_page_idx on public.notifications(user_id,created_at desc,id desc);
create index stories_feed_idx on public.stories(expires_at,created_at desc);
create index reports_queue_idx on public.reports(status,created_at);
create index sessions_activity_idx on public.user_sessions(last_seen_at,user_id);
create index asset_owner_idx on public.asset_objects(owner_id,state,created_at);
create function private.touch_updated() returns trigger language plpgsql set search_path='' as $$begin new.updated_at=now();return new;end$$;
do $$declare t text;begin foreach t in array array['profiles','user_settings','posts','comments','stories','conversations','messages','notification_preferences','device_tokens','reports','application_configuration'] loop
 execute format('create trigger touch_updated before update on public.%I for each row execute function private.touch_updated()',t);end loop;end$$;
create function private.new_user() returns trigger language plpgsql security definer set search_path='' as $$
begin insert into public.profiles(id) values(new.id);insert into public.account_status(user_id) values(new.id);
insert into public.user_settings(user_id) values(new.id);insert into public.notification_preferences(user_id) values(new.id);return new;end$$;
create trigger on_auth_user_created after insert on auth.users for each row execute function private.new_user();
-- Preserve existing registered identities without inventing users or passwords.
insert into public.profiles(id) select id from auth.users on conflict do nothing;
insert into public.account_status(user_id) select id from public.profiles on conflict do nothing;
insert into public.user_settings(user_id) select id from public.profiles on conflict do nothing;
insert into public.notification_preferences(user_id) select id from public.profiles on conflict do nothing;
commit;
create index post_media_asset_id_idx on public.post_media(asset_id);
create index post_media_post_id_idx on public.post_media(post_id);
create index likes_post_id_idx on public.likes(post_id);
create index comment_likes_comment_id_idx on public.comment_likes(comment_id);
create index reposts_post_id_idx on public.reposts(post_id);
create index bookmarks_post_id_idx on public.bookmarks(post_id);
create index post_hashtags_hashtag_id_idx on public.post_hashtags(hashtag_id);
create index mentions_user_id_idx on public.mentions(user_id);
create index story_media_asset_id_idx on public.story_media(asset_id);
create index story_media_story_id_idx on public.story_media(story_id);
create index story_views_user_id_idx on public.story_views(user_id);
create index story_reactions_user_id_idx on public.story_reactions(user_id);
create index message_media_asset_id_idx on public.message_media(asset_id);
create index message_media_message_id_idx on public.message_media(message_id);
create index message_reactions_user_id_idx on public.message_reactions(user_id);
create index message_read_receipts_user_id_idx on public.message_read_receipts(user_id);
create index notifications_actor_id_idx on public.notifications(actor_id);
create index reports_reporter_id_idx on public.reports(reporter_id);
create index blocked_users_target_id_idx on public.blocked_users(target_id);
create index muted_users_target_id_idx on public.muted_users(target_id);
