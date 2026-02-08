defmodule ChessLv.Repo do
  use Ecto.Repo,
    otp_app: :chess_lv,
    adapter: Ecto.Adapters.Postgres
end
