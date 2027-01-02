defmodule Finanfluencer.PredictionsTest do
  use FinanfluencerWeb.ConnCase
  import Phoenix.LiveViewTest
  alias Finanfluencer.{Predictions, Repo}
  alias Finanfluencer.Prices.Price
  alias Finanfluencer.Videos.Video

  defp say(date, short, long \\ :not_stated, attrs \\ %{}) do
    {channel, attrs} = Map.pop(attrs, :channel, "Ana")

    topic =
      Map.merge(
        %{name: "Gold", short_term: short, long_term: long, headline: "h", view: "v", seconds: 1},
        attrs
      )

    %Video{youtube_id: "#{System.unique_integer([:positive])}"}
    |> Video.changeset(%{status: :done, channel: channel, published_on: date, topics: [topic]})
    |> Repo.insert!()
  end

  defp prices(closes, topic \\ "Gold") do
    for {date, close} <- closes, do: Repo.insert!(%Price{topic: topic, date: date, close: close})
  end

  defp results, do: for(p <- Predictions.list(), do: {p.video.published_on, p.stance, p.status})

  test "checks short-term views after 3 months and long-term ones after a year" do
    prices([
      {~D[2025-01-01], 100.0},
      {~D[2025-04-01], 90.0},
      {~D[2026-01-01], 120.0},
      {~D[2026-01-02], 1.0}
    ])

    say(~D[2025-01-01], :bearish, :bullish)

    assert [%{status: :right}, %{status: :right}] = list = Predictions.list()

    assert Map.new(list, &{&1.period, {&1.due, round(&1.change)}}) == %{
             short_term: {~D[2025-04-01], -10},
             long_term: {~D[2026-01-01], 20}
           }
  end

  test "stays open until a later price makes the last close final" do
    prices([{~D[2025-01-01], 100.0}, {~D[2025-04-01], 110.0}])
    say(~D[2025-01-01], :bullish)
    assert [%{status: :open, change: change}] = Predictions.list()
    assert_in_delta change, 10, 0.01

    prices([{~D[2025-04-02], 50.0}])
    assert [%{status: :right}] = Predictions.list()
  end

  test "a repeated view counts once until it is checked or changes" do
    prices([{~D[2025-01-01], 100.0}])
    say(~D[2025-01-01], :bullish)
    say(~D[2025-02-01], :bullish)
    say(~D[2025-02-10], :neutral)
    say(~D[2025-02-20], :bullish)
    say(~D[2025-05-20], :bullish)

    assert Enum.map(results(), &elem(&1, 0)) == [~D[2025-05-20], ~D[2025-02-20], ~D[2025-01-01]]
  end

  test "leaves out guests, neutral views and topics without a price" do
    prices([{~D[2025-01-01], 100.0}])
    say(~D[2025-01-01], :neutral)
    say(~D[2025-01-01], :bullish, :not_stated, %{guest: "Eva"})
    say(~D[2025-01-01], :bullish, :not_stated, %{name: "Liquidity"})
    assert results() == []
  end

  describe "pages" do
    # The price rises by 1 every day, so Ana is always right and Bob never is.
    setup do
      prices(for day <- 0..1500, do: {Date.add(~D[2022-01-01], day), 100.0 + day})

      for n <- 0..9 do
        date = Date.shift(~D[2022-01-01], month: 3 * n)
        say(date, :bullish)
        say(date, :bearish, :not_stated, %{channel: "Bob"})
      end

      say(~D[2022-01-01], :bullish, :not_stated, %{channel: "Eva"})
      say(~D[2026-01-20], :bullish, :not_stated, %{channel: "Eva"})
      :ok
    end

    test "the ranking puts the best first and needs enough checked predictions", %{conn: conn} do
      assert [
               %{channel: "Ana", hits: 10, total: 10, always_up: 10, ranked?: true},
               %{channel: "Bob", hits: 0, total: 10, always_up: 10, ranked?: true},
               %{channel: "Eva", hits: 1, total: 1, open: 1, ranked?: false}
             ] = Predictions.list() |> Predictions.ranking()

      {:ok, view, _} = live(conn, ~p"/ranking")
      assert has_element?(view, "#ranking li:first-child", "Ana")
      assert has_element?(view, "#ranking li:nth-child(2)", "Bob")
      assert has_element?(view, "#unranked", "Eva")

      {:ok, view, _} =
        view
        |> element("#ranking li:nth-child(2) a", "0")
        |> render_click()
        |> follow_redirect(conn)

      assert has_element?(view, "#predictions [data-status=wrong]")
      refute has_element?(view, "#predictions [data-status=right]")
    end

    test "the predictions can be filtered", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/predictions?channel=Eva")
      assert has_element?(view, "#predictions [data-status=open]")
      assert has_element?(view, "#predictions [data-status=right]")

      view |> element("#filters a", "Comprobadas") |> render_click()
      refute has_element?(view, "#predictions [data-status=open]")
      assert has_element?(view, "#predictions [data-status=right]")

      {:ok, view, _} = live(conn, ~p"/predictions?channel=nobody&topic[]=x&status=x")
      assert has_element?(view, "#predictions-empty")
    end
  end

  test "the pages work without any data", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/ranking")
    assert has_element?(view, "#ranking-empty")
    {:ok, view, _} = live(conn, ~p"/predictions")
    assert has_element?(view, "#predictions-empty")
  end
end
