defmodule ChessLv.Chess.Position do
  @moduledoc false

  alias ChessLv.Chess.Move

  @type color :: :white | :black
  @type piece_type :: :pawn | :knight | :bishop | :rook | :queen | :king
  @type piece :: {color(), piece_type()}
  @type square :: {1..8, 1..8}

  @type castling_rights :: %{
          white_kingside: boolean(),
          white_queenside: boolean(),
          black_kingside: boolean(),
          black_queenside: boolean()
        }

  @type t :: %__MODULE__{
          board: %{optional(square()) => piece()},
          side_to_move: color(),
          castling: castling_rights(),
          en_passant: square() | nil,
          halfmove_clock: non_neg_integer(),
          fullmove_number: pos_integer(),
          repetition: %{optional(String.t()) => pos_integer()},
          last_move: Move.t() | nil
        }

  defstruct board: %{},
            side_to_move: :white,
            castling: %{
              white_kingside: false,
              white_queenside: false,
              black_kingside: false,
              black_queenside: false
            },
            en_passant: nil,
            halfmove_clock: 0,
            fullmove_number: 1,
            repetition: %{},
            last_move: nil
end
