defmodule ChessLvWeb.ProfileLive do
  use ChessLvWeb, :live_view

  alias ChessLv.Accounts
  alias ChessLv.Play
  import ChessLvWeb.ShellComponents

  @impl true
  def mount(%{"username" => username}, _session, socket) do
    case Accounts.get_user_by_username(username) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "Player not found.")
         |> push_navigate(to: ~p"/lobby")}

      user ->
        {:ok,
         socket
         |> assign(:page_title, "#{user.username}'s Profile")
         |> assign(:profile_user, user)
         |> assign(:record, Play.user_record(user.id))
         |> assign(:recent_games, Play.list_recent_games_for_user(user.id, limit: 10))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={%{}}>
      <.app_shell current_user={@current_user} page_title={@page_title}>
        <div class="space-y-6">
          <section class="grid gap-3 rounded-lg border border-stone-800 bg-stone-950/50 p-4 sm:grid-cols-4">
            <div class="rounded border border-stone-800 bg-stone-900/70 p-3 text-center">
              <p class="text-xs uppercase tracking-wide text-stone-400">Rating</p>
              <p class="text-2xl font-bold text-stone-100">{@profile_user.rating}</p>
            </div>
            <div class="rounded border border-stone-800 bg-stone-900/70 p-3 text-center">
              <p class="text-xs uppercase tracking-wide text-stone-400">Wins</p>
              <p class="text-2xl font-bold text-lime-300">{@record.wins}</p>
            </div>
            <div class="rounded border border-stone-800 bg-stone-900/70 p-3 text-center">
              <p class="text-xs uppercase tracking-wide text-stone-400">Losses</p>
              <p class="text-2xl font-bold text-rose-300">{@record.losses}</p>
            </div>
            <div class="rounded border border-stone-800 bg-stone-900/70 p-3 text-center">
              <p class="text-xs uppercase tracking-wide text-stone-400">Draws</p>
              <p class="text-2xl font-bold text-sky-300">{@record.draws}</p>
            </div>
          </section>

          <section class="space-y-3 rounded-lg border border-stone-800 bg-stone-950/50 p-4">
            <h2 class="text-lg font-bold text-lime-300">Recent Games</h2>

            <p
              :if={@recent_games == []}
              class="rounded border border-dashed border-stone-700 px-3 py-2 text-sm text-stone-400"
            >
              No games yet.
            </p>

            <.link
              :for={game <- @recent_games}
              id={"recent-game-#{game.id}"}
              navigate={~p"/game/#{game.id}"}
              class="flex items-center justify-between rounded border border-stone-800 bg-stone-900/60 px-3 py-2 text-sm transition hover:border-lime-400"
            >
              <span class="font-semibold text-stone-100">
                @{game.white_user.username} vs @{game.black_user.username}
              </span>
              <span class="text-xs uppercase text-stone-400">{game.status}</span>
            </.link>
          </section>
        </div>
      </.app_shell>
    </Layouts.app>
    """
  end
end
