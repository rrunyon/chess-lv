defmodule ChessLv.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      ChessLvWeb.Telemetry,
      ChessLv.Repo,
      {DNSCluster, query: Application.get_env(:chess_lv, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: ChessLv.PubSub},
      ChessLvWeb.Presence,
      # Start a worker by calling: ChessLv.Worker.start_link(arg)
      # {ChessLv.Worker, arg},
      # Start to serve requests, typically the last entry
      ChessLvWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: ChessLv.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    ChessLvWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
