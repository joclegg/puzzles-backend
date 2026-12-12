# puzzles-backend

The Supabase backend behind Puzzles. It syncs saved games and settings between devices for the [Android](https://github.com/joclegg/puzzles-android), [iOS](https://github.com/joclegg/puzzles-ios) and [web](https://github.com/joclegg/puzzles-web) apps. Signing in is optional: each app works offline on its own and syncs when signed in, with Google, Microsoft or an emailed link with a code.

The whole backend is a database schema. The apps talk to the tables directly through Supabase's Data API, and row level security keeps every row private to its owner.

## How sync works

- `saved_games`: one row per game played, keyed by user, game and a client-made UUID. `data` holds the client's save as JSON.
- `game_settings`: one row per user per game.
- `game` is the app's id for the game (`sudoku`, `crossword`, ...). Any id is accepted, so a new game needs no backend change.
- Conflicts resolve last-write-wins on `updated_at`. A trigger drops any update older than the stored row, so a device that was offline can't overwrite newer data, and sets `synced_at` to the server's time on every write.
- Clients pull rows whose `synced_at` is after their last pull, a page at a time.
- Deletes are soft (`deleted = true`), so they sync too.

## Friends

- `profiles`: a signed-in player's display name and `friend_code`, the code in their invite links. Each player creates their own and can rename it.
- `friendships`: one row each way per pair of friends, written only by `add_friend` and `remove_friend`.
- `results`: the first solve of each daily (`game`, `puzzle_id` such as `daily_2026-12-12_easy`, `time_ms`, and `moves`, `hints`, `mistakes` and `retries` (lost attempts before the win) where the game counts them). Players see their own, and a friend's only once they have solved the same puzzle, so nothing is spoiled.
- Nobody but a player and their friends can read any of it. Deleting an account deletes all three, so the player leaves their friends' boards and their invite links stop working.

## Functions

- `add_friend(code)`: makes the caller and the owner of the invite code friends, both ways, and returns the friend's id and name.
- `remove_friend(friend)`: ends a friendship, both ways.
- `fill_results(rows)`: fills in the moves, hints, mistakes and retries a result of the caller's went up without, never the time.
- `new_friend_code()`: gives the caller a new invite code, so old invite links stop working.
- `has_solved(game, puzzle_id)`: whether the caller has solved a daily; used by the `results` policy.

- `delete_account()`: deletes the caller's account, and their rows with it. The apps call it from settings and then sign out.
- `keep_alive()`: a no-op anyone may call. A daily Cloudflare Worker in [joclegg-infra](https://github.com/joclegg/joclegg-infra) calls it so the free plan never pauses the project.

## Working on it

With the Supabase CLI and Docker:

```sh
supabase db start                          # local database with every migration applied
supabase db lint --local --fail-on error   # lint, as CI does
supabase db schema declarative sync --name <name>  # generate a migration from supabase/schemas/
```

Every merge to `main` pushes new migrations to the live project through the `Deploy` workflow. The `SUPABASE_ACCESS_TOKEN` it uses is managed in joclegg-infra.
