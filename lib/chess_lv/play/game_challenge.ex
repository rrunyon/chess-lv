defmodule ChessLv.Play.GameChallenge do
  @moduledoc false

  use Ecto.Schema
  import Ecto.Changeset

  alias ChessLv.Accounts.User

  @statuses ~w(open accepted declined cancelled expired)
  @color_preferences ~w(white black random)

  schema "game_challenges" do
    field :color_preference, :string, default: "random"
    field :status, :string, default: "open"
    field :time_control, :string, default: "15+10"
    field :rated, :boolean, default: true
    field :expires_at, :utc_datetime
    field :accepted_at, :utc_datetime
    field :closed_at, :utc_datetime
    field :target_username, :string, virtual: true

    belongs_to :creator_user, User
    belongs_to :target_user, User
    belongs_to :accepted_by_user, User

    timestamps(type: :utc_datetime)
  end

  def request_changeset(challenge, attrs) do
    challenge
    |> cast(attrs, [
      :target_user_id,
      :target_username,
      :color_preference,
      :time_control,
      :rated,
      :expires_at
    ])
    |> validate_required([:color_preference, :time_control, :rated, :expires_at])
    |> validate_inclusion(:color_preference, @color_preferences)
    |> validate_length(:time_control, min: 3, max: 10)
    |> foreign_key_constraint(:creator_user_id)
    |> foreign_key_constraint(:target_user_id)
    |> check_constraint(:target_user_id, name: :creator_target_must_differ)
    |> unique_constraint(:creator_user_id, name: :game_challenges_creator_open_idx)
  end

  def transition_changeset(challenge, attrs) do
    challenge
    |> cast(attrs, [:status, :accepted_by_user_id, :accepted_at, :closed_at])
    |> validate_required([:status])
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:accepted_by_user_id)
  end
end
