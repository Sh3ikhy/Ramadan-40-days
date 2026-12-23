create table profiles(id uuid primary key references auth.users on delete cascade, name text not null default '', anonymous boolean not null default false, is_admin boolean not null default false);
create table tasks(day int primary key check(day between 1 and 40), title text not null, reference text default '', reward text default '');
create table done(user_id uuid references profiles on delete cascade, day int, primary key(user_id,day));
create table actions(id bigint generated always as identity primary key, user_id uuid not null default auth.uid() references profiles on delete cascade, title text not null);
create table action_done(action_id bigint references actions on delete cascade, user_id uuid references profiles on delete cascade, day int, primary key(action_id,day));

create function today() returns int language sql stable as $$ select (now() at time zone 'Europe/London')::date - date '2026-12-30' + 1 $$;
create function admin() returns boolean language sql stable security definer set search_path=public as $$ select coalesce((select is_admin from profiles where id=auth.uid()),false) $$;
create function new_user() returns trigger language plpgsql security definer set search_path=public as $$ begin insert into profiles(id,name) values(new.id,coalesce(new.raw_user_meta_data->>'name','')); return new; end $$;
create trigger on_signup after insert on auth.users for each row execute function new_user();

alter table profiles enable row level security;
alter table tasks enable row level security;
alter table done enable row level security;
alter table actions enable row level security;
alter table action_done enable row level security;

create policy p_read on profiles for select using(id=auth.uid());
create policy p_edit on profiles for update using(id=auth.uid());
revoke update on profiles from anon, authenticated;
grant update(name,anonymous) on profiles to authenticated;

create policy t_read on tasks for select to authenticated using(day<=today() or admin());
create policy t_admin on tasks for all to authenticated using(admin()) with check(admin());

create policy d_read on done for select using(user_id=auth.uid());
create policy d_add on done for insert with check(user_id=auth.uid() and day=today() and day between 1 and 40);
create policy d_del on done for delete using(user_id=auth.uid() and day=today());

create policy a_own on actions for all using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy ad_read on action_done for select using(user_id=auth.uid());
create policy ad_add on action_done for insert with check(user_id=auth.uid() and day=today() and day between 1 and 40 and exists(select 1 from actions a where a.id=action_id and a.user_id=auth.uid()));
create policy ad_del on action_done for delete using(user_id=auth.uid() and day=today());

create function board() returns table(name text, days int[]) language sql stable security definer set search_path=public as $$
 select case when p.anonymous or p.name='' then 'Anonymous' else p.name end, coalesce(array_agg(d.day) filter(where d.day is not null),'{}')
 from profiles p left join done d on d.user_id=p.id group by p.id order by count(d.day) desc $$;
revoke execute on function board() from public, anon;
grant execute on function board() to authenticated;
