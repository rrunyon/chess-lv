defmodule ChessLvWeb.GameLive do
  use ChessLvWeb, :live_view

  import ChessLvWeb.ShellComponents
  alias ChessLv.Play

  @impl true
  def mount(%{"id" => game_id}, _session, socket) do
    case Play.get_game(parse_game_id(game_id)) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "Game not found.")
         |> push_navigate(to: ~p"/lobby")}

      game ->
        {:ok,
         socket
         |> assign(:game, game)
         |> assign(:page_title, "Game ##{game.id}")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={%{}}>
      <.app_shell current_user={@current_user} page_title={@page_title}>
        <div class="grid gap-6 xl:grid-cols-[2fr_1fr]">
          <div class="space-y-4">
            <div class="flex items-center justify-between rounded-lg border border-stone-800 bg-stone-950/60 p-4">
              <div class="space-y-1">
                <p class="text-sm font-semibold text-stone-100">
                  @{@game.white_user.username} vs @{@game.black_user.username}
                </p>
                <p class="text-xs text-stone-400">Time control {@game.time_control}</p>
              </div>
              <span class="rounded-full border border-stone-700 px-2 py-1 text-xs uppercase tracking-wide text-stone-300">
                {@game.status}
              </span>
            </div>

            <div class="aspect-square rounded-lg border border-stone-800 bg-stone-950/60 p-4">
              <div class="flex h-full items-center justify-center rounded border border-dashed border-stone-700 text-center text-stone-400">
                Interactive board and clocks arrive in Stage 4.
              </div>
            </div>
          </div>

          <aside class="space-y-3 rounded-lg border border-stone-800 bg-stone-950/60 p-4">
            <h2 class="text-lg font-bold text-lime-300">Moves & Clocks</h2>
            <p class="text-sm text-stone-300">
              SAN moves, running clocks, and material tracking are planned in the next stage.
            </p>
          </aside>
        </div>
      </.app_shell>
    </Layouts.app>
    """
  end

  defp parse_game_id(id) when is_integer(id), do: id

  defp parse_game_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {parsed_id, ""} -> parsed_id
      _ -> nil
    end
  end

  defp parse_game_id(_), do: nil
end
