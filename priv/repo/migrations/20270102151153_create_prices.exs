defmodule Finanfluencer.Repo.Migrations.CreatePrices do
  use Ecto.Migration

  def change do
    create table(:prices, primary_key: false) do
      add :topic, :string, primary_key: true
      add :date, :date, primary_key: true
      add :close, :float, null: false
    end
  end
end
