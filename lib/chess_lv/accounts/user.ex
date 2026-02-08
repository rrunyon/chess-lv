defmodule ChessLv.Accounts.User do
  @moduledoc false

  use Ecto.Schema
  import Ecto.Changeset

  @username_regex ~r/^[a-zA-Z0-9_]+$/
  @roles ~w(player admin)

  schema "users" do
    field :username, :string
    field :rating, :integer, default: 1000
    field :role, :string, default: "player"
    field :banned_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, [:username])
    |> validate_required([:username])
    |> validate_length(:username, min: 3, max: 20)
    |> validate_format(:username, @username_regex,
      message: "must contain only letters, numbers, or underscores"
    )
    |> put_change(:rating, 1000)
    |> put_change(:role, "player")
    |> unique_constraint(:username)
  end

  def moderation_changeset(user, attrs) do
    user
    |> cast(attrs, [:username, :role, :banned_at])
    |> validate_required([:username, :role])
    |> validate_length(:username, min: 3, max: 20)
    |> validate_format(:username, @username_regex,
      message: "must contain only letters, numbers, or underscores"
    )
    |> validate_inclusion(:role, @roles)
    |> unique_constraint(:username)
  end
end
