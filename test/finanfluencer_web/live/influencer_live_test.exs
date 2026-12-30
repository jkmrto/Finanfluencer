defmodule FinanfluencerWeb.InfluencerLiveTest do
  use FinanfluencerWeb.ConnCase
  import Phoenix.LiveViewTest
  alias Finanfluencer.Repo
  alias Finanfluencer.Videos.{Timeline, Video}

  @channel "Ana | Bolsa / Oro"

  defp insert(id, date, short, long, attrs \\ %{}) do
    topic =
      Map.merge(
        %{name: "Gold", short_term: short, long_term: long, headline: id, view: "x", seconds: 1},
        attrs
      )

    %Video{youtube_id: id}
    |> Video.changeset(%{status: :done, channel: @channel, published_on: date, topics: [topic]})
    |> Repo.insert!()
  end

  test "reports changes against the last stated stance and skips guests" do
    insert("third", ~D[2026-12-03], :bearish, :bullish)
    insert("first", ~D[2026-12-01], :bullish, :bullish)
    insert("second", ~D[2026-12-02], :not_stated, :bullish)
    insert("guest", ~D[2026-12-02], :bearish, :bearish, %{guest: "Eva"})

    entries = Timeline.for_channel(@channel)["Gold"]
    assert Enum.map(entries, & &1.topic.headline) == ["first", "second", "third"]
    assert Enum.map(entries, & &1.changes) == [[], [], [{:short_term, :bullish, :bearish}]]
  end

  test "shows the timeline from the main table", %{conn: conn} do
    insert("first", ~D[2026-12-01], :bullish, :not_stated)
    insert("second", ~D[2026-12-02], :bearish, :neutral)

    {:ok, index, _} = live(conn, ~p"/")

    {:ok, view, html} =
      index |> element("#outlook a", @channel) |> render_click() |> follow_redirect(conn)

    assert html =~ "Cambio a corto plazo: de alcista a bajista"
    assert view |> element("#timeline li:first-child") |> render() =~ "second"
    assert has_element?(view, "#timeline-chart a[data-stance=neutral]")
  end

  test "travels to the views held on a past date", %{conn: conn} do
    insert("first", ~D[2026-12-01], :bullish, :not_stated)
    insert("btc", ~D[2026-12-03], :neutral, :not_stated, %{name: "Bitcoin"})
    insert("second", ~D[2026-12-06], :bearish, :neutral)

    {:ok, view, _} = live(conn, ~p"/influencers/#{@channel}")
    views = fn -> view |> element("#views") |> render() end
    assert views.() =~ "second"

    view |> form("#travel", day: 1) |> render_change()
    assert render(view) =~ "2 dic 2026"
    assert views.() =~ "first"
    assert views.() =~ "Dicho el día anterior"
    assert views.() =~ "Todavía no había opinado"

    view |> element("button", "Siguiente") |> render_click()
    assert views.() =~ "btc"
    view |> element("button", "Siguiente") |> render_click()
    assert views.() =~ "second"
    assert has_element?(view, "button[disabled]", "Siguiente")
  end

  test "leaves out mentions without an opinion", %{conn: conn} do
    insert("mention", ~D[2026-12-01], :not_stated, :not_stated)
    {:ok, view, _} = live(conn, ~p"/")
    refute has_element?(view, "#outlook")
  end

  test "explains when there are only guest views", %{conn: conn} do
    insert("guest", ~D[2026-12-02], :bearish, :bearish, %{guest: "Eva"})
    {:ok, _, html} = live(conn, ~p"/influencers/#{@channel}")
    assert html =~ "Todavía no hay opiniones propias"
  end
end
