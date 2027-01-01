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

  @doc "Processes one more video, the first in the queue by then."
  def enqueue, do: GenServer.cast(__MODULE__, :process)

  @doc "Tries again now instead of waiting for the pause to end."
  def resume, do: GenServer.cast(__MODULE__, :resume)

  @impl true
  def init(_) do
    enqueue_unfinished()
    {:ok, :running}
  end

  @impl true
  def handle_cast(:resume, :running), do: {:noreply, :running}

  def handle_cast(:resume, {:paused, timer}) do
    Process.cancel_timer(timer)
    enqueue_unfinished()
    {:noreply, :running}
  end

  def handle_cast(:process, {:paused, _timer} = state), do: {:noreply, state}

  def handle_cast(:process, :running) do
    case Videos.list_unfinished() do
      [] -> {:noreply, :running}
      [video | _] -> {:noreply, process(video.id)}
    end
  end

  @impl true
  def handle_info(:resume, {:paused, _timer}) do
    enqueue_unfinished()
    {:noreply, :running}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp process(id) do
    result =
      try do
        Videos.process(id)
      rescue
        error ->
          Logger.error(Exception.format(:error, error, __STACKTRACE__))
          Videos.fail(id, "Error inesperado. Mira el registro del servidor.")
      end

    if result == :paused do
      {:paused, Process.send_after(self(), :resume, @pause)}
    else
      :running
    end
  end

  defp enqueue_unfinished do
    Videos.clear_pause()
    Enum.each(Videos.list_unfinished(), fn _ -> enqueue() end)
  end
end
