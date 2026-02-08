defmodule ChessLvWeb.OnboardingController do
  use ChessLvWeb, :controller

  alias ChessLv.Accounts
  alias ChessLv.Accounts.User

  def new(conn, _params) do
    render(conn, :new,
      form: Phoenix.Component.to_form(Accounts.change_user_registration(%User{}))
    )
  end

  def create(conn, %{"user" => user_params}) do
    case Accounts.register_user(user_params) do
      {:ok, user} ->
        conn
        |> configure_session(renew: true)
        |> put_session(:user_id, user.id)
        |> put_flash(:info, "Welcome, #{user.username}.")
        |> redirect(to: ~p"/lobby")

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> render(:new, form: Phoenix.Component.to_form(changeset, action: :insert))
    end
  end

  def create(conn, _params) do
    conn
    |> put_flash(:error, "Invalid onboarding payload.")
    |> redirect(to: ~p"/onboarding")
  end
end
