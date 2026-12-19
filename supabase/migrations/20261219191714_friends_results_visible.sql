set local check_function_bodies = off;

drop policy "Own and friends' solved results" on "public"."results";

drop function "public"."has_solved"(text, text);

create policy "Own and friends' results" on "public"."results"
  for select
  to "authenticated"
  using (((( select auth.uid() as uid) = user_id) or (exists ( select 1
   from public.friendships f
  where ((f.user_id = ( select auth.uid() as uid)) AND (f.friend_id = results.user_id))))));
