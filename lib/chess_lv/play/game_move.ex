defmodule ChessLv.Play.GameMove do
  @moduledoc false

  use Ecto.Schema
  import Ecto.Changeset

  alias ChessLv.Accounts.User
  alias ChessLv.Play.Game

  schema "game_moves" do
    field :ply, :integer
    field :san, :string
    field :uci, :string
    field :fen, :string
    field :move_time_ms, :integer

    belongs_to :game, Game
    belongs_to :moved_by_user, User

    timestamps(type: :utc_datetime)
  end

  def changeset(game_move, attrs) do
    game_move
    |> cast(attrs, [:game_id, :moved_by_user_id, :ply, :san, :uci, :fen, :move_time_ms])
    |> validate_required([:game_id, :ply, :san, :uci, :fen])
    |> validate_number(:ply, greater_than: 0)
    |> validate_number(:move_time_ms, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:game_id)
    |> foreign_key_constraint(:moved_by_user_id)
    |> unique_constraint(:ply, name: :game_moves_game_id_ply_idx)
  end
end
