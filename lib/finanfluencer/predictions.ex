defmodule Finanfluencer.Predictions do
  @moduledoc """
  What each influencer said would happen, checked against the price.

  A prediction is an opinion that the price will rise or fall. Saying the same again is part of
  the same prediction until it is checked. Neutral opinions and those of guests do not count.
  """
  alias Finanfluencer.{Prices, Videos}
  alias Finanfluencer.Videos.Video

  @periods [short_term: [month: 3], long_term: [year: 1]]
  @min_calls 10

  @doc "How many checked predictions it takes to get a position."
  def min_calls, do: @min_calls

  @doc """
  Every prediction, newest first, with the `due` date on which it is checked. Its `status` is
  `:open`, `:right` or `:wrong`, and `change` is how much the price moved, in percent, until
  that date or until now.
  """
  def list do
    prices = Prices.all()

    Videos.list_videos()
    |> Enum.filter(&(&1.status == :done and &1.published_on != nil))
    |> Enum.group_by(& &1.channel)
    |> Enum.flat_map(fn {_channel, videos} -> calls(videos, prices) end)
    |> Enum.sort_by(&{Date.to_gregorian_days(&1.video.published_on), &1.video.id}, :desc)
  end

  @doc """
  The influencers with predictions, best first, and those with too few checked ones last.
  `always_up` is how many they would have got right by always saying that the price will rise.
  """
  def ranking(predictions) do
    predictions
    |> Enum.group_by(& &1.video.channel)
    |> Enum.map(fn {channel, calls} -> score(channel, calls) end)
    |> Enum.sort_by(&{not &1.ranked?, -rate(&1), -&1.total, &1.channel})
  end

  defp score(channel, calls) do
    {open, checked} = Enum.split_with(calls, &(&1.status == :open))
    total = length(checked)

    %{
      channel: channel,
      open: length(open),
      total: total,
      hits: Enum.count(checked, &(&1.status == :right)),
      always_up: Enum.count(checked, &(&1.change > 0)),
      ranked?: total >= @min_calls
    }
  end

  defp rate(%{total: 0}), do: 0
  defp rate(%{hits: hits, total: total}), do: hits / total

  defp calls(videos, prices) do
    opinions =
      for video <- Enum.sort_by(videos, &{Date.to_gregorian_days(&1.published_on), &1.id}),
          topic <- video.topics,
          topic.guest in [nil, ""] and Video.opinion?(topic) and is_map_key(prices, topic.name),
          {period, _} <- @periods,
          stance = Map.fetch!(topic, period),
          stance not in [nil, :not_stated],
          do: %{video: video, topic: topic, period: period, stance: stance}

    opinions
    |> Enum.group_by(&{&1.topic.name, &1.period})
    |> Enum.flat_map(fn {{name, period}, opinions} ->
      opinions
      |> without_repeats(@periods[period])
      |> Enum.reject(&(&1.stance == :neutral))
      |> Enum.map(&check(&1, prices[name]))
    end)
  end

  defp without_repeats(opinions, length) do
    {calls, _} =
      Enum.flat_map_reduce(opinions, nil, fn opinion, last ->
        date = opinion.video.published_on

        if last && last.stance == opinion.stance && Date.before?(date, last.due) do
          {[], last}
        else
          call = Map.put(opinion, :due, Date.shift(date, length))
          {[call], call}
        end
      end)

    calls
  end

  # A later price means that the close of the last day is final.
  defp check(call, prices) do
    last = prices |> Map.keys() |> Enum.max(Date)
    final? = Date.after?(last, call.due)
    from = Prices.on(prices, call.video.published_on)
    to = Prices.on(prices, if(final?, do: call.due, else: last))
    change = if from && to, do: (to - from) / from * 100

    status =
      cond do
        not final? or change == nil -> :open
        right?(call.stance, change) -> :right
        true -> :wrong
      end

    Map.merge(call, %{change: change, status: status})
  end

  defp right?(:bullish, change), do: change > 0
  defp right?(:bearish, change), do: change < 0
end
