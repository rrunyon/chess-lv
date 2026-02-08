defmodule ChessLvWeb.PageController do
  use ChessLvWeb, :controller

  def home(conn, _params) do
    if conn.assigns[:current_user] do
      redirect(conn, to: ~p"/lobby")
    else
      redirect(conn, to: ~p"/onboarding")
    end
  end
end
