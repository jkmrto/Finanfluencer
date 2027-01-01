defmodule Finanfluencer.Settings do
  @moduledoc "What can be changed from the admin panel, kept in a single row."
  use Ecto.Schema

  import Ecto.Changeset, except: [change: 2]
  alias Finanfluencer.Repo

  schema "settings" do
    # The share of Claude's 5-hour window, in percent, at which videos stop being processed.
    field :session_limit, :integer
  end

  def get, do: Repo.one!(__MODULE__)

  def change(settings, attrs \\ %{}) do
    settings
    |> cast(attrs, [:session_limit])
    |> validate_required([:session_limit], message: "Escribe un número.")
    |> validate_number(:session_limit,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100,
      message: "Debe estar entre 0 y 100."
    )
  end

  def update(attrs), do: get() |> change(attrs) |> Repo.update()
end
