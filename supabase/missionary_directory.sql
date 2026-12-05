-- Public missionary directory with moderator approval. Needs help_requests.sql (is_admin) first.
create table if not exists public.mission_pub(
  id uuid primary key default gen_random_uuid(),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  replaces uuid references public.mission_pub(id) on delete cascade,
  name text not null, country text not null, place text, org text, church text, ministry text, family text,
  give text, website text, newsletter text, social text, email text, phone text, photo text,
  prayers jsonb not null default '[]'::jsonb,
  reason text, created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());
alter table public.mission_pub enable row level security;
revoke all on public.mission_pub from anon, authenticated;

create or replace function public.mp_clean(p jsonb) returns jsonb language sql immutable as $f$
  select jsonb_build_object(
   'name',left(trim(coalesce(p->>'name','')),80),'country',left(trim(coalesce(p->>'country','')),60),'place',left(trim(coalesce(p->>'place','')),80),
   'org',left(trim(coalesce(p->>'org','')),100),'church',left(trim(coalesce(p->>'church','')),100),'ministry',left(trim(coalesce(p->>'ministry','')),1500),
   'family',left(trim(coalesce(p->>'family','')),200),'give',left(trim(coalesce(p->>'give','')),300),'website',left(trim(coalesce(p->>'website','')),300),
   'newsletter',left(trim(coalesce(p->>'newsletter','')),300),'social',left(trim(coalesce(p->>'social','')),300),'email',left(trim(coalesce(p->>'email','')),120),
   'phone',left(trim(coalesce(p->>'phone','')),40),
   'photo',case when length(coalesce(p->>'photo',''))<=200000 and coalesce(p->>'photo','') like 'data:image/%' then p->>'photo' else null end,
   'prayers',coalesce((select jsonb_agg(left(x,500)) from (select jsonb_array_elements_text(case when jsonb_typeof(p->'prayers')='array' then p->'prayers' else '[]'::jsonb end) x limit 30) t),'[]'::jsonb)) $f$;

create or replace function public.mp_list() returns setof public.mission_pub language sql security definer set search_path=public as $f$
  select * from public.mission_pub where status='approved' and replaces is null order by country,name $f$;

create or replace function public.mp_my() returns setof public.mission_pub language sql security definer set search_path=public as $f$
  select * from public.mission_pub where created_by=auth.uid() and status<>'approved' order by created_at desc $f$;

create or replace function public.mp_submit(p jsonb, p_replaces uuid default null) returns uuid language plpgsql security definer set search_path=public as $f$
declare c jsonb := public.mp_clean(p); nid uuid; adm boolean := public.is_admin();
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if length(c->>'name')<2 or length(c->>'country')<2 then raise exception 'name and country required'; end if;
  if not adm and (select count(*) from public.mission_pub where created_by=auth.uid() and created_at>now()-interval '1 day')>=10 then raise exception 'too many today'; end if;
  if adm and p_replaces is not null then
    update public.mission_pub set name=c->>'name',country=c->>'country',place=c->>'place',org=c->>'org',church=c->>'church',ministry=c->>'ministry',family=c->>'family',
      give=c->>'give',website=c->>'website',newsletter=c->>'newsletter',social=c->>'social',email=c->>'email',phone=c->>'phone',photo=c->>'photo',prayers=c->'prayers',updated_at=now()
      where id=p_replaces;
    return p_replaces;
  end if;
  insert into public.mission_pub(status,replaces,name,country,place,org,church,ministry,family,give,website,newsletter,social,email,phone,photo,prayers,created_by)
   values(case when adm then 'approved' else 'pending' end,p_replaces,c->>'name',c->>'country',c->>'place',c->>'org',c->>'church',c->>'ministry',c->>'family',
     c->>'give',c->>'website',c->>'newsletter',c->>'social',c->>'email',c->>'phone',c->>'photo',c->'prayers',auth.uid()) returning id into nid;
  return nid;
end $f$;

create or replace function public.mp_pending() returns setof public.mission_pub language plpgsql security definer set search_path=public as $f$
begin if not public.is_admin() then raise exception 'not allowed'; end if;
  return query select * from public.mission_pub where status='pending' order by created_at; end $f$;

create or replace function public.mp_review(p_id uuid, p_ok boolean, p_reason text default null) returns void language plpgsql security definer set search_path=public as $f$
declare r public.mission_pub;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  select * into r from public.mission_pub where id=p_id; if not found then return; end if;
  if not p_ok then update public.mission_pub set status='rejected',reason=left(coalesce(p_reason,''),300),updated_at=now() where id=p_id; return; end if;
  if r.replaces is not null then
    update public.mission_pub set name=r.name,country=r.country,place=r.place,org=r.org,church=r.church,ministry=r.ministry,family=r.family,give=r.give,website=r.website,
      newsletter=r.newsletter,social=r.social,email=r.email,phone=r.phone,photo=r.photo,prayers=r.prayers,updated_at=now() where id=r.replaces;
    delete from public.mission_pub where id=p_id;
  else update public.mission_pub set status='approved',updated_at=now() where id=p_id; end if;
end $f$;

create or replace function public.mp_delete(p_id uuid) returns void language plpgsql security definer set search_path=public as $f$
begin
  delete from public.mission_pub where id=p_id and (public.is_admin() or (created_by=auth.uid() and status<>'approved'));
end $f$;

revoke execute on function public.mp_list(),public.mp_my(),public.mp_submit(jsonb,uuid),public.mp_pending(),public.mp_review(uuid,boolean,text),public.mp_delete(uuid) from public,anon,authenticated;
grant execute on function public.mp_list(),public.mp_my(),public.mp_submit(jsonb,uuid),public.mp_pending(),public.mp_review(uuid,boolean,text),public.mp_delete(uuid) to authenticated;
