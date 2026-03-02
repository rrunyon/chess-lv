# CLAUDE.md

## Project Overview

ChessLv is a multiplayer realtime chess application built with Elixir, Phoenix 1.8, and LiveView. It uses PostgreSQL for persistence and Phoenix PubSub + Presence for realtime lobby/game state. The chess engine is implemented as a pure domain module with no UI coupling.

## Quick Reference

```bash
# Install dependencies
mix deps.get

# Database setup (create + migrate + seed)
mix ecto.setup

# Run the dev server
mix phx.server

# Run tests (auto-creates/migrates DB)
mix test

# Full quality gate (format, compile warnings, credo, dialyzer, tests)
mix quality

# Pre-commit check (compile warnings, unlock unused deps, format, then quality)
mix precommit
```

## Database Configuration

PostgreSQL connection is configured via environment variables in `config/dev.exs` and `config/test.exs`:

- `PGHOST` - hostname or Unix socket path (socket paths starting with `/` use Ecto `:socket_dir`)
- `PGPORT` - port (default: 5432)
- `PGUSER` - username (default: `$USER` or `postgres`)
- `PGPASSWORD` - password (omitted if empty for peer auth)
- `PGDATABASE` - database name (default: `chess_lv_dev` / `chess_lv_test`)

If system PostgreSQL is unavailable, start a temporary instance:

```bash
initdb -D /tmp/chess_lv_pgdata -A trust -U postgres
pg_ctl -D /tmp/chess_lv_pgdata -l /tmp/chess_lv_pg.log -o "-h 127.0.0.1 -k /tmp/chess_lv_pgdata -p 55432" start
PGHOST=127.0.0.1 PGPORT=55432 PGUSER=postgres mix quality
pg_ctl -D /tmp/chess_lv_pgdata stop
```

## Architecture

### Domain Layer (`lib/chess_lv/`)

- `ChessLv.Chess` - Pure chess engine: FEN parsing/serialization, legal move generation, move application, SAN notation, check/checkmate/stalemate detection, draw rules (threefold repetition, 50-move, insufficient material)
- `ChessLv.Chess.Position` - Board state struct (board map, side to move, castling rights, en passant, clocks, repetition tracking)
- `ChessLv.Chess.Move` - Move struct (from/to squares, piece, promotion, castling, SAN/UCI strings)
- `ChessLv.Accounts` - User registration and lookup (username-only auth, no passwords)
- `ChessLv.Play` - Game/challenge lifecycle: create/accept/decline/cancel challenges, submit moves with server-authoritative validation, leaderboard queries, W/L/D records

### Schemas

- `ChessLv.Accounts.User` - `id`, `username` (unique), `rating` (default 1000), `role`, `banned_at`
- `ChessLv.Play.Game` - `white_user_id`, `black_user_id`, `status`, `result`, `initial_fen`, `current_fen`, `moves_count`, `time_control`, `rated`
- `ChessLv.Play.GameChallenge` - `creator_user_id`, `target_user_id`, `color_preference`, `status`, `expires_at`
- `ChessLv.Play.GameMove` - `game_id`, `moved_by_user_id`, `ply`, `san`, `uci`, `fen`, `move_time_ms`

### Web Layer (`lib/chess_lv_web/`)

- `ChessLvWeb.Router` - Routes with session-based auth pipelines
- `ChessLvWeb.UserAuth` - Plug + LiveView on_mount for session-based authentication
- `ChessLvWeb.Presence` - Phoenix Presence for online user tracking
- LiveViews: `LobbyLive`, `GameLive`, `LeaderboardLive`, `ProfileLive`
- Controllers: `OnboardingController` (username registration), `PageController` (landing page)

### Routes

- `/` - Landing page
- `/onboarding` - Username registration (redirects to lobby if already authenticated)
- `/lobby` - Challenge creation/acceptance, online users, in-progress games (requires auth)
- `/game/:id` - Game room (requires auth)
- `/leaderboard` - Global leaderboard (requires auth)
- `/profile/:username` - Player profile with stats and recent games (requires auth)

## Testing

```bash
# Run all tests
mix test

# Run a specific test file
mix test test/chess_lv/chess_test.exs

# Run previously failed tests
mix test --failed
```

Test support files are in `test/support/`:
- `ConnCase` and `DataCase` for test setup
- `AccountsFixtures` and `PlayFixtures` for test data factories

## Code Quality

The project enforces these checks via `mix quality` (run in test env):

1. `mix format --check-formatted` - Code formatting
2. `mix compile --warnings-as-errors` - No compiler warnings
3. `mix credo --strict` - Static analysis
4. `mix dialyzer` - Type checking
5. `mix test` - Test suite

Use `mix precommit` before committing, which also runs `mix format` and `deps.unlock --unused`.

## Key Conventions

- Use `Req` for HTTP requests (already included); never use HTTPoison, Tesla, or httpc
- Use LiveView streams for collections, never assign raw lists
- Use `to_form/2` for forms; never pass changesets directly to templates
- Use `<.input>` component from `core_components.ex` for form inputs
- Use `<.icon name="hero-x-mark">` for icons; never use Heroicons modules
- Templates must begin with `<Layouts.app flash={@flash} ...>`
- Tailwind CSS v4 syntax (no `tailwind.config.js`, no `@apply`)
- No inline `<script>` tags; use colocated JS hooks with `.` prefix names
- Never nest multiple modules in the same file
- Migrations: always use `mix ecto.gen.migration migration_name`
- Fields set programmatically (like `user_id`) must not appear in `cast` calls

## Implementation Status

Completed: Stages 0-3 (project bootstrap, accounts/onboarding, chess engine, lobby/matchmaking)

Next up: Stage 4 (realtime game room with board, clocks, moves panel), Stage 5 (ELO ratings), Stage 6 (admin/moderation, polish)

See `implementation.md` for the full delivery plan and context checkpoint.
