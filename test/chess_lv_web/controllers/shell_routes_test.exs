defmodule ChessLvWeb.ShellRoutesTest do
  use ChessLvWeb.ConnCase, async: true
  import ChessLv.PlayFixtures

  test "anonymous user is redirected from shell routes", %{conn: conn} do
    for path <- ["/lobby", "/game/123", "/leaderboard", "/profile/demo_user"] do
      response_conn = conn |> recycle() |> get(path)
      assert redirected_to(response_conn) == ~p"/onboarding"
    end
  end

  test "authenticated user can load shell routes", %{conn: conn} do
    user = user_fixture()
    opponent = user_fixture()
    game = game_fixture(white_user: user, black_user: opponent)
    conn = log_in_user(conn, user)

    assert html_response(get(conn, ~p"/lobby"), 200) =~ "Create Challenge"

    assert html_response(get(conn, ~p"/game/#{game.id}"), 200) =~
             "@#{user.username} vs @#{opponent.username}"

    assert html_response(get(conn, ~p"/leaderboard"), 200) =~ "Global Ratings"
    assert html_response(get(conn, ~p"/profile/#{user.username}"), 200) =~ "Recent Games"
  end
end
