defmodule Finanfluencer.Channels.Channel do
  use Ecto.Schema

  schema "channels" do
    # What follows youtube.com/, such as "@HectorChamizo".
    field :path, :string
    field :name, :string
    # How far back to look for videos when the channel is added.
    field :months, :integer, default: 12
    field :status, Ecto.Enum, values: [:searching, :ready, :failed], default: :searching
    field :error, :string
    # Videos queued by the last search.
    field :added, :integer

    timestamps(type: :utc_datetime)
  end
end
