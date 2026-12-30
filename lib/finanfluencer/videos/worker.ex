defmodule Finanfluencer.Videos.Worker do
  @moduledoc """
  Processes one video at a time, which keeps Claude and YouTube usage bounded.
  Unfinished videos are picked up again on start.
  """
  use GenServer, restart: :permanent

  require Logger
  alias Finanfluencer.Videos

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  def enqueue(id), do: GenServer.cast(__MODULE__, {:process, id})

  @impl true
  def init(_) do
    Enum.each(Videos.list_unfinished_ids(), &enqueue/1)
    {:ok, nil}
  end

  @impl true
  def handle_cast({:process, id}, state) do
    try do
      Videos.process(id)
    rescue
      error ->
        Logger.error(Exception.format(:error, error, __STACKTRACE__))
        Videos.fail(id, "Unexpected error. See the server log.")
    end

    {:noreply, state}
  end
end
