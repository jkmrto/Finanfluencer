defmodule FinanfluencerWeb.InfluencerLive do
  use FinanfluencerWeb, :live_view

  import FinanfluencerWeb.VideoComponents
  alias Finanfluencer.Videos
  alias Finanfluencer.Videos.Timeline

  @lane_height 104
  @level_top %{bullish: 14, neutral: 40, bearish: 66}

  @impl true
  def mount(%{"channel" => channel}, _session, socket) do
    if connected?(socket), do: Videos.subscribe()
    {:ok, assign(socket, channel: channel, page_title: channel, requested: nil, picked: nil)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, socket |> assign(requested: params["topic"]) |> load()}
  end

  @impl true
  def handle_info({:video_changed, _id}, socket), do: {:noreply, load(socket)}

  @impl true
  def handle_event("travel", %{"day" => day}, socket) do
    {:noreply, travel(socket, Date.add(socket.assigns.first, String.to_integer(day)))}
  end

  def handle_event("previous", _params, %{assigns: %{dates: dates, date: date}} = socket) do
    {:noreply, travel(socket, dates |> Enum.filter(&Date.before?(&1, date)) |> List.last(date))}
  end

  def handle_event("next", _params, %{assigns: %{dates: dates, date: date}} = socket) do
    {:noreply, travel(socket, Enum.find(dates, date, &Date.after?(&1, date)))}
  end

  # On the last day it keeps following new videos.
  defp travel(%{assigns: %{last: last}} = socket, date) do
    socket |> assign(picked: if(Date.before?(date, last), do: date)) |> load()
  end

  defp load(%{assigns: %{channel: channel, requested: requested, picked: picked}} = socket) do
    timeline = Timeline.for_channel(channel)
    topics = Enum.filter(Videos.topics(), &is_map_key(timeline, &1))
    topic = if requested in topics, do: requested, else: List.first(topics)
    entries = Map.get(timeline, topic, [])
    dates = Timeline.dates(timeline)
    {first, last} = {List.first(dates), List.last(dates)}
    date = picked || last

    assign(socket,
      topics: topics,
      topic: topic,
      entries: entries,
      positions: positions(entries, first, last),
      dates: dates,
      first: first,
      last: last,
      date: date,
      views: if(date, do: Timeline.as_of(timeline, date), else: %{})
    )
  end

  # Horizontal position by date, spreading videos published on the same day.
  defp positions(entries, first, last) do
    entries
    |> Enum.chunk_by(& &1.video.published_on)
    |> Enum.flat_map(fn same_day ->
      for {entry, n} <- Enum.with_index(same_day) do
        offset = (n + 0.5) / length(same_day)
        {entry, position(entry.video.published_on, offset, first, last)}
      end
    end)
  end

  defp position(date, offset, first, last) do
    Float.round((Date.diff(date, first) + offset) / (Date.diff(last, first) + 1) * 100, 2)
  end

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns,
        lanes:
          Enum.with_index(for period <- [:short_term, :long_term], do: {period, term(period)}),
        chart_height: 2 * @lane_height
      )

    ~H"""
    <Layouts.app flash={@flash}>
      <div>
        <.link navigate={~p"/"} class="link text-sm">{gettext("Todos los influencers")}</.link>
        <h1 class="mt-4 text-2xl font-bold leading-tight text-balance">{@channel}</h1>

        <.link
          id="predictions-link"
          navigate={~p"/predictions?#{[channel: @channel]}"}
          class="link text-sm"
        >
          {gettext("Sus predicciones y si acertó")}
        </.link>

        <p :if={@topics == []} class="mt-6 text-base-content/70">
          {gettext(
            "Todavía no hay opiniones propias de este influencer. Las de sus invitados no se incluyen aquí."
          )}
        </p>

        <div :if={@topic}>
          <p class="mt-1 text-sm text-base-content/70">
            {gettext("Cómo cambia su opinión sobre cada activo. No incluye las de sus invitados.")}
          </p>

          <section class="contents" aria-labelledby="travel-date">
            <div
              id="travel-bar"
              class="sticky top-0 z-30 -mx-4 mt-3 border-b border-base-300 bg-base-100 px-4 pt-3 pb-2 sm:-mx-6 sm:px-6"
            >
              <div class="flex items-center justify-between gap-2">
                <h2 class="font-bold sm:text-lg">
                  {gettext("Qué pensaba el")} <span id="travel-date">{date_text(@date)}</span>
                </h2>
                <div class="flex gap-2">
                  <button phx-click="previous" disabled={@date == @first} class="btn btn-sm">
                    {gettext("Anterior")}
                  </button>
                  <button phx-click="next" disabled={@date == @last} class="btn btn-sm">
                    {gettext("Siguiente")}
                  </button>
                </div>
              </div>
              <form id="travel" phx-change="travel" phx-submit="travel" class="mt-2">
                <input
                  type="range"
                  name="day"
                  min="0"
                  max={Date.diff(@last, @first)}
                  value={Date.diff(@date, @first)}
                  aria-label={gettext("Fecha")}
                  aria-valuetext={date_text(@date)}
                  class="range range-primary range-sm w-full"
                />
                <div class="flex justify-between text-xs text-base-content/70">
                  <span>{date_text(@first)}</span>
                  <span>{date_text(@last)}</span>
                </div>
              </form>
            </div>
            <div id="views" class="mt-5 grid gap-x-6 gap-y-5 sm:grid-cols-2">
              <div
                :for={topic <- @topics}
                class={[
                  "space-y-1.5",
                  @views[topic] && old?(@views[topic].video, @date) && "opacity-60 hover:opacity-100"
                ]}
              >
                <h3 class="font-semibold">{topic_name(topic)}</h3>
                <%= if entry = @views[topic] do %>
                  <.stances topic={entry.topic} />
                  <.link navigate={~p"/videos/#{entry.video}"} class="block text-sm hover:underline">
                    {headline(entry.topic) || entry.topic.view}
                  </.link>
                  <p class="text-xs text-base-content/70">
                    {age(Date.diff(@date, entry.video.published_on))}
                  </p>
                <% else %>
                  <p class="text-sm text-base-content/70">{gettext("Todavía no había opinado")}</p>
                <% end %>
              </div>
            </div>
          </section>

          <nav class="mt-10 flex flex-wrap gap-2" aria-label={gettext("Activo")}>
            <.link
              :for={topic <- @topics}
              patch={~p"/influencers/#{@channel}?#{[topic: topic]}"}
              aria-current={topic == @topic && "page"}
              class={["btn btn-sm", if(topic == @topic, do: "btn-neutral", else: "btn-ghost")]}
            >
              {topic_name(topic)}
            </.link>
          </nav>

          <div class="mt-6 overflow-x-auto rounded-lg border border-base-300 p-4">
            <div class="flex min-w-[40rem] gap-3">
              <div class="relative w-20 shrink-0 text-xs" style={"height: #{@chart_height}px"}>
                <div :for={{{_, label}, lane} <- @lanes}>
                  <span class="absolute font-semibold" style={"top: #{lane * lane_height() - 6}px"}>
                    {label}
                  </span>
                  <span
                    :for={stance <- [:bullish, :neutral, :bearish]}
                    class="absolute text-base-content/70"
                    style={"top: #{top(lane, stance) - 8}px"}
                  >
                    {stance_text(stance, @topic)}
                  </span>
                </div>
              </div>
              <div id="timeline-chart" class="relative flex-1 pb-5">
                <div class="relative" style={"height: #{@chart_height}px"}>
                  <div
                    id="travel-marker"
                    class="absolute inset-y-0 border-l-2 border-primary"
                    style={"left: #{position(@date, 0.5, @first, @last)}%"}
                  >
                  </div>
                  <%= for {{horizon, label}, lane} <- @lanes do %>
                    <div
                      :for={stance <- [:bullish, :neutral, :bearish]}
                      class="absolute inset-x-0 border-t border-base-300"
                      style={"top: #{top(lane, stance)}px"}
                    >
                    </div>
                    <%= for {entry, x} <- @positions, stance = Map.fetch!(entry.topic, horizon), stance != :not_stated do %>
                      <.link
                        navigate={~p"/videos/#{entry.video}"}
                        aria-label={"#{label}, #{date_text(entry.video.published_on)}: #{stance_text(stance, @topic)}. #{headline(entry.topic)}"}
                        class="peer absolute z-10 flex size-6 -translate-x-1/2 -translate-y-1/2 items-center justify-center rounded-full hover:bg-base-content/10"
                        style={"left: #{x}%; top: #{top(lane, stance)}px"}
                        data-stance={stance}
                      >
                        <span class={["size-3 rounded-full ring-2 ring-base-100", dot(stance)]}></span>
                      </.link>
                      <div class="pointer-events-none absolute inset-x-0 top-full z-20 mt-7 hidden bg-base-100 text-sm [.peer:hover+&]:block [.peer:focus-visible+&]:block">
                        <span class="font-semibold">
                          {date_text(entry.video.published_on)} · {label}: {stance_text(
                            stance,
                            @topic
                          )}
                        </span>
                        <span class="block">{headline(entry.topic)}</span>
                      </div>
                    <% end %>
                  <% end %>
                </div>
                <div class="flex justify-between text-xs text-base-content/70">
                  <span>{date_text(@first)}</span>
                  <span>{date_text(@last)}</span>
                </div>
                <p class="mt-3 text-sm text-base-content/70">
                  {gettext(
                    "Pasa el cursor por un punto para ver la opinión, o púlsalo para abrir el vídeo."
                  )}
                </p>
              </div>
            </div>
          </div>

          <h2 class="mt-10 text-xl font-bold">
            {gettext("Opiniones, de la más reciente a la más antigua")}
          </h2>
          <ol id="timeline" class="mt-2 divide-y divide-base-300">
            <li :for={entry <- Enum.reverse(@entries)}>
              <.link
                navigate={~p"/videos/#{entry.video}"}
                class="group grid gap-x-4 gap-y-1.5 py-4 sm:grid-cols-[6rem_1fr]"
              >
                <span class="text-sm text-base-content/70 tabular-nums">
                  {date_text(entry.video.published_on)}
                </span>
                <span class="space-y-1.5">
                  <span class="block group-hover:underline">{headline(entry.topic) || entry.topic.view}</span>
                  <.stances topic={entry.topic} />
                  <span
                    :for={{horizon, from, to} <- entry.changes}
                    class="block text-sm font-semibold"
                  >
                    {change_text(horizon, stance_text(from, @topic), stance_text(to, @topic))}
                  </span>
                </span>
              </.link>
            </li>
          </ol>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp change_text(:short_term, from, to),
    do: gettext("Cambio a corto plazo: de %{from} a %{to}", from: from, to: to)

  defp change_text(:long_term, from, to),
    do: gettext("Cambio a largo plazo: de %{from} a %{to}", from: from, to: to)

  defp age(0), do: gettext("Dicho ese mismo día")
  defp age(1), do: gettext("Dicho el día anterior")
  defp age(days), do: gettext("Dicho %{days} días antes", days: days)

  defp lane_height, do: @lane_height
  defp top(lane, stance), do: lane * @lane_height + @level_top[stance] + 12

  defp dot(:bullish), do: "bg-emerald-600 dark:bg-emerald-400"
  defp dot(:bearish), do: "bg-red-600 dark:bg-red-400"
  defp dot(:neutral), do: "bg-gray-500 dark:bg-gray-400"
end
