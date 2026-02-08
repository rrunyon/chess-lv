defmodule ChessLv.AccountsFixtures do
  @moduledoc false

  alias ChessLv.Accounts

  def unique_username, do: "user_#{System.unique_integer([:positive])}"

  def user_fixture(attrs \\ %{}) do
    {:ok, user} =
      attrs
      |> Enum.into(%{username: unique_username()})
      |> Accounts.register_user()

    user
  end
end
