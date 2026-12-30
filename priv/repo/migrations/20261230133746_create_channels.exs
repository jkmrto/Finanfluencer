defmodule Finanfluencer.Repo.Migrations.CreateChannels do
  use Ecto.Migration

  def up do
    create table(:channels) do
      add :path, :string, null: false
      add :name, :string
      add :months, :integer, null: false, default: 12
      add :status, :string, null: false, default: "searching"
      add :error, :string
      add :added, :integer
      timestamps(type: :utc_datetime)
    end

    create unique_index(:channels, [:path])

    # The channels followed so far, which were listed in the configuration.
    for {path, name} <- [
          {"@Misterpuertas", "Diego Puertas | Economía e Inversión"},
          {"@HectorChamizo", "Hector Chamizo"},
          {"channel/UCPQ2dheMajZPnIleYZHzblg", "Pablo Gil Trader"},
          {"channel/UCGBuHt_WnA9W9VlIE7FOowA", "Javier DV - Inversión y Finanzas"}
        ] do
      execute """
      INSERT INTO channels (path, name, status, inserted_at, updated_at)
      VALUES ('#{path}', '#{name}', 'ready', '2026-12-30T00:00:00Z', '2026-12-30T00:00:00Z')
      """
    end
  end

  def down, do: drop(table(:channels))
end
