defmodule Finanfluencer.YouTubeTest do
  use ExUnit.Case, async: true
  alias Finanfluencer.YouTube

  test "video_id/1 accepts the usual URL shapes" do
    for url <- [
          "https://www.youtube.com/watch?v=TL7I7KduGrk",
          "https://www.youtube.com/watch?app=desktop&v=TL7I7KduGrk&t=10s",
          "https://youtu.be/TL7I7KduGrk?si=abc",
          "youtube.com/shorts/TL7I7KduGrk",
          " https://m.youtube.com/live/TL7I7KduGrk "
        ] do
      assert YouTube.video_id(url) == {:ok, "TL7I7KduGrk"}
    end
  end

  test "video_id/1 rejects anything else" do
    for url <- ["", "https://example.com/watch?v=TL7I7KduGrk", "https://youtu.be/short"] do
      assert {:error, _} = YouTube.video_id(url)
    end
  end

  test "caption_track/1 picks the spoken language on dubbed videos" do
    info = %{
      "language" => "en-US",
      "automatic_captions" => %{"bn-orig" => [], "en-orig" => [], "en" => []}
    }

    assert YouTube.caption_track(info) == {"--write-auto-subs", "en-orig"}
  end

  test "caption_track/1 never picks a dub or a translation" do
    auto = %{"en-orig" => [], "pt-orig" => [], "es" => []}
    assert YouTube.caption_track(%{"language" => "es-US", "automatic_captions" => auto}) == nil

    auto = Map.take(auto, ["en-orig", "es"])
    assert YouTube.caption_track(%{"language" => "es-US", "automatic_captions" => auto}) == nil

    assert YouTube.caption_track(%{"language" => "es", "automatic_captions" => %{"es" => []}}) ==
             {"--write-auto-subs", "es"}
  end

  test "caption_track/1 prefers manual captions and ignores live chat" do
    auto = %{"es-orig" => []}

    assert YouTube.caption_track(%{
             "language" => "es",
             "subtitles" => %{"es" => [], "en" => []},
             "automatic_captions" => auto
           }) == {"--write-subs", "es"}

    assert YouTube.caption_track(%{"subtitles" => %{"live_chat" => []}}) == nil
  end
end
