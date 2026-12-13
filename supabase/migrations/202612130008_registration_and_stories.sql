begin;
-- Public usernames are discoverable; this endpoint returns only a boolean, never profile/contact data.
-- Apply Auth/gateway abuse controls as described in the deployment guide.
create or replace function public.username_available(candidate text) returns boolean
language sql stable security definer set search_path='' as $$
 select candidate ~ '^[a-z0-9_]{3,24}$' and not exists(
   select 1 from public.profiles where username=candidate and id is distinct from auth.uid())$$;
revoke all on function public.username_available(text) from public;
grant execute on function public.username_available(text) to anon,authenticated;
-- Unique constraint on profiles.username remains the final race-safe authority.
alter table public.user_settings add column if not exists first_name text not null default '';
alter table public.user_settings add column if not exists last_name text not null default '';
create or replace function public.finish_registration(data jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid;birth date;begin
 u=private.require_active();perform private.rate_limit('registration',10);
 birth=(data->>'dob')::date;
 if birth is null or birth>current_date-interval '13 years' or birth<date '1900-01-01' then
  raise exception 'You must be at least 13 to join VYBELLA';end if;
 if coalesce(data->>'username','') !~ '^[a-z0-9_]{3,24}$' or btrim(coalesce(data->>'name',''))='' then
  raise exception 'Valid name and username required';end if;
 perform public.social_command('completeOnboarding',data);
 update public.user_settings set first_name=left(coalesce(data->>'firstName',''),30),last_name=left(coalesce(data->>'lastName',''),30) where user_id=u;
 perform public.social_command('finishOnboarding',jsonb_build_object('followIds','[]'::jsonb));
 return jsonb_build_object('id',u,'complete',true);
end$$;
revoke all on function public.finish_registration(jsonb) from public,anon;
grant execute on function public.finish_registration(jsonb) to authenticated;
-- Server-side expiry/visibility and viewer-specific segments. Existing story CRUD is retained.
create or replace function public.story_tray() returns jsonb
language plpgsql stable security invoker set search_path='' as $$
declare result jsonb;begin
 if not public.is_active() then raise exception 'Verified active account required' using errcode='42501';end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'authorId',s.author_id,'text',s.text,'audience',s.audience,
  'createdAt',s.created_at,'expiresAt',s.expires_at,'viewed',exists(select 1 from public.story_views v where v.story_id=s.id and v.user_id=auth.uid()),
  'media',coalesce((select jsonb_agg(public.media_json(a,m.type)||jsonb_build_object('storyId',s.id) order by m.position)
    from public.story_media m join public.asset_objects a on a.id=m.asset_id where m.story_id=s.id),'[]')) order by s.created_at,s.id),'[]')
 into result from public.stories s where not s.removed and s.expires_at>now() and public.can_view_story(s.id);
 return result;end$$;
revoke all on function public.story_tray() from public,anon;
grant execute on function public.story_tray() to authenticated;
commit;
