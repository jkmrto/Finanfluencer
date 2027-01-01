defmodule Finanfluencer.Channels.Checker do
  @moduledoc "Looks for new videos on start and then every 6 hours."
  use GenServer

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(_), do: {:ok, nil, {:continue, :check}}

  @impl true
  def handle_continue(:check, state), do: check(state)

  @impl true
  def handle_info(:check, state), do: check(state)

  defp check(state) do
    Finanfluencer.Channels.check()
    Process.send_after(self(), :check, :timer.hours(6))
    {:noreply, state}
  end
end
