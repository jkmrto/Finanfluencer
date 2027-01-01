defmodule Finanfluencer.Channels.Importer do
  @moduledoc "Searches added channels one at a time. Unfinished searches start again on start."
  use GenServer

  require Logger
  alias Finanfluencer.Channels

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  def enqueue(id), do: GenServer.cast(__MODULE__, {:import, id})

  @impl true
  def init(_) do
    Enum.each(Channels.list_channels(), &if(&1.status == :searching, do: enqueue(&1.id)))
    {:ok, nil}
  end

  @impl true
  def handle_cast({:import, id}, state) do
    try do
      Channels.import_videos(id)
    rescue
      error ->
        Logger.error(Exception.format(:error, error, __STACKTRACE__))
        Channels.fail(id, "Error inesperado. Mira el registro del servidor.")
    end

    {:noreply, state}
  end

  @impl true
  def handle_info(_message, state), do: {:noreply, state}
end
