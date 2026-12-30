defmodule Finanfluencer.Videos.Worker do
  @moduledoc """
  Processes one video at a time, which keeps Claude and YouTube usage bounded.
  Unfinished videos are picked up again on start. When a limit is reached, the queue
  waits and then tries again.
  """
  use GenServer, restart: :permanent

  require Logger
  alias Finanfluencer.Videos

  @pause :timer.minutes(30)

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  def enqueue(id), do: GenServer.cast(__MODULE__, {:process, id})

  @impl true
  def init(_) do
    enqueue_unfinished()
    {:ok, :running}
  end

  @impl true
  def handle_cast({:process, _id}, :paused), do: {:noreply, :paused}

  def handle_cast({:process, id}, :running) do
    result =
      try do
        Videos.process(id)
      rescue
        error ->
          Logger.error(Exception.format(:error, error, __STACKTRACE__))
          Videos.fail(id, "Unexpected error. See the server log.")
      end

    if result == :paused do
      Process.send_after(self(), :resume, @pause)
      {:noreply, :paused}
    else
      {:noreply, :running}
    end
  end

  @impl true
  def handle_info(:resume, _state) do
    enqueue_unfinished()
    {:noreply, :running}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp enqueue_unfinished, do: Enum.each(Videos.list_unfinished_ids(), &enqueue/1)
end
