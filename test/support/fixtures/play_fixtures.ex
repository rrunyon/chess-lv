defmodule ChessLv.PlayFixtures do
  @moduledoc false

  alias ChessLv.Play
  alias ChessLv.Play.Game
  alias ChessLv.Repo

  import ChessLv.AccountsFixtures

  def challenge_fixture(creator \\ user_fixture(), attrs \\ %{}) do
    params =
      attrs
      |> Enum.into(%{})
      |> Map.put_new("color_preference", "random")
      |> Map.put_new("target_username", "")

    {:ok, challenge} = Play.create_challenge(creator, params)
    challenge
  end

  def game_fixture(attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})

    white_user = Map.get(attrs, :white_user, user_fixture())
    black_user = Map.get(attrs, :black_user, user_fixture())

    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {:ok, game} =
      %Game{}
      |> Game.creation_changeset(%{
        white_user_id: white_user.id,
        black_user_id: black_user.id,
        source_challenge_id: Map.get(attrs, :source_challenge_id),
        time_control: Map.get(attrs, :time_control, "15+10"),
        rated: Map.get(attrs, :rated, true),
        initial_fen: Game.start_fen(),
        current_fen: Map.get(attrs, :current_fen, Game.start_fen()),
        moves_count: Map.get(attrs, :moves_count, 0),
        started_at: Map.get(attrs, :started_at, now)
      })
      |> Repo.insert()

    game
    |> maybe_finish_game(attrs, now)
    |> Repo.preload([:white_user, :black_user, :winner_user])
  end

  defp maybe_finish_game(game, attrs, now) do
    case Map.get(attrs, :status, "in_progress") do
      "finished" ->
        result = Map.get(attrs, :result, "draw")

        winner_user_id =
          case result do
            "white_win" -> game.white_user_id
            "black_win" -> game.black_user_id
            _ -> nil
          end

        {:ok, game} =
          game
          |> Game.result_changeset(%{
            status: "finished",
            result: result,
            winner_user_id: winner_user_id,
            finished_at: Map.get(attrs, :finished_at, now),
            moves_count: Map.get(attrs, :moves_count, game.moves_count)
          })
          |> Repo.update()

        game

      "void" ->
        {:ok, game} =
          game
          |> Game.result_changeset(%{
            status: "void",
            result: "void",
            finished_at: Map.get(attrs, :finished_at, now),
            moves_count: Map.get(attrs, :moves_count, game.moves_count)
          })
          |> Repo.update()

        game

      _ ->
        game
    end
  end
end
