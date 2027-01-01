defmodule Finanfluencer.Repo.Migrations.CreateSettings do
  use Ecto.Migration

  def up do
    create table(:settings) do
      add :session_limit, :integer, null: false, default: 75
    end

    # The only row.
    execute "INSERT INTO settings (id, session_limit) VALUES (1, 75)"
  end

  def down, do: drop(table(:settings))
end
