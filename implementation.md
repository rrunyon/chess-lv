# Multiplayer Realtime Chess (Phoenix LiveView) - Implementation Plan

## Clarifying Questions
Please confirm these so we can lock scope before coding:

1. Do you want guest users with only a username, or full auth (email/password, password reset, etc.) in v1?
2. Should usernames be globally unique and immutable after creation?
3. Is v1 strictly 1 game at a time per user, or can users play multiple concurrent games?
4. For matchmaking proposals, should invites be direct-to-user only, open challenge, or both?
5. If a player disconnects, how long should we wait before forfeiting on timeout?
6. Should we allow premoves in v1, or skip until later?
7. Do we enforce draw rules in v1 (threefold repetition, 50-move rule, insufficient material) automatically?
8. Is casual mode needed now, or rated-only games in v1?
9. Should leaderboard be global only, or also weekly/monthly slices?
10. Do we need admin/moderation tools in v1 (rename users, ban, void game)?

## Confirmed Product Decisions

- v1 uses username-only auth via Phoenix session cookie.
- Usernames are globally unique.
- One active game per user.
- Lobby supports both open challenges and direct challenges.
- Disconnect timeout grace period is 30 seconds (confirmed).
- No premoves in v1.
- Draw rules are auto-enforced in v1:
  - threefold repetition
  - 50-move rule
  - insufficient material
- Rated games only in v1.
- Leaderboard is global.
- Admin/moderation tools are required in v1.

## Tech Stack and Standards

- Elixir + Phoenix + LiveView (latest stable compatible set at implementation time).
- PostgreSQL for persistence.
- `chess` engine logic in domain modules (`Chess.*`) with no UI coupling.
- Phoenix PubSub + Presence for lobby/game realtime state.
- Static quality gates:
  - `mix format --check-formatted`
  - `mix credo --strict`
  - `mix dialyzer`
  - `mix test`
- Recommended additions:
  - `stream_data` for property tests on move legality/state transitions.
  - `sobelow` for security checks before release.

## Delivery Stages

### Stage 0 - Bootstrap + CI Baseline
Scope:
- Create Phoenix LiveView project with PostgreSQL.
- Set up base layout, asset pipeline, and simple navigation shell (`/`, `/lobby`, `/game/:id`, `/leaderboard`, `/profile/:username`).
- Add CI pipeline with formatter, credo, dialyzer, tests.
- Add seed task for local sample users and games.

Tests:
- Smoke test: app boots and core routes return expected HTTP status.
- CI validation job that fails on format/lint/type/test regressions.

Exit criteria:
- `mix test`, `mix credo --strict`, `mix dialyzer`, `mix format --check-formatted` all green in CI.

### Stage 1 - Accounts (Username Onboarding)
Scope:
- `users` table with:
  - `id`, `username`, `rating` (default `1000`), `role`, `banned_at`, timestamps.
- Session-based onboarding:
  - If no user in session: force `/onboarding` username form.
  - Validate uniqueness and format.
- Profile page with:
  - Current rating, W/L/D totals, recent games list placeholder.
- Username change is not supported in v1 (immutable after creation).

Tests:
- Changeset tests for username validation and uniqueness.
- Controller/LiveView tests for onboarding redirects and successful session creation.
- Authorization test: anonymous users cannot access lobby/game pages.

Exit criteria:
- New user can create username and land in lobby in one flow.

### Stage 2 - Core Chess Domain Engine
Scope:
- Domain modules:
  - Board representation
  - Move generation and legality checks
  - Turn handling
  - Check/checkmate/stalemate
  - Draw detection with full v1 enforcement:
    - insufficient material
    - threefold repetition
    - 50-move rule
  - SAN move notation generation
- Persist canonical move list and resulting FEN snapshots.

Tests:
- Unit tests for each piece movement and illegal-move rejection.
- Special move tests: castling, en passant, promotion.
- End-condition tests: checkmate/stalemate/draw.
- Property tests:
  - Legal move never leaves own king in check.
  - Applying and undoing deterministic sequences preserves board invariants.

Exit criteria:
- Engine is deterministic and fully test-covered for standard rules.

### Stage 3 - Realtime Lobby + Match Proposals
Scope:
- `games` table with:
  - `id`, `white_user_id`, `black_user_id`, `status`, `time_control` (`15+10` initially), `rated` bool, timestamps.
- `game_challenges` table for lobby proposals:
  - creator, optional target user, color preference (`white|black|random`), status.
- Lobby LiveView:
  - Online users (Presence)
  - Open challenges and in-progress games
  - Create challenge (15+10 only for v1)
  - Accept/decline challenge
- Matchmaking assignment handles random color preference.

Tests:
- Context tests for challenge lifecycle (create/accept/decline/expire).
- LiveView tests: lobby list updates across connected clients.
- Concurrency tests: only one accept succeeds when two users race.

Exit criteria:
- Two users can match from lobby into a created game reliably.

### Stage 4 - Realtime Game Room (Board + Clocks + Moves Sidebar)
Scope:
- Game LiveView with:
  - 8x8 board + piece rendering
  - Click-click move flow
  - Drag-drop move flow
  - Legal move highlights
  - Clock controls for 15+10 (increment after each move)
  - Moves panel with SAN and per-move elapsed time
  - Material advantage display for side to move
- Realtime synchronization through PubSub:
  - Moves, clock ticks, resignations, draw offers (if included), reconnect recovery.
- Server-authoritative move validation and clock state.

Tests:
- LiveView integration tests for move submission and board rerender.
- Clock tests for timeout behavior and increment application.
- Reconnect tests: client recovers correct board/clock from persisted state.
- Security tests: illegal/forged move events are rejected server-side.

Exit criteria:
- Full playable realtime chess game with accurate clocks and move list.

### Stage 5 - Ratings (ELO 1000 Baseline) + History + Leaderboard
Scope:
- End-of-game rating updates via ELO formula:
  - K-factor strategy (e.g., 32 default; configurable).
- Persist rating deltas on each finished game.
- User game history page:
  - Opponent, color, result, rating change, timestamps.
- Leaderboard page:
  - Top players by rating with W/L/D stats.

Tests:
- Unit tests for ELO calculations and edge cases (upsets, draws, equal ratings).
- Transaction tests ensuring game result + both rating updates are atomic.
- Leaderboard query tests for ordering and pagination correctness.

Exit criteria:
- Rated results update both players consistently and appear in history/leaderboard.

### Stage 6 - Reliability, Observability, and UX Polish
Scope:
- Telemetry metrics for game creation, move latency, disconnects, timeout endings.
- Rate limiting on challenge creation and move events.
- Anti-cheat baseline controls:
  - Strict server validation
  - Event throttling
  - Audit logs for suspicious flows
- UI polish inspired by chess.com:
  - Responsive board layout
  - Strong visual hierarchy for clocks/moves/material
  - Status banners (check, checkmate, draw, reconnecting)
- Add support hooks for future time controls.
- Admin/moderation panel:
  - rename user
  - ban/unban user
  - void game and reverse rating changes with audit record

Tests:
- Load-oriented integration tests for multiple simultaneous games.
- Regression tests for reconnect + timeout races.
- Accessibility checks (keyboard interaction for move selection and ARIA labels).
- Admin authorization and audit tests for all moderation actions.

Exit criteria:
- Stable v1 with measurable operational signals and production-ready UX.

## Suggested Data Model (Initial)

- `users`
- `games`
- `game_moves`
- `game_challenges`
- `user_stats` (optional denormalized counters)
- `rating_events`
- `moderation_actions`

## Test Strategy by Layer

- Domain unit tests: chess rules, clock math, ELO math.
- Context tests: lobby, game lifecycle, persistence transactions.
- LiveView tests: UI behaviors and realtime updates.
- Property tests: move/state invariants.
- End-to-end happy paths:
  - onboarding -> lobby -> challenge -> game -> rating update.

## Definition of Done (per PR)

- Feature implemented behind tests.
- No formatter/lint/type issues.
- Migration + rollback path included for schema changes.
- Telemetry and logs added for critical flows.
- User-visible behavior documented in changelog/notes.

## Initial Milestone Plan

1. Milestone A: Stages 0-1 (foundation + onboarding)
2. Milestone B: Stages 2-3 (engine + lobby matchmaking)
3. Milestone C: Stage 4 (realtime play experience)
4. Milestone D: Stages 5-6 (ratings, leaderboard, hardening)

## Context Checkpoint Checklist

Use this checklist to resume work after clearing thread context.

### Completed in this thread

- [x] Product decisions confirmed (username-only auth, one active game, both challenge types, no premoves, rated-only, global leaderboard, admin tools in v1).
- [x] Phoenix LiveView project scaffolded in this repo.
- [x] Stage 0 route shell placeholders created:
  - `/lobby`
  - `/game/:id`
  - `/leaderboard`
  - `/profile/:username`
- [x] Stage 1 onboarding/auth baseline implemented:
  - `/onboarding` flow
  - unique username validation
  - session-backed current user
  - protected routes requiring authentication
- [x] `users` migration added with `rating` default `1000`, `role`, and `banned_at`.
- [x] Sample seed users added.
- [x] CI workflow added with format/compile/credo/test/dialyzer steps.
- [x] Initial tests added for:
  - accounts username validation/uniqueness
  - onboarding flow
  - route protection
- [x] Static checks and tests passed together via `mix quality` (February 7, 2026) against temporary local Postgres (`127.0.0.1:55432`).
- [x] Stage 3 lobby/matchmaking baseline implemented:
  - `games` and `game_challenges` schema migrations added.
  - `ChessLv.Play` context added for challenge lifecycle and game creation.
  - race-safe challenge accept implemented with transaction + row lock.
  - Presence-backed lobby implemented (online users + realtime open challenge/in-progress game lists).
  - Lobby actions implemented: create, accept, decline, cancel challenge.
- [x] Shell pages now use persisted data instead of placeholders:
  - `GameLive` loads real game records.
  - `LeaderboardLive` renders rating and W/L/D rows.
  - `ProfileLive` renders stats + recent games from DB.
- [x] Stage 3 tests added and passing:
  - `test/chess_lv/play_test.exs`
  - `test/chess_lv_web/live/lobby_live_test.exs`
  - `test/support/fixtures/play_fixtures.ex`
- [x] Seed data expanded for Stage 3 with idempotent sample challenge/game rows.
- [x] Full quality gate passed via `mix precommit` (February 8, 2026) using temporary local Postgres (`127.0.0.1:55432`).
- [x] Stage 2 chess engine baseline implemented:
  - Added `ChessLv.Chess` domain with FEN parsing/serialization, legal move generation, move application, SAN output, check/checkmate, stalemate, and draw-rule detection (threefold repetition, 50-move, insufficient material).
  - Added `game_moves` persistence schema + migration for canonical move history (`san`, `uci`, `fen`, `ply`).
  - Added `Play.submit_move/3` and `Play.list_game_moves/1` for server-authoritative move validation and transactional game/move persistence updates.
  - Added Stage 2-focused tests:
    - `test/chess_lv/chess_test.exs`
    - `test/chess_lv/play_test.exs` (new game-move lifecycle coverage)
- [x] Database config updated to support Unix socket `PGHOST` values via Ecto `:socket_dir` in `dev` and `test`, enabling system-Postgres runs without temp DB.
- [x] Full quality gate passed via `mix precommit` (February 8, 2026) using system Postgres socket auth (`PGHOST=/var/run/postgresql`, `PGUSER=rick`).

### In Progress / Verify Before Next Stage

- [x] Run full quality gate successfully in local environment:
  - `mix format --check-formatted`
  - `mix compile --warnings-as-errors`
  - `mix ecto.create && mix ecto.migrate`
  - `mix test`
  - `mix credo --strict`
  - `mix dialyzer`
- [x] Confirm PostgreSQL config supports env-driven `PG*` overrides for `dev` and `test`.
- [x] System PostgreSQL runs are supported through Unix socket host configuration (`PGHOST` socket path maps to Ecto `:socket_dir`).
- [ ] Confirm admin/moderation UX acceptance criteria before Stage 6 implementation.

### Next Implementation Order

- [x] Stage 2: chess engine domain (board state, legality, SAN, draw rules).
- [ ] Stage 4: playable realtime game room (board interactions, clocks, moves panel).
- [ ] Stage 5: ELO updates and rating events (leaderboard/profile query scaffolding is in place, rating math is not).
- [ ] Stage 6: moderation panel, observability, hardening, polish.

### Canonical Resume Commands

```bash
mix deps.get
PGHOST=/var/run/postgresql PGUSER=rick PGPASSWORD=postgres mix ecto.create
PGHOST=/var/run/postgresql PGUSER=rick PGPASSWORD=postgres mix ecto.migrate
PGHOST=/var/run/postgresql PGUSER=rick PGPASSWORD=postgres mix test
PGHOST=/var/run/postgresql PGUSER=rick PGPASSWORD=postgres mix quality
```

If system PostgreSQL auth blocks local runs, start isolated temp PostgreSQL and then run checks:

```bash
rm -rf /tmp/chess_lv_pgdata /tmp/chess_lv_pg.log
initdb -D /tmp/chess_lv_pgdata -A trust -U postgres
pg_ctl -D /tmp/chess_lv_pgdata -l /tmp/chess_lv_pg.log -o "-h 127.0.0.1 -k /tmp/chess_lv_pgdata -p 55432" start
PGHOST=127.0.0.1 PGPORT=55432 PGUSER=postgres PGDATABASE=chess_lv_test mix quality
pg_ctl -D /tmp/chess_lv_pgdata stop
```
