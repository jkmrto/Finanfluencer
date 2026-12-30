defmodule Finanfluencer.Repo.Migrations.AddTranscriptToVideos do
  use Ecto.Migration

  def change do
    alter table(:videos) do
      add :description, :text
      add :transcript, :text
    end
  end
end
