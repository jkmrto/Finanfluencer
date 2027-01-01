defmodule FinanfluencerWeb.VideoLiveTest do
  use FinanfluencerWeb.ConnCase
  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest
  alias Finanfluencer.Videos

  @url "https://www.youtube.com/watch?v=TL7I7KduGrk"

  test "rejects a URL that is not a YouTube video", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/admin")
    html = view |> form("#add-video", url: "https://example.com") |> render_submit()
    assert html =~ "no es un enlace a un vídeo de YouTube"
    assert Videos.list_videos() == []
  end

  test "adds a video and shows the summary when it is ready", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/admin")

    {:ok, show, html} =
      view |> form("#add-video", url: @url) |> render_submit() |> follow_redirect(conn)

    assert html =~ "En la cola"

    [video] = Videos.list_videos()
    Videos.process(video.id)

    html = render(show)
    assert html =~ "The speaker expects gold to rise."
    assert html =~ "1:05"
    assert html =~ "1:00:05"
    assert html =~ "bajista"
    assert html =~ "alcista"
    assert html =~ "Invitado: Eva Guest"
  end

  test "saves the transcript and reuses it when summarizing again" do
    {:ok, video} = Videos.add_video(@url)
    Videos.process(video.id)
    assert_received {:fetched, "TL7I7KduGrk"}
    assert Finanfluencer.Repo.one(from v in Videos.Video, select: v.transcript) == "[0] hello"

    Videos.retry_video(Videos.get_video(video.id))
    assert %{status: :done} = Videos.process(video.id)
    refute_received {:fetched, _}
  end

  test "adding the same video twice reuses it" do
    assert {:ok, %{id: id}} = Videos.add_video(@url)
    assert {:ok, %{id: ^id}} = Videos.add_video("https://youtu.be/TL7I7KduGrk")
  end

  test "lists every video, with or without topics", %{conn: conn} do
    {:ok, done} = Videos.add_video(@url)
    Videos.process(done.id)
    {:ok, _} = Videos.add_video("https://youtu.be/abcdefghijk")

    {:ok, _, html} = live(conn, ~p"/admin")
    assert html =~ "Gold in 2027"
    assert html =~ "youtu.be/abcdefghijk"
  end

  test "shows the latest view per influencer and asset", %{conn: conn} do
    view =
      &%{
        name: &1,
        short_term: :bearish,
        long_term: :not_stated,
        headline: &2,
        view: "x",
        seconds: 1
      }

    for {id, channel, date, topics} <- [
          {"aaaaaaaaaaa", "Ana", ~D[2026-12-20], [view.("Gold", "Ana new gold")]},
          {"bbbbbbbbbbb", "Ana", ~D[2026-11-01],
           [view.("Gold", "Ana old gold"), view.("Bitcoin", "Ana bitcoin")]},
          {"ccccccccccc", "Bob", ~D[2026-12-01], [view.("S&P 500", "Bob stocks")]}
        ] do
      %Videos.Video{youtube_id: id}
      |> Videos.Video.changeset(%{
        status: :done,
        channel: channel,
        published_on: date,
        topics: topics
      })
      |> Finanfluencer.Repo.insert!()
    end

    {:ok, live, _} = live(conn, ~p"/admin")
    row = fn n -> live |> element("#outlook tbody tr:nth-child(#{n})") |> render() end

    header = live |> element("#outlook thead") |> render()
    assert header =~ "Oro"
    refute header =~ "Mercados emergentes"

    assert row.(1) =~ "Ana new gold"
    assert row.(1) =~ "Ana bitcoin"
    refute row.(1) =~ "Ana old gold"
    assert row.(2) =~ "Bob stocks"
    assert row.(2) =~ "Sin opinión"
    refute row.(2) =~ "Largo"
    assert has_element?(live, "#consensus")
    assert row.(1) =~ "20 dic 2026"
    assert row.(1) =~ "bajista"
  end

  test "shows what was expected in a past week", %{conn: conn} do
    for {id, channel, date, headline} <- [
          {"aaaaaaaaaaa", "Ana", ~D[2026-11-03], "Ana old"},
          {"bbbbbbbbbbb", "Ana", ~D[2026-11-17], "Ana new"},
          {"ccccccccccc", "Bob", ~D[2026-11-18], "Bob only"}
        ] do
      topic = %{
        name: "Gold",
        short_term: :bullish,
        long_term: :neutral,
        headline: headline,
        view: "x",
        seconds: 1
      }

      %Videos.Video{youtube_id: id}
      |> Videos.Video.changeset(%{
        status: :done,
        channel: channel,
        published_on: date,
        topics: [topic]
      })
      |> Finanfluencer.Repo.insert!()
    end

    {:ok, view, _} = live(conn, ~p"/admin")
    table = fn -> view |> element("#outlook") |> render() end
    assert table.() =~ "Ana new"

    view |> form("#week-line", index: 1) |> render_change()
    assert_patch(view, ~p"/admin?#{[week: "2026-11-09"]}")
    assert has_element?(view, "#week", "9 nov 2026")
    assert table.() =~ "Ana old"
    assert table.() =~ "Bob"
    refute table.() =~ "Bob only"

    view |> element("button", "Siguiente") |> render_click()
    assert_patch(view, ~p"/admin?#{[week: "2026-11-16"]}")
    assert table.() =~ "Bob only"
    assert has_element?(view, "#videos", "youtu.be/ccccccccccc")
    refute has_element?(view, "#videos", "youtu.be/aaaaaaaaaaa")

    view |> element("#week-filter a") |> render_click()
    assert_patch(view, ~p"/admin")
    assert has_element?(view, "#videos", "youtu.be/aaaaaaaaaaa")

    {:ok, _, html} = live(conn, ~p"/admin?#{[week: "nonsense"]}")
    assert html =~ "Ana new"
  end

  test "prefers an influencer's own view over a later guest's and skips failed videos" do
    topic = &%{name: &1, short_term: :bullish, long_term: :bullish, guest: &2}
    own = %Videos.Video{id: 1, status: :done, channel: "Ana", published_on: ~D[2026-12-01]}
    failed = %{own | id: 3, status: :failed, published_on: ~D[2026-12-20]}
    interview = %{own | id: 2, published_on: ~D[2026-12-10]}

    videos = [
      %{own | topics: [topic.("Gold", nil)]},
      %{failed | topics: [topic.("Gold", nil)]},
      %{interview | topics: [topic.("Gold", "Eva"), topic.("Bitcoin", "Eva")]}
    ]

    assert [{"Ana", %{"Gold" => {%{id: 1}, _}, "Bitcoin" => {%{id: 2}, _}}}] =
             Videos.outlook(videos)
  end

  test "fades opinions older than 4 weeks on the chosen date" do
    render = fn published_on ->
      topic = %{
        name: "Gold",
        short_term: :bullish,
        long_term: :neutral,
        headline: "x",
        view: "x",
        guest: nil
      }

      video = %Videos.Video{id: 1, published_on: published_on}

      render_component(&FinanfluencerWeb.VideoComponents.outlook_table/1,
        outlook: [{"Ana", %{"Gold" => {video, topic}}}],
        topics: ["Gold"],
        date: ~D[2026-12-29]
      )
    end

    refute render.(~D[2026-12-01]) =~ "data-old"
    assert render.(~D[2026-11-30]) =~ "data-old"
    assert render.(~D[2026-11-30]) =~ ~r/hace 4\s+semanas/
  end

  test "shows how many videos are left to process", %{conn: conn} do
    {:ok, video} = Videos.add_video(@url)
    {:ok, other} = Videos.add_video("https://youtu.be/nocaptions1")
    {:ok, view, _} = live(conn, ~p"/admin")
    assert has_element?(view, "#queue", "Quedan 2 vídeos por procesar")

    Videos.process(video.id)
    assert has_element?(view, "#queue", "Queda 1 vídeo por procesar")

    Videos.process(other.id)
    assert has_element?(view, "#queue", "No queda ningún vídeo por procesar")
    assert has_element?(view, "#queue", "1 vídeo ha fallado")
  end

  test "filters by topic", %{conn: conn} do
    {:ok, video} = Videos.add_video(@url)
    Videos.process(video.id)

    {:ok, _, html} = live(conn, ~p"/admin?#{[topic: "Gold"]}")
    assert html =~ "Up 10%."

    {:ok, _, html} = live(conn, ~p"/admin?#{[topic: "S&P 500"]}")
    assert html =~ "Todavía ningún vídeo opina sobre"
    refute html =~ "Gold in 2027"
  end

  test "shows a failure, retries and deletes", %{conn: conn} do
    {:ok, video} = Videos.add_video("https://youtu.be/nocaptions1")
    Videos.process(video.id)

    {:ok, view, html} = live(conn, ~p"/admin/videos/#{video}")
    assert html =~ "This video has no captions."
    assert view |> element("button", "Reintentar") |> render_click() =~ "En la cola"

    Videos.process(video.id)
    view |> element("button", "Borrar") |> render_click()
    assert_redirect(view, ~p"/admin")
    assert Videos.list_videos() == []
  end

  test "the worker processes videos left unfinished" do
    Videos.subscribe()
    {:ok, %{id: id}} = Videos.add_video(@url)
    worker = start_supervised!(Videos.Worker)
    for _ <- 1..4, do: assert_receive({:video_changed, ^id})
    assert Videos.get_video(id).status == :done

    Videos.Worker.enqueue()
    assert :sys.get_state(worker) == :running
  end

  test "describes the dollar and liquidity in their own words and explains the columns" do
    topic = %{
      name: "Dollar",
      short_term: :bullish,
      long_term: :bearish,
      headline: "x",
      guest: nil
    }

    video = %Videos.Video{id: 1, published_on: ~D[2026-12-28]}

    html =
      render_component(&FinanfluencerWeb.VideoComponents.outlook_table/1,
        outlook: [
          {"Ana",
           %{"Dollar" => {video, topic}, "Liquidity" => {video, %{topic | name: "Liquidity"}}}}
        ],
        topics: ["Gold", "Dollar", "Liquidity"],
        date: ~D[2026-12-29]
      )

    assert html =~ "Dólar"
    assert html =~ "fuerte"
    assert html =~ "débil"
    assert html =~ "sube"
    assert html =~ "baja"
    refute html =~ "alcista"

    assert [_, _] =
             html
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("[role=tooltip]")
             |> Enum.to_list()
  end

  test "counts the recent opinions on each asset" do
    view = fn short, long ->
      %{name: "Gold", short_term: short, long_term: long, headline: "Porque sí", guest: nil}
    end

    recent = %Videos.Video{id: 1, published_on: ~D[2026-12-28]}
    old = %Videos.Video{id: 2, published_on: ~D[2026-11-01]}

    html =
      render_component(&FinanfluencerWeb.VideoComponents.consensus/1,
        outlook: [
          {"Ana", %{"Gold" => {recent, view.(:bullish, :not_stated)}}},
          {"Bob", %{"Gold" => {recent, view.(:bullish, :not_stated)}}},
          {"Eva", %{"Gold" => {recent, %{view.(:bearish, :not_stated) | guest: "Luis"}}}},
          {"Old", %{"Gold" => {old, view.(:neutral, :bullish)}}}
        ],
        topics: ["Gold", "Bitcoin"],
        date: ~D[2026-12-29]
      )
      |> LazyHTML.from_fragment()

    text = fn selector ->
      html |> LazyHTML.query(selector) |> LazyHTML.text() |> String.split() |> Enum.join(" ")
    end

    assert text.("#consensus-Gold button") == "Corto 2 alcista 1 bajista"

    assert text.("#consensus-Gold-short_term") ==
             "Corto plazo: alcista Ana: Porque sí Bob: Porque sí " <>
               "Corto plazo: bajista Luis (invitado): Porque sí"

    assert html |> LazyHTML.query("#consensus-Bitcoin") |> LazyHTML.text() =~ "Sin opiniones"
  end
end
