defmodule ChessLvWeb.UserAuth do
  @moduledoc false

  import Plug.Conn
  import Phoenix.Controller, only: [put_flash: 3, redirect: 2]
  use ChessLvWeb, :verified_routes

  alias ChessLv.Accounts
  alias ChessLv.Accounts.User

  def init(action), do: action

  def call(conn, action), do: apply(__MODULE__, action, [conn, []])

  def fetch_current_user(conn, _opts) do
    assign(conn, :current_user, current_user_from_session(conn))
  end

  def require_authenticated_user(conn, _opts) do
    if conn.assigns[:current_user] do
      conn
    else
      conn
      |> put_flash(:error, "Choose a username to continue.")
      |> redirect(to: ~p"/onboarding")
      |> halt()
    end
  end

  def redirect_if_user_is_authenticated(conn, _opts) do
    if conn.assigns[:current_user] do
      conn
      |> redirect(to: ~p"/lobby")
      |> halt()
    else
      conn
    end
  end

  def on_mount(:ensure_authenticated, _params, session, socket) do
    case current_user_from_session(session) do
      %User{} = current_user ->
        {:cont, Phoenix.Component.assign(socket, :current_user, current_user)}

      _ ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "Choose a username to continue.")
         |> Phoenix.LiveView.redirect(to: ~p"/onboarding")}
    end
  end

  defp current_user_from_session(conn_or_session) do
    conn_or_session
    |> user_id_from_session()
    |> Accounts.get_user()
  end

  defp user_id_from_session(%Plug.Conn{} = conn) do
    conn
    |> get_session(:user_id)
    |> case do
      nil -> get_session(conn, "user_id")
      user_id -> user_id
    end
    |> parse_user_id()
  end

  defp user_id_from_session(%{"user_id" => user_id}), do: parse_user_id(user_id)
  defp user_id_from_session(%{:user_id => user_id}), do: parse_user_id(user_id)
  defp user_id_from_session(_), do: nil

  defp parse_user_id(user_id) when is_integer(user_id), do: user_id

  defp parse_user_id(user_id) when is_binary(user_id) do
    case Integer.parse(user_id) do
      {id, ""} -> id
      _ -> nil
    end
  end

  defp parse_user_id(_), do: nil
end
