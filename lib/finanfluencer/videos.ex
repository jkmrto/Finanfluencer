defmodule Finanfluencer.Videos do
  import Ecto.Query

  alias Finanfluencer.Repo
  alias Finanfluencer.Videos.{Video, Worker}
  alias Finanfluencer.YouTube

  @pubsub Finanfluencer.PubSub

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
    |> Enum.filter(&(&1.channel && &1.topics != []))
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

  def list_unfinished_ids do
    Repo.all(
      from v in Video, where: v.status in [:queued, :processing], order_by: v.id, select: v.id
    )
  end

  def get_video(id), do: Repo.get(Video, id)
  def get_video!(id), do: Repo.get!(Video, id)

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

  def delete_video(%Video{} = video) do
    Repo.delete!(video, allow_stale: true)
    broadcast(video)
  end

  def process(id) do
    if video = Repo.get(Video, id) do
      video = update!(video, %{status: :processing})

      case run(video) do
        {:ok, video} -> video
        {:error, message} -> update!(video, %{status: :failed, error: message})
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
    with {:ok, info} <- fetch(video),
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
    Worker.enqueue(video.id)
  end

  defp broadcast(video) do
    Phoenix.PubSub.broadcast(@pubsub, "videos", {:video_changed, video.id})
  end

  defp youtube, do: Application.get_env(:finanfluencer, :youtube, YouTube)
  defp summarizer, do: Application.get_env(:finanfluencer, :summarizer, Finanfluencer.Summarizer)
end
