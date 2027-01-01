defmodule Finanfluencer.ChannelsTest do
  use Finanfluencer.DataCase
  alias Finanfluencer.{Channels, ClaudeUsage, Videos}

  test "recognizes tutorials by their title" do
    for title <- [
          "Cómo INVERTIR desde CERO en 2027 | Curso de Inversión GRATIS",
          "Cómo invertir en bonos: rentabilidad, riesgos y errores que debes evitar",
          "¿Cómo saber si INVIERTES BIEN? Rentabilidad, riesgo y costes",
          "Tardé Años en Entender los RATIOS (tú en 30 minutos)",
          "Guía sobre BONOS: el verdadero termómetro del mercado",
          "¿Qué es el HALVING de BITCOIN?",
          "How to invest in gold"
        ],
        do: assert(Channels.tutorial?(title), title)

    for title <- [
          "El DÓLAR no FRENA y aumenta la PRESIÓN",
          "Ha llegado el reset (cómo voy a invertir en 2027)",
          "ALTO RIESGO: Cómo INVERTIR en SpaceX antes de su salida a bolsa",
          "VUELVEN Las SUBIDAS de TIPOS a WALLSTREET: Cómo Impacta",
          "Guía de Inversión 2026: Diversificación y Gestión Activa"
        ],
        do: refute(Channels.tutorial?(title), title)
  end

  test "reads the channel from its link" do
    for {url, path} <- [
          {"https://www.youtube.com/@HectorChamizo", "@HectorChamizo"},
          {" youtube.com/@some.name/videos?view=0 ", "@some.name"},
          {"@handle", "@handle"},
          {"https://www.youtube.com/channel/UCGBuHt_WnA9W9VlIE7FOowA",
           "channel/UCGBuHt_WnA9W9VlIE7FOowA"}
        ],
        do: assert(Channels.channel_path(url) == {:ok, path})

    for url <- [
          "https://www.youtube.com/watch?v=TL7I7KduGrk",
          "https://example.com/@name",
          "--exec x",
          "@a --exec"
        ],
        do: assert({:error, _} = Channels.channel_path(url))
  end

  test "queues the best video of each week without one" do
    {:ok, _} = Videos.add_video("https://youtu.be/known000001")
    {:ok, channel} = Channels.add_channel("@new", 12)
    Channels.import_videos(channel.id)

    assert ["known000001", "asset000001"] = youtube_ids()
    assert %{name: "New Channel", status: :ready, added: 1} = channel("@new")
  end

  test "keeps the error when the channel cannot be read" do
    {:ok, channel} = Channels.add_channel("@gone", 1)
    Channels.import_videos(channel.id)
    assert %{status: :failed, error: "yt-dlp" <> _} = channel("@gone")

    assert {:ok, %{id: id, status: :searching}} = Channels.add_channel("@GONE", 1)
    assert id == channel.id
  end

  test "spreads the videos that share an approximate date" do
    videos =
      for {id, date} <- [a: ~D[2026-12-01], b: ~D[2026-12-01], c: ~D[2026-11-01]],
          do: %{id: id, published_on: date}

    assert [~D[2026-12-01], ~D[2026-11-16], ~D[2026-11-01]] =
             videos |> Finanfluencer.YouTube.estimate_dates() |> Enum.map(& &1.published_on)
  end

  test "adds the new videos except tutorials and stops at the first known one" do
    Repo.delete_all(Channels.Channel)

    for path <- ["@one", "@blocked"],
        do: Repo.insert!(%Channels.Channel{path: path, status: :ready})

    {:ok, _} = Videos.add_video("https://youtu.be/known000000")
    Channels.check()

    assert ["known000000", "goldnew0000"] = youtube_ids()

    assert Channels.check() == []
  end

  test "a usage limit pauses the queue instead of failing the video" do
    {:ok, video} = Videos.add_video("https://youtu.be/ratelimited")
    assert Videos.process(video.id) == :paused
    assert Videos.get_video(video.id).status == :queued
    assert Videos.paused?()
  end

  test "an old limit does not show the queue as paused once it runs again" do
    {:ok, video} = Videos.add_video("https://youtu.be/ratelimited")
    Videos.process(video.id)
    assert {:paused, 1} = Videos.queue_state()

    Videos.clear_pause()
    assert {:busy, 1} = Videos.queue_state()
  end

  test "new uploads go before older videos in the queue" do
    add = fn id, at ->
      Repo.insert!(%Videos.Video{youtube_id: id, status: :queued, inserted_at: at}).id
    end

    newest = add.("backfill001", ~U[2026-12-01 10:00:00Z])
    oldest = add.("backfill002", ~U[2026-12-01 10:00:00Z])
    upload = add.("upload00001", ~U[2026-12-02 10:00:00Z])
    assert Enum.map(Videos.list_unfinished(), & &1.id) == [upload, newest, oldest]
  end

  test "summarizing again goes last and keeps the old summary until it is replaced" do
    topic = %{name: "Bitcoin", short_term: :neutral, long_term: :neutral, view: "x", seconds: 1}

    add = fn id, attrs ->
      attrs = Map.merge(%{status: :done, channel: "Ana", topics: [topic]}, attrs)
      %Videos.Video{youtube_id: id} |> Videos.Video.changeset(attrs) |> Repo.insert!()
    end

    old = add.("old00000001", %{published_on: ~D[2026-01-01]})
    recent = add.("recent00001", %{published_on: ~D[2026-12-01]})
    limited = add.("ratelimited", %{published_on: ~D[2025-01-01]})
    {:ok, upload} = Videos.add_video("https://youtu.be/goldnew0000")

    assert Videos.redo([old.id, recent.id, limited.id, upload.id]) == 3

    assert Enum.map(Videos.list_unfinished(), & &1.id) == [
             upload.id,
             recent.id,
             old.id,
             limited.id
           ]

    assert Videos.queue_state() == {:busy, 4}
    assert [{"Ana", %{"Bitcoin" => _}}] = Videos.outlook(Videos.list_videos())

    assert %{status: :done, redo: false, topics: [%{name: "Gold"}]} = Videos.process(recent.id)

    assert Videos.process(limited.id) == :paused
    assert %{status: :done, redo: true} = Videos.get_video(limited.id)
    assert Videos.paused?()
  end

  test "the queue leaves part of the 5-hour window free" do
    {:ok, video} = Videos.add_video("https://youtu.be/goldnew0000")
    {:ok, usage} = Finanfluencer.FakeSummarizer.usage()
    on_exit(fn -> ClaudeUsage.put(usage) end)

    ClaudeUsage.put(put_in(usage.session.percent, 75))
    assert Videos.process(video.id) == :paused
    assert Videos.paused?()
    refute_received {:fetched, _}

    {:ok, _} = Videos.update_settings(%{session_limit: 80})
    assert Videos.process(video.id).status == :done
  end

  test "the usage is read again once the 5-hour window renews" do
    {:ok, usage} = Finanfluencer.FakeSummarizer.usage()
    on_exit(fn -> ClaudeUsage.put(usage) end)

    renewed = DateTime.add(DateTime.utc_now(), -1, :minute)
    ClaudeUsage.put(%{usage | session: %{percent: 93, resets_at: renewed}})
    assert ClaudeUsage.check_room() == :ok
  end

  defp youtube_ids,
    do: Videos.list_videos() |> Enum.sort_by(& &1.id) |> Enum.map(& &1.youtube_id)

  defp channel(path), do: Enum.find(Channels.list_channels(), &(&1.path == path))
end
