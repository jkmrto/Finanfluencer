defmodule Finanfluencer.FakeYouTube do
  def fetch("nocaptions1"), do: {:error, "This video has no captions."}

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
  def summarize(_info, _topics) do
    {:ok,
     %{
       summary: "The speaker expects gold to rise.",
       points: [%{"title" => "Rates", "detail" => "Lower rates help.", "seconds" => 65}],
       topics: [
         %{
           "name" => "Gold",
           "short_term" => "bearish",
           "long_term" => "bullish",
           "headline" => "Up 10% by June",
           "guest" => "Eva Guest",
           "view" => "Up 10%.",
           "seconds" => 3605
         }
       ]
     }}
  end
end
