defmodule ChessLv.PlayTest do
  use ChessLv.DataCase

  alias ChessLv.Play
  alias ChessLv.Play.Game
  alias ChessLv.Play.GameMove
  alias ChessLv.Repo

  import ChessLv.AccountsFixtures
  import ChessLv.PlayFixtures

  describe "challenge lifecycle" do
    test "create_challenge/2 creates an open challenge" do
      creator = user_fixture()
      target = user_fixture()

      assert {:ok, challenge} =
               Play.create_challenge(creator, %{
                 "target_username" => target.username,
                 "color_preference" => "black"
               })

      assert challenge.creator_user_id == creator.id
      assert challenge.target_user_id == target.id
      assert challenge.color_preference == "black"
      assert challenge.status == "open"
    end

    test "create_challenge/2 prevents duplicate open challenges by creator" do
      creator = user_fixture()
      assert {:ok, _challenge} = Play.create_challenge(creator, %{})

      assert {:error, :open_challenge_exists} = Play.create_challenge(creator, %{})
    end

    test "accept_challenge/3 creates game and closes challenge" do
      creator = user_fixture()
      acceptor = user_fixture()
      challenge = challenge_fixture(creator)

      assert {:ok, %Game{} = game} =
               Play.accept_challenge(challenge.id, acceptor, randomizer: fn -> true end)

      assert game.status == "in_progress"
      assert game.white_user_id == creator.id
      assert game.black_user_id == acceptor.id

      reloaded_challenge = Play.get_challenge(challenge.id)
      assert reloaded_challenge.status == "accepted"
      assert reloaded_challenge.accepted_by_user_id == acceptor.id
    end

    test "accept_challenge/2 is race safe" do
      creator = user_fixture()
      player_one = user_fixture()
      player_two = user_fixture()
      challenge = challenge_fixture(creator)

      task_one =
        Task.async(fn ->
          Play.accept_challenge(challenge.id, player_one, randomizer: fn -> true end)
        end)

      task_two =
        Task.async(fn ->
          Play.accept_challenge(challenge.id, player_two, randomizer: fn -> false end)
        end)

      results = [Task.await(task_one), Task.await(task_two)]

      assert Enum.count(results, fn result -> match?({:ok, %Game{}}, result) end) == 1
      assert Enum.count(results, fn result -> match?({:error, _}, result) end) == 1

      assert Repo.aggregate(Game, :count, :id) == 1
    end

    test "cancel and decline transitions enforce ownership" do
      creator = user_fixture()
      target = user_fixture()
      intruder = user_fixture()

      open_challenge = challenge_fixture(creator, %{"target_username" => target.username})
      assert {:error, :challenge_unavailable} = Play.cancel_challenge(open_challenge.id, intruder)
      assert {:ok, _challenge} = Play.decline_challenge(open_challenge.id, target)

      open_challenge = challenge_fixture(creator, %{})
      assert {:ok, _challenge} = Play.cancel_challenge(open_challenge.id, creator)
    end
  end

  describe "stats and leaderboard" do
    test "user_record/1 calculates wins, losses, and draws" do
      user = user_fixture()
      opponent = user_fixture()

      game_fixture(%{
        white_user: user,
        black_user: opponent,
        status: "finished",
        result: "white_win"
      })

      game_fixture(%{
        white_user: user,
        black_user: opponent,
        status: "finished",
        result: "black_win"
      })

      game_fixture(%{white_user: user, black_user: opponent, status: "finished", result: "draw"})

      assert %{wins: 1, losses: 1, draws: 1, played: 3} = Play.user_record(user.id)
    end

    test "leaderboard/1 is ordered by rating and includes record stats" do
      high = user_fixture(%{username: unique_username()})
      low = user_fixture(%{username: unique_username()})

      Repo.update_all(from(u in ChessLv.Accounts.User, where: u.id == ^high.id),
        set: [rating: 1250]
      )

      Repo.update_all(from(u in ChessLv.Accounts.User, where: u.id == ^low.id),
        set: [rating: 980]
      )

      game_fixture(%{white_user: high, black_user: low, status: "finished", result: "white_win"})

      entries = Play.leaderboard(limit: 10)
      [first | _rest] = entries
      low_entry = Enum.find(entries, &(&1.user.id == low.id))

      assert first.user.id == high.id
      assert first.wins == 1
      assert low_entry.user.id == low.id
      assert low_entry.losses == 1
    end
  end

  describe "game moves" do
    test "submit_move/3 validates, persists SAN/FEN, and increments ply" do
      white = user_fixture()
      black = user_fixture()
      game = game_fixture(%{white_user: white, black_user: black})

      assert {:ok, result} = Play.submit_move(game, white, %{"from" => "e2", "to" => "e4"})

      assert result.status == :in_progress
      assert result.move.ply == 1
      assert result.move.uci == "e2e4"
      assert result.move.san == "e4"
      assert result.game.moves_count == 1
      assert result.game.status == "in_progress"

      assert result.game.current_fen ==
               "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1"

      assert [%GameMove{} = move] = Play.list_game_moves(result.game.id)
      assert move.san == "e4"
      assert move.fen == result.game.current_fen
    end

    test "submit_move/3 enforces turn ownership" do
      white = user_fixture()
      black = user_fixture()
      game = game_fixture(%{white_user: white, black_user: black})

      assert {:error, :not_players_turn} =
               Play.submit_move(game, black, %{"from" => "e7", "to" => "e5"})
    end

    test "submit_move/3 updates game result when checkmate is reached" do
      white = user_fixture()
      black = user_fixture()
      game = game_fixture(%{white_user: white, black_user: black})

      assert {:ok, step_one} = Play.submit_move(game, white, %{"from" => "f2", "to" => "f3"})

      assert {:ok, step_two} =
               Play.submit_move(step_one.game, black, %{"from" => "e7", "to" => "e5"})

      assert {:ok, step_three} =
               Play.submit_move(step_two.game, white, %{"from" => "g2", "to" => "g4"})

      assert {:ok, step_four} =
               Play.submit_move(step_three.game, black, %{"from" => "d8", "to" => "h4"})

      assert step_four.status == {:checkmate, :black}
      assert step_four.game.status == "finished"
      assert step_four.game.result == "black_win"
      assert step_four.game.winner_user_id == black.id
      assert step_four.move.san == "Qh4#"

      assert Repo.aggregate(GameMove, :count, :id) == 4
    end
  end
end
