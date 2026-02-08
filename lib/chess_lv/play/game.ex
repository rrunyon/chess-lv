defmodule ChessLv.Play.Game do
  @moduledoc false

  use Ecto.Schema
  import Ecto.Changeset

  alias ChessLv.Accounts.User
  alias ChessLv.Play.GameChallenge
  alias ChessLv.Play.GameMove

  @statuses ~w(in_progress finished void)
  @results ~w(white_win black_win draw void)
  @start_fen "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

  schema "games" do
    field :status, :string, default: "in_progress"
    field :result, :string
    field :time_control, :string, default: "15+10"
    field :rated, :boolean, default: true
    field :initial_fen, :string, default: @start_fen
    field :current_fen, :string, default: @start_fen
    field :moves_count, :integer, default: 0
    field :started_at, :utc_datetime
    field :finished_at, :utc_datetime

    belongs_to :white_user, User
    belongs_to :black_user, User
    belongs_to :winner_user, User
    belongs_to :source_challenge, GameChallenge
    has_many :moves, GameMove

    timestamps(type: :utc_datetime)
  end

  def creation_changeset(game, attrs) do
    game
    |> cast(attrs, [
      :white_user_id,
      :black_user_id,
      :source_challenge_id,
      :time_control,
      :rated,
      :initial_fen,
      :current_fen,
      :moves_count,
      :started_at
    ])
    |> validate_required([:white_user_id, :black_user_id, :time_control, :rated, :started_at])
    |> validate_length(:time_control, min: 3, max: 10)
    |> validate_number(:moves_count, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:white_user_id)
    |> foreign_key_constraint(:black_user_id)
    |> foreign_key_constraint(:source_challenge_id)
    |> check_constraint(:black_user_id, name: :players_must_differ)
  end

  def result_changeset(game, attrs) do
    game
    |> cast(attrs, [:status, :result, :winner_user_id, :finished_at, :current_fen, :moves_count])
    |> validate_required([:status])
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:result, @results)
    |> foreign_key_constraint(:winner_user_id)
  end

  def start_fen, do: @start_fen
end
