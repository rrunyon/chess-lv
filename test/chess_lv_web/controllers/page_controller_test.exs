defmodule ChessLvWeb.PageControllerTest do
  use ChessLvWeb.ConnCase, async: true

  test "GET / redirects unauthenticated users to onboarding", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert redirected_to(conn) == ~p"/onboarding"
  end

  test "GET / redirects authenticated users to lobby", %{conn: conn} do
    user = user_fixture()
    conn = conn |> log_in_user(user) |> get(~p"/")
    assert redirected_to(conn) == ~p"/lobby"
  end
end
