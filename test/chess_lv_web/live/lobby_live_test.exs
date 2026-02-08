defmodule ChessLvWeb.LobbyLiveTest do
  use ChessLvWeb.ConnCase

  import Phoenix.LiveViewTest

  alias ChessLv.Play
  alias ChessLv.Play.Game
  alias ChessLv.Repo

  test "creating a challenge updates connected lobby clients", %{conn: conn} do
    creator = user_fixture()
    opponent = user_fixture()

    {:ok, creator_view, _html} = conn |> log_in_user(creator) |> live(~p"/lobby")
    {:ok, opponent_view, _html} = conn |> recycle() |> log_in_user(opponent) |> live(~p"/lobby")

    render_submit(element(creator_view, "#challenge-form"), %{
      "challenge" => %{"target_username" => "", "color_preference" => "random"}
    })

    [challenge] = Play.list_open_challenges()

    assert has_element?(creator_view, "#challenge-#{challenge.id}")
    assert has_element?(opponent_view, "#challenge-#{challenge.id}")
  end

  test "accepting a challenge creates one game and redirects acceptor", %{conn: conn} do
    creator = user_fixture()
    opponent = user_fixture()

    {:ok, creator_view, _html} = conn |> log_in_user(creator) |> live(~p"/lobby")
    {:ok, opponent_view, _html} = conn |> recycle() |> log_in_user(opponent) |> live(~p"/lobby")

    render_submit(element(creator_view, "#challenge-form"), %{
      "challenge" => %{"target_username" => "", "color_preference" => "random"}
    })

    [challenge] = Play.list_open_challenges()

    assert {:error, {:live_redirect, %{to: to_path}}} =
             render_click(element(opponent_view, "#accept-challenge-#{challenge.id}"))

    assert String.starts_with?(to_path, "/game/")
    assert Repo.aggregate(Game, :count, :id) == 1
  end
end
