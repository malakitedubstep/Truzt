-- Owner can read feedback in the app and mark it read. Needs help_requests.sql (is_admin) first.
alter table public.feedback add column if not exists seen boolean not null default false;

create or replace function public.admin_feedback(p_all boolean default false)
returns table(id bigint, username text, category text, message text, screen text, app_version text, device text, created_at timestamptz, seen boolean)
language plpgsql security definer set search_path=public as $f$
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  return query select f.id,f.username,f.category,f.message,f.screen,f.app_version,f.device,f.created_at,f.seen
    from public.feedback f where p_all or not f.seen order by f.created_at desc limit 200;
end $f$;

create or replace function public.admin_feedback_seen(p_ids bigint[], p_seen boolean default true) returns void
language plpgsql security definer set search_path=public as $f$
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  update public.feedback set seen=p_seen where id = any(p_ids);
end $f$;

revoke execute on function public.admin_feedback(boolean),public.admin_feedback_seen(bigint[],boolean) from public,anon,authenticated;
grant execute on function public.admin_feedback(boolean),public.admin_feedback_seen(bigint[],boolean) to authenticated;
