defmodule Finanfluencer.YouTube do
  @moduledoc "Fetches video metadata and captions with yt-dlp."

  alias Finanfluencer.{ChildEnv, TmpDir}

  @timeout_seconds "120"
  @url ~r"^(?:https?://)?(?:(?:www\.|m\.)?youtube\.com/(?:watch\?(?:\S*&)?v=|shorts/|live/|embed/)|youtu\.be/)([\w-]{11})(?![\w-])"

  def video_id(url) do
    case Regex.run(@url, String.trim(url)) do
      [_, id] -> {:ok, id}
      nil -> {:error, "Eso no es un enlace a un vídeo de YouTube."}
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
  def latest(channel), do: list_videos(channel, 15, "youtube:lang=es")

  @doc """
  The channel's name and its videos of about the last `months`, newest first, with estimated
  dates. It assumes at most a video a day or so.
  """
  def history(channel, months) do
    limit = min(45 * months, 400)

    # YouTube gives either the original titles or the dates, so it takes two lists.
    [titles, dates] =
      ["youtube:lang=es", "youtubetab:approximate_date"]
      |> Task.async_stream(&list_videos(channel, limit, &1), timeout: :infinity)
      |> Enum.map(fn {:ok, result} -> result end)

    with {:ok, titles} <- titles, {:ok, dates} <- dates do
      titles = Map.new(titles, &{&1.id, &1.title})
      videos = for v <- estimate_dates(dates), do: %{v | title: titles[v.id] || v.title}
      {:ok, %{name: List.first(dates)[:channel], videos: videos}}
    end
  end

  @doc """
  YouTube only says "2 months ago", so many videos share a date. This spreads them evenly
  until the next older date.
  """
  def estimate_dates(videos) do
    groups = videos |> Enum.filter(& &1.published_on) |> Enum.chunk_by(& &1.published_on)
    older = groups |> Enum.drop(1) |> Enum.map(&hd(&1).published_on)

    groups
    |> Enum.zip(older ++ [nil])
    |> Enum.flat_map(fn {[%{published_on: date} | _] = group, next} ->
      days = Date.diff(date, next || Date.add(date, -30))

      for {video, index} <- Enum.with_index(group),
          do: %{video | published_on: Date.add(date, -div(index * days, length(group)))}
    end)
  end

  defp list_videos(channel, limit, extractor_args) do
    TmpDir.with_dir(fn dir ->
      args =
        ["--flat-playlist", "--playlist-end", "#{limit}", "--extractor-args", extractor_args] ++
          ["--match-filters", "live_status!=?is_upcoming & live_status!=?is_live"] ++
          ["--print-to-file", "%(.{id,title,upload_date,playlist_channel})j", "videos.jsonl"] ++
          ["--", "https://www.youtube.com/#{channel}/videos"]

      with :ok <- yt_dlp(args, dir) do
        file = Path.join(dir, "videos.jsonl")

        # There is no file for a channel without videos.
        lines =
          if File.exists?(file), do: file |> File.stream!() |> Enum.map(&JSON.decode!/1), else: []

        {:ok,
         for line <- lines do
           %{
             id: line["id"],
             title: line["title"],
             channel: line["playlist_channel"],
             published_on: parse_date(line["upload_date"])
           }
         end}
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
        [file | _] ->
          {:ok, file |> File.read!() |> JSON.decode!() |> to_text()}

        [] ->
          {:error,
           "YouTube no ha devuelto los subtítulos. Puede que esté limitando las peticiones."}
      end
    else
      nil -> {:error, "YouTube no ofrece los subtítulos originales de este vídeo."}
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
      track = originals == [] && find_language(auto, spoken) -> {"--write-auto-subs", track}
      # Only dubs are left, or machine translations of them.
      spoken -> nil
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

    case System.cmd("timeout", command, cd: dir, env: ChildEnv.only(), stderr_to_stdout: true) do
      {_, 0} -> :ok
      {_, 124} -> {:error, "YouTube ha tardado demasiado en responder."}
      {output, _} -> {:error, "yt-dlp: " <> last_line(output)}
    end
  end

  defp last_line(output), do: output |> String.trim() |> String.split("\n") |> List.last()
end
