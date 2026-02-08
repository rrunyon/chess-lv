defmodule ChessLv.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users) do
      add :username, :string, null: false
      add :rating, :integer, null: false, default: 1000
      add :role, :string, null: false, default: "player"
      add :banned_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:users, [:username])
    create index(:users, [:rating])
    create index(:users, [:role])
  end
end
