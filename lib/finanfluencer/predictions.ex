defmodule Finanfluencer.Predictions do
  @moduledoc """
  What each influencer said would happen, checked against the price.

  A prediction is an opinion that the price will rise or fall. Saying the same again is part of
  the same prediction until it is checked. Neutral opinions and those of guests do not count.

  Exact prices are predictions of their own, of the kind `:target`. They are right as soon as a
  close reaches the price, and wrong if none does by the deadline.
  """
  alias Finanfluencer.{Prices, Videos}
  alias Finanfluencer.Videos.Video

  @periods [short_term: [month: 3], long_term: [year: 1]]
  @min_calls 10

  # Further away than this, the price is surely in another unit.
  @max_times 5

  @doc "How many checked predictions it takes to get a position."
  def min_calls, do: @min_calls

  @doc """
  Every prediction, newest first, with the `due` date on which it is checked. Its `status` is
  `:open`, `:right` or `:wrong`. In those of the kind `:direction`, `change` is how much the price
  moved, in percent, `from` the day of the video `to` that date or now. In a `:target`, `reached` is when it got to
  the `price`, and `last` is the latest close.
  """
  def list do
    prices = Prices.all()

    Videos.list_videos()
    |> Enum.filter(&(&1.status == :done and &1.published_on != nil))
    |> Enum.group_by(& &1.channel)
    |> Enum.flat_map(fn {_channel, videos} ->
      calls(videos, prices) ++ targets(videos, prices)
    end)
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
    {targets, calls} = Enum.split_with(calls, &(&1.kind == :target))
    {open, checked} = Enum.split_with(calls, &(&1.status == :open))
    total = length(checked)

    %{
      channel: channel,
      open: length(open),
      total: total,
      hits: Enum.count(checked, &(&1.status == :right)),
      always_up: Enum.count(checked, &(&1.change > 0)),
      ranked?: total >= @min_calls,
      targets: Enum.count(targets, &(&1.status != :open)),
      targets_hit: Enum.count(targets, &(&1.status == :right))
    }
  end

  defp rate(%{total: 0}), do: 0
  defp rate(%{hits: hits, total: total}), do: hits / total

  defp calls(videos, prices) do
    opinions =
      for video <- by_date(videos),
          topic <- own_views(video),
          is_map_key(prices, topic.name),
          {period, _} <- @periods,
          stance = Map.fetch!(topic, period),
          stance not in [nil, :not_stated],
          do: %{kind: :direction, video: video, topic: topic, period: period, stance: stance}

    opinions
    |> Enum.group_by(&{&1.topic.name, &1.period})
    |> Enum.flat_map(fn {{name, period}, opinions} ->
      opinions
      |> without_repeats(@periods[period])
      |> Enum.reject(&(&1.stance == :neutral))
      |> Enum.map(&check(&1, prices[name]))
    end)
  end

  # Claude could return the same topic twice.
  defp own_views(video) do
    video.topics
    |> Enum.filter(&(&1.guest in [nil, ""] and Video.opinion?(&1)))
    |> Enum.uniq_by(& &1.name)
  end

  defp by_date(videos),
    do: Enum.sort_by(videos, &{Date.to_gregorian_days(&1.published_on), &1.id})

  defp targets(videos, prices) do
    targets =
      for video <- by_date(videos),
          target <- video.targets,
          target.guest in [nil, ""],
          closes = prices[target.topic],
          from = Prices.on(closes, video.published_on),
          target.price != from and target.price / from < @max_times and
            from / target.price < @max_times,
          do: check_target(video, target, from, closes)

    targets |> Enum.reduce([], &if(repeated?(&1, &2), do: &2, else: [&1 | &2]))
  end

  # The same price, give or take, while the previous one was still to be seen.
  defp repeated?(target, earlier) do
    Enum.any?(earlier, fn previous ->
      previous.topic.name == target.topic.name and previous.stance == target.stance and
        abs(previous.price / target.price - 1) < 0.02 and
        Date.before?(target.video.published_on, previous.reached || previous.due)
    end)
  end

  defp check_target(video, target, from, closes) do
    date = video.published_on
    last = closes |> Map.keys() |> Enum.max(Date)
    stance = if target.price > from, do: :bullish, else: :bearish

    due =
      if target.deadline && Date.after?(target.deadline, date),
        do: target.deadline,
        else: Date.shift(date, @periods[:long_term])

    # The close of the last day may not be final.
    reached =
      closes
      |> Enum.filter(fn {day, close} ->
        Date.after?(day, date) and not Date.after?(day, due) and Date.before?(day, last) and
          if(stance == :bullish, do: close >= target.price, else: close <= target.price)
      end)
      |> Enum.map(&elem(&1, 0))
      |> Enum.min(Date, fn -> nil end)

    status =
      cond do
        reached -> :right
        Date.after?(last, due) -> :wrong
        true -> :open
      end

    %{
      kind: :target,
      video: video,
      topic: %{
        name: target.topic,
        headline: target.statement,
        headline_en: target.statement_en,
        view: target.statement
      },
      stance: stance,
      price: target.price,
      from: from,
      due: due,
      reached: reached,
      last: closes[last],
      status: status
    }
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

    Map.merge(call, %{from: from, to: to, change: change, status: status})
  end

  defp right?(:bullish, change), do: change > 0
  defp right?(:bearish, change), do: change < 0
end
