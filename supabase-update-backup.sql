-- Band Order — Online Backup (ل سەر Supabase)
-- Supabase → SQL Editor → New query → paste all → Run   (only once)
-- Keeps the last 3 backups online. Only admins can save, list, download or delete them.

create table if not exists public.app_backups (
  id       bigserial primary key,
  created  timestamptz not null default now(),
  by_name  text,
  auto     boolean not null default false,
  size     int,
  data     jsonb not null
);
alter table public.app_backups enable row level security;
revoke all on table public.app_backups from anon, authenticated;

create or replace function public._need_admin(p_token text) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if not _is_admin(_session_user(p_token)) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
end $$;

create or replace function public.backup_list(p_token text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform _need_admin(p_token);
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'created', created, 'by', by_name, 'auto', auto, 'size', size) order by created desc)
                   from app_backups), '[]'::jsonb);
end $$;

create or replace function public.backup_save(p_token text, p_data jsonb, p_auto boolean, p_by text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform _need_admin(p_token);
  insert into app_backups(by_name, auto, size, data) values (p_by, coalesce(p_auto,false), octet_length(p_data::text), p_data);
  delete from app_backups where id not in (select id from app_backups order by created desc limit 3);
  return backup_list(p_token);
end $$;

create or replace function public.backup_get(p_token text, p_id bigint) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform _need_admin(p_token);
  return (select data from app_backups where id = p_id);
end $$;

create or replace function public.backup_del(p_token text, p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform _need_admin(p_token);
  delete from app_backups where id = p_id;
  return backup_list(p_token);
end $$;

revoke execute on function public._need_admin(text) from public, anon, authenticated;
grant execute on function public.backup_list(text) to anon, authenticated;
grant execute on function public.backup_save(text, jsonb, boolean, text) to anon, authenticated;
grant execute on function public.backup_get(text, bigint) to anon, authenticated;
grant execute on function public.backup_del(text, bigint) to anon, authenticated;
