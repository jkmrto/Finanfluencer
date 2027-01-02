defmodule Finanfluencer.Prices.Updater do
  @moduledoc "Updates the prices on start and then every 6 hours."
  use GenServer

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(_), do: {:ok, nil, {:continue, :update}}

  @impl true
  def handle_continue(:update, state), do: update(state)

  @impl true
  def handle_info(:update, state), do: update(state)

  def handle_info(_message, state), do: {:noreply, state}

  defp update(state) do
    Finanfluencer.Prices.update()
    Process.send_after(self(), :update, :timer.hours(6))
    {:noreply, state}
  end
end
