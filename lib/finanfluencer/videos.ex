defmodule Finanfluencer.Videos do
  import Ecto.Query

  alias Finanfluencer.{ClaudeUsage, Repo, Settings}
  alias Finanfluencer.Videos.{Video, Worker}
  alias Finanfluencer.YouTube

  @pubsub Finanfluencer.PubSub

  # Usage limits, a missing Claude login and YouTube blocks affect every video, not just one.
  @temporary ~r"hit your .*limit|usage limit|overloaded|/login|authenticat|Error 429|Too Many Req|rate limiting|not a bot"i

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

  @doc "The last added go first, so new uploads do not wait behind a channel's old videos."
  def list_unfinished_ids do
    Repo.all(
      from v in Video,
        where: v.status in [:queued, :processing],
        order_by: [desc: v.inserted_at, asc: v.id],
        select: v.id
    )
  end

  @doc "Whether the queue is waiting for a Claude or YouTube limit to pass."
  def paused?,
    do: Repo.exists?(from v in Video, where: v.status == :queued and not is_nil(v.error))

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
      where: v.status == :failed and v.inserted_at > ^since and like(v.error, "%captions%")
    )
    |> Repo.all()
    |> Enum.each(&retry_video/1)
  end

  def get_video(id), do: Repo.get(Video, id)
  def get_video!(id), do: Repo.get!(Video, id)
  def get_done_video!(id), do: Repo.get_by!(Video, id: id, status: :done)

  @doc "Queues the video, or returns the existing one if it was already added."
  def add_video(url) do
    with {:ok, youtube_id} <- YouTube.video_id(url) do
      case Repo.get_by(Video, youtube_id: youtube_id) do
        nil ->
          video = Repo.insert!(%Video{youtube_id: youtube_id})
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

    if video && video.status in [:queued, :processing] do
      video = update!(video, %{status: :processing, error: nil})

      case run(video) do
        {:ok, video} ->
          video

        {:error, message} ->
          if message =~ @temporary do
            update!(video, %{status: :queued, error: message})
            :paused
          else
            update!(video, %{status: :failed, error: message})
          end
      end
    end
  rescue
    # Deleted while it was being processed.
    Ecto.StaleEntryError -> nil
  end

  def fail(id, message) do
    if video = Repo.get(Video, id), do: update!(video, %{status: :failed, error: message})
  end

  defp run(video) do
    with :ok <- ClaudeUsage.check_room(),
         {:ok, info} <- fetch(video),
         video = update!(video, info),
         {:ok, result} <- summarizer().summarize(info, topics()) do
      {:ok, update!(video, Map.put(result, :status, :done))}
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
