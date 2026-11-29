alter table public.account_deletion_audit
  add column if not exists profile_snapshot jsonb;

update public.account_deletion_audit audit
set profile_snapshot = jsonb_build_object(
  'full_name', profile.full_name,
  'phone_number', profile.phone_number,
  'birth_date', profile.birth_date,
  'nickname', profile.nickname,
  'created_at', profile.created_at,
  'signup_source', profile.signup_source
)
from public.member_profiles profile
where audit.user_id = profile.user_id
  and audit.profile_snapshot is null;
