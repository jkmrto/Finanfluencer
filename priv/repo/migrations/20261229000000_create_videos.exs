defmodule Finanfluencer.Repo.Migrations.CreateVideos do
  use Ecto.Migration

  def change do
    create table(:videos) do
      add :youtube_id, :string, null: false
      add :status, :string, null: false
      add :error, :text
      add :title, :string
      add :channel, :string
      add :duration, :integer
      add :published_on, :date
      add :summary, :text
      add :points, {:array, :map}, default: []
      add :topics, {:array, :map}, default: []

      timestamps(type: :utc_datetime)
    end

    create unique_index(:videos, [:youtube_id])
  end
end
