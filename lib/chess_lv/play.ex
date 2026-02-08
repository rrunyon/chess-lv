defmodule ChessLv.Play do
  @moduledoc false

  import Ecto.Query, warn: false

  alias ChessLv.Accounts
  alias ChessLv.Accounts.User
  alias ChessLv.Chess
  alias ChessLv.Play.Game
  alias ChessLv.Play.GameChallenge
  alias ChessLv.Play.GameMove
  alias ChessLv.Repo

  @challenge_ttl_seconds 300
  @default_time_control "15+10"
  @lobby_topic "lobby"

  def lobby_topic, do: @lobby_topic

  def list_open_challenges do
    now = DateTime.utc_now()

    from(c in GameChallenge,
      where: c.status == "open" and c.expires_at > ^now,
      order_by: [asc: c.inserted_at],
      preload: [:creator_user, :target_user]
    )
    |> Repo.all()
  end

  def list_in_progress_games(opts \\ []) do
    limit = Keyword.get(opts, :limit, 20)

    from(g in Game,
      where: g.status == "in_progress",
      order_by: [desc: g.inserted_at],
      limit: ^limit,
      preload: [:white_user, :black_user]
    )
    |> Repo.all()
  end

  def list_recent_games_for_user(user_id, opts \\ []) when is_integer(user_id) do
    limit = Keyword.get(opts, :limit, 10)

    from(g in Game,
      where:
        (g.white_user_id == ^user_id or g.black_user_id == ^user_id) and
          g.status in ["in_progress", "finished", "void"],
      order_by: [desc: g.inserted_at],
      limit: ^limit,
      preload: [:white_user, :black_user, :winner_user]
    )
    |> Repo.all()
  end

  def get_game(id) when is_integer(id) do
    Repo.get(Game, id)
    |> Repo.preload([:white_user, :black_user, :winner_user])
  end

  def get_game(_), do: nil

  def get_game!(id) do
    Repo.get!(Game, id)
    |> Repo.preload([:white_user, :black_user, :winner_user])
  end

  def list_game_moves(%Game{id: game_id}), do: list_game_moves(game_id)

  def list_game_moves(game_id) when is_integer(game_id) do
    from(m in GameMove,
      where: m.game_id == ^game_id,
      order_by: [asc: m.ply]
    )
    |> Repo.all()
  end

  def list_game_moves(_), do: []

  def submit_move(game_id, %User{} = player, attrs) when is_integer(game_id) and is_map(attrs) do
    case get_game(game_id) do
      %Game{} = game -> submit_move(game, player, attrs)
      nil -> {:error, :game_not_found}
    end
  end

  def submit_move(%Game{} = game, %User{} = player, attrs) when is_map(attrs) do
    Repo.transaction(fn ->
      locked_game = get_locked_game_or_rollback!(game.id)
      ensure_game_active!(locked_game)

      position = load_position_with_repetition_or_rollback!(locked_game)
      ensure_player_turn!(locked_game, player, position.side_to_move)

      case Chess.apply_move(position, attrs) do
        {:ok, result} ->
          persist_game_move!(locked_game, player, result, attrs)

        {:error, reason} ->
          Repo.rollback(reason)
      end
    end)
    |> case do
      {:ok, move_result} -> {:ok, move_result}
      {:error, reason} -> {:error, reason}
    end
  end

  def submit_move(_game, _player, _attrs), do: {:error, :invalid_move_payload}

  def get_challenge(id) when is_integer(id) do
    Repo.get(GameChallenge, id)
    |> Repo.preload([:creator_user, :target_user, :accepted_by_user])
  end

  def get_challenge(_), do: nil

  def create_challenge(%User{} = creator, attrs \\ %{}) do
    expire_stale_challenges()

    with :ok <- ensure_not_banned(creator),
         :ok <- ensure_no_active_game(creator.id),
         :ok <- ensure_no_open_challenge(creator.id),
         {:ok, target_user} <- resolve_target_user(attrs),
         :ok <- ensure_not_self_target(creator, target_user) do
      params = challenge_params(attrs, target_user)

      %GameChallenge{creator_user_id: creator.id}
      |> GameChallenge.request_changeset(params)
      |> Repo.insert()
      |> case do
        {:ok, challenge} ->
          challenge = Repo.preload(challenge, [:creator_user, :target_user])
          broadcast_lobby({:challenge_upserted, challenge})
          {:ok, challenge}

        {:error, changeset} ->
          {:error, changeset}
      end
    end
  end

  def accept_challenge(challenge_id, %User{} = acceptor, opts \\ []) do
    expire_stale_challenges()

    with {:ok, parsed_id} <- parse_id(challenge_id),
         :ok <- ensure_not_banned(acceptor) do
      randomizer = Keyword.get(opts, :randomizer, &default_randomizer/0)
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      Repo.transaction(fn ->
        challenge = get_locked_challenge_or_rollback!(parsed_id)

        ensure_challenge_is_open!(challenge, now)
        ensure_accept_authorized!(challenge, acceptor)
        ensure_no_active_game_or_rollback!(challenge.creator_user_id)
        ensure_no_active_game_or_rollback!(acceptor.id)

        {white_user_id, black_user_id} = assign_colors(challenge, acceptor, randomizer)

        game_attrs = %{
          white_user_id: white_user_id,
          black_user_id: black_user_id,
          source_challenge_id: challenge.id,
          time_control: challenge.time_control,
          rated: challenge.rated,
          initial_fen: Game.start_fen(),
          current_fen: Game.start_fen(),
          moves_count: 0,
          started_at: now
        }

        game =
          %Game{}
          |> Game.creation_changeset(game_attrs)
          |> Repo.insert!()

        challenge =
          challenge
          |> GameChallenge.transition_changeset(%{
            status: "accepted",
            accepted_by_user_id: acceptor.id,
            accepted_at: now,
            closed_at: now
          })
          |> Repo.update!()

        {game, challenge}
      end)
      |> case do
        {:ok, {game, challenge}} ->
          game = Repo.preload(game, [:white_user, :black_user])
          challenge = Repo.preload(challenge, [:creator_user, :target_user, :accepted_by_user])
          broadcast_lobby({:challenge_accepted, %{challenge: challenge, game: game}})
          {:ok, game}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  def decline_challenge(challenge_id, %User{} = user) do
    with {:ok, parsed_id} <- parse_id(challenge_id),
         %GameChallenge{} = challenge <- get_challenge(parsed_id),
         :ok <- ensure_challenge_declinable(challenge, user) do
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      challenge
      |> GameChallenge.transition_changeset(%{status: "declined", closed_at: now})
      |> Repo.update()
      |> case do
        {:ok, challenge} ->
          challenge = Repo.preload(challenge, [:creator_user, :target_user, :accepted_by_user])
          broadcast_lobby({:challenge_upserted, challenge})
          {:ok, challenge}

        {:error, changeset} ->
          {:error, changeset}
      end
    else
      nil -> {:error, :challenge_not_found}
      {:error, _} = error -> error
    end
  end

  def cancel_challenge(challenge_id, %User{} = user) do
    with {:ok, parsed_id} <- parse_id(challenge_id),
         %GameChallenge{} = challenge <- get_challenge(parsed_id),
         :ok <- ensure_challenge_cancelable(challenge, user) do
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      challenge
      |> GameChallenge.transition_changeset(%{status: "cancelled", closed_at: now})
      |> Repo.update()
      |> case do
        {:ok, challenge} ->
          challenge = Repo.preload(challenge, [:creator_user, :target_user, :accepted_by_user])
          broadcast_lobby({:challenge_upserted, challenge})
          {:ok, challenge}

        {:error, changeset} ->
          {:error, changeset}
      end
    else
      nil -> {:error, :challenge_not_found}
      {:error, _} = error -> error
    end
  end

  def expire_stale_challenges do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {count, _} =
      from(c in GameChallenge,
        where: c.status == "open" and c.expires_at <= ^now
      )
      |> Repo.update_all(set: [status: "expired", closed_at: now, updated_at: now])

    if count > 0 do
      broadcast_lobby(:challenges_expired)
    end

    count
  end

  def active_game_for_user(user_id) when is_integer(user_id) do
    from(g in Game,
      where:
        g.status == "in_progress" and (g.white_user_id == ^user_id or g.black_user_id == ^user_id),
      order_by: [desc: g.inserted_at],
      limit: 1,
      preload: [:white_user, :black_user]
    )
    |> Repo.one()
  end

  def active_game_for_user(_), do: nil

  def user_record(user_id) when is_integer(user_id) do
    from(g in Game,
      where:
        g.status == "finished" and
          (g.white_user_id == ^user_id or g.black_user_id == ^user_id),
      select: %{
        wins:
          fragment(
            "COALESCE(SUM(CASE WHEN (? = 'white_win' AND ? = ?) OR (? = 'black_win' AND ? = ?) THEN 1 ELSE 0 END), 0)",
            g.result,
            g.white_user_id,
            ^user_id,
            g.result,
            g.black_user_id,
            ^user_id
          ),
        losses:
          fragment(
            "COALESCE(SUM(CASE WHEN (? = 'white_win' AND ? = ?) OR (? = 'black_win' AND ? = ?) THEN 1 ELSE 0 END), 0)",
            g.result,
            g.black_user_id,
            ^user_id,
            g.result,
            g.white_user_id,
            ^user_id
          ),
        draws: fragment("COALESCE(SUM(CASE WHEN ? = 'draw' THEN 1 ELSE 0 END), 0)", g.result)
      }
    )
    |> Repo.one()
    |> normalize_record()
  end

  def user_record(_), do: %{wins: 0, losses: 0, draws: 0, played: 0}

  def leaderboard(opts \\ []) do
    limit = Keyword.get(opts, :limit, 25)

    users =
      from(u in User,
        order_by: [desc: u.rating, asc: u.username],
        limit: ^limit
      )
      |> Repo.all()

    records = build_records_map(users)

    Enum.map(users, fn user ->
      record = Map.get(records, user.id, %{wins: 0, losses: 0, draws: 0, played: 0})

      %{
        user: user,
        wins: record.wins,
        losses: record.losses,
        draws: record.draws,
        played: record.played
      }
    end)
  end

  defp build_records_map([]), do: %{}

  defp build_records_map(users) do
    user_ids = Enum.map(users, & &1.id)

    from(g in Game,
      where:
        g.status == "finished" and
          (g.white_user_id in ^user_ids or g.black_user_id in ^user_ids) and
          g.result in ["white_win", "black_win", "draw"],
      select: %{white_user_id: g.white_user_id, black_user_id: g.black_user_id, result: g.result}
    )
    |> Repo.all()
    |> Enum.reduce(%{}, fn game, acc ->
      acc
      |> bump_record(game.white_user_id, score_for(game, :white))
      |> bump_record(game.black_user_id, score_for(game, :black))
    end)
    |> Enum.into(%{}, fn {user_id, record} ->
      {user_id, Map.put(record, :played, record.wins + record.losses + record.draws)}
    end)
  end

  defp bump_record(acc, user_id, key) do
    Map.update(acc, user_id, base_record(key), fn record ->
      Map.update!(record, key, &(&1 + 1))
    end)
  end

  defp base_record(key) do
    %{wins: 0, losses: 0, draws: 0}
    |> Map.update!(key, &(&1 + 1))
  end

  defp score_for(%{result: "draw"}, _side), do: :draws
  defp score_for(%{result: "white_win"}, :white), do: :wins
  defp score_for(%{result: "white_win"}, :black), do: :losses
  defp score_for(%{result: "black_win"}, :white), do: :losses
  defp score_for(%{result: "black_win"}, :black), do: :wins

  defp normalize_record(nil), do: %{wins: 0, losses: 0, draws: 0, played: 0}

  defp normalize_record(record) do
    wins = to_integer(record.wins)
    losses = to_integer(record.losses)
    draws = to_integer(record.draws)

    %{wins: wins, losses: losses, draws: draws, played: wins + losses + draws}
  end

  defp to_integer(value) when is_integer(value), do: value
  defp to_integer(value) when is_float(value), do: trunc(value)
  defp to_integer(_), do: 0

  defp challenge_params(attrs, target_user) do
    %{
      target_user_id: if(is_nil(target_user), do: nil, else: target_user.id),
      target_username: target_username(attrs),
      color_preference: color_preference(attrs),
      time_control: @default_time_control,
      rated: true,
      expires_at:
        DateTime.utc_now()
        |> DateTime.add(@challenge_ttl_seconds, :second)
        |> DateTime.truncate(:second)
    }
  end

  defp target_username(attrs) do
    attrs
    |> fetch_attr([:target_username, "target_username"])
    |> normalize_username()
  end

  defp color_preference(attrs) do
    attrs
    |> fetch_attr([:color_preference, "color_preference"])
    |> case do
      value when value in ["white", "black", "random"] -> value
      _ -> "random"
    end
  end

  defp fetch_attr(attrs, keys) do
    Enum.find_value(keys, fn key ->
      if Map.has_key?(attrs, key), do: Map.get(attrs, key)
    end)
  end

  defp normalize_username(nil), do: nil

  defp normalize_username(value) when is_binary(value) do
    value
    |> String.trim()
    |> case do
      "" -> nil
      normalized -> normalized
    end
  end

  defp normalize_username(_), do: nil

  defp resolve_target_user(attrs) do
    case target_username(attrs) do
      nil ->
        {:ok, nil}

      username ->
        resolve_named_target_user(username)
    end
  end

  defp resolve_named_target_user(username) do
    case Accounts.get_user_by_username(username) do
      %User{banned_at: nil} = user -> {:ok, user}
      %User{} -> {:error, :target_user_banned}
      nil -> {:error, :target_user_not_found}
    end
  end

  defp parse_id(value) when is_integer(value), do: {:ok, value}

  defp parse_id(value) when is_binary(value) do
    case Integer.parse(value) do
      {id, ""} -> {:ok, id}
      _ -> {:error, :invalid_id}
    end
  end

  defp parse_id(_), do: {:error, :invalid_id}

  defp ensure_not_self_target(creator, %User{id: creator_id}) when creator.id == creator_id,
    do: {:error, :cannot_challenge_self}

  defp ensure_not_self_target(_creator, _target), do: :ok

  defp ensure_not_banned(%User{banned_at: nil}), do: :ok
  defp ensure_not_banned(%User{}), do: {:error, :banned}

  defp ensure_no_active_game(user_id) do
    if has_active_game?(user_id), do: {:error, :active_game_exists}, else: :ok
  end

  defp ensure_no_open_challenge(user_id) do
    query =
      from(c in GameChallenge,
        where: c.creator_user_id == ^user_id and c.status == "open",
        select: c.id
      )

    if Repo.exists?(query), do: {:error, :open_challenge_exists}, else: :ok
  end

  defp get_locked_challenge_or_rollback!(challenge_id) do
    case Repo.one(from c in GameChallenge, where: c.id == ^challenge_id, lock: "FOR UPDATE") do
      %GameChallenge{} = challenge -> challenge
      nil -> Repo.rollback(:challenge_not_found)
    end
  end

  defp ensure_challenge_is_open!(challenge, now) do
    cond do
      challenge.status != "open" ->
        Repo.rollback(:challenge_unavailable)

      DateTime.compare(challenge.expires_at, now) in [:lt, :eq] ->
        challenge
        |> GameChallenge.transition_changeset(%{status: "expired", closed_at: now})
        |> Repo.update!()

        Repo.rollback(:challenge_expired)

      true ->
        :ok
    end
  end

  defp ensure_accept_authorized!(challenge, acceptor) do
    cond do
      challenge.creator_user_id == acceptor.id ->
        Repo.rollback(:cannot_accept_own_challenge)

      is_integer(challenge.target_user_id) and challenge.target_user_id != acceptor.id ->
        Repo.rollback(:challenge_not_for_user)

      true ->
        :ok
    end
  end

  defp ensure_challenge_declinable(
         %GameChallenge{status: "open", target_user_id: target_id},
         %User{} = user
       )
       when is_integer(target_id) and target_id == user.id,
       do: :ok

  defp ensure_challenge_declinable(%GameChallenge{status: "open", target_user_id: nil}, %User{}),
    do: {:error, :cannot_decline_open_challenge}

  defp ensure_challenge_declinable(%GameChallenge{}, %User{}),
    do: {:error, :challenge_unavailable}

  defp ensure_challenge_cancelable(
         %GameChallenge{status: "open", creator_user_id: creator_id},
         %User{} = user
       )
       when creator_id == user.id,
       do: :ok

  defp ensure_challenge_cancelable(%GameChallenge{}, %User{}),
    do: {:error, :challenge_unavailable}

  defp ensure_no_active_game_or_rollback!(user_id) do
    if has_active_game?(user_id) do
      Repo.rollback(:active_game_exists)
    end
  end

  defp has_active_game?(user_id) do
    from(g in Game,
      where:
        g.status == "in_progress" and (g.white_user_id == ^user_id or g.black_user_id == ^user_id),
      select: g.id
    )
    |> Repo.exists?()
  end

  defp get_locked_game_or_rollback!(game_id) do
    case Repo.one(from g in Game, where: g.id == ^game_id, lock: "FOR UPDATE") do
      %Game{} = game -> game
      nil -> Repo.rollback(:game_not_found)
    end
  end

  defp ensure_game_active!(%Game{status: "in_progress"}), do: :ok
  defp ensure_game_active!(%Game{}), do: Repo.rollback(:game_not_active)

  defp load_position_with_repetition_or_rollback!(%Game{} = game) do
    repetition =
      game_repetition_keys(game)
      |> Enum.frequencies()

    case Chess.from_fen(game.current_fen, track_repetition: false) do
      {:ok, position} ->
        %{position | repetition: repetition}

      {:error, :invalid_fen} ->
        Repo.rollback(:invalid_game_position)
    end
  end

  defp game_repetition_keys(%Game{} = game) do
    fens =
      from(m in GameMove,
        where: m.game_id == ^game.id,
        order_by: [asc: m.ply],
        select: m.fen
      )
      |> Repo.all()

    [game.initial_fen | fens]
    |> Enum.map(fn fen ->
      case Chess.fen_repetition_key(fen) do
        {:ok, key} -> key
        {:error, :invalid_fen} -> Repo.rollback(:invalid_game_move_fen)
      end
    end)
  end

  defp ensure_player_turn!(%Game{} = game, %User{} = player, :white) do
    if game.white_user_id == player.id, do: :ok, else: Repo.rollback(:not_players_turn)
  end

  defp ensure_player_turn!(%Game{} = game, %User{} = player, :black) do
    if game.black_user_id == player.id, do: :ok, else: Repo.rollback(:not_players_turn)
  end

  defp persist_game_move!(%Game{} = game, %User{} = player, result, attrs) do
    move = result.move
    position = result.position
    game_status = result.status
    next_fen = Chess.to_fen(position)
    ply = game.moves_count + 1
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    move_time_ms =
      attrs
      |> fetch_attr([:move_time_ms, "move_time_ms"])
      |> normalize_move_time_ms()

    game_update = game_update_params(game_status, position, game, ply, now)

    updated_game =
      game
      |> Game.result_changeset(game_update)
      |> Repo.update!()
      |> Repo.preload([:white_user, :black_user, :winner_user])

    game_move =
      %GameMove{}
      |> GameMove.changeset(%{
        game_id: game.id,
        moved_by_user_id: player.id,
        ply: ply,
        san: move.san,
        uci: move.uci,
        fen: next_fen,
        move_time_ms: move_time_ms
      })
      |> Repo.insert!()

    %{game: updated_game, move: game_move, status: game_status, chess_move: move}
  end

  defp normalize_move_time_ms(nil), do: nil
  defp normalize_move_time_ms(value) when is_integer(value) and value >= 0, do: value

  defp normalize_move_time_ms(value) when is_binary(value) do
    case Integer.parse(String.trim(value)) do
      {parsed, ""} when parsed >= 0 -> parsed
      _ -> nil
    end
  end

  defp normalize_move_time_ms(_), do: nil

  defp game_update_params(game_status, position, game, ply, now) do
    base = %{
      status: "in_progress",
      current_fen: Chess.to_fen(position),
      moves_count: ply
    }

    case game_status do
      {:checkmate, :white} ->
        Map.merge(base, %{
          status: "finished",
          result: "white_win",
          winner_user_id: game.white_user_id,
          finished_at: now
        })

      {:checkmate, :black} ->
        Map.merge(base, %{
          status: "finished",
          result: "black_win",
          winner_user_id: game.black_user_id,
          finished_at: now
        })

      {:draw, _reason} ->
        Map.merge(base, %{
          status: "finished",
          result: "draw",
          winner_user_id: nil,
          finished_at: now
        })

      :in_progress ->
        Map.merge(base, %{winner_user_id: nil, finished_at: nil})
    end
  end

  defp assign_colors(%GameChallenge{color_preference: "white"} = challenge, acceptor, _randomizer) do
    {challenge.creator_user_id, acceptor.id}
  end

  defp assign_colors(%GameChallenge{color_preference: "black"} = challenge, acceptor, _randomizer) do
    {acceptor.id, challenge.creator_user_id}
  end

  defp assign_colors(%GameChallenge{} = challenge, acceptor, randomizer) do
    if randomizer.() do
      {challenge.creator_user_id, acceptor.id}
    else
      {acceptor.id, challenge.creator_user_id}
    end
  end

  defp default_randomizer, do: :rand.uniform(2) == 1

  defp broadcast_lobby(event) do
    Phoenix.PubSub.broadcast(ChessLv.PubSub, @lobby_topic, {:lobby, event})
  end
end
