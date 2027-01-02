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

  test "counts a topic once per video" do
    prices([{~D[2025-01-01], 100.0}])
    topic = %{name: "Gold", short_term: :bullish, long_term: :not_stated, view: "v", seconds: 1}

    %Video{youtube_id: "twice"}
    |> Video.changeset(%{
      status: :done,
      channel: "Ana",
      published_on: ~D[2025-01-01],
      topics: [topic, %{topic | short_term: :bearish}]
    })
    |> Repo.insert!()

    assert [%{stance: :bullish}] = Predictions.list()
  end

  test "open pages follow the prices", %{conn: conn} do
    prices([{~D[2025-01-01], 100.0}])
    say(~D[2025-01-01], :bullish)
    {:ok, view, _} = live(conn, ~p"/predictions")
    assert has_element?(view, "#predictions [data-status=open]")

    prices([{~D[2025-04-01], 110.0}, {~D[2025-04-02], 110.0}])
    Phoenix.PubSub.broadcast(Finanfluencer.PubSub, "prices", :prices_changed)
    _ = :sys.get_state(view.pid)
    assert has_element?(view, "#predictions [data-status=right]")
  end

  test "can be filtered by period, which exact prices do not have", %{conn: conn} do
    prices([{~D[2025-01-01], 100.0}])
    say(~D[2025-01-01], :bullish, :bearish)
    {:ok, view, _} = live(conn, ~p"/predictions?kind=target")

    view |> element("#filters a", "Largo plazo") |> render_click()
    assert_patch(view, ~p"/predictions?period=long")
    assert has_element?(view, "#predictions li", "Largo plazo")
    refute has_element?(view, "#predictions li", "Corto plazo")

    view |> element("#filters a", "Precio exacto") |> render_click()
    assert_patch(view, ~p"/predictions?kind=target")
  end

  test "explains each result", %{conn: conn} do
    prices([{~D[2025-01-01], 100.0}, {~D[2025-04-01], 110.5}, {~D[2025-04-02], 90.0}])
    say(~D[2025-01-01], :bullish, :bearish)
    {:ok, view, _} = live(conn, ~p"/predictions")

    checked = "#predictions [data-status=right] [role=tooltip]"
    assert has_element?(view, checked, "GC=F")
    assert has_element?(view, checked, "1 ene 2025: 100,00. 1 abr 2025: 110,50 (+10,5 %).")
    assert has_element?(view, checked, "dijo que subiría y subió")

    open = "#predictions [data-status=open] [role=tooltip]"
    assert has_element?(view, open, "Acertará si el 1 ene 2026 cierra por debajo de 100,00.")
  end

  describe "exact prices" do
    defp target(date, price, attrs \\ %{}) do
      target =
        Map.merge(%{topic: "Gold", price: price, statement: "t #{price}", seconds: 1}, attrs)

      %Video{youtube_id: "#{System.unique_integer([:positive])}"}
      |> Video.changeset(%{status: :done, channel: "Ana", published_on: date, targets: [target]})
      |> Repo.insert!()
    end

    setup do
      prices([
        {~D[2025-01-01], 100.0},
        {~D[2025-02-01], 120.0},
        {~D[2025-03-01], 80.0},
        {~D[2025-04-01], 200.0}
      ])

      :ok
    end

    test "are right once a close reaches them, and wrong after the deadline" do
      target(~D[2025-01-01], 115)
      target(~D[2025-01-01], 85)
      target(~D[2025-01-01], 130, %{deadline: ~D[2025-03-10]})
      # Only reached on the last day, whose close may not be final.
      target(~D[2025-01-01], 190)

      assert Map.new(Predictions.list(), &{&1.price, {&1.status, &1.reached, &1.due}}) == %{
               115.0 => {:right, ~D[2025-02-01], ~D[2026-01-01]},
               85.0 => {:right, ~D[2025-03-01], ~D[2026-01-01]},
               130.0 => {:wrong, nil, ~D[2025-03-10]},
               190.0 => {:open, nil, ~D[2026-01-01]}
             }
    end

    test "leave out guests, other units, and repeats that are still to be seen" do
      target(~D[2025-01-01], 9000)
      target(~D[2025-01-01], 150, %{guest: "Eva"})
      target(~D[2025-01-01], 115)
      target(~D[2025-01-05], 116)
      assert [%{price: 115.0}] = Predictions.list()

      target(~D[2025-03-01], 115)
      assert [%{price: 115.0}, %{price: 115.0}] = Predictions.list()
    end

    test "are shown apart and do not count for the position", %{conn: conn} do
      target(~D[2025-01-01], 115)

      assert [%{total: 0, targets: 1, targets_hit: 1}] =
               Predictions.list() |> Predictions.ranking()

      {:ok, view, _} = live(conn, ~p"/predictions?kind=target")
      assert has_element?(view, "#predictions", "t 115")
      assert has_element?(view, "#predictions [role=tooltip]", "lo pasó el 1 feb 2025")
      {:ok, view, _} = live(conn, ~p"/predictions?kind=direction")
      assert has_element?(view, "#predictions-empty")
    end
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
      assert has_element?(view, "#unranked", "1 acierto de 1")

      {:ok, view, _} =
        view
        |> element("#ranking li:nth-child(2) a", "0")
        |> render_click()
        |> follow_redirect(conn)

      assert has_element?(view, "#predictions [data-status=wrong]")
      refute has_element?(view, "#predictions [data-status=right]")
    end

    test "the predictions can be filtered by influencer", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/predictions")
      view |> form("#channel-form", channel: "Eva") |> render_change()
      assert_patch(view, ~p"/predictions?channel=Eva")
      assert has_element?(view, "#channel-form option[selected]", "Eva")
      assert has_element?(view, "#predictions", "Eva")
      refute has_element?(view, "#predictions", "Bob")

      view |> form("#channel-form", channel: "") |> render_change()
      assert has_element?(view, "#predictions", "Bob")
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
