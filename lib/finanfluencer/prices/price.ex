defmodule Finanfluencer.Prices.Price do
  use Ecto.Schema

  @primary_key false
  schema "prices" do
    field :topic, :string, primary_key: true
    field :date, :date, primary_key: true
    field :close, :float
  end
end
