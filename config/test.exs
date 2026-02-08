import Config

db_username = System.get_env("PGUSER") || System.get_env("USER") || "postgres"
db_password = System.get_env("PGPASSWORD")
db_hostname = System.get_env("PGHOST") || "localhost"
db_port = String.to_integer(System.get_env("PGPORT") || "5432")

db_name =
  (System.get_env("PGDATABASE") || "chess_lv_test") <>
    (System.get_env("MIX_TEST_PARTITION") || "")

repo_config = [
  username: db_username,
  port: db_port,
  database: db_name,
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2
]

repo_config =
  if String.starts_with?(db_hostname, "/") do
    Keyword.put(repo_config, :socket_dir, db_hostname)
  else
    Keyword.put(repo_config, :hostname, db_hostname)
  end

repo_config =
  if is_binary(db_password) and db_password != "" do
    Keyword.put(repo_config, :password, db_password)
  else
    repo_config
  end

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :chess_lv, ChessLv.Repo, repo_config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :chess_lv, ChessLvWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "zFvijoAhz1TPLg8vG4t0QXIGLnWMbGyhGLzaFqm0IZYVsTcW7EM8HaDr0+Lul7n+",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
