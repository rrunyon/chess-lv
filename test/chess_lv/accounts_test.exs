defmodule ChessLv.AccountsTest do
  use ChessLv.DataCase, async: true

  alias ChessLv.Accounts
  alias ChessLv.Accounts.User

  import ChessLv.AccountsFixtures

  describe "register_user/1" do
    test "creates a user with default rating and role" do
      assert {:ok, %User{} = user} = Accounts.register_user(%{username: unique_username()})
      assert user.rating == 1000
      assert user.role == "player"
    end

    test "rejects duplicate usernames" do
      username = unique_username()
      user_fixture(%{username: username})

      assert {:error, changeset} = Accounts.register_user(%{username: username})
      assert "has already been taken" in errors_on(changeset).username
    end

    test "rejects invalid usernames" do
      assert {:error, changeset} = Accounts.register_user(%{username: "x"})
      assert "should be at least 3 character(s)" in errors_on(changeset).username

      assert {:error, changeset} = Accounts.register_user(%{username: "bad name"})
      assert "must contain only letters, numbers, or underscores" in errors_on(changeset).username
    end
  end
end
