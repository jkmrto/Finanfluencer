defmodule Finanfluencer.FakeYouTube do
  def latest("@blocked"), do: {:error, "yt-dlp: ERROR"}

  def latest("@one") do
    {:ok,
     [
       %{id: "unrelated00", title: "Cómo ahorrar desde cero"},
       %{id: "goldnew0000", title: "El oro sube"},
       %{id: "known000000", title: "La bolsa cae"},
       %{id: "goldold0000", title: "El oro cae"}
     ]}
  end

  def history("@gone", _months), do: {:error, "yt-dlp: ERROR: HTTP Error 404: Not Found"}

  def history("@new", _months) do
    today = Date.utc_today()
    monday = Date.beginning_of_week(today)
    video = &%{id: &1, title: &2, published_on: &3}

    {:ok,
     %{
       name: "New Channel",
       videos: [
         video.("market00001", "La bolsa sube", Date.add(monday, -1)),
         video.("asset000001", "El oro sube", Date.add(monday, -2)),
         video.("savings0001", "Cómo ahorrar desde cero", Date.add(monday, -8)),
         video.("known000001", "Bitcoin cae", Date.add(monday, -15)),
         video.("sameweek001", "El oro cae", Date.add(monday, -16)),
         video.("tooold00001", "El oro cae", Date.add(today, -400))
       ]
     }}
  end

  def fetch("nocaptions1"), do: {:error, "This video has no captions."}

  def fetch("ratelimited"), do: {:error, "yt-dlp: ERROR: HTTP Error 429: Too Many Requests"}

  def fetch(id) do
    send(self(), {:fetched, id})

    {:ok,
     %{
       title: "Gold in 2027",
       channel: "Test Channel",
       description: "",
       duration: 3700,
       published_on: ~D[2026-12-28],
       transcript: "[0] hello"
     }}
  end
end

defmodule Finanfluencer.FakeSummarizer do
  def usage do
    resets_at = DateTime.add(DateTime.utc_now(), 90, :minute)

    {:ok,
     %{session: %{percent: 24, resets_at: resets_at}, week: %{percent: 13, resets_at: resets_at}}}
  end

  def translate(headlines), do: {:ok, Enum.map(headlines, &"EN #{&1}")}

  def summarize(_info, _topics) do
    {:ok,
     %{
       summary: "The speaker expects gold to rise.",
       targets: [
         %{
           "topic" => "Gold",
           "price" => 5000,
           "deadline" => "",
           "statement" => "El oro llegará a 5.000 dólares",
           "statement_en" => "Gold will reach 5,000 dollars",
           "guest" => "",
           "seconds" => 60
         }
       ],
       points: [%{"title" => "Rates", "detail" => "Lower rates help.", "seconds" => 65}],
       topics: [
         %{
           "name" => "Gold",
           "short_term" => "bearish",
           "long_term" => "bullish",
           "headline" => "Subirá un 10 %",
           "headline_en" => "Up 10% by June",
           "guest" => "Eva Guest",
           "view" => "Up 10%.",
           "seconds" => 3605
         }
       ]
     }}
  end
end
