defmodule ChessLvWeb.LobbyLive do
  use ChessLvWeb, :live_view

  import ChessLvWeb.ShellComponents
  alias ChessLv.Play
  alias ChessLvWeb.Presence

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:page_title, "Lobby")
      |> assign(:challenge_form, challenge_form())
      |> assign(:open_challenges_count, 0)
      |> assign(:in_progress_games_count, 0)
      |> assign(:online_players_count, 0)
      |> stream_configure(:online_players, dom_id: &"online-player-#{&1.id}")
      |> stream_configure(:open_challenges, dom_id: &"challenge-#{&1.id}")
      |> stream_configure(:live_games, dom_id: &"game-#{&1.id}")
      |> stream(:online_players, [], reset: true)
      |> stream(:open_challenges, [], reset: true)
      |> stream(:live_games, [], reset: true)

    socket =
      if connected?(socket) do
        Phoenix.PubSub.subscribe(ChessLv.PubSub, Play.lobby_topic())
        track_presence(socket)
        socket
      else
        socket
      end

    {:ok, refresh_lobby(socket)}
  end

  @impl true
  def handle_info({:lobby, _event}, socket) do
    {:noreply, refresh_lobby(socket)}
  end

  @impl true
  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
    {:noreply, refresh_lobby(socket)}
  end

  @impl true
  def handle_event("validate_challenge", %{"challenge" => params}, socket) do
    {:noreply, assign(socket, :challenge_form, to_form(params, as: :challenge))}
  end

  @impl true
  def handle_event("create_challenge", %{"challenge" => params}, socket) do
    case Play.create_challenge(socket.assigns.current_user, params) do
      {:ok, _challenge} ->
        {:noreply,
         socket
         |> put_flash(:info, "Challenge created.")
         |> assign(:challenge_form, challenge_form())
         |> refresh_lobby()}

      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(:error, error_message(reason))
         |> assign(:challenge_form, to_form(params, as: :challenge))
         |> refresh_lobby()}
    end
  end

  @impl true
  def handle_event("accept_challenge", %{"id" => challenge_id}, socket) do
    case Play.accept_challenge(challenge_id, socket.assigns.current_user) do
      {:ok, game} ->
        {:noreply,
         socket
         |> put_flash(:info, "Challenge accepted. Game started.")
         |> push_navigate(to: ~p"/game/#{game.id}")}

      {:error, reason} ->
        {:noreply, socket |> put_flash(:error, error_message(reason)) |> refresh_lobby()}
    end
  end

  @impl true
  def handle_event("decline_challenge", %{"id" => challenge_id}, socket) do
    case Play.decline_challenge(challenge_id, socket.assigns.current_user) do
      {:ok, _challenge} ->
        {:noreply, socket |> put_flash(:info, "Challenge declined.") |> refresh_lobby()}

      {:error, reason} ->
        {:noreply, socket |> put_flash(:error, error_message(reason)) |> refresh_lobby()}
    end
  end

  @impl true
  def handle_event("cancel_challenge", %{"id" => challenge_id}, socket) do
    case Play.cancel_challenge(challenge_id, socket.assigns.current_user) do
      {:ok, _challenge} ->
        {:noreply, socket |> put_flash(:info, "Challenge canceled.") |> refresh_lobby()}

      {:error, reason} ->
        {:noreply, socket |> put_flash(:error, error_message(reason)) |> refresh_lobby()}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={%{}}>
      <.app_shell current_user={@current_user} page_title={@page_title}>
        <div class="grid gap-6 xl:grid-cols-[1.2fr_1fr]">
          <section class="space-y-4 rounded-lg border border-stone-800 bg-stone-950/60 p-4">
            <div class="flex items-end justify-between">
              <div>
                <h2 class="text-lg font-bold text-lime-300">Players Looking For A Game</h2>
                <p class="text-xs text-stone-400">Currently online in the lobby</p>
              </div>
              <span class="rounded-full border border-stone-700 px-2 py-1 text-xs text-stone-300">
                {@online_players_count}
              </span>
            </div>

            <div id="online-players" phx-update="stream" class="space-y-2">
              <p
                id="online-players-empty"
                class="hidden rounded border border-dashed border-stone-700 px-3 py-2 text-sm text-stone-400 only:block"
              >
                No players online yet.
              </p>

              <div
                :for={{dom_id, player} <- @streams.online_players}
                id={dom_id}
                class="flex items-center justify-between rounded border border-stone-800 bg-stone-900/60 px-3 py-2 text-sm"
              >
                <.link
                  navigate={~p"/profile/#{player.username}"}
                  class="font-semibold text-stone-100 hover:text-lime-300"
                >
                  @{player.username}
                </.link>
                <span class="text-xs text-stone-400">online</span>
              </div>
            </div>
          </section>

          <section class="space-y-4 rounded-lg border border-stone-800 bg-stone-950/60 p-4">
            <h2 class="text-lg font-bold text-lime-300">Create Challenge</h2>
            <.form
              for={@challenge_form}
              id="challenge-form"
              phx-change="validate_challenge"
              phx-submit="create_challenge"
              class="space-y-2"
            >
              <.input
                field={@challenge_form[:target_username]}
                id="challenge-target"
                type="text"
                label="Direct challenge (optional username)"
                autocomplete="off"
                placeholder="Leave blank for open challenge"
              />
              <.input
                field={@challenge_form[:color_preference]}
                id="challenge-color"
                type="select"
                label="Color preference"
                options={[{"Random", "random"}, {"White", "white"}, {"Black", "black"}]}
              />
              <button
                id="create-challenge-button"
                type="submit"
                class="w-full rounded-md bg-lime-300 px-3 py-2 text-sm font-semibold text-stone-950 transition hover:bg-lime-200"
              >
                Post 15+10 Challenge
              </button>
            </.form>
          </section>
        </div>

        <div class="mt-6 grid gap-6 xl:grid-cols-2">
          <section class="space-y-4 rounded-lg border border-stone-800 bg-stone-950/60 p-4">
            <div class="flex items-end justify-between">
              <div>
                <h2 class="text-lg font-bold text-lime-300">Open Challenges</h2>
                <p class="text-xs text-stone-400">Accept a game proposal instantly</p>
              </div>
              <span class="rounded-full border border-stone-700 px-2 py-1 text-xs text-stone-300">
                {@open_challenges_count}
              </span>
            </div>

            <div id="open-challenges" phx-update="stream" class="space-y-3">
              <p
                id="open-challenges-empty"
                class="hidden rounded border border-dashed border-stone-700 px-3 py-2 text-sm text-stone-400 only:block"
              >
                No open challenges.
              </p>

              <article
                :for={{dom_id, challenge} <- @streams.open_challenges}
                id={dom_id}
                class="space-y-3 rounded border border-stone-800 bg-stone-900/60 p-3"
              >
                <div class="flex items-start justify-between gap-3">
                  <div>
                    <p class="text-sm text-stone-200">
                      <span class="font-semibold">@{challenge.creator_user.username}</span>
                      <span class="text-stone-400"> challenged </span>
                      <span class="font-semibold">
                        {(challenge.target_user && "@#{challenge.target_user.username}") || "anyone"}
                      </span>
                    </p>
                    <p class="text-xs text-stone-400">
                      {String.upcase(challenge.color_preference)} color preference
                    </p>
                  </div>
                  <span class="rounded-full border border-stone-700 px-2 py-1 text-xs text-stone-300">
                    {challenge.time_control}
                  </span>
                </div>

                <div class="flex flex-wrap gap-2">
                  <button
                    :if={
                      challenge.creator_user_id != @current_user.id and
                        (is_nil(challenge.target_user_id) or
                           challenge.target_user_id == @current_user.id)
                    }
                    id={"accept-challenge-#{challenge.id}"}
                    type="button"
                    phx-click="accept_challenge"
                    phx-value-id={challenge.id}
                    class="rounded-md bg-lime-300 px-3 py-1.5 text-xs font-semibold text-stone-950 transition hover:bg-lime-200"
                  >
                    Accept
                  </button>

                  <button
                    :if={challenge.target_user_id == @current_user.id}
                    id={"decline-challenge-#{challenge.id}"}
                    type="button"
                    phx-click="decline_challenge"
                    phx-value-id={challenge.id}
                    class="rounded-md border border-stone-700 px-3 py-1.5 text-xs text-stone-300 transition hover:border-stone-500 hover:text-stone-100"
                  >
                    Decline
                  </button>

                  <button
                    :if={challenge.creator_user_id == @current_user.id}
                    id={"cancel-challenge-#{challenge.id}"}
                    type="button"
                    phx-click="cancel_challenge"
                    phx-value-id={challenge.id}
                    class="rounded-md border border-stone-700 px-3 py-1.5 text-xs text-stone-300 transition hover:border-stone-500 hover:text-stone-100"
                  >
                    Cancel
                  </button>
                </div>
              </article>
            </div>
          </section>

          <section class="space-y-4 rounded-lg border border-stone-800 bg-stone-950/60 p-4">
            <div class="flex items-end justify-between">
              <div>
                <h2 class="text-lg font-bold text-lime-300">Games In Progress</h2>
                <p class="text-xs text-stone-400">Watch or jump back into your game</p>
              </div>
              <span class="rounded-full border border-stone-700 px-2 py-1 text-xs text-stone-300">
                {@in_progress_games_count}
              </span>
            </div>

            <div id="live-games" phx-update="stream" class="space-y-2">
              <p
                id="live-games-empty"
                class="hidden rounded border border-dashed border-stone-700 px-3 py-2 text-sm text-stone-400 only:block"
              >
                No active games.
              </p>

              <.link
                :for={{dom_id, game} <- @streams.live_games}
                id={dom_id}
                navigate={~p"/game/#{game.id}"}
                class="flex items-center justify-between rounded border border-stone-800 bg-stone-900/60 px-3 py-2 text-sm transition hover:border-lime-400"
              >
                <span class="font-semibold text-stone-100">
                  @{game.white_user.username} vs @{game.black_user.username}
                </span>
                <span class="text-xs text-stone-400">{game.time_control}</span>
              </.link>
            </div>
          </section>
        </div>
      </.app_shell>
    </Layouts.app>
    """
  end

  defp challenge_form(params \\ %{}) do
    base = %{"target_username" => "", "color_preference" => "random"}
    to_form(Map.merge(base, params), as: :challenge)
  end

  defp track_presence(socket) do
    user = socket.assigns.current_user

    Presence.track(self(), Play.lobby_topic(), "user:#{user.id}", %{
      user_id: user.id,
      username: user.username
    })
  end

  defp refresh_lobby(socket) do
    Play.expire_stale_challenges()

    open_challenges = Play.list_open_challenges()
    in_progress_games = Play.list_in_progress_games(limit: 20)
    online_players = list_online_players()

    socket
    |> assign(:open_challenges_count, length(open_challenges))
    |> assign(:in_progress_games_count, length(in_progress_games))
    |> assign(:online_players_count, length(online_players))
    |> stream(:open_challenges, open_challenges, reset: true)
    |> stream(:live_games, in_progress_games, reset: true)
    |> stream(:online_players, online_players, reset: true)
  end

  defp list_online_players do
    Play.lobby_topic()
    |> Presence.list()
    |> Enum.flat_map(fn {_key, %{metas: metas}} -> metas end)
    |> Enum.uniq_by(& &1.user_id)
    |> Enum.sort_by(&String.downcase(&1.username))
    |> Enum.map(fn presence -> %{id: presence.user_id, username: presence.username} end)
  end

  defp error_message(%Ecto.Changeset{}), do: "Unable to save challenge."

  defp error_message(:active_game_exists),
    do: "Finish your active game before creating or accepting another."

  defp error_message(:open_challenge_exists), do: "You already have an open challenge."
  defp error_message(:target_user_not_found), do: "Target username was not found."
  defp error_message(:target_user_banned), do: "Target user is currently banned."
  defp error_message(:cannot_challenge_self), do: "You cannot challenge yourself."
  defp error_message(:challenge_not_for_user), do: "This challenge is not addressed to you."
  defp error_message(:challenge_unavailable), do: "This challenge is no longer available."
  defp error_message(:challenge_expired), do: "This challenge expired."
  defp error_message(:cannot_accept_own_challenge), do: "You cannot accept your own challenge."

  defp error_message(:cannot_decline_open_challenge),
    do: "Only direct challenges can be declined."

  defp error_message(:challenge_not_found), do: "Challenge not found."
  defp error_message(:invalid_id), do: "Invalid challenge id."
  defp error_message(:banned), do: "Your account is currently banned."
  defp error_message(_), do: "Action failed."
end
