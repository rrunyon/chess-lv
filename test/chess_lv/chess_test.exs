defmodule ChessLv.ChessTest do
  use ExUnit.Case, async: true

  alias ChessLv.Chess

  describe "fen parsing" do
    test "round-trips start position" do
      position = Chess.new()
      assert Chess.to_fen(position) == Chess.start_fen()
    end

    test "rejects invalid fen" do
      assert {:error, :invalid_fen} = Chess.from_fen("invalid")
    end
  end

  describe "move generation and legality" do
    test "start position has 20 legal moves" do
      position = Chess.new()
      assert length(Chess.legal_moves(position)) == 20
    end

    test "rejects illegal move" do
      assert {:error, :illegal_move} = Chess.apply_uci(Chess.new(), "e2e5")
    end

    test "supports castling" do
      {:ok, position} = Chess.from_fen("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")

      ucis = position |> Chess.legal_moves() |> Enum.map(& &1.uci)
      assert "e1g1" in ucis
      assert "e1c1" in ucis

      {:ok, %{position: castled_position}} = Chess.apply_uci(position, "e1c1")

      assert Chess.to_fen(castled_position) == "r3k2r/8/8/8/8/8/8/2KR3R b kq - 1 1"
    end

    test "supports en passant" do
      position =
        Chess.new()
        |> play!("e2e4")
        |> play!("a7a6")
        |> play!("e4e5")
        |> play!("d7d5")

      move = Enum.find(Chess.legal_moves(position), &(&1.uci == "e5d6"))
      assert move.en_passant_capture

      {:ok, %{position: next_position}} = Chess.apply_uci(position, "e5d6")

      assert Chess.to_fen(next_position) ==
               "rnbqkbnr/1pp1pppp/p2P4/8/8/8/PPPP1PPP/RNBQKBNR b KQkq - 0 3"
    end

    test "supports promotion and SAN" do
      {:ok, position} = Chess.from_fen("6k1/4P3/8/8/8/8/8/4K3 w - - 0 1")

      {:ok, %{move: move, position: next_position}} = Chess.apply_uci(position, "e7e8q")

      assert move.san == "e8=Q+"
      assert Chess.to_fen(next_position) == "4Q1k1/8/8/8/8/8/8/4K3 b - - 0 1"
    end

    test "reports checkmate with SAN suffix" do
      position = Chess.new()

      {:ok, %{position: position}} = Chess.apply_uci(position, "f2f3")
      {:ok, %{position: position}} = Chess.apply_uci(position, "e7e5")
      {:ok, %{position: position}} = Chess.apply_uci(position, "g2g4")
      {:ok, %{move: move, position: position}} = Chess.apply_uci(position, "d8h4")

      assert move.san == "Qh4#"
      assert Chess.game_status(position) == {:checkmate, :black}
    end
  end

  describe "draw detection" do
    test "detects stalemate" do
      {:ok, position} = Chess.from_fen("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
      assert Chess.game_status(position) == {:draw, :stalemate}
    end

    test "detects insufficient material" do
      {:ok, position} = Chess.from_fen("8/8/8/8/8/8/4k3/4K3 w - - 0 1")
      assert Chess.insufficient_material?(position)
      assert Chess.game_status(position) == {:draw, :insufficient_material}
    end

    test "detects threefold repetition" do
      position =
        Chess.new()
        |> play!("g1f3")
        |> play!("g8f6")
        |> play!("f3g1")
        |> play!("f6g8")
        |> play!("g1f3")
        |> play!("g8f6")
        |> play!("f3g1")
        |> play!("f6g8")

      assert Chess.threefold_repetition?(position)
      assert Chess.game_status(position) == {:draw, :threefold_repetition}
    end

    test "detects fifty-move rule" do
      {:ok, position} = Chess.from_fen("k7/8/2K5/8/8/8/8/7R w - - 100 1")
      assert Chess.fifty_move_rule?(position)
      assert Chess.game_status(position) == {:draw, :fifty_move_rule}
    end
  end

  defp play!(position, uci) do
    {:ok, %{position: next_position}} = Chess.apply_uci(position, uci)
    next_position
  end
end
