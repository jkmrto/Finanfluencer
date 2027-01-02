defmodule Finanfluencer.PricesTest do
  use Finanfluencer.DataCase
  alias Finanfluencer.Prices

  @moduletag :capture_log

  defp respond(closes) do
    Req.Test.stub(Prices, fn conn ->
      if conn.request_path =~ "GC%3DF" do
        times =
          for {date, _} <- closes, do: date |> DateTime.new!(~T[05:00:00]) |> DateTime.to_unix()

        Req.Test.json(conn, %{
          chart: %{
            result: [
              %{
                meta: %{gmtoffset: -18_000},
                timestamp: times,
                indicators: %{quote: [%{close: Enum.map(closes, &elem(&1, 1))}]}
              }
            ]
          }
        })
      else
        Plug.Conn.send_resp(conn, 500, "")
      end
    end)
  end

  test "saves the closes, replaces the last one and survives failures" do
    respond([{~D[2026-12-29], 100}, {~D[2026-12-30], nil}, {~D[2026-12-31], 110.5}])
    Prices.subscribe()
    assert Prices.update() == :ok
    assert_receive :prices_changed
    assert Prices.all() == %{"Gold" => %{~D[2026-12-29] => 100.0, ~D[2026-12-31] => 110.5}}

    respond([{~D[2026-12-31], 120}])
    Prices.update()
    assert Prices.all()["Gold"][~D[2026-12-31]] == 120.0
  end

  test "uses the last close when the market was closed" do
    prices = %{~D[2026-12-24] => 100.0}
    assert Prices.on(prices, ~D[2026-12-27]) == 100.0
    assert Prices.on(prices, ~D[2026-12-23]) == nil
    assert Prices.on(prices, ~D[2027-01-10]) == nil
  end
end
