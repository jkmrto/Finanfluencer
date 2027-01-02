defmodule Finanfluencer.Prices do
  @moduledoc """
  The daily closing price of each topic, from Yahoo Finance. Its API is not official, so this
  is the only module that knows about it.
  """
  import Ecto.Query
  require Logger

  alias Finanfluencer.Prices.Price
  alias Finanfluencer.Repo

  # Liquidity has no price, so opinions on it cannot be checked.
  @symbols %{
    "Gold" => "GC=F",
    "S&P 500" => "^GSPC",
    "Bitcoin" => "BTC-USD",
    "Emerging markets" => "EEM",
    "Dollar" => "DX-Y.NYB"
  }

  @years 5
  @pubsub Finanfluencer.PubSub

  @doc "Sends `:prices_changed` after every update."
  def subscribe, do: Phoenix.PubSub.subscribe(@pubsub, "prices")

  @doc "Saves the new prices of every topic. The last saved day is read again, as it may have been open."
  def update do
    for {topic, symbol} <- @symbols do
      since = last_date(topic) || Date.shift(Date.utc_today(), year: -@years)

      case fetch(symbol, since) do
        {:ok, prices} ->
          rows = for {date, close} <- prices, do: %{topic: topic, date: date, close: close}

          # All or none, as the next update only asks for what follows the last saved day.
          Repo.transaction(fn ->
            for chunk <- Enum.chunk_every(rows, 500),
                do:
                  Repo.insert_all(Price, chunk,
                    on_conflict: {:replace, [:close]},
                    conflict_target: [:topic, :date]
                  )
          end)

        {:error, reason} ->
          Logger.warning("No prices for #{topic}: #{inspect(reason)}")
      end
    end

    Phoenix.PubSub.broadcast(@pubsub, "prices", :prices_changed)
  end

  @doc "Every price, as `%{topic => %{date => close}}`."
  def all do
    Repo.all(Price)
    |> Enum.group_by(& &1.topic)
    |> Map.new(fn {topic, prices} -> {topic, Map.new(prices, &{&1.date, &1.close})} end)
  end

  @doc "The close on the date, or the one before it when the market was closed."
  def on(prices, date) do
    Enum.find_value(0..7, &prices[Date.add(date, -&1)])
  end

  defp last_date(topic),
    do: Repo.one(from p in Price, where: p.topic == ^topic, select: max(p.date))

  defp fetch(symbol, since) do
    options =
      [
        base_url: "https://query1.finance.yahoo.com/v8/finance/chart/",
        url: URI.encode(symbol, &URI.char_unreserved?/1),
        headers: [user_agent: "Mozilla/5.0"],
        params: [
          interval: "1d",
          period1: since |> DateTime.new!(~T[00:00:00]) |> DateTime.to_unix(),
          period2: DateTime.to_unix(DateTime.utc_now())
        ]
      ] ++ Application.get_env(:finanfluencer, :prices_req_options, [])

    case Req.get(options) do
      {:ok, %{status: 200, body: %{"chart" => %{"result" => [result | _]}}}} ->
        {:ok, parse(result)}

      {:ok, %{status: status}} ->
        {:error, status}

      {:error, error} ->
        {:error, error}
    end
  end

  # Times are when each market opened, so the offset gives the day there.
  defp parse(%{"timestamp" => times, "meta" => meta, "indicators" => %{"quote" => [quote | _]}}) do
    for {time, close} <- Enum.zip(times, quote["close"]), is_number(close), into: %{} do
      {(time + meta["gmtoffset"]) |> DateTime.from_unix!() |> DateTime.to_date(), close / 1}
    end
  end

  defp parse(_no_new_prices), do: %{}
end
