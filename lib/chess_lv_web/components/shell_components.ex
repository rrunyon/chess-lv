defmodule ChessLvWeb.ShellComponents do
  @moduledoc false

  use ChessLvWeb, :html

  attr :current_user, :map, required: true
  attr :page_title, :string, required: true
  slot :inner_block, required: true

  def app_shell(assigns) do
    ~H"""
    <main class="min-h-screen bg-stone-950 text-stone-100">
      <div class="mx-auto flex w-full max-w-6xl flex-col gap-8 px-6 py-8">
        <header class="flex flex-col gap-3 rounded-xl border border-stone-800 bg-stone-900/70 p-4 md:flex-row md:items-center md:justify-between">
          <div>
            <p class="text-xs uppercase tracking-[0.3em] text-lime-300">Chess LV</p>
            <h1 class="text-2xl font-black tracking-tight">{@page_title}</h1>
          </div>
          <div class="text-sm text-stone-300">
            Signed in as <span class="font-semibold text-stone-100">{@current_user.username}</span>
          </div>
        </header>

        <nav class="flex flex-wrap gap-2 text-sm">
          <.link
            navigate={~p"/lobby"}
            class="rounded-md border border-stone-800 bg-stone-900 px-3 py-2 hover:border-lime-300 hover:text-lime-300"
          >
            Lobby
          </.link>
          <.link
            navigate={~p"/leaderboard"}
            class="rounded-md border border-stone-800 bg-stone-900 px-3 py-2 hover:border-lime-300 hover:text-lime-300"
          >
            Leaderboard
          </.link>
          <.link
            navigate={~p"/profile/#{@current_user.username}"}
            class="rounded-md border border-stone-800 bg-stone-900 px-3 py-2 hover:border-lime-300 hover:text-lime-300"
          >
            My Profile
          </.link>
        </nav>

        <section class="rounded-xl border border-stone-800 bg-stone-900/70 p-6">
          {render_slot(@inner_block)}
        </section>
      </div>
    </main>
    """
  end
end
