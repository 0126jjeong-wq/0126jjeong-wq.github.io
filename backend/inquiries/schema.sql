create table if not exists public.one_to_one_inquiries (
 id bigint generated always as identity primary key,
 category text not null check(category in ('system','copyright','account','other')),
 email text not null check(length(email)<=254),
 message text not null check(length(message) between 5 and 5000),
 user_id uuid references auth.users(id) on delete set null,
 status text not null default 'pending' check(status in ('pending','answered','closed')),
 admin_reply text,
 replied_at timestamptz,
 created_at timestamptz not null default now()
);
alter table public.one_to_one_inquiries add column if not exists access_token_hash text;
create table if not exists public.one_to_one_inquiry_messages (
 id bigint generated always as identity primary key,
 inquiry_id bigint not null references public.one_to_one_inquiries(id) on delete cascade,
 sender text not null check(sender in ('user','admin')),
 message text not null check(length(message) between 1 and 5000),
 created_at timestamptz not null default now()
);
alter table public.one_to_one_inquiry_messages enable row level security;
revoke all on public.one_to_one_inquiry_messages from anon, authenticated;
grant all on public.one_to_one_inquiry_messages to service_role;
create index if not exists one_to_one_inquiry_messages_thread_idx on public.one_to_one_inquiry_messages(inquiry_id,created_at);
insert into public.one_to_one_inquiry_messages(inquiry_id,sender,message,created_at)
select i.id,'user',i.message,i.created_at from public.one_to_one_inquiries i
where not exists (
 select 1 from public.one_to_one_inquiry_messages m
 where m.inquiry_id=i.id and m.sender='user' and m.message=i.message and m.created_at=i.created_at
);
insert into public.one_to_one_inquiry_messages(inquiry_id,sender,message,created_at)
select i.id,'admin',i.admin_reply,coalesce(i.replied_at,i.created_at) from public.one_to_one_inquiries i
where nullif(trim(i.admin_reply),'') is not null
and not exists (
 select 1 from public.one_to_one_inquiry_messages m
 where m.inquiry_id=i.id and m.sender='admin' and m.message=i.admin_reply
);
alter table public.one_to_one_inquiries enable row level security;
revoke all on public.one_to_one_inquiries from anon, authenticated;
grant all on public.one_to_one_inquiries to service_role;
create index if not exists one_to_one_inquiries_created_idx on public.one_to_one_inquiries(created_at desc);
