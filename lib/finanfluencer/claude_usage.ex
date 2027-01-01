defmodule Finanfluencer.ClaudeUsage do
  @moduledoc """
  The last known usage of the Claude plan. Every summary updates it. When it is old, a
  minimal request to Claude reads it again.
  """
  use GenServer

  @max_age_minutes 10
  @session_limit 75

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "Returns `{:ok, %{session: window, week: window}}` or `{:error, message}`."
  def get, do: GenServer.call(__MODULE__, :get, :infinity)

  @doc "The share of the 5-hour window, in percent, at which videos stop being processed."
  def session_limit, do: @session_limit

  @doc "Returns `:ok` while the plan has room for videos, leaving the rest for other uses."
  def check_room do
    case get() do
      {:ok, %{session: %{percent: percent}}} when percent >= @session_limit ->
        {:error, "Usage limit for videos reached: #{percent}% of the 5-hour window."}

      {:ok, _usage} ->
        :ok

      {:error, message} ->
        {:error, "Usage limit could not be checked. #{message}"}
    end
  end

  def put(usage), do: GenServer.cast(__MODULE__, {:put, usage})

  @doc "Reads the usage from the events that Claude Code prints, or returns nil."
  def from_events(events) do
    windows =
      for %{"rate_limit_info" => %{"unifiedWindows" => windows}} <- events, do: windows

    with %{"five_hour" => session, "seven_day" => week} <- List.last(windows) do
      %{session: window(session), week: window(week)}
    end
  end

  defp window(%{"utilization" => used, "resetsAt" => resets_at}),
    do: %{percent: round(used * 100), resets_at: DateTime.from_unix!(resets_at)}

  @impl true
  def init(_), do: {:ok, nil}

  @impl true
  def handle_call(:get, _from, state) do
    state = if fresh?(state), do: state, else: {DateTime.utc_now(), summarizer().usage()}
    {:reply, elem(state, 1), state}
  end

  @impl true
  def handle_cast({:put, usage}, _state), do: {:noreply, {DateTime.utc_now(), {:ok, usage}}}

  defp fresh?(nil), do: false
  defp fresh?({at, _}), do: DateTime.diff(DateTime.utc_now(), at, :minute) < @max_age_minutes

  defp summarizer,
    do: Application.get_env(:finanfluencer, :summarizer, Finanfluencer.Summarizer)
end
