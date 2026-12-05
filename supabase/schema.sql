-- Academy Programmers / Supabase schema
-- Run this entire file in Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  public_id text unique not null default ('AP-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8))),
  display_name text not null default 'مستخدم',
  created_at timestamptz not null default now()
);
create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table if not exists public.courses (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text not null default 'عام',
  description text not null default '',
  access_type text not null default 'free' check (access_type in ('free','vip')),
  price_text text not null default '',
  thumbnail_url text,
  published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.branches (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null default '',
  published boolean not null default true,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);
create table if not exists public.lessons (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  title text not null,
  content text not null default '',
  video_url text,
  sort_order int not null default 1,
  created_at timestamptz not null default now()
);
create table if not exists public.vip_codes (
  id uuid primary key default gen_random_uuid(),
  code_hash text unique not null,
  course_id uuid not null references public.courses(id) on delete cascade,
  max_uses int not null default 1 check (max_uses > 0),
  uses int not null default 0 check (uses >= 0),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.course_access (
  user_id uuid not null references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  granted_at timestamptz not null default now(),
  primary key(user_id,course_id)
);
create table if not exists public.site_settings (
  key text primary key,
  value text not null default ''
);

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.admin_users where user_id=auth.uid()); $$;

alter table public.profiles enable row level security;
alter table public.admin_users enable row level security;
alter table public.courses enable row level security;
alter table public.branches enable row level security;
alter table public.lessons enable row level security;
alter table public.vip_codes enable row level security;
alter table public.course_access enable row level security;
alter table public.site_settings enable row level security;

drop policy if exists "profile self read" on public.profiles;
create policy "profile self read" on public.profiles for select to authenticated using (id=auth.uid() or public.is_admin());
drop policy if exists "profile self insert" on public.profiles;
create policy "profile self insert" on public.profiles for insert to authenticated with check (id=auth.uid());
drop policy if exists "profile self update" on public.profiles;
create policy "profile self update" on public.profiles for update to authenticated using (id=auth.uid() or public.is_admin()) with check (id=auth.uid() or public.is_admin());

drop policy if exists "admin list self" on public.admin_users;
create policy "admin list self" on public.admin_users for select to authenticated using (user_id=auth.uid());
drop policy if exists "public read published courses" on public.courses;
create policy "public read published courses" on public.courses for select to anon, authenticated using (published or public.is_admin());
drop policy if exists "admin manage courses" on public.courses;
create policy "admin manage courses" on public.courses for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "public read branches" on public.branches;
create policy "public read branches" on public.branches for select to anon, authenticated using (published or public.is_admin());
drop policy if exists "admin manage branches" on public.branches;
create policy "admin manage branches" on public.branches for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "read lessons for accessible courses" on public.lessons;
create policy "read lessons for accessible courses" on public.lessons for select to authenticated
using (exists(select 1 from public.courses c where c.id=course_id and (c.access_type='free' or public.is_admin()))
or exists(select 1 from public.course_access a where a.course_id=lessons.course_id and a.user_id=auth.uid()));
drop policy if exists "admin manage lessons" on public.lessons;
create policy "admin manage lessons" on public.lessons for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "admin manage vip codes" on public.vip_codes;
create policy "admin manage vip codes" on public.vip_codes for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "user read own course access" on public.course_access;
create policy "user read own course access" on public.course_access for select to authenticated using (user_id=auth.uid() or public.is_admin());

drop policy if exists "public read settings" on public.site_settings;
create policy "public read settings" on public.site_settings for select to anon, authenticated using (true);
drop policy if exists "admin manage settings" on public.site_settings;
create policy "admin manage settings" on public.site_settings for all to authenticated using (public.is_admin()) with check (public.is_admin());

create or replace function public.get_public_stats()
returns json language sql stable security definer set search_path=public
as $$ select json_build_object('user_count',(select count(*) from public.profiles)); $$;

create or replace function public.has_course_access(p_course_id uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.courses c where c.id=p_course_id and (c.access_type='free' or public.is_admin()))
or exists(select 1 from public.course_access a where a.course_id=p_course_id and a.user_id=auth.uid()); $$;

create or replace function public.create_vip_code(p_code text,p_course_id uuid,p_max_uses int default 1)
returns json language plpgsql security definer set search_path=public
as $$
begin
 if not public.is_admin() then raise exception 'admin access required'; end if;
 if length(trim(p_code)) < 6 then raise exception 'code must be at least 6 characters'; end if;
 if p_max_uses < 1 or p_max_uses > 10000 then raise exception 'invalid max uses'; end if;
 insert into public.vip_codes(code_hash,course_id,max_uses)
 values(encode(digest(upper(trim(p_code)),'sha256'),'hex'),p_course_id,p_max_uses);
 return json_build_object('success',true);
end; $$;

create or replace function public.redeem_vip_code(p_code text,p_course_id uuid)
returns json language plpgsql security definer set search_path=public
as $$
declare v_id uuid;
begin
 if auth.uid() is null then raise exception 'login required'; end if;
 select id into v_id from public.vip_codes
 where code_hash=encode(digest(upper(trim(p_code)),'sha256'),'hex')
 and course_id=p_course_id and active=true and uses < max_uses
 for update;
 if v_id is null then return json_build_object('success',false,'message','رمز غير صالح أو مستنفد'); end if;
 update public.vip_codes set uses=uses+1 where id=v_id;
 insert into public.course_access(user_id,course_id) values(auth.uid(),p_course_id)
 on conflict(user_id,course_id) do nothing;
 return json_build_object('success',true,'message','تم تفعيل الوصول');
end; $$;

grant execute on function public.get_public_stats() to anon, authenticated;
grant execute on function public.has_course_access(uuid) to authenticated;
grant execute on function public.create_vip_code(text,uuid,int) to authenticated;
grant execute on function public.redeem_vip_code(text,uuid) to authenticated;

-- Create storage bucket for thumbnails and profile photo.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('public-assets','public-assets',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
drop policy if exists "public view assets" on storage.objects;
create policy "public view assets" on storage.objects for select to anon,authenticated using(bucket_id='public-assets');
drop policy if exists "admin upload assets" on storage.objects;
create policy "admin upload assets" on storage.objects for insert to authenticated with check(bucket_id='public-assets' and public.is_admin());
drop policy if exists "admin update assets" on storage.objects;
create policy "admin update assets" on storage.objects for update to authenticated using(bucket_id='public-assets' and public.is_admin()) with check(bucket_id='public-assets' and public.is_admin());
drop policy if exists "admin delete assets" on storage.objects;
create policy "admin delete assets" on storage.objects for delete to authenticated using(bucket_id='public-assets' and public.is_admin());

-- IMPORTANT: after the first admin account has signed in once, get its auth.users.id
-- from Authentication > Users, then run:
-- insert into public.admin_users(user_id) values ('PASTE-USER-UUID-HERE');
