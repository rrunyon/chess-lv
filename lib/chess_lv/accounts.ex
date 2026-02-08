defmodule ChessLv.Accounts do
  @moduledoc false

  import Ecto.Query, warn: false
  alias ChessLv.Accounts.User
  alias ChessLv.Repo

  def list_users do
    Repo.all(from u in User, order_by: [desc: u.rating, asc: u.username])
  end

  def get_user(id) when is_integer(id), do: Repo.get(User, id)
  def get_user(_), do: nil

  def get_user!(id), do: Repo.get!(User, id)

  def get_user_by_username(username) when is_binary(username) do
    Repo.get_by(User, username: username)
  end

  def get_user_by_username(_), do: nil

  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  def change_user_registration(%User{} = user, attrs \\ %{}) do
    User.registration_changeset(user, attrs)
  end
end
