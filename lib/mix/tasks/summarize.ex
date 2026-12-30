defmodule Mix.Tasks.Summarize do
  @shortdoc "Prints the summary of a YouTube video"
  @moduledoc "Usage: mix summarize <youtube-url>"
  use Mix.Task

  alias Finanfluencer.{Summarizer, Videos, YouTube}

  @requirements ["app.config"]

  @impl true
  def run([url]) do
    with {:ok, id} <- YouTube.video_id(url),
         {:ok, info} <- YouTube.fetch(id),
         {:ok, result} <- Summarizer.summarize(info, Videos.topics()) do
      IO.puts("\n#{info.title}\n#{info.channel}\n\n#{result.summary}\n")

      for point <- result.points do
        IO.puts("- #{point["title"]}\n  #{point["detail"]}")
        IO.puts("  #{YouTube.watch_url(id, point["seconds"])}\n")
      end

      for topic <- result.topics do
        IO.puts(
          "#{topic["name"]} (short #{topic["short_term"]}, long #{topic["long_term"]}): #{topic["view"]}"
        )

        IO.puts("  #{YouTube.watch_url(id, topic["seconds"])}\n")
      end
    else
      {:error, message} -> Mix.raise(message)
    end
  end

  def run(_), do: Mix.raise("Usage: mix summarize <youtube-url>")
end
