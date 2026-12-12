-- Friends: profiles with invite codes, two-way friendships, and daily results
-- that friends can see once they have solved the same puzzle.

create table public.profiles (
  user_id uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 30),
  friend_code text not null unique default upper(substr(md5(gen_random_uuid()::text), 1, 8)),
  created_at timestamptz not null default now()
);

create table public.friendships (
  user_id uuid not null references auth.users (id) on delete cascade,
  friend_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id),
  check (user_id <> friend_id)
);

create index friendships_friend on public.friendships (friend_id);

create table public.results (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  game text not null,
  puzzle_id text not null,
  time_ms integer not null check (time_ms > 0),
  moves integer check (moves >= 0),
  completed_at timestamptz not null default now(),
  primary key (user_id, game, puzzle_id)
);

alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.results enable row level security;

create policy "Own and friends' profiles" on public.profiles
  for select to authenticated
  using (
    (select auth.uid()) = user_id
    or exists (
      select 1 from public.friendships f
      where f.user_id = (select auth.uid()) and f.friend_id = profiles.user_id
    )
  );

create policy "Create own profile" on public.profiles
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy "Rename own profile" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Own friendships" on public.friendships
  for select to authenticated
  using ((select auth.uid()) = user_id);

create function public.has_solved(game text, puzzle_id text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.results r
    where r.user_id = (select auth.uid())
      and r.game = has_solved.game
      and r.puzzle_id = has_solved.puzzle_id
  );
$$;

revoke execute on function public.has_solved(text, text) from public, anon;
grant execute on function public.has_solved(text, text) to authenticated;

create policy "Own and friends' solved results" on public.results
  for select to authenticated
  using (
    (select auth.uid()) = user_id
    or (
      exists (
        select 1 from public.friendships f
        where f.user_id = (select auth.uid()) and f.friend_id = results.user_id
      )
      and public.has_solved(results.game, results.puzzle_id)
    )
  );

create policy "Add own results" on public.results
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

grant select, insert on public.profiles to authenticated;
grant update (display_name) on public.profiles to authenticated;
grant select on public.friendships to authenticated;
grant select, insert on public.results to authenticated;

create function public.add_friend(code text)
returns table (user_id uuid, display_name text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  friend public.profiles;
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  select * into friend from public.profiles p where p.friend_code = upper(code);
  if friend.user_id is null or friend.user_id = auth.uid() then
    return;
  end if;
  insert into public.friendships (user_id, friend_id)
  values (auth.uid(), friend.user_id), (friend.user_id, auth.uid())
  on conflict do nothing;
  return query select friend.user_id, friend.display_name;
end;
$$;

revoke execute on function public.add_friend(text) from public, anon;
grant execute on function public.add_friend(text) to authenticated;

create function public.remove_friend(friend uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  delete from public.friendships f
  where (f.user_id = auth.uid() and f.friend_id = friend)
     or (f.user_id = friend and f.friend_id = auth.uid());
end;
$$;

revoke execute on function public.remove_friend(uuid) from public, anon;
grant execute on function public.remove_friend(uuid) to authenticated;

create function public.new_friend_code()
returns text
language sql
security invoker
set search_path = ''
as $$
  update public.profiles
  set friend_code = upper(substr(md5(gen_random_uuid()::text), 1, 8))
  where user_id = (select auth.uid())
  returning friend_code;
$$;

grant execute on function public.new_friend_code() to authenticated;
