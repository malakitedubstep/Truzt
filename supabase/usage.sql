-- Owner-only storage report: how much each account stores.
create or replace function public.admin_usage() returns table(username text, total_bytes bigint, file_bytes bigint, items bigint, last_active timestamptz)
language plpgsql security definer set search_path=public,auth as $f$
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  return query
    select split_part(u.email,'@',1)::text,
      coalesce(sum(pg_column_size(e.data)),0)::bigint,
      coalesce(sum(pg_column_size(e.data)) filter (where e.collection='chunks'),0)::bigint,
      count(e.id)::bigint,
      max(e.updated_at)
    from auth.users u left join public.entries e on e.user_id=u.id
    group by u.email order by 2 desc;
end $f$;
revoke execute on function public.admin_usage() from public,anon,authenticated;
grant execute on function public.admin_usage() to authenticated;
