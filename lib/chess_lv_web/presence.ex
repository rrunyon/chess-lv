defmodule ChessLvWeb.Presence do
  @moduledoc false

  use Phoenix.Presence,
    otp_app: :chess_lv,
    pubsub_server: ChessLv.PubSub
end
