defmodule ChessLv.Repo.Migrations.CreateGameMoves do
  use Ecto.Migration

  def change do
    create table(:game_moves) do
      add :game_id, references(:games, on_delete: :delete_all), null: false
      add :moved_by_user_id, references(:users, on_delete: :nilify_all)
      add :ply, :integer, null: false
      add :san, :string, null: false
      add :uci, :string, null: false
      add :fen, :string, null: false
      add :move_time_ms, :integer

      timestamps(type: :utc_datetime)
    end

    create index(:game_moves, [:game_id])
    create index(:game_moves, [:moved_by_user_id])

    create unique_index(:game_moves, [:game_id, :ply], name: :game_moves_game_id_ply_idx)

    create constraint(:game_moves, :game_moves_positive_ply, check: "ply > 0")

    create constraint(:game_moves, :game_moves_non_negative_move_time,
             check: "move_time_ms IS NULL OR move_time_ms >= 0"
           )
  end
end
