defmodule ChessLv.Repo.Migrations.CreateGamesAndGameChallenges do
  use Ecto.Migration

  def change do
    create table(:game_challenges) do
      add :creator_user_id, references(:users, on_delete: :delete_all), null: false
      add :target_user_id, references(:users, on_delete: :nilify_all)
      add :accepted_by_user_id, references(:users, on_delete: :nilify_all)
      add :color_preference, :string, null: false, default: "random"
      add :status, :string, null: false, default: "open"
      add :time_control, :string, null: false, default: "15+10"
      add :rated, :boolean, null: false, default: true
      add :expires_at, :utc_datetime, null: false
      add :accepted_at, :utc_datetime
      add :closed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:game_challenges, [:creator_user_id])
    create index(:game_challenges, [:target_user_id])
    create index(:game_challenges, [:status])
    create index(:game_challenges, [:expires_at])

    create unique_index(:game_challenges, [:creator_user_id],
             where: "status = 'open'",
             name: :game_challenges_creator_open_idx
           )

    create constraint(:game_challenges, :creator_target_must_differ,
             check: "target_user_id IS NULL OR creator_user_id <> target_user_id"
           )

    create constraint(:game_challenges, :valid_challenge_status,
             check: "status IN ('open', 'accepted', 'declined', 'cancelled', 'expired')"
           )

    create constraint(:game_challenges, :valid_color_preference,
             check: "color_preference IN ('white', 'black', 'random')"
           )

    create table(:games) do
      add :white_user_id, references(:users, on_delete: :restrict), null: false
      add :black_user_id, references(:users, on_delete: :restrict), null: false
      add :winner_user_id, references(:users, on_delete: :nilify_all)
      add :source_challenge_id, references(:game_challenges, on_delete: :nilify_all)
      add :status, :string, null: false, default: "in_progress"
      add :result, :string
      add :time_control, :string, null: false, default: "15+10"
      add :rated, :boolean, null: false, default: true

      add :initial_fen, :string,
        null: false,
        default: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

      add :current_fen, :string,
        null: false,
        default: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

      add :moves_count, :integer, null: false, default: 0
      add :started_at, :utc_datetime, null: false
      add :finished_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:games, [:white_user_id])
    create index(:games, [:black_user_id])
    create index(:games, [:winner_user_id])
    create index(:games, [:source_challenge_id])
    create index(:games, [:status])
    create index(:games, [:inserted_at])

    create constraint(:games, :players_must_differ, check: "white_user_id <> black_user_id")

    create constraint(:games, :valid_game_status,
             check: "status IN ('in_progress', 'finished', 'void')"
           )

    create constraint(:games, :valid_game_result,
             check: "result IS NULL OR result IN ('white_win', 'black_win', 'draw', 'void')"
           )
  end
end
