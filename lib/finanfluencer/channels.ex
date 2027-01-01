defmodule Finanfluencer.Channels do
  @moduledoc "Finds new videos on the followed channels, leaving out tutorials."
  import Ecto.Query

  alias Finanfluencer.Channels.{Channel, Importer}
  alias Finanfluencer.{Repo, Videos}

  @pubsub Finanfluencer.PubSub
  @periods [1, 3, 12]

  @url ~r"^(?:(?:https?://)?(?:(?:www|m)\.)?youtube\.com/)?(@[\w.·-]+|channel/UC[\w-]{22}|(?:c|user)/[\w.-]+)(?:[/?#]\S*)?$"u

  @asset ~r"\boro\b|\bgold\b|bitcoin|\bbtc\b|s&p|\bsp ?500|emergentes|emerging markets|\bchina\b|\bd[oó]lar\b|\bdollar\b"iu
  @market ~r"\bbolsas?\b|wall street|mercados?\b|stock market|\bmarkets?\b|\brally|correcci[oó]n|nasdaq|crash|desplome|ca[ií]das?\b|m[aá]ximos|bajista|alcista|volatilidad|recesi[oó]n|recession|rebote"iu
  # Starting with "how to", or anything sold as a course or a guide. "How I will invest in
  # 2027" is an opinion, and so is a yearly "investment guide".
  @tutorial ~r"^\W*c[oó]mo (invertir|ahorrar|crear|empezar|analizar|valorar|elegir|calcular|funcionan?|gestionar|construir|saber|repartir)\b|^\W*how to (invest|save|start|build|analy[sz]e|value|choose)\b|^\W*(qu[eé] (es|son)|what (is|are))\b|desde (cero|0)\b|\bde (cero|0) a\b|from (zero|scratch)|paso a paso|step by step|\b(curso|course|tutorial|principiantes|beginners?)\b|gu[ií]a\b(?! de inversi[oó]n \d)|explicado f[aá]cil|tard[eé] años en"iu

  def periods, do: @periods

  def subscribe, do: Phoenix.PubSub.subscribe(@pubsub, "channels")

  def list_channels,
    do: Repo.all(from c in Channel, order_by: [desc: c.inserted_at, asc: c.name])

  def channel_path(url) do
    case Regex.run(@url, String.trim(url)) do
      [_, path] -> {:ok, path}
      nil -> {:error, "Eso no es un enlace a un canal de YouTube."}
    end
  end

  @doc """
  Follows the channel and searches its videos of the last `months`. For a channel that is
  already followed, it searches again.
  """
  def add_channel(url, months) when months in @periods do
    with {:ok, path} <- channel_path(url) do
      channel =
        Repo.one(from c in Channel, where: fragment("lower(?)", c.path) == ^String.downcase(path)) ||
          %Channel{path: path}

      channel =
        channel
        |> Ecto.Changeset.change(months: months, status: :searching, error: nil)
        |> Repo.insert_or_update!()

      broadcast()
      Importer.enqueue(channel.id)
      {:ok, channel}
    end
  end

  @doc "Stops following the channel. Its videos are kept."
  def delete_channel(id) do
    Repo.delete_all(from c in Channel, where: c.id == ^id)
    broadcast()
  end

  @doc """
  Queues one video per week, newest first, skipping tutorials and weeks that already have
  one. Titles about a tracked asset go first, then those about the market.
  """
  def import_videos(id) do
    if channel = Repo.get(Channel, id) do
      case youtube().history(channel.path, channel.months) do
        {:ok, %{name: name, videos: videos}} ->
          picked = pick_weekly(videos, Date.shift(Date.utc_today(), month: -channel.months))
          Enum.each(picked, &add_video(&1, name))
          save(id, name: name, status: :ready, added: length(picked))

        {:error, message} ->
          fail(id, message)
      end
    end
  end

  def fail(id, message), do: save(id, status: :failed, error: message)

  defp pick_weekly(videos, since) do
    known = videos |> Enum.map(& &1.id) |> Videos.known_youtube_ids()

    videos
    |> Enum.reject(&Date.before?(&1.published_on, since))
    |> Enum.group_by(&Date.beginning_of_week(&1.published_on))
    |> Enum.sort_by(&elem(&1, 0), {:desc, Date})
    |> Enum.reject(fn {_week, videos} -> Enum.any?(videos, &(&1.id in known)) end)
    |> Enum.flat_map(fn {_week, videos} ->
      videos
      |> Enum.reject(&tutorial?(&1.title))
      |> Enum.sort_by(&priority(&1.title))
      |> Enum.take(1)
    end)
  end

  defp priority(title) do
    cond do
      title =~ @asset -> 0
      title =~ @market -> 1
      true -> 2
    end
  end

  @doc "Queues the new videos of every followed channel."
  def check do
    Videos.retry_missing_captions()

    for %{status: :ready, path: path, name: name} <- list_channels(),
        {:ok, latest} <- [youtube().latest(path)],
        video <- latest |> newer_than_known() |> Enum.reverse(),
        not tutorial?(video.title),
        do: add_video(video, name)
  end

  def tutorial?(title), do: title =~ @tutorial

  # The list is newest first. Older videos were already considered, even if left out.
  defp newer_than_known(latest) do
    known = latest |> Enum.map(& &1.id) |> Videos.known_youtube_ids()
    Enum.take_while(latest, &(&1.id not in known))
  end

  defp add_video(video, channel) do
    url = "https://youtu.be/#{video.id}"
    {:ok, video} = Videos.add_video(url, %{title: video.title, channel: channel})
    video
  end

  # The channel may have been removed during the search.
  defp save(id, changes) do
    Repo.update_all(from(c in Channel, where: c.id == ^id), set: changes)
    broadcast()
  end

  defp broadcast, do: Phoenix.PubSub.broadcast(@pubsub, "channels", :channels_changed)

  defp youtube, do: Application.get_env(:finanfluencer, :youtube, Finanfluencer.YouTube)
end
