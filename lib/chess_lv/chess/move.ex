defmodule ChessLv.Chess.Move do
  @moduledoc false

  alias ChessLv.Chess.Position

  @type t :: %__MODULE__{
          from: Position.square(),
          to: Position.square(),
          piece: Position.piece(),
          captured_piece: Position.piece() | nil,
          promotion: Position.piece_type() | nil,
          castle: :kingside | :queenside | nil,
          san: String.t() | nil,
          uci: String.t(),
          capture: boolean(),
          double_pawn_push: boolean(),
          en_passant_capture: boolean()
        }

  defstruct from: nil,
            to: nil,
            piece: nil,
            captured_piece: nil,
            promotion: nil,
            castle: nil,
            san: nil,
            uci: nil,
            capture: false,
            double_pawn_push: false,
            en_passant_capture: false
end
