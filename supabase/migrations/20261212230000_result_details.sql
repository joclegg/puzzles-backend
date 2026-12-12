alter table "public"."results" add column "hints" integer;

alter table "public"."results" add column "mistakes" integer;

alter table "public"."results" add column "retries" integer;

alter table "public"."results" add constraint "results_hints_check" CHECK ((hints >= 0)) not valid;

alter table "public"."results" validate constraint "results_hints_check";

alter table "public"."results" add constraint "results_mistakes_check" CHECK ((mistakes >= 0)) not valid;

alter table "public"."results" validate constraint "results_mistakes_check";

alter table "public"."results" add constraint "results_retries_check" CHECK ((retries >= 0)) not valid;

alter table "public"."results" validate constraint "results_retries_check";

set check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.fill_results(rows jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.results r
  set moves = coalesce(r.moves, (x->>'moves')::integer),
      hints = coalesce(r.hints, (x->>'hints')::integer),
      mistakes = coalesce(r.mistakes, (x->>'mistakes')::integer),
      retries = coalesce(r.retries, (x->>'retries')::integer)
  from jsonb_array_elements(rows) x
  where r.user_id = (select auth.uid())
    and r.game = x->>'game'
    and r.puzzle_id = x->>'puzzle_id'
    and (r.moves is null or r.hints is null or r.mistakes is null or r.retries is null);
$function$
;

revoke execute on function public.fill_results(jsonb) from public, anon;

grant execute on function public.fill_results(jsonb) to authenticated;
