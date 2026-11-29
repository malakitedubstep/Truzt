-- "Ask the app owner for help" sign-in requests, and operator password reset.
create table if not exists public.app_admins(user_id uuid primary key references auth.users(id) on delete cascade);
alter table public.app_admins enable row level security;
revoke all on public.app_admins from anon, authenticated;
-- the owner is the first account ever created
insert into public.app_admins(user_id) select id from auth.users where email not like 'zztest_%' order by created_at limit 1 on conflict do nothing;

create table if not exists public.help_requests(
  id uuid primary key default gen_random_uuid(),
  username text not null, contact text, note text,
  status text not null default 'open',
  created_at timestamptz not null default now(), resolved_at timestamptz);
alter table public.help_requests enable row level security;
revoke all on public.help_requests from anon, authenticated;

create or replace function public.is_admin() returns boolean language sql security definer set search_path=public as $f$
  select exists(select 1 from public.app_admins where user_id=auth.uid()) $f$;

create or replace function public.request_help(p_username text, p_contact text, p_note text) returns boolean
language plpgsql security definer set search_path=public as $f$
declare u text := left(lower(trim(coalesce(p_username,''))),40);
begin
  if length(u)<2 or length(trim(coalesce(p_contact,'')))<3 then return false; end if;
  if (select count(*) from public.help_requests where username=u and created_at>now()-interval '1 day')>=3 then return false; end if;
  if (select count(*) from public.help_requests where created_at>now()-interval '1 hour')>=30 then return false; end if;
  insert into public.help_requests(username,contact,note) values(u,left(trim(p_contact),120),left(trim(coalesce(p_note,'')),500));
  return true;
end $f$;

create or replace function public.admin_help_list() returns table(id uuid, username text, contact text, note text, created_at timestamptz, has_account boolean)
language plpgsql security definer set search_path=public,auth as $f$
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  return query select h.id,h.username,h.contact,h.note,h.created_at,
    exists(select 1 from auth.users x where x.email=h.username||'@truzt.app')
    from public.help_requests h where h.status='open' order by h.created_at;
end $f$;

create or replace function public.admin_set_password(p_id uuid, p_new text) returns boolean
language plpgsql security definer set search_path=public,extensions,auth as $f$
declare h public.help_requests; uid uuid;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  if length(coalesce(p_new,''))<6 then return false; end if;
  select * into h from public.help_requests where id=p_id;
  if not found then return false; end if;
  select id into uid from auth.users where email=h.username||'@truzt.app';
  if uid is null then return false; end if;
  update auth.users set encrypted_password=crypt(p_new,gen_salt('bf')),updated_at=now() where id=uid;
  delete from auth.sessions where user_id=uid;
  update public.help_requests set status='resolved',resolved_at=now() where id=p_id;
  return true;
end $f$;

create or replace function public.admin_dismiss_help(p_id uuid) returns void
language plpgsql security definer set search_path=public as $f$
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  update public.help_requests set status='dismissed',resolved_at=now() where id=p_id;
end $f$;

revoke execute on function public.is_admin(),public.request_help(text,text,text),public.admin_help_list(),public.admin_set_password(uuid,text),public.admin_dismiss_help(uuid) from public,anon,authenticated;
grant execute on function public.request_help(text,text,text) to anon,authenticated;
grant execute on function public.is_admin(),public.admin_help_list(),public.admin_set_password(uuid,text),public.admin_dismiss_help(uuid) to authenticated;
