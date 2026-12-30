defmodule Finanfluencer.YouTube do
  @moduledoc "Fetches video metadata and captions with yt-dlp."

  alias Finanfluencer.TmpDir

  @timeout_seconds "120"
  @url ~r"^(?:https?://)?(?:(?:www\.|m\.)?youtube\.com/(?:watch\?(?:\S*&)?v=|shorts/|live/|embed/)|youtu\.be/)([\w-]{11})(?![\w-])"

  def video_id(url) do
    case Regex.run(@url, String.trim(url)) do
      [_, id] -> {:ok, id}
      nil -> {:error, "That is not a YouTube video URL."}
    end
  end

  def watch_url(id), do: "https://www.youtube.com/watch?v=#{id}"
  def watch_url(id, seconds), do: "#{watch_url(id)}&t=#{seconds}s"

  def fetch(id) do
    TmpDir.with_dir(fn dir ->
      with {:ok, info} <- fetch_info(id, dir),
           {:ok, transcript} <- fetch_transcript(info, dir) do
        {:ok,
         %{
           title: info["title"],
           channel: info["channel"],
           description: info["description"],
           duration: info["duration"],
           published_on: parse_date(info["upload_date"]),
           transcript: transcript
         }}
      end
    end)
  end

  @doc "The latest published videos of a channel, newest first."
  def latest(channel) do
    TmpDir.with_dir(fn dir ->
      args =
        ["--flat-playlist", "--playlist-end", "15", "--extractor-args", "youtube:lang=es"] ++
          ["--match-filters", "live_status!=?is_upcoming & live_status!=?is_live"] ++
          ["--print-to-file", "%(.{id,title})j", "videos.jsonl"] ++
          ["--", "https://www.youtube.com/#{channel}/videos"]

      with :ok <- yt_dlp(args, dir) do
        videos =
          dir
          |> Path.join("videos.jsonl")
          |> File.stream!()
          |> Enum.map(&JSON.decode!/1)
          |> Enum.map(&%{id: &1["id"], title: &1["title"]})

        {:ok, videos}
      end
    end)
  end

  defp fetch_info(id, dir) do
    args = ["--skip-download", "--write-info-json", "-o", "video", "--", watch_url(id)]

    with :ok <- yt_dlp(args, dir) do
      {:ok, dir |> Path.join("video.info.json") |> File.read!() |> JSON.decode!()}
    end
  end

  defp fetch_transcript(info, dir) do
    with {flag, lang} <- caption_track(info),
         args =
           ["--skip-download", "--load-info-json", "video.info.json", flag] ++
             ["--sub-langs", lang, "--sub-format", "json3", "-o", "captions"],
         :ok <- yt_dlp(args, dir) do
      case Path.wildcard(Path.join(dir, "captions*.json3")) do
        [file | _] -> {:ok, file |> File.read!() |> JSON.decode!() |> to_text()}
        [] -> {:error, "YouTube did not return the captions. It may be rate limiting."}
      end
    else
      nil -> {:error, "This video has no captions."}
      error -> error
    end
  end

  # Manual captions in the spoken language first, then the original auto-generated ones.
  # Dubbed videos have one "-orig" track per dub, and the remaining automatic tracks
  # are machine translations, so both need matching against the spoken language.
  def caption_track(info) do
    manual = info |> Map.get("subtitles", %{}) |> Map.keys() |> List.delete("live_chat")
    auto = info |> Map.get("automatic_captions", %{}) |> Map.keys()
    originals = Enum.filter(auto, &String.ends_with?(&1, "-orig"))
    spoken = info["language"]

    cond do
      track = find_language(manual, spoken) -> {"--write-subs", track}
      track = find_language(originals, spoken) -> {"--write-auto-subs", track}
      track = find_language(auto, spoken) -> {"--write-auto-subs", track}
      match?([_], originals) -> {"--write-auto-subs", hd(originals)}
      manual != [] -> {"--write-subs", hd(manual)}
      true -> nil
    end
  end

  defp find_language(_tracks, nil), do: nil

  defp find_language(tracks, spoken) do
    Enum.find(tracks, &(&1 == spoken)) ||
      Enum.find(tracks, &(base_language(&1) == base_language(spoken)))
  end

  defp base_language(tag), do: tag |> String.split("-") |> hd()

  defp to_text(%{"events" => events}) do
    events
    |> Enum.filter(& &1["segs"])
    |> Enum.map(fn event ->
      {div(event["tStartMs"] || 0, 1000), Enum.map_join(event["segs"], & &1["utf8"])}
    end)
    |> Enum.chunk_by(fn {seconds, _} -> div(seconds, 20) end)
    |> Enum.map_join("\n", fn [{seconds, _} | _] = chunk ->
      text = chunk |> Enum.map_join(" ", &elem(&1, 1)) |> String.split() |> Enum.join(" ")
      "[#{seconds}] #{text}"
    end)
  end

  defp parse_date(<<y::binary-4, m::binary-2, d::binary-2>>),
    do: Date.from_iso8601!("#{y}-#{m}-#{d}")

  defp parse_date(_), do: nil

  defp yt_dlp(args, dir) do
    command = [
      @timeout_seconds,
      "uvx",
      "yt-dlp@latest",
      "--ignore-config",
      "--no-playlist" | args
    ]

    case System.cmd("timeout", command, cd: dir, stderr_to_stdout: true) do
      {_, 0} -> :ok
      {_, 124} -> {:error, "YouTube took too long to respond."}
      {output, _} -> {:error, "yt-dlp: " <> last_line(output)}
    end
  end

  defp last_line(output), do: output |> String.trim() |> String.split("\n") |> List.last()
end
