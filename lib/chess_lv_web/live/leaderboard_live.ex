defmodule ChessLvWeb.LeaderboardLive do
  use ChessLvWeb, :live_view

  import ChessLvWeb.ShellComponents
  alias ChessLv.Play

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Leaderboard")
     |> assign(:entries, Play.leaderboard(limit: 50))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={%{}}>
      <.app_shell current_user={@current_user} page_title={@page_title}>
        <div class="space-y-4">
          <h2 class="text-lg font-bold text-lime-300">Global Ratings</h2>
          <div class="overflow-hidden rounded-lg border border-stone-800">
            <table class="w-full divide-y divide-stone-800 text-sm">
              <thead class="bg-stone-900/70 text-xs uppercase tracking-wide text-stone-400">
                <tr>
                  <th class="px-3 py-2 text-left">Rank</th>
                  <th class="px-3 py-2 text-left">Player</th>
                  <th class="px-3 py-2 text-right">Rating</th>
                  <th class="px-3 py-2 text-right">W</th>
                  <th class="px-3 py-2 text-right">L</th>
                  <th class="px-3 py-2 text-right">D</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-stone-800 bg-stone-950/40">
                <tr
                  :for={{entry, index} <- Enum.with_index(@entries, 1)}
                  id={"leaderboard-row-#{entry.user.id}"}
                >
                  <td class="px-3 py-2 text-stone-300">{index}</td>
                  <td class="px-3 py-2">
                    <.link
                      navigate={~p"/profile/#{entry.user.username}"}
                      class="font-semibold text-stone-100 hover:text-lime-300"
                    >
                      @{entry.user.username}
                    </.link>
                  </td>
                  <td class="px-3 py-2 text-right font-semibold text-stone-100">
                    {entry.user.rating}
                  </td>
                  <td class="px-3 py-2 text-right text-stone-300">{entry.wins}</td>
                  <td class="px-3 py-2 text-right text-stone-300">{entry.losses}</td>
                  <td class="px-3 py-2 text-right text-stone-300">{entry.draws}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </.app_shell>
    </Layouts.app>
    """
  end
end
