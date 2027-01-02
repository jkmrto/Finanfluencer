defmodule Finanfluencer.Videos do
  import Ecto.Query

  alias Finanfluencer.{ClaudeUsage, Repo, Settings}
  alias Finanfluencer.Videos.{Video, Worker}
  alias Finanfluencer.YouTube

  @pubsub Finanfluencer.PubSub

  # Usage limits, a missing Claude login and YouTube blocks affect every video, not just one.
  @temporary ~r"hit your .*limit|usage limit|límite de uso|overloaded|/login|authenticat|Error 429|Too Many Req|limitando las peticiones|not a bot"iu

  def topics, do: Application.fetch_env!(:finanfluencer, :topics)

  def subscribe, do: Phoenix.PubSub.subscribe(@pubsub, "videos")

  def list_videos,
    do: Repo.all(from v in Video, order_by: [desc_nulls_first: v.published_on, desc: v.id])

  @doc """
  The latest view of each channel on each topic, as `{channel, %{topic_name => {video, topic}}}`
  sorted by channel. A guest's view only counts when the channel has none of its own.
  """
  def outlook(videos) do
    videos
    |> Enum.filter(&(&1.status == :done and &1.topics != []))
    |> Enum.sort_by(&{Date.to_gregorian_days(&1.published_on || ~D[0000-01-01]), &1.id})
    |> Enum.group_by(& &1.channel)
    |> Enum.map(fn {channel, videos} ->
      views =
        for video <- videos, topic <- video.topics, Video.opinion?(topic), do: {video, topic}

      {guest, own} = Enum.split_with(views, fn {_, topic} -> topic.guest end)
      {channel, Map.new(guest ++ own, fn {_, topic} = view -> {topic.name, view} end)}
    end)
    |> Enum.reject(fn {_channel, views} -> views == %{} end)
    |> Enum.sort_by(fn {channel, _} -> String.downcase(channel) end)
  end

  @doc """
  The last added go first, so new uploads do not wait behind a channel's old videos. Those
  to summarize again go last.
  """
  def list_unfinished do
    Repo.all(
      from v in Video,
        where: v.status in [:queued, :processing] or v.redo,
        order_by: [
          asc: v.redo,
          desc: fragment("CASE WHEN ? THEN ? END", v.redo, v.published_on),
          desc: v.inserted_at,
          asc: v.id
        ]
    )
  end

  @doc "Whether the queue is waiting for a Claude or YouTube limit to pass."
  def paused?,
    do:
      Repo.exists?(
        from v in Video, where: (v.status == :queued or v.redo) and not is_nil(v.error)
      )

  @doc "Tries again now instead of waiting. The queue pauses again if the limit is still there."
  def resume do
    ClaudeUsage.clear()
    Worker.resume()
  end

  @doc "Forgets the limits that paused the queue, as it is about to try again."
  def clear_pause do
    Repo.update_all(from(v in Video, where: v.status == :queued or v.redo), set: [error: nil])
    Phoenix.PubSub.broadcast(@pubsub, "videos", {:video_changed, nil})
  end

  def list_failed,
    do: Repo.all(from v in Video, where: v.status == :failed, order_by: [desc: v.id])

  @doc "What the queue is doing and how many videos are left in it."
  def queue_state do
    pending = length(list_unfinished())

    cond do
      pending == 0 -> {:empty, 0}
      paused?() -> {:paused, pending}
      true -> {:busy, pending}
    end
  end

  @doc "Saves the settings. A paused queue checks the new limit straight away."
  def update_settings(attrs) do
    with {:ok, settings} <- Settings.update(attrs) do
      Worker.resume()
      Phoenix.PubSub.broadcast(@pubsub, "videos", {:video_changed, nil})
      {:ok, settings}
    end
  end

  def known_youtube_ids(youtube_ids) do
    Repo.all(from v in Video, where: v.youtube_id in ^youtube_ids, select: v.youtube_id)
  end

  @doc "Retries recent videos whose captions were not ready yet."
  def retry_missing_captions do
    since = DateTime.add(DateTime.utc_now(), -3, :day)

    from(v in Video,
      where:
        v.status == :failed and v.inserted_at > ^since and
          (like(v.error, "%subtítulos%") or like(v.error, "%captions%"))
    )
    |> Repo.all()
    |> Enum.each(&retry_video/1)
  end

  def get_video(id), do: Repo.get(Video, id)
  def get_video!(id), do: Repo.get!(Video, id)
  def get_done_video!(id), do: Repo.get_by!(Video, id: id, status: :done)

  @doc """
  Queues the video, or returns the existing one if it was already added. The title and the
  channel, when known, identify it in the queue until it is processed.
  """
  def add_video(url, attrs \\ %{}) do
    with {:ok, youtube_id} <- YouTube.video_id(url) do
      case Repo.get_by(Video, youtube_id: youtube_id) do
        nil ->
          video = Repo.insert!(struct!(%Video{youtube_id: youtube_id}, attrs))
          enqueue(video)
          {:ok, video}

        video ->
          {:ok, video}
      end
    end
  end

  def retry_video(%Video{} = video) do
    video = update!(video, %{status: :queued, error: nil})
    enqueue(video)
    video
  end

  def retry_failed do
    {_, ids} =
      Repo.update_all(from(v in Video, where: v.status == :failed, select: v.id),
        set: [status: :queued, error: nil]
      )

    Enum.each(ids, fn _ -> Worker.enqueue() end)
    Phoenix.PubSub.broadcast(@pubsub, "videos", {:video_changed, nil})
  end

  @doc "Summarizes finished videos again, such as after adding a topic."
  def redo(ids) do
    {count, _} =
      Repo.update_all(from(v in Video, where: v.id in ^ids and v.status == :done),
        set: [redo: true]
      )

    for _ <- 1..count//1, do: Worker.enqueue()
    Phoenix.PubSub.broadcast(@pubsub, "videos", {:video_changed, nil})
    count
  end

  @doc "Summarizes every finished video again. It takes a good part of the Claude plan."
  def redo_all, do: redo(Repo.all(from v in Video, where: v.status == :done, select: v.id))

  @doc """
  Translates the headlines that are not in English yet, such as those from before they were
  asked for. Returns how many it translated, or the error that stopped it. Calling it again
  carries on with the rest.
  """
  def translate_headlines do
    pending =
      for video <- list_videos(), topic <- video.topics, untranslated?(topic), do: topic.headline

    pending
    |> Enum.uniq()
    |> Enum.chunk_every(50)
    |> Enum.reduce_while({:ok, 0}, fn headlines, {:ok, count} ->
      with :ok <- ClaudeUsage.check_room(),
           {:ok, translated} <- summarizer().translate(headlines) do
        headlines |> Enum.zip(translated) |> Map.new() |> save_translations()
        {:cont, {:ok, count + length(headlines)}}
      else
        error -> {:halt, error}
      end
    end)
  end

  # Reads the videos again, as they may have changed while Claude was translating.
  defp save_translations(translations) do
    for video <- list_videos(),
        Enum.any?(video.topics, &(untranslated?(&1) and is_map_key(translations, &1.headline))) do
      topics =
        for topic <- video.topics do
          if untranslated?(topic),
            do: %{topic | headline_en: translations[topic.headline]},
            else: topic
        end

      video
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.put_embed(:topics, topics)
      |> Repo.update!()

      broadcast(video)
    end
  end

  defp untranslated?(topic),
    do: topic.headline not in [nil, ""] and topic.headline_en in [nil, ""]

  def delete_video(%Video{} = video) do
    Repo.delete!(video, allow_stale: true)
    broadcast(video)
  end

  @doc """
  Processes a queued video. Returns `:paused` when Claude or YouTube cannot take more work
  for now, which leaves the video in the queue.
  """
  def process(id) do
    video = Repo.get(Video, id)

    if video && (video.redo or video.status in [:queued, :processing]) do
      waiting = if video.redo, do: :done, else: :queued
      video = update!(video, %{status: if(video.redo, do: :done, else: :processing), error: nil})

      case run(video) do
        {:ok, video} ->
          video

        {:error, message} ->
          cond do
            message =~ @temporary ->
              update!(video, %{status: waiting, error: message})
              :paused

            video.redo ->
              update!(video, %{redo: false, error: message})

            true ->
              update!(video, %{status: :failed, error: message})
          end
      end
    end
  rescue
    # Deleted while it was being processed.
    Ecto.StaleEntryError -> nil
  end

  def fail(id, message) do
    if video = Repo.get(Video, id),
      do: update!(video, %{status: :failed, redo: false, error: message})
  end

  defp run(video) do
    with :ok <- ClaudeUsage.check_room(video.redo),
         {:ok, info} <- fetch(video),
         video = update!(video, info),
         {:ok, result} <- summarizer().summarize(info, topics()) do
      {:ok, update!(video, Map.merge(result, %{status: :done, redo: false}))}
    end
  end

  # A saved transcript is reused, so summarizing again does not depend on YouTube.
  defp fetch(video) do
    saved =
      Repo.one(
        from v in Video,
          where: v.id == ^video.id and not is_nil(v.transcript),
          select: map(v, [:title, :channel, :description, :duration, :published_on, :transcript])
      )

    if saved, do: {:ok, saved}, else: youtube().fetch(video.youtube_id)
  end

  defp update!(video, attrs) do
    video = video |> Video.changeset(attrs) |> Repo.update!()
    broadcast(video)
    video
  end

  defp enqueue(video) do
    broadcast(video)
    Worker.enqueue()
  end

  defp broadcast(video) do
    Phoenix.PubSub.broadcast(@pubsub, "videos", {:video_changed, video.id})
  end

  defp youtube, do: Application.get_env(:finanfluencer, :youtube, YouTube)
  defp summarizer, do: Application.get_env(:finanfluencer, :summarizer, Finanfluencer.Summarizer)
end
