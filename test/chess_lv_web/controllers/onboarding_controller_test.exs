defmodule ChessLvWeb.OnboardingControllerTest do
  use ChessLvWeb.ConnCase, async: true

  alias ChessLv.Accounts

  test "GET /onboarding renders onboarding form", %{conn: conn} do
    conn = get(conn, ~p"/onboarding")
    assert html_response(conn, 200) =~ "Choose your username"
  end

  test "POST /onboarding creates account and session", %{conn: conn} do
    username = unique_username()
    conn = post(conn, ~p"/onboarding", user: %{username: username})
    assert redirected_to(conn) == ~p"/lobby"

    assert %{} = get_session(conn)
    assert is_integer(get_session(conn, :user_id))
    assert Accounts.get_user(get_session(conn, :user_id)).username == username
  end

  test "POST /onboarding with invalid username renders errors", %{conn: conn} do
    conn = post(conn, ~p"/onboarding", user: %{username: "x"})
    assert html_response(conn, 422) =~ "should be at least 3 character(s)"
  end

  test "authenticated users are redirected out of onboarding", %{conn: conn} do
    user = user_fixture()
    conn = conn |> log_in_user(user) |> get(~p"/onboarding")
    assert redirected_to(conn) == ~p"/lobby"
  end
end
