-- =====================================================================
-- DevRealm · 第四轮迁移：管理员账号模型 + 后台内容管理 RLS 收紧
-- 前置：已执行 schema.sql、migration_v2.sql、migration_v3.sql。
-- 执行位置：Supabase SQL Editor（service 级权限），可重复执行。
-- 模型说明：
--   1. 管理员不是前端写死的角色，而是 profiles 表中 role = 'admin' 的一个注册账号；
--   2. 新注册账号由触发器自动建档，role 默认为 'dev'；只有后台把某条 profiles
--      记录的 role 改为 'admin'，该账号才获得管理权限，前端不提供自助提权入口；
--   3. 所有后台写操作在数据库层用 is_admin() 判定，前端隐藏按钮只是体验层，不能绕过 RLS。
-- =====================================================================

create extension if not exists "uuid-ossp";

-- ---------------------------------------------------------------------
-- 0. 管理员判定函数（security definer，避免 RLS 递归查 profiles）
-- ---------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean
language sql
security definer
stable
set search_path = ''
as $$
  select exists(
    select 1 from public.profiles
    where auth_id = auth.uid() and role = 'admin'
  );
$$;

-- ---------------------------------------------------------------------
-- 1. 内容表：仅管理员可新增 / 编辑 / 删除（公开只读策略保持不变）
-- ---------------------------------------------------------------------

-- 游戏
drop policy if exists "games: admin insert" on public.games;
create policy "games: admin insert" on public.games
  for insert to authenticated
  with check (public.is_admin());

drop policy if exists "games: admin update" on public.games;
create policy "games: admin update" on public.games
  for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "games: admin delete" on public.games;
create policy "games: admin delete" on public.games
  for delete to authenticated
  using (public.is_admin());

-- 资源库
drop policy if exists "resources: admin insert" on public.resources;
create policy "resources: admin insert" on public.resources
  for insert to authenticated
  with check (public.is_admin());

drop policy if exists "resources: admin update" on public.resources;
create policy "resources: admin update" on public.resources
  for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "resources: admin delete" on public.resources;
create policy "resources: admin delete" on public.resources
  for delete to authenticated
  using (public.is_admin());

-- 渠道接入
drop policy if exists "channels: admin insert" on public.channels;
create policy "channels: admin insert" on public.channels
  for insert to authenticated
  with check (public.is_admin());

drop policy if exists "channels: admin update" on public.channels;
create policy "channels: admin update" on public.channels
  for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "channels: admin delete" on public.channels;
create policy "channels: admin delete" on public.channels
  for delete to authenticated
  using (public.is_admin());

-- ---------------------------------------------------------------------
-- 2. 成员档案：本人可改昵称 / 邮箱 / 头像；管理员可改全部（含角色、状态）
-- ---------------------------------------------------------------------

-- 本人更新自己的档案（不含角色变更：角色只能由管理员在后台调整）
drop policy if exists "profiles: self update" on public.profiles;
create policy "profiles: self update" on public.profiles
  for update to authenticated
  using (auth_id = auth.uid())
  with check (auth_id = auth.uid() and role = (
    select role from public.profiles where auth_id = auth.uid() limit 1
  ));

-- 管理员更新任意成员（提权 / 降权 / 改状态都走这条策略）
drop policy if exists "profiles: admin update" on public.profiles;
create policy "profiles: admin update" on public.profiles
  for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- 管理员可新增成员档案（一般由注册触发器自动建档，此条用于后台补录）
drop policy if exists "profiles: admin insert" on public.profiles;
create policy "profiles: admin insert" on public.profiles
  for insert to authenticated
  with check (public.is_admin());

-- ---------------------------------------------------------------------
-- 3. 帖子：作者本人或管理员可删除
-- ---------------------------------------------------------------------
drop policy if exists "posts: author or admin delete" on public.posts;
create policy "posts: author or admin delete" on public.posts
  for delete to authenticated
  using (
    author_id in (select id from public.profiles where auth_id = auth.uid())
    or public.is_admin()
  );

-- =====================================================================
-- 首个管理员配置步骤（在 Supabase 后台手动执行一次）：
--   1. 在 Authentication → Users 注册管理员邮箱与密码；
--   2. 在 SQL Editor 执行：
--      update public.profiles
--         set role = 'admin'
--       where email = 'admin@example.com';
--   3. 该账号登录后，前端进入管理后台，可管理游戏 / 帖子 / 资源 / 成员 / 渠道。
-- 说明：anonKey 只能执行上述策略允许的操作，提权必须在后台 SQL 完成。
-- =====================================================================
