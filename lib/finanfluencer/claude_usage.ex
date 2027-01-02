defmodule Finanfluencer.ClaudeUsage do
  @moduledoc """
  The last known usage of the Claude plan. Every summary updates it. When it is old, a
  minimal request to Claude reads it again.
  """
  use GenServer

  alias Finanfluencer.Settings

  @max_age_minutes 10
  @redo_week_limit 70
  @pubsub Finanfluencer.PubSub

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "Sends `:usage_changed` every time the usage is read or updated."
  def subscribe, do: Phoenix.PubSub.subscribe(@pubsub, "claude_usage")

  @doc "Returns `{:ok, %{session: window, week: window}}` or `{:error, message}`."
  def get, do: GenServer.call(__MODULE__, :get, :infinity)

  @doc """
  Returns `:ok` while the plan has room for videos, leaving the rest for other uses. Doing
  videos again also stops at #{@redo_week_limit}% of the week, and carries on in the next one.
  """
  def check_room(redo? \\ false) do
    limit = Settings.get().session_limit

    case get() do
      {:ok, %{session: %{percent: percent}}} when percent >= limit ->
        {:error, "Límite de uso para vídeos alcanzado: #{percent} % de la sesión de 5 horas."}

      {:ok, %{week: %{percent: percent}}} when redo? and percent >= @redo_week_limit ->
        {:error, "Límite de uso semanal para rehacer vídeos alcanzado: #{percent} %."}

      {:ok, _usage} ->
        :ok

      {:error, message} ->
        {:error, "Límite de uso sin comprobar. #{message}"}
    end
  end

  def put(usage), do: GenServer.cast(__MODULE__, {:put, usage})

  @doc "Forgets the last known usage, so the next check asks Claude again."
  def clear, do: GenServer.cast(__MODULE__, :clear)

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
    state = if fresh?(state), do: state, else: save(summarizer().usage())
    {:reply, elem(state, 1), state}
  end

  @impl true
  def handle_cast({:put, usage}, _state), do: {:noreply, save({:ok, usage})}

  def handle_cast(:clear, _state), do: {:noreply, nil}

  defp save(result) do
    Phoenix.PubSub.broadcast(@pubsub, "claude_usage", :usage_changed)
    {DateTime.utc_now(), result}
  end

  defp fresh?(nil), do: false

  defp fresh?({at, usage}) do
    now = DateTime.utc_now()
    DateTime.diff(now, at, :minute) < @max_age_minutes and not renewed?(usage, now)
  end

  defp renewed?({:ok, %{session: %{resets_at: at}}}, now), do: not DateTime.before?(now, at)
  defp renewed?(_error, _now), do: false

  defp summarizer,
    do: Application.get_env(:finanfluencer, :summarizer, Finanfluencer.Summarizer)
end
