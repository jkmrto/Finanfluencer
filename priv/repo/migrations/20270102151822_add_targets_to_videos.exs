defmodule Finanfluencer.Repo.Migrations.AddTargetsToVideos do
  use Ecto.Migration

  def change do
    alter table(:videos) do
      add :targets, {:array, :map}, default: []
    end
  end
end
