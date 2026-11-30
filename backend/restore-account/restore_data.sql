create or replace function public.restore_deleted_account_data(p_deleted_user_id uuid, p_current_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_deleted_user_id is null or p_current_user_id is null or p_deleted_user_id = p_current_user_id then
    raise exception 'Invalid account recovery request';
  end if;
  if not exists (
    select 1 from public.account_deletion_audit a
    where a.user_id = p_deleted_user_id and a.restored_at is null and a.blocked_until > now()
  ) then
    raise exception 'No recoverable deleted account';
  end if;

  update public.account_deletion_audit set restored_at=now() where user_id=p_deleted_user_id and restored_at is null;

  insert into public.member_profiles (user_id,full_name,phone_number,birth_date,nickname,created_at,updated_at,visit_tracking_consent,visit_tracking_consented_at,kakao_marketing_consent,kakao_marketing_consented_at,kakao_marketing_withdrawn_at,signup_source)
  select p_current_user_id,full_name,phone_number,birth_date,nickname,created_at,now(),visit_tracking_consent,visit_tracking_consented_at,kakao_marketing_consent,kakao_marketing_consented_at,kakao_marketing_withdrawn_at,signup_source
  from public.member_profiles where user_id=p_deleted_user_id
  on conflict (user_id) do update set full_name=excluded.full_name,phone_number=excluded.phone_number,birth_date=excluded.birth_date,nickname=excluded.nickname,updated_at=now(),visit_tracking_consent=excluded.visit_tracking_consent,visit_tracking_consented_at=excluded.visit_tracking_consented_at,kakao_marketing_consent=excluded.kakao_marketing_consent,kakao_marketing_consented_at=excluded.kakao_marketing_consented_at,kakao_marketing_withdrawn_at=excluded.kakao_marketing_withdrawn_at,signup_source=excluded.signup_source;
  delete from public.member_profiles where user_id=p_deleted_user_id;

  insert into public.user_reel_library(user_id,url,place,created_at,saved_via)
  select p_current_user_id,url,place,created_at,saved_via from public.user_reel_library where user_id=p_deleted_user_id
  on conflict(user_id,url) do nothing;
  delete from public.user_reel_library where user_id=p_deleted_user_id;

  insert into public.user_saved_restaurants(user_id,restaurant_id,created_at)
  select p_current_user_id,restaurant_id,created_at from public.user_saved_restaurants where user_id=p_deleted_user_id
  on conflict(user_id,restaurant_id) do nothing;
  delete from public.user_saved_restaurants where user_id=p_deleted_user_id;

  insert into public.user_reels(id,user_id,permalink,creator_handle,shared_at,created_at)
  select id,p_current_user_id,permalink,creator_handle,shared_at,created_at from public.user_reels where user_id=p_deleted_user_id
  on conflict(user_id,permalink) do nothing;
  delete from public.user_reels where user_id=p_deleted_user_id;

  insert into public.user_reels_preferences(user_id,share_consent_at,consent_version,updated_at)
  select p_current_user_id,share_consent_at,consent_version,now() from public.user_reels_preferences where user_id=p_deleted_user_id
  on conflict(user_id) do update set share_consent_at=excluded.share_consent_at,consent_version=excluded.consent_version,updated_at=now();
  delete from public.user_reels_preferences where user_id=p_deleted_user_id;

end;
$$;
revoke all on function public.restore_deleted_account_data(uuid,uuid) from public, anon, authenticated;
grant execute on function public.restore_deleted_account_data(uuid,uuid) to service_role;
