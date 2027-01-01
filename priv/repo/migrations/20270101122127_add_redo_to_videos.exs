defmodule Finanfluencer.Repo.Migrations.AddRedoToVideos do
  use Ecto.Migration

  def change do
    alter table(:videos) do
      add :redo, :boolean, null: false, default: false
    end
  end
end
