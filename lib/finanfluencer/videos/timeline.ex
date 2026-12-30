defmodule Finanfluencer.Videos.Timeline do
  @moduledoc "How the views of a channel's host change over time. Guest views are left out."
  import Ecto.Query

  alias Finanfluencer.Repo
  alias Finanfluencer.Videos.Video

  @doc """
  Returns `%{topic_name => entries}`, oldest first. Each entry has the `video`, the `topic`
  view and the `changes` since the last stated stance, as `{horizon, from, to}`.
  """
  def for_channel(channel) do
    videos =
      Repo.all(
        from v in Video,
          where: v.channel == ^channel and v.status == :done and not is_nil(v.published_on),
          order_by: [v.published_on, v.id]
      )

    for(
      video <- videos,
      topic <- video.topics,
      topic.guest == nil and Video.opinion?(topic),
      do: {video, topic}
    )
    |> Enum.group_by(fn {_, topic} -> topic.name end)
    |> Map.new(fn {name, views} -> {name, with_changes(views)} end)
  end

  @doc "The dates with at least one view, oldest first."
  def dates(timeline) do
    for({_, entries} <- timeline, entry <- entries, do: entry.video.published_on)
    |> Enum.uniq()
    |> Enum.sort(Date)
  end

  @doc "The latest entry of each topic on the given date."
  def as_of(timeline, date) do
    for {topic, entries} <- timeline,
        entry =
          entries
          |> Enum.reverse()
          |> Enum.find(&(Date.compare(&1.video.published_on, date) != :gt)),
        into: %{},
        do: {topic, entry}
  end

  defp with_changes(views) do
    {entries, _} =
      Enum.map_reduce(views, %{}, fn {video, topic}, last ->
        stated =
          for horizon <- [:short_term, :long_term],
              stance = Map.fetch!(topic, horizon),
              stance != :not_stated,
              do: {horizon, stance}

        changes =
          for {horizon, stance} <- stated,
              from = last[horizon],
              from != stance,
              do: {horizon, from, stance}

        {%{video: video, topic: topic, changes: changes}, Map.merge(last, Map.new(stated))}
      end)

    entries
  end
end
