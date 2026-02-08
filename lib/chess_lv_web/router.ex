defmodule ChessLvWeb.Router do
  use ChessLvWeb, :router
  alias ChessLvWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ChessLvWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug UserAuth, :fetch_current_user
  end

  pipeline :redirect_if_user_is_authenticated do
    plug UserAuth, :redirect_if_user_is_authenticated
  end

  pipeline :require_authenticated_user do
    plug UserAuth, :require_authenticated_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", ChessLvWeb do
    pipe_through :browser

    get "/", PageController, :home
  end

  scope "/", ChessLvWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    get "/onboarding", OnboardingController, :new
    post "/onboarding", OnboardingController, :create
  end

  scope "/", ChessLvWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :authenticated, on_mount: [{UserAuth, :ensure_authenticated}] do
      live "/lobby", LobbyLive, :index
      live "/game/:id", GameLive, :show
      live "/leaderboard", LeaderboardLive, :index
      live "/profile/:username", ProfileLive, :show
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", ChessLvWeb do
  #   pipe_through :api
  # end
end
