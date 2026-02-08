defmodule ChessLv.Chess do
  @moduledoc false

  alias ChessLv.Chess.Move
  alias ChessLv.Chess.Position

  @start_fen "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

  @file_to_index %{"a" => 1, "b" => 2, "c" => 3, "d" => 4, "e" => 5, "f" => 6, "g" => 7, "h" => 8}
  @index_to_file %{1 => "a", 2 => "b", 3 => "c", 4 => "d", 5 => "e", 6 => "f", 7 => "g", 8 => "h"}

  @piece_type_to_letter %{
    pawn: "",
    knight: "N",
    bishop: "B",
    rook: "R",
    queen: "Q",
    king: "K"
  }
  @promotion_map %{
    "q" => :queen,
    "queen" => :queen,
    "r" => :rook,
    "rook" => :rook,
    "b" => :bishop,
    "bishop" => :bishop,
    "n" => :knight,
    "knight" => :knight
  }

  @start_castling %{
    white_kingside: false,
    white_queenside: false,
    black_kingside: false,
    black_queenside: false
  }

  @type move_result :: %{position: Position.t(), move: Move.t(), status: game_status()}
  @type draw_reason ::
          :stalemate | :insufficient_material | :fifty_move_rule | :threefold_repetition
  @type game_status :: :in_progress | {:checkmate, Position.color()} | {:draw, draw_reason()}

  @spec start_fen() :: String.t()
  def start_fen, do: @start_fen

  @spec new() :: Position.t()
  def new, do: from_fen!(@start_fen)

  @spec from_fen(String.t(), keyword()) :: {:ok, Position.t()} | {:error, :invalid_fen}
  def from_fen(fen, opts \\ [])

  def from_fen(fen, opts) when is_binary(fen) do
    track_repetition = Keyword.get(opts, :track_repetition, true)

    with {:ok, [board, side, castling, en_passant, halfmove, fullmove]} <- parse_fen_parts(fen),
         {:ok, parsed_board} <- parse_board(board),
         {:ok, parsed_side} <- parse_side_to_move(side),
         {:ok, parsed_castling} <- parse_castling(castling),
         {:ok, parsed_en_passant} <- parse_en_passant(en_passant),
         {:ok, parsed_halfmove} <- parse_non_negative_integer(halfmove),
         {:ok, parsed_fullmove} <- parse_positive_integer(fullmove) do
      position = %Position{
        board: parsed_board,
        side_to_move: parsed_side,
        castling: parsed_castling,
        en_passant: parsed_en_passant,
        halfmove_clock: parsed_halfmove,
        fullmove_number: parsed_fullmove,
        repetition: %{},
        last_move: nil
      }

      repetition =
        if track_repetition do
          %{repetition_key(position) => 1}
        else
          %{}
        end

      {:ok, %Position{position | repetition: repetition}}
    else
      _ -> {:error, :invalid_fen}
    end
  end

  def from_fen(_, _), do: {:error, :invalid_fen}

  @spec from_fen!(String.t(), keyword()) :: Position.t()
  def from_fen!(fen, opts \\ []) do
    case from_fen(fen, opts) do
      {:ok, position} -> position
      {:error, :invalid_fen} -> raise ArgumentError, "invalid FEN: #{inspect(fen)}"
    end
  end

  @spec to_fen(Position.t()) :: String.t()
  def to_fen(%Position{} = position) do
    [
      serialize_board(position.board),
      serialize_side_to_move(position.side_to_move),
      serialize_castling(position.castling),
      serialize_en_passant(position.en_passant),
      Integer.to_string(position.halfmove_clock),
      Integer.to_string(position.fullmove_number)
    ]
    |> Enum.join(" ")
  end

  @spec fen_repetition_key(String.t()) :: {:ok, String.t()} | {:error, :invalid_fen}
  def fen_repetition_key(fen) when is_binary(fen) do
    case String.split(fen, " ", trim: true) do
      [board, side, castling, en_passant | _rest] ->
        {:ok, Enum.join([board, side, castling, en_passant], " ")}

      _ ->
        {:error, :invalid_fen}
    end
  end

  def fen_repetition_key(_), do: {:error, :invalid_fen}

  @spec repetition_key(Position.t()) :: String.t()
  def repetition_key(%Position{} = position) do
    Enum.join(
      [
        serialize_board(position.board),
        serialize_side_to_move(position.side_to_move),
        serialize_castling(position.castling),
        serialize_en_passant(position.en_passant)
      ],
      " "
    )
  end

  @spec legal_moves(Position.t()) :: [Move.t()]
  def legal_moves(%Position{} = position) do
    legal = legal_moves_without_san(position)
    Enum.map(legal, &attach_san(&1, position, legal))
  end

  @spec legal_moves_from(Position.t(), String.t() | Position.square()) :: [Move.t()]
  def legal_moves_from(%Position{} = position, square) do
    case normalize_square(square) do
      {:ok, parsed_square} -> Enum.filter(legal_moves(position), &(&1.from == parsed_square))
      _ -> []
    end
  end

  @spec apply_move(Position.t(), map() | Move.t()) :: {:ok, move_result()} | {:error, atom()}
  def apply_move(%Position{} = position, %Move{} = move) do
    with {:ok, legal_move} <- find_legal_move(position, move.from, move.to, move.promotion) do
      finalize_move(position, legal_move)
    end
  end

  def apply_move(%Position{} = position, attrs) when is_map(attrs) do
    from = fetch_attr(attrs, [:from, "from"])
    to = fetch_attr(attrs, [:to, "to"])
    promotion = fetch_attr(attrs, [:promotion, "promotion"])

    apply_move(position, from, to, promotion)
  end

  @spec apply_move(Position.t(), String.t(), String.t(), atom() | String.t() | nil) ::
          {:ok, move_result()} | {:error, atom()}
  def apply_move(position, from, to, promotion \\ nil)

  def apply_move(%Position{} = position, from, to, promotion)
      when is_binary(from) and is_binary(to) do
    with {:ok, parsed_from} <- parse_square(from),
         {:ok, parsed_to} <- parse_square(to),
         {:ok, parsed_promotion} <- normalize_promotion(promotion),
         {:ok, move} <- find_legal_move(position, parsed_from, parsed_to, parsed_promotion) do
      finalize_move(position, move)
    else
      {:error, _} = error -> error
    end
  end

  def apply_move(%Position{}, _from, _to, _promotion), do: {:error, :invalid_move_format}
  def apply_move(_, _from, _to, _promotion), do: {:error, :invalid_move_format}

  @spec apply_uci(Position.t(), String.t()) :: {:ok, move_result()} | {:error, atom()}
  def apply_uci(%Position{} = position, uci) when is_binary(uci) do
    with {:ok, from, to, promotion} <- parse_uci(uci),
         {:ok, move} <- find_legal_move(position, from, to, promotion) do
      finalize_move(position, move)
    end
  end

  def apply_uci(%Position{}, _), do: {:error, :invalid_move_format}

  @spec in_check?(Position.t(), Position.color()) :: boolean()
  def in_check?(%Position{} = position, color) when color in [:white, :black] do
    case find_king_square(position.board, color) do
      nil -> false
      king_square -> square_attacked?(position, king_square, opposite_color(color))
    end
  end

  @spec fifty_move_rule?(Position.t()) :: boolean()
  def fifty_move_rule?(%Position{} = position), do: position.halfmove_clock >= 100

  @spec threefold_repetition?(Position.t()) :: boolean()
  def threefold_repetition?(%Position{} = position) do
    Map.get(position.repetition, repetition_key(position), 0) >= 3
  end

  @spec insufficient_material?(Position.t()) :: boolean()
  def insufficient_material?(%Position{} = position) do
    no_major_material?(position.board) and insufficient_minor_material?(position.board)
  end

  @spec game_status(Position.t()) :: game_status()
  def game_status(%Position{} = position) do
    legal = legal_moves_without_san(position)

    cond do
      legal == [] and in_check?(position, position.side_to_move) ->
        {:checkmate, opposite_color(position.side_to_move)}

      legal == [] ->
        {:draw, :stalemate}

      insufficient_material?(position) ->
        {:draw, :insufficient_material}

      fifty_move_rule?(position) ->
        {:draw, :fifty_move_rule}

      threefold_repetition?(position) ->
        {:draw, :threefold_repetition}

      true ->
        :in_progress
    end
  end

  defp finalize_move(position, move) do
    next_position = apply_unchecked(position, move)
    {:ok, %{position: next_position, move: move, status: game_status(next_position)}}
  end

  defp find_legal_move(%Position{} = position, from, to, promotion) do
    case Enum.find(legal_moves(position), fn move ->
           move.from == from and move.to == to and move.promotion == promotion
         end) do
      nil -> {:error, :illegal_move}
      move -> {:ok, move}
    end
  end

  defp legal_moves_without_san(%Position{} = position) do
    side_to_move = position.side_to_move

    position
    |> pseudo_legal_moves()
    |> Enum.filter(fn move ->
      next_position = apply_unchecked(position, move)
      not in_check?(next_position, side_to_move)
    end)
  end

  defp pseudo_legal_moves(%Position{} = position) do
    position.board
    |> Enum.filter(fn {_square, {color, _piece_type}} -> color == position.side_to_move end)
    |> Enum.sort_by(fn {{file, rank}, _piece} -> {rank, file} end)
    |> Enum.flat_map(fn {square, piece} -> pseudo_moves_for_piece(position, square, piece) end)
  end

  defp pseudo_moves_for_piece(position, square, {color, :pawn} = piece),
    do: pawn_moves(position, square, color, piece)

  defp pseudo_moves_for_piece(position, square, {_color, :knight} = piece),
    do: knight_moves(position, square, piece)

  defp pseudo_moves_for_piece(position, square, {_color, :bishop} = piece),
    do: slider_moves(position, square, piece, [{1, 1}, {1, -1}, {-1, 1}, {-1, -1}])

  defp pseudo_moves_for_piece(position, square, {_color, :rook} = piece),
    do: slider_moves(position, square, piece, [{1, 0}, {-1, 0}, {0, 1}, {0, -1}])

  defp pseudo_moves_for_piece(position, square, {_color, :queen} = piece),
    do:
      slider_moves(position, square, piece, [
        {1, 1},
        {1, -1},
        {-1, 1},
        {-1, -1},
        {1, 0},
        {-1, 0},
        {0, 1},
        {0, -1}
      ])

  defp pseudo_moves_for_piece(position, square, {color, :king} = piece) do
    king_steps =
      for file_delta <- -1..1,
          rank_delta <- -1..1,
          file_delta != 0 or rank_delta != 0 do
        {file_delta, rank_delta}
      end

    normal_moves =
      king_steps
      |> Enum.map(fn {file_delta, rank_delta} ->
        {file_delta + elem(square, 0), rank_delta + elem(square, 1)}
      end)
      |> Enum.filter(&on_board?/1)
      |> Enum.flat_map(fn target ->
        case Map.get(position.board, target) do
          nil ->
            [build_move(square, target, piece)]

          {target_color, _} when target_color != color ->
            [build_move(square, target, piece, captured_piece: Map.get(position.board, target))]

          _ ->
            []
        end
      end)

    normal_moves ++ castling_moves(position, square, piece)
  end

  defp pawn_moves(position, {file, rank} = from, color, piece) do
    direction = pawn_direction(color)
    start_rank = pawn_start_rank(color)
    promotion_rank = promotion_rank(color)

    one_step = {file, rank + direction}
    two_step = {file, rank + 2 * direction}

    forward_moves =
      if on_board?(one_step) and empty_square?(position.board, one_step) do
        base_forward = promotion_moves(from, one_step, piece, nil, promotion_rank)

        double_push_moves =
          if rank == start_rank and on_board?(two_step) and
               empty_square?(position.board, two_step) do
            [build_move(from, two_step, piece, double_pawn_push: true)]
          else
            []
          end

        base_forward ++ double_push_moves
      else
        []
      end

    capture_moves =
      [-1, 1]
      |> Enum.map(fn file_delta -> {file + file_delta, rank + direction} end)
      |> Enum.filter(&on_board?/1)
      |> Enum.flat_map(fn target_square ->
        case Map.get(position.board, target_square) do
          {target_color, _} = captured_piece when target_color != color ->
            promotion_moves(from, target_square, piece, captured_piece, promotion_rank)

          _ ->
            maybe_en_passant_move(position, from, target_square, color, piece)
        end
      end)

    forward_moves ++ capture_moves
  end

  defp maybe_en_passant_move(position, from, target_square, color, piece) do
    case position.en_passant do
      ^target_square ->
        captured_pawn_square = en_passant_capture_square(target_square, color)

        case Map.get(position.board, captured_pawn_square) do
          {captured_color, :pawn} = captured_piece when captured_color != color ->
            [
              build_move(from, target_square, piece,
                captured_piece: captured_piece,
                en_passant_capture: true
              )
            ]

          _ ->
            []
        end

      _ ->
        []
    end
  end

  defp promotion_moves(from, to, piece, captured_piece, promotion_rank) do
    if elem(to, 1) == promotion_rank do
      [:queen, :rook, :bishop, :knight]
      |> Enum.map(fn promoted_piece ->
        build_move(from, to, piece, captured_piece: captured_piece, promotion: promoted_piece)
      end)
    else
      [build_move(from, to, piece, captured_piece: captured_piece)]
    end
  end

  defp knight_moves(position, {file, rank} = from, {color, _piece_type} = piece) do
    offsets = [
      {1, 2},
      {2, 1},
      {2, -1},
      {1, -2},
      {-1, -2},
      {-2, -1},
      {-2, 1},
      {-1, 2}
    ]

    offsets
    |> Enum.map(fn {file_delta, rank_delta} -> {file + file_delta, rank + rank_delta} end)
    |> Enum.filter(&on_board?/1)
    |> Enum.flat_map(fn target ->
      case Map.get(position.board, target) do
        nil ->
          [build_move(from, target, piece)]

        {target_color, _} when target_color != color ->
          [build_move(from, target, piece, captured_piece: Map.get(position.board, target))]

        _ ->
          []
      end
    end)
  end

  defp slider_moves(position, from, {color, _piece_type} = piece, directions) do
    Enum.flat_map(directions, fn direction ->
      ray_moves(position, from, from, color, piece, direction)
    end)
  end

  defp ray_moves(position, origin, {file, rank}, color, piece, {file_delta, rank_delta}) do
    next_square = {file + file_delta, rank + rank_delta}

    if on_board?(next_square) do
      case Map.get(position.board, next_square) do
        nil ->
          [
            build_move(origin, next_square, piece)
            | ray_moves(position, origin, next_square, color, piece, {file_delta, rank_delta})
          ]

        {target_color, _} = captured_piece when target_color != color ->
          [build_move(origin, next_square, piece, captured_piece: captured_piece)]

        _ ->
          []
      end
    else
      []
    end
  end

  defp castling_moves(position, {5, rank} = from, {color, :king} = piece)
       when rank in [1, 8] do
    if in_check?(position, color) do
      []
    else
      [
        maybe_kingside_castle(position, from, color, piece),
        maybe_queenside_castle(position, from, color, piece)
      ]
      |> Enum.reject(&is_nil/1)
    end
  end

  defp castling_moves(_position, _from, _piece), do: []

  defp maybe_kingside_castle(position, from, color, piece) do
    rank = castling_rank(color)

    if castling_allowed?(position.castling, color, :kingside) and
         Map.get(position.board, {8, rank}) == {color, :rook} and
         empty_square?(position.board, {6, rank}) and
         empty_square?(position.board, {7, rank}) and
         not square_attacked?(position, {6, rank}, opposite_color(color)) and
         not square_attacked?(position, {7, rank}, opposite_color(color)) do
      build_move(from, {7, rank}, piece, castle: :kingside)
    else
      nil
    end
  end

  defp maybe_queenside_castle(position, from, color, piece) do
    rank = castling_rank(color)

    if castling_allowed?(position.castling, color, :queenside) and
         Map.get(position.board, {1, rank}) == {color, :rook} and
         empty_square?(position.board, {2, rank}) and
         empty_square?(position.board, {3, rank}) and
         empty_square?(position.board, {4, rank}) and
         not square_attacked?(position, {4, rank}, opposite_color(color)) and
         not square_attacked?(position, {3, rank}, opposite_color(color)) do
      build_move(from, {3, rank}, piece, castle: :queenside)
    else
      nil
    end
  end

  defp castling_allowed?(castling, :white, :kingside), do: castling.white_kingside
  defp castling_allowed?(castling, :white, :queenside), do: castling.white_queenside
  defp castling_allowed?(castling, :black, :kingside), do: castling.black_kingside
  defp castling_allowed?(castling, :black, :queenside), do: castling.black_queenside

  defp square_attacked?(position, {file, rank} = square, by_color) do
    pawn_attack?(position.board, square, by_color) or
      knight_attack?(position.board, {file, rank}, by_color) or
      king_attack?(position.board, {file, rank}, by_color) or
      slider_attack?(
        position.board,
        {file, rank},
        by_color,
        [{1, 1}, {1, -1}, {-1, 1}, {-1, -1}],
        [
          :bishop,
          :queen
        ]
      ) or
      slider_attack?(position.board, {file, rank}, by_color, [{1, 0}, {-1, 0}, {0, 1}, {0, -1}], [
        :rook,
        :queen
      ])
  end

  defp pawn_attack?(board, {file, rank}, by_color) do
    attack_source_rank = rank - pawn_direction(by_color)

    [{file - 1, attack_source_rank}, {file + 1, attack_source_rank}]
    |> Enum.filter(&on_board?/1)
    |> Enum.any?(fn square -> Map.get(board, square) == {by_color, :pawn} end)
  end

  defp knight_attack?(board, {file, rank}, by_color) do
    offsets = [
      {1, 2},
      {2, 1},
      {2, -1},
      {1, -2},
      {-1, -2},
      {-2, -1},
      {-2, 1},
      {-1, 2}
    ]

    offsets
    |> Enum.map(fn {file_delta, rank_delta} -> {file + file_delta, rank + rank_delta} end)
    |> Enum.filter(&on_board?/1)
    |> Enum.any?(fn square -> Map.get(board, square) == {by_color, :knight} end)
  end

  defp king_attack?(board, {file, rank}, by_color) do
    for(
      file_delta <- -1..1,
      rank_delta <- -1..1,
      file_delta != 0 or rank_delta != 0,
      do: {file + file_delta, rank + rank_delta}
    )
    |> Enum.filter(&on_board?/1)
    |> Enum.any?(fn square -> Map.get(board, square) == {by_color, :king} end)
  end

  defp slider_attack?(board, square, by_color, directions, piece_types) do
    Enum.any?(directions, fn direction ->
      first_piece_along_ray(board, square, direction)
      |> case do
        {^by_color, piece_type} -> Enum.member?(piece_types, piece_type)
        _ -> false
      end
    end)
  end

  defp first_piece_along_ray(board, {file, rank}, {file_delta, rank_delta}) do
    next_square = {file + file_delta, rank + rank_delta}

    if on_board?(next_square) do
      case Map.get(board, next_square) do
        nil -> first_piece_along_ray(board, next_square, {file_delta, rank_delta})
        piece -> piece
      end
    else
      nil
    end
  end

  defp apply_unchecked(%Position{} = position, %Move{} = move) do
    {color, piece_type} = move.piece

    board_without_from = Map.delete(position.board, move.from)

    {board_without_capture, captured_piece} =
      if move.en_passant_capture do
        capture_square = en_passant_capture_square(move.to, color)
        {Map.delete(board_without_from, capture_square), Map.get(position.board, capture_square)}
      else
        {Map.delete(board_without_from, move.to), Map.get(position.board, move.to)}
      end

    placed_piece =
      if piece_type == :pawn and not is_nil(move.promotion),
        do: {color, move.promotion},
        else: move.piece

    board_with_piece = Map.put(board_without_capture, move.to, placed_piece)
    final_board = move_castling_rook(board_with_piece, move, color)

    next_position =
      %Position{
        board: final_board,
        side_to_move: opposite_color(position.side_to_move),
        castling: update_castling(position.castling, move, captured_piece),
        en_passant: next_en_passant_square(move, piece_type),
        halfmove_clock: next_halfmove_clock(position.halfmove_clock, piece_type, captured_piece),
        fullmove_number:
          if(position.side_to_move == :black,
            do: position.fullmove_number + 1,
            else: position.fullmove_number
          ),
        repetition: %{},
        last_move: move
      }

    repetition = Map.update(position.repetition, repetition_key(next_position), 1, &(&1 + 1))
    %Position{next_position | repetition: repetition}
  end

  defp next_halfmove_clock(_current_halfmove_clock, :pawn, _captured_piece), do: 0

  defp next_halfmove_clock(_current_halfmove_clock, _piece_type, captured_piece)
       when not is_nil(captured_piece), do: 0

  defp next_halfmove_clock(current_halfmove_clock, _piece_type, _captured_piece),
    do: current_halfmove_clock + 1

  defp next_en_passant_square(
         %Move{double_pawn_push: true, from: {file, from_rank}, to: {_file, to_rank}},
         :pawn
       ) do
    {file, div(from_rank + to_rank, 2)}
  end

  defp next_en_passant_square(_move, _piece_type), do: nil

  defp move_castling_rook(board, %Move{castle: :kingside}, color) do
    rank = castling_rank(color)
    board |> Map.delete({8, rank}) |> Map.put({6, rank}, {color, :rook})
  end

  defp move_castling_rook(board, %Move{castle: :queenside}, color) do
    rank = castling_rank(color)
    board |> Map.delete({1, rank}) |> Map.put({4, rank}, {color, :rook})
  end

  defp move_castling_rook(board, _move, _color), do: board

  defp update_castling(castling, move, captured_piece) do
    castling
    |> disable_castling_by_piece_move(move)
    |> disable_castling_by_rook_capture(move.to, captured_piece)
  end

  defp disable_castling_by_piece_move(castling, %Move{piece: {:white, :king}}) do
    %{castling | white_kingside: false, white_queenside: false}
  end

  defp disable_castling_by_piece_move(castling, %Move{piece: {:black, :king}}) do
    %{castling | black_kingside: false, black_queenside: false}
  end

  defp disable_castling_by_piece_move(castling, %Move{piece: {:white, :rook}, from: {1, 1}}) do
    %{castling | white_queenside: false}
  end

  defp disable_castling_by_piece_move(castling, %Move{piece: {:white, :rook}, from: {8, 1}}) do
    %{castling | white_kingside: false}
  end

  defp disable_castling_by_piece_move(castling, %Move{piece: {:black, :rook}, from: {1, 8}}) do
    %{castling | black_queenside: false}
  end

  defp disable_castling_by_piece_move(castling, %Move{piece: {:black, :rook}, from: {8, 8}}) do
    %{castling | black_kingside: false}
  end

  defp disable_castling_by_piece_move(castling, _move), do: castling

  defp disable_castling_by_rook_capture(castling, {1, 1}, {:white, :rook}) do
    %{castling | white_queenside: false}
  end

  defp disable_castling_by_rook_capture(castling, {8, 1}, {:white, :rook}) do
    %{castling | white_kingside: false}
  end

  defp disable_castling_by_rook_capture(castling, {1, 8}, {:black, :rook}) do
    %{castling | black_queenside: false}
  end

  defp disable_castling_by_rook_capture(castling, {8, 8}, {:black, :rook}) do
    %{castling | black_kingside: false}
  end

  defp disable_castling_by_rook_capture(castling, _to, _captured_piece), do: castling

  defp attach_san(%Move{} = move, position, legal_moves) do
    san = san_for_move(move, position, legal_moves)
    %Move{move | san: san}
  end

  defp san_for_move(%Move{castle: :kingside} = move, position, _legal_moves) do
    "O-O" <> check_suffix(position, move)
  end

  defp san_for_move(%Move{castle: :queenside} = move, position, _legal_moves) do
    "O-O-O" <> check_suffix(position, move)
  end

  defp san_for_move(%Move{} = move, position, legal_moves) do
    {_color, piece_type} = move.piece

    piece_prefix =
      if piece_type == :pawn do
        if move.capture, do: file_letter(elem(move.from, 0)), else: ""
      else
        @piece_type_to_letter[piece_type] <> disambiguation_suffix(move, legal_moves)
      end

    capture_marker = if move.capture, do: "x", else: ""
    destination = square_to_string(move.to)

    promotion_suffix =
      if is_nil(move.promotion), do: "", else: "=" <> @piece_type_to_letter[move.promotion]

    piece_prefix <>
      capture_marker <> destination <> promotion_suffix <> check_suffix(position, move)
  end

  defp disambiguation_suffix(move, legal_moves) do
    ambiguous_moves =
      Enum.filter(legal_moves, fn candidate ->
        candidate.from != move.from and candidate.to == move.to and candidate.piece == move.piece
      end)

    cond do
      ambiguous_moves == [] ->
        ""

      not Enum.any?(ambiguous_moves, fn candidate ->
        elem(candidate.from, 0) == elem(move.from, 0)
      end) ->
        file_letter(elem(move.from, 0))

      not Enum.any?(ambiguous_moves, fn candidate ->
        elem(candidate.from, 1) == elem(move.from, 1)
      end) ->
        Integer.to_string(elem(move.from, 1))

      true ->
        file_letter(elem(move.from, 0)) <> Integer.to_string(elem(move.from, 1))
    end
  end

  defp check_suffix(position, move) do
    next_position = apply_unchecked(position, move)
    side_to_move = next_position.side_to_move

    if in_check?(next_position, side_to_move) do
      if legal_moves_without_san(next_position) == [] do
        "#"
      else
        "+"
      end
    else
      ""
    end
  end

  defp build_move(from, to, piece, opts \\ []) do
    captured_piece = Keyword.get(opts, :captured_piece)
    promotion = Keyword.get(opts, :promotion)

    %Move{
      from: from,
      to: to,
      piece: piece,
      captured_piece: captured_piece,
      promotion: promotion,
      castle: Keyword.get(opts, :castle),
      san: nil,
      uci: uci_for(from, to, promotion),
      capture: not is_nil(captured_piece),
      double_pawn_push: Keyword.get(opts, :double_pawn_push, false),
      en_passant_capture: Keyword.get(opts, :en_passant_capture, false)
    }
  end

  defp uci_for(from, to, promotion) do
    base = square_to_string(from) <> square_to_string(to)

    case promotion do
      nil -> base
      :queen -> base <> "q"
      :rook -> base <> "r"
      :bishop -> base <> "b"
      :knight -> base <> "n"
    end
  end

  defp parse_uci(uci) do
    case String.downcase(String.trim(uci)) do
      <<from_file::binary-size(1), from_rank::binary-size(1), to_file::binary-size(1),
        to_rank::binary-size(1), rest::binary>> ->
        from = from_file <> from_rank
        to = to_file <> to_rank

        with {:ok, from_square} <- parse_square(from),
             {:ok, to_square} <- parse_square(to),
             {:ok, promotion} <- parse_uci_promotion(rest) do
          {:ok, from_square, to_square, promotion}
        else
          _ -> {:error, :invalid_move_format}
        end

      _ ->
        {:error, :invalid_move_format}
    end
  end

  defp parse_uci_promotion(""), do: {:ok, nil}

  defp parse_uci_promotion(<<char::binary-size(1)>>) do
    normalize_promotion(char)
  end

  defp parse_uci_promotion(_), do: {:error, :invalid_move_format}

  defp normalize_promotion(nil), do: {:ok, nil}

  defp normalize_promotion(promotion) when promotion in [:queen, :rook, :bishop, :knight] do
    {:ok, promotion}
  end

  defp normalize_promotion(promotion) when is_binary(promotion) do
    normalized = String.downcase(String.trim(promotion))

    if normalized == "" do
      {:ok, nil}
    else
      case Map.get(@promotion_map, normalized) do
        nil -> {:error, :invalid_move_format}
        piece_type -> {:ok, piece_type}
      end
    end
  end

  defp normalize_promotion(_), do: {:error, :invalid_move_format}

  defp parse_fen_parts(fen) do
    case String.split(String.trim(fen), " ", trim: true) do
      [_board, _side, _castling, _en_passant, _halfmove, _fullmove] = parts -> {:ok, parts}
      _ -> {:error, :invalid_fen}
    end
  end

  defp parse_board(board_fen) do
    ranks = String.split(board_fen, "/", trim: true)

    case length(ranks) do
      8 -> parse_rank_rows(ranks)
      _ -> {:error, :invalid_fen}
    end
  end

  defp parse_rank_rows(ranks) do
    Enum.zip(ranks, Enum.to_list(8..1//-1))
    |> Enum.reduce_while({:ok, %{}}, &reduce_rank_row/2)
  end

  defp reduce_rank_row({rank_fen, rank}, {:ok, board}) do
    rank_fen
    |> String.graphemes()
    |> parse_rank(1, rank, board)
    |> continue_rank_row()
  end

  defp continue_rank_row({:ok, parsed_board}), do: {:cont, {:ok, parsed_board}}
  defp continue_rank_row({:error, :invalid_fen}), do: {:halt, {:error, :invalid_fen}}

  defp parse_rank([], 9, _rank, board), do: {:ok, board}
  defp parse_rank([], _file, _rank, _board), do: {:error, :invalid_fen}

  defp parse_rank([token | rest], file, rank, board) do
    case parse_rank_token(token) do
      {:empty, count} ->
        next_file = file + count

        if next_file <= 9 do
          parse_rank(rest, next_file, rank, board)
        else
          {:error, :invalid_fen}
        end

      {:piece, piece} ->
        if file <= 8 do
          parse_rank(rest, file + 1, rank, Map.put(board, {file, rank}, piece))
        else
          {:error, :invalid_fen}
        end

      :error ->
        {:error, :invalid_fen}
    end
  end

  defp parse_rank_token(token) when token in ["1", "2", "3", "4", "5", "6", "7", "8"] do
    {:empty, String.to_integer(token)}
  end

  defp parse_rank_token(token) do
    case piece_from_fen(token) do
      {:ok, piece} -> {:piece, piece}
      {:error, :invalid_fen} -> :error
    end
  end

  defp piece_from_fen(token)
       when token in ["P", "N", "B", "R", "Q", "K", "p", "n", "b", "r", "q", "k"] do
    color = if token == String.upcase(token), do: :white, else: :black

    piece_type =
      token
      |> String.downcase()
      |> case do
        "p" -> :pawn
        "n" -> :knight
        "b" -> :bishop
        "r" -> :rook
        "q" -> :queen
        "k" -> :king
      end

    {:ok, {color, piece_type}}
  end

  defp piece_from_fen(_), do: {:error, :invalid_fen}

  defp parse_side_to_move("w"), do: {:ok, :white}
  defp parse_side_to_move("b"), do: {:ok, :black}
  defp parse_side_to_move(_), do: {:error, :invalid_fen}

  defp parse_castling("-"), do: {:ok, @start_castling}

  defp parse_castling(castling_fen) when is_binary(castling_fen) do
    flags = String.graphemes(castling_fen)

    valid_flags =
      flags != [] and
        flags == Enum.uniq(flags) and
        Enum.all?(flags, &(&1 in ["K", "Q", "k", "q"]))

    if valid_flags do
      {:ok,
       %{
         white_kingside: "K" in flags,
         white_queenside: "Q" in flags,
         black_kingside: "k" in flags,
         black_queenside: "q" in flags
       }}
    else
      {:error, :invalid_fen}
    end
  end

  defp parse_en_passant("-"), do: {:ok, nil}

  defp parse_en_passant(square) when is_binary(square) do
    with {:ok, parsed_square} <- parse_square(square),
         true <- elem(parsed_square, 1) in [3, 6] do
      {:ok, parsed_square}
    else
      _ -> {:error, :invalid_fen}
    end
  end

  defp parse_non_negative_integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {integer, ""} when integer >= 0 -> {:ok, integer}
      _ -> {:error, :invalid_fen}
    end
  end

  defp parse_positive_integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {integer, ""} when integer >= 1 -> {:ok, integer}
      _ -> {:error, :invalid_fen}
    end
  end

  defp serialize_board(board) do
    Enum.map_join(8..1//-1, "/", fn rank ->
      squares = Enum.map(1..8, fn file -> Map.get(board, {file, rank}) end)

      {parts, empty_count} =
        Enum.reduce(squares, {[], 0}, fn
          nil, {parts_acc, empty_acc} ->
            {parts_acc, empty_acc + 1}

          piece, {parts_acc, empty_acc} ->
            parts_with_empties = append_empty_squares(parts_acc, empty_acc)
            {parts_with_empties ++ [piece_to_fen(piece)], 0}
        end)

      parts
      |> append_empty_squares(empty_count)
      |> Enum.join("")
    end)
  end

  defp append_empty_squares(parts, 0), do: parts
  defp append_empty_squares(parts, count), do: parts ++ [Integer.to_string(count)]

  defp piece_to_fen({color, piece_type}) do
    token =
      case piece_type do
        :pawn -> "p"
        :knight -> "n"
        :bishop -> "b"
        :rook -> "r"
        :queen -> "q"
        :king -> "k"
      end

    if color == :white, do: String.upcase(token), else: token
  end

  defp serialize_side_to_move(:white), do: "w"
  defp serialize_side_to_move(:black), do: "b"

  defp serialize_castling(castling) do
    rights =
      [
        if(castling.white_kingside, do: "K"),
        if(castling.white_queenside, do: "Q"),
        if(castling.black_kingside, do: "k"),
        if(castling.black_queenside, do: "q")
      ]
      |> Enum.reject(&is_nil/1)
      |> Enum.join("")

    if rights == "", do: "-", else: rights
  end

  defp serialize_en_passant(nil), do: "-"
  defp serialize_en_passant(square), do: square_to_string(square)

  defp parse_square(<<file::binary-size(1), rank::binary-size(1)>>) do
    case {Map.get(@file_to_index, String.downcase(file)), Integer.parse(rank)} do
      {nil, _} -> {:error, :invalid_move_format}
      {_file_index, :error} -> {:error, :invalid_move_format}
      {file_index, {rank_index, ""}} when rank_index in 1..8 -> {:ok, {file_index, rank_index}}
      _ -> {:error, :invalid_move_format}
    end
  end

  defp parse_square(_), do: {:error, :invalid_move_format}

  defp square_to_string({file, rank}) do
    file_letter(file) <> Integer.to_string(rank)
  end

  defp normalize_square({file, rank} = square) when file in 1..8 and rank in 1..8,
    do: {:ok, square}

  defp normalize_square(square) when is_binary(square), do: parse_square(square)
  defp normalize_square(_), do: :error

  defp file_letter(file), do: Map.fetch!(@index_to_file, file)

  defp empty_square?(board, square), do: not Map.has_key?(board, square)

  defp on_board?({file, rank}), do: file in 1..8 and rank in 1..8

  defp find_king_square(board, color) do
    Enum.find_value(board, fn {square, piece} -> if piece == {color, :king}, do: square end)
  end

  defp opposite_color(:white), do: :black
  defp opposite_color(:black), do: :white

  defp pawn_direction(:white), do: 1
  defp pawn_direction(:black), do: -1

  defp pawn_start_rank(:white), do: 2
  defp pawn_start_rank(:black), do: 7

  defp promotion_rank(:white), do: 8
  defp promotion_rank(:black), do: 1

  defp castling_rank(:white), do: 1
  defp castling_rank(:black), do: 8

  defp en_passant_capture_square({file, rank}, :white), do: {file, rank - 1}
  defp en_passant_capture_square({file, rank}, :black), do: {file, rank + 1}

  defp no_major_material?(board) do
    not Enum.any?(board, fn {_square, {_color, piece_type}} ->
      piece_type in [:pawn, :rook, :queen]
    end)
  end

  defp insufficient_minor_material?(board) do
    counts = %{
      white_knights: count_piece(board, {:white, :knight}),
      black_knights: count_piece(board, {:black, :knight}),
      white_bishops: count_piece(board, {:white, :bishop}),
      black_bishops: count_piece(board, {:black, :bishop})
    }

    total_minors =
      counts.white_knights + counts.black_knights + counts.white_bishops + counts.black_bishops

    cond do
      total_minors in [0, 1] ->
        true

      king_and_two_knights_vs_king?(counts) ->
        true

      opposite_kings_with_same_color_bishops?(counts, board) ->
        true

      true ->
        false
    end
  end

  defp king_and_two_knights_vs_king?(counts) do
    (counts.white_knights == 2 and counts.black_knights == 0 and counts.white_bishops == 0 and
       counts.black_bishops == 0) or
      (counts.black_knights == 2 and counts.white_knights == 0 and counts.white_bishops == 0 and
         counts.black_bishops == 0)
  end

  defp opposite_kings_with_same_color_bishops?(counts, board) do
    counts.white_bishops == 1 and counts.black_bishops == 1 and counts.white_knights == 0 and
      counts.black_knights == 0 and bishops_on_same_color_squares?(board)
  end

  defp bishops_on_same_color_squares?(board) do
    white_bishop_square = find_piece_square(board, {:white, :bishop})
    black_bishop_square = find_piece_square(board, {:black, :bishop})

    case {white_bishop_square, black_bishop_square} do
      {{white_file, white_rank}, {black_file, black_rank}} ->
        rem(white_file + white_rank, 2) == rem(black_file + black_rank, 2)

      _ ->
        false
    end
  end

  defp find_piece_square(board, piece) do
    Enum.find_value(board, fn {square, board_piece} -> if board_piece == piece, do: square end)
  end

  defp count_piece(board, piece) do
    Enum.count(board, fn {_square, board_piece} -> board_piece == piece end)
  end

  defp fetch_attr(attrs, keys) do
    Enum.find_value(keys, fn key ->
      if Map.has_key?(attrs, key), do: Map.get(attrs, key)
    end)
  end
end
