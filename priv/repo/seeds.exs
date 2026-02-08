# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Inside the script, you can read and write to any of your
# repositories directly:
#
#     ChessLv.Repo.insert!(%ChessLv.SomeSchema{})
#
# We recommend using the bang functions (`insert!`, `update!`
# and so on) as they will fail if something goes wrong.
import Ecto.Query

alias ChessLv.Accounts.User
alias ChessLv.Play.Game
alias ChessLv.Play.GameChallenge
alias ChessLv.Repo

# Stage 0 sample users for local development.
for username <- ~w(magnus_hikaru anna_chesster rick_dev) do
  Repo.insert!(
    %User{username: username},
    on_conflict: :nothing,
    conflict_target: :username
  )
end

users_by_name =
  Repo.all(User)
  |> Enum.into(%{}, fn user -> {user.username, user} end)

now = DateTime.utc_now() |> DateTime.truncate(:second)

with %User{} = magnus <- Map.get(users_by_name, "magnus_hikaru"),
     %User{} = anna <- Map.get(users_by_name, "anna_chesster"),
     %User{} = rick <- Map.get(users_by_name, "rick_dev") do
  challenge =
    Repo.one(
      from c in GameChallenge,
        where: c.creator_user_id == ^anna.id and c.status == "open",
        limit: 1
    ) ||
      Repo.insert!(%GameChallenge{
        creator_user_id: anna.id,
        target_user_id: nil,
        color_preference: "random",
        status: "open",
        time_control: "15+10",
        rated: true,
        expires_at: DateTime.add(now, 300, :second)
      })

  existing_game? =
    Repo.exists?(
      from g in Game,
        where:
          g.white_user_id == ^magnus.id and g.black_user_id == ^rick.id and
            g.status == "in_progress"
    )

  unless existing_game? do
    Repo.insert!(%Game{
      white_user_id: magnus.id,
      black_user_id: rick.id,
      source_challenge_id: challenge.id,
      status: "in_progress",
      time_control: "15+10",
      rated: true,
      initial_fen: Game.start_fen(),
      current_fen: Game.start_fen(),
      moves_count: 0,
      started_at: now
    })
  end
end
