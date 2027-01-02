defmodule FinanfluencerWeb.VideoComponents do
  use FinanfluencerWeb, :html

  alias Finanfluencer.YouTube

  attr :video, :map, required: true

  def meta(assigns) do
    ~H"""
    <p class="text-sm text-base-content/70">
      {[@video.channel, date_text(@video.published_on), @video.duration && clock(@video.duration)]
      |> Enum.reject(&is_nil/1)
      |> Enum.join(" · ")}
    </p>
    """
  end

  attr :video, :map, required: true

  def status(assigns) do
    ~H"""
    <p :if={@video.status == :queued} class="text-sm text-base-content/70">{gettext("En la cola")}</p>
    <p :if={@video.status == :processing} class="flex items-center gap-2 text-sm">
      <span class="loading loading-spinner loading-xs"></span>
      {if @video.duration,
        do: gettext("Escribiendo el resumen"),
        else: gettext("Obteniendo los subtítulos")}
    </p>
    <p :if={@video.status == :failed} class="text-sm break-words text-error">
      {translate_error({@video.error, []})}
    </p>
    """
  end

  attr :topic, :map, required: true

  @doc "The periods for which the speaker gives an opinion."
  def stances(assigns) do
    ~H"""
    <span class="flex flex-wrap gap-1.5">
      <.stance
        :for={{label, period} <- periods()}
        :if={Map.fetch!(@topic, period) not in [nil, :not_stated]}
        label={label}
        value={Map.fetch!(@topic, period)}
        topic={@topic.name}
      />
    </span>
    """
  end

  defp periods, do: [{gettext("Corto"), :short_term}, {gettext("Largo"), :long_term}]

  def term(:short_term), do: gettext("Corto plazo")
  def term(:long_term), do: gettext("Largo plazo")

  def stance(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-1 rounded-md px-2 py-0.5 text-xs font-semibold whitespace-nowrap",
      @value == :bullish && "bg-success/15 text-emerald-800 dark:text-emerald-300",
      @value == :bearish && "bg-error/15 text-red-800 dark:text-red-300",
      @value == :neutral && "bg-base-200 text-base-content/80"
    ]}>
      {@label}: <.icon name={stance_icon(@value)} class="size-3" />
      {stance_text(@value, @topic)}
    </span>
    """
  end

  @doc "The dollar is strong or weak and liquidity rises or falls. The rest is bullish or bearish."
  def stance_text(value, topic)
  def stance_text(:bullish, "Dollar"), do: gettext("fuerte")
  def stance_text(:bearish, "Dollar"), do: gettext("débil")
  def stance_text(:bullish, "Liquidity"), do: gettext("sube")
  def stance_text(:bearish, "Liquidity"), do: gettext("baja")
  def stance_text(:bullish, _), do: gettext("alcista")
  def stance_text(:bearish, _), do: gettext("bajista")
  def stance_text(:neutral, _), do: gettext("neutral")

  attr :outlook, :list, required: true
  attr :topics, :list, required: true
  attr :date, Date, required: true

  @doc "How many influencers expect each thing from each asset, leaving out old opinions."
  def consensus(assigns) do
    ~H"""
    <dl
      id="consensus"
      class="mt-4 grid grid-cols-2 gap-2 sm:grid-cols-3 lg:grid-cols-6"
    >
      <div
        :for={{topic, index} <- Enum.with_index(@topics)}
        id={"consensus-#{slug(topic)}"}
        class="rounded-lg border border-base-300 p-3"
      >
        <dt class="font-semibold">{topic_name(topic)}</dt>
        <dd
          :for={{label, period} <- periods()}
          :if={stances = recent_stances(@outlook, topic, period, @date)}
          class="group/line relative mt-1 text-xs"
        >
          <button
            type="button"
            aria-describedby={"consensus-#{slug(topic)}-#{period}"}
            class="-mx-1.5 block w-[calc(100%+0.75rem)] cursor-help rounded-md px-1.5 py-1 text-left transition-colors hover:bg-base-200"
          >
            <span class="flex flex-wrap items-center justify-between gap-x-2">
              <span class="text-base-content/70">{label}</span>
              <span class="flex gap-2 font-semibold tabular-nums">
                <span :for={{stance, views} <- stances} class="inline-flex items-center gap-0.5">
                  <.icon name={stance_icon(stance)} class="size-3.5" />{length(views)}
                  <span class="sr-only">{stance_text(stance, topic)}</span>
                </span>
              </span>
            </span>
            <span class="mt-1 flex h-2 gap-0.5" aria-hidden="true">
              <span
                :for={{stance, views} <- stances}
                class={["rounded-xs", stance_fill(stance)]}
                style={"flex-grow: #{length(views)}"}
              ></span>
            </span>
          </button>
          <div
            id={"consensus-#{slug(topic)}-#{period}"}
            role="tooltip"
            class={
              [
                "pointer-events-none invisible absolute top-full z-40 w-72 space-y-3 rounded-lg border border-base-300 bg-base-100 p-3 text-sm opacity-0 shadow-lg transition-opacity group-focus-within/line:visible group-focus-within/line:opacity-100 group-hover/line:visible group-hover/line:opacity-100",
                # Opens towards the inside, whatever the number of columns.
                if(rem(index, 2) == 1, do: "max-sm:right-0", else: "max-sm:left-0"),
                if(rem(index, 3) == 2, do: "sm:max-lg:right-0", else: "sm:max-lg:left-0"),
                if(index > 2, do: "lg:right-0", else: "lg:left-0")
              ]
            }
          >
            <div :for={{stance, views} <- stances}>
              <p class="flex items-center gap-1.5 font-semibold">
                <span class={["size-2.5 rounded-xs", stance_fill(stance)]}></span>
                {term(period)}: {stance_text(stance, topic)}
              </p>
              <p :for={{channel, view} <- views} class="mt-1.5 leading-snug">
                <span class="font-semibold">{speaker(channel, view)}:</span>
                {headline(view) || view.view}
              </p>
            </div>
          </div>
        </dd>
        <dd
          :if={Enum.all?(periods(), fn {_, p} -> !recent_stances(@outlook, topic, p, @date) end)}
          class="mt-2 text-xs text-base-content/70"
        >
          {gettext("Sin opiniones recientes")}
        </dd>
      </div>
    </dl>
    """
  end

  # The recent opinions as `{stance, [{channel, view}]}`, or nil when there are none.
  defp recent_stances(outlook, topic, period, date) do
    views =
      for {channel, %{^topic => {video, view}}} <- outlook,
          not old?(video, date),
          do: {channel, view}

    by_stance = Enum.group_by(views, fn {_, view} -> Map.fetch!(view, period) end)
    stances = for s <- [:bullish, :neutral, :bearish], by_stance[s], do: {s, by_stance[s]}
    if stances != [], do: stances
  end

  defp speaker(_channel, %{guest: guest}) when is_binary(guest),
    do: gettext("%{guest} (invitado)", guest: guest)

  defp speaker(channel, _view), do: channel

  defp slug(topic), do: String.replace(topic, ~r/\W+/, "-")

  defp stance_fill(:bullish), do: "bg-emerald-600 dark:bg-emerald-400"
  defp stance_fill(:bearish), do: "bg-red-600 dark:bg-red-400"
  defp stance_fill(:neutral), do: "bg-base-content/35"

  attr :outlook, :list, required: true
  attr :topics, :list, required: true
  attr :date, Date, required: true, doc: "the day the table refers to"

  def outlook_table(assigns) do
    ~H"""
    <%!-- A scrolling box would stop the header from sticking to the page, so only small
    screens, where the table does not fit, get one. --%>
    <div
      id="outlook-box"
      class="mt-4 rounded-lg border border-base-300 max-lg:max-h-[75dvh] max-lg:snap-x max-lg:scroll-pl-24 max-lg:overflow-auto"
    >
      <table id="outlook" class="w-full min-w-[64rem] table-fixed text-left text-sm">
        <thead class="[&_th]:sticky [&_th]:top-0 [&_th]:z-20 [&_th]:bg-base-200 lg:[&_th]:top-[101px]">
          <tr>
            <th
              scope="col"
              class="w-24 px-3 py-2 font-semibold max-lg:left-0 max-lg:z-25! max-lg:px-2 max-lg:text-xs max-lg:shadow-[1px_0_0_var(--color-base-300)] lg:w-48"
            >
              Influencer
            </th>
            <th :for={topic <- @topics} scope="col" class="px-3 py-2 font-semibold">
              {topic_name(topic)}
              <.hint :if={topic_hint(topic)} id={"hint-#{topic}"} text={topic_hint(topic)} />
            </th>
          </tr>
        </thead>
        <tbody class="divide-y divide-base-300">
          <tr :for={{channel, views} <- @outlook}>
            <th
              scope="row"
              class="px-3 py-3 align-top font-semibold break-words max-lg:sticky max-lg:left-0 max-lg:z-10 max-lg:bg-base-100 max-lg:px-2 max-lg:text-xs max-lg:shadow-[1px_0_0_var(--color-base-300)]"
            >
              <.link navigate={~p"/influencers/#{channel}"} class="link">{channel}</.link>
            </th>
            <td :for={name <- @topics} class="snap-start p-0 align-top">
              <%= case views[name] do %>
                <% nil -> %>
                  <span class="block px-3 py-3 text-base-content/60">{gettext("Sin opinión")}</span>
                <% {video, topic} -> %>
                  <.link
                    navigate={~p"/videos/#{video}"}
                    class={[
                      "group block space-y-1.5 px-3 py-3",
                      old?(video, @date) && "opacity-60 hover:opacity-100 focus-visible:opacity-100"
                    ]}
                    data-old={old?(video, @date)}
                  >
                    <div class="[&>*]:flex-col [&>*]:items-start">
                      <.stances topic={topic} />
                    </div>
                    <span class="line-clamp-6 group-hover:underline">
                      {headline(topic) || topic.view}
                    </span>
                    <span :if={topic.guest} class="block text-xs font-semibold">
                      {gettext("Invitado: %{guest}", guest: topic.guest)}
                    </span>
                    <span class="block text-xs text-base-content/70">{date_text(video.published_on)}
                    <span :if={old?(video, @date)}>
                      · {gettext("hace %{weeks} semanas",
                        weeks: div(Date.diff(@date, video.published_on), 7)
                      )}
                    </span></span>
                  </.link>
              <% end %>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :text, :string, required: true
  attr :class, :string, default: "right-2 w-64", doc: "the position and width of the text"

  def hint(assigns) do
    ~H"""
    <span class="group/hint">
      <button
        type="button"
        aria-label={gettext("Más información")}
        aria-describedby={@id}
        class="cursor-help rounded-full p-1 align-middle text-base-content/70 hover:text-base-content"
      >
        <.icon name="hero-information-circle-mini" class="block size-4" />
      </button>
      <span
        id={@id}
        role="tooltip"
        phx-no-format
        class={[
          "invisible absolute top-full z-40 rounded-lg border border-base-300 bg-base-100 p-3 text-sm font-normal text-base-content opacity-0 shadow-lg transition-opacity group-focus-within/hint:visible group-focus-within/hint:opacity-100 group-hover/hint:visible group-hover/hint:opacity-100",
          @class
        ]}
      >{@text}</span>
    </span>
    """
  end

  attr :video, :map, required: true
  attr :seconds, :integer, required: true

  def timestamp(assigns) do
    ~H"""
    <a
      href={YouTube.watch_url(@video.youtube_id, @seconds)}
      data-seek={@seconds}
      target="_blank"
      rel="noopener"
      class="link link-primary text-sm font-medium tabular-nums"
      aria-label={gettext("Reproducir desde %{time}", time: clock(@seconds))}
    >{clock(@seconds)}</a>
    """
  end

  def clock(seconds) do
    minutes = seconds |> rem(3600) |> div(60)
    rest = seconds |> rem(60) |> pad()

    if seconds >= 3600,
      do: "#{div(seconds, 3600)}:#{pad(minutes)}:#{rest}",
      else: "#{minutes}:#{rest}"
  end

  defp pad(number), do: number |> to_string() |> String.pad_leading(2, "0")

  @doc "Whether the video is more than 4 weeks older than the date."
  def old?(video, date) do
    video.published_on != nil and Date.diff(date, video.published_on) > 28
  end

  @doc "In the language of the page. Until it is translated, English pages show it in Spanish."
  def headline(topic) do
    if Gettext.get_locale(FinanfluencerWeb.Gettext) == "en",
      do: topic.headline_en || topic.headline,
      else: topic.headline
  end

  @doc "Such as 3,530, or 3.530 in Spanish."
  def number(number) do
    separator = if Gettext.get_locale(FinanfluencerWeb.Gettext) == "es", do: ".", else: ","
    number |> round() |> to_string() |> String.replace(~r/\B(?=(\d{3})+$)/, separator)
  end

  @doc "A closing price, with cents when they matter."
  def close_text(close) when close >= 1000, do: number(close)

  def close_text(close) do
    text = :erlang.float_to_binary(close, decimals: 2)

    if Gettext.get_locale(FinanfluencerWeb.Gettext) == "es",
      do: String.replace(text, ".", ","),
      else: text
  end

  @doc "Such as +4.2 %, or +4,2 % in Spanish."
  def change_text(change) do
    sign = if change > 0, do: "+", else: ""
    number = :erlang.float_to_binary(change, decimals: 1)
    comma? = Gettext.get_locale(FinanfluencerWeb.Gettext) == "es"
    "#{sign}#{if comma?, do: String.replace(number, ".", ","), else: number} %"
  end

  def date_text(nil), do: nil

  def date_text(date),
    do: "#{date.day} #{month_name(date)} #{date.year}"

  def month_name(date), do: Enum.at(months(), date.month - 1)

  defp months do
    [
      gettext("ene"),
      gettext("feb"),
      gettext("mar"),
      gettext("abr"),
      gettext("may"),
      gettext("jun"),
      gettext("jul"),
      gettext("ago"),
      gettext("sept"),
      gettext("oct"),
      gettext("nov"),
      gettext("dic")
    ]
  end

  def topic_name("Gold"), do: gettext("Oro")
  def topic_name("Emerging markets"), do: gettext("Mercados emergentes")
  def topic_name("Dollar"), do: gettext("Dólar")
  def topic_name("Liquidity"), do: gettext("Liquidez")
  def topic_name(topic), do: topic

  defp topic_hint("Dollar") do
    gettext(
      "Si espera que el dólar se haga más fuerte o más débil frente a otras monedas, como el euro. " <>
        "Un dólar fuerte suele ser malo para el oro y el bitcoin."
    )
  end

  defp topic_hint("Liquidity") do
    gettext(
      "Si espera que haya más o menos dinero circulando en los mercados. " <>
        "Más liquidez suele ser buena para la bolsa, el oro y el bitcoin."
    )
  end

  defp topic_hint(_topic), do: nil

  defp stance_icon(:bullish), do: "hero-arrow-trending-up-mini"
  defp stance_icon(:bearish), do: "hero-arrow-trending-down-mini"
  defp stance_icon(:neutral), do: "hero-minus-mini"

  attr :settings, Phoenix.HTML.Form, required: true

  def limit_form(assigns) do
    ~H"""
    <.form
      for={@settings}
      id="settings-form"
      phx-submit="save_settings"
      class="mt-10 max-w-3xl text-sm"
    >
      <label for="session-limit" class="font-semibold">{gettext(
        "Parar los vídeos cuando la sesión de 5 horas llegue al"
      )}</label>
      <div class="mt-1 flex items-center gap-2">
        <.input
          field={@settings[:session_limit]}
          id="session-limit"
          type="number"
          min="0"
          max="100"
          required
          class="input input-sm w-20 tabular-nums"
        />
        <span>%</span>
        <button class="btn btn-sm" phx-disable-with={gettext("Guardando...")}>{gettext("Guardar")}</button>
      </div>
      <p class="mt-1 text-base-content/70">
        {gettext("El resto queda libre para ti. Con 0 no se procesa ningún vídeo.")}
      </p>
    </.form>
    """
  end

  defp queue_badge(%{queue: {state, pending}} = assigns) do
    assigns = assign(assigns, state: state, pending: pending)

    ~H"""
    <span
      id="queue-badge"
      data-state={@state}
      title={if @state == :paused, do: gettext("En pausa"), else: gettext("Procesando")}
      class="ml-1 inline-flex items-center gap-1 rounded-full bg-base-200 px-2 py-0.5 align-middle text-xs text-base-content tabular-nums"
    >
      <span :if={@state == :busy} class="loading loading-spinner size-3"></span>
      <.icon :if={@state == :paused} name="hero-pause-mini" class="size-3" />
      {@pending} <span class="sr-only">{gettext("pendientes")}</span>
    </span>
    """
  end

  attr :current, :atom, required: true

  def public_tabs(assigns) do
    ~H"""
    <nav
      id="public-tabs"
      class="mb-8 flex gap-4 overflow-x-auto border-b whitespace-nowrap sm:gap-6 border-base-300"
      aria-label={gettext("Secciones")}
    >
      <.link
        :for={
          {label, tab, path} <- [
            {gettext("Opiniones"), :opinions, ~p"/"},
            {gettext("Predicciones"), :predictions, ~p"/predictions"},
            {gettext("Ranking"), :ranking, ~p"/ranking"}
          ]
        }
        navigate={path}
        aria-current={tab == @current && "page"}
        class={tab_class(tab == @current)}
      >
        {label}
      </.link>
    </nav>
    """
  end

  defp tab_class(current?) do
    [
      "border-b-2 pb-2 font-semibold transition-colors",
      if(current?,
        do: "border-primary",
        else: "border-transparent text-base-content/70 hover:text-base-content"
      )
    ]
  end

  attr :current, :atom, required: true
  attr :queue, :any, required: true, doc: "from `Finanfluencer.Videos.queue_state/0`"

  def admin_tabs(assigns) do
    ~H"""
    <nav
      class="mb-8 flex gap-4 overflow-x-auto border-b whitespace-nowrap sm:gap-6 border-base-300"
      aria-label={gettext("Administración")}
    >
      <.link
        :for={
          {label, tab, path} <- [
            {gettext("Vídeos"), :videos, ~p"/admin"},
            {gettext("Canales"), :channels, ~p"/admin/channels"},
            {nil, :queue, ~p"/admin/queue"}
          ]
        }
        navigate={path}
        aria-current={tab == @current && "page"}
        class={tab_class(tab == @current)}
      >
        {label}<span :if={tab == :queue} class="sm:hidden">{gettext("Cola")}</span><span
          :if={tab == :queue}
          class="max-sm:hidden"
        >{gettext("Cola de procesamiento")}</span>
        <.queue_badge :if={tab == :queue and elem(@queue, 1) > 0} queue={@queue} />
      </.link>
    </nav>
    """
  end
end
