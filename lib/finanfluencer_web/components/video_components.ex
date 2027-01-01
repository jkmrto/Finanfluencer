defmodule FinanfluencerWeb.VideoComponents do
  use FinanfluencerWeb, :html

  alias Finanfluencer.YouTube

  attr :video, :map, required: true

  def meta(assigns) do
    ~H"""
    <p class="text-sm text-base-content/70">
      {[@video.channel, spanish_date(@video.published_on), @video.duration && clock(@video.duration)]
      |> Enum.reject(&is_nil/1)
      |> Enum.join(" · ")}
    </p>
    """
  end

  attr :video, :map, required: true

  def status(assigns) do
    ~H"""
    <p :if={@video.status == :queued} class="text-sm text-base-content/70">En la cola</p>
    <p :if={@video.status == :processing} class="flex items-center gap-2 text-sm">
      <span class="loading loading-spinner loading-xs"></span>
      {if @video.duration, do: "Escribiendo el resumen", else: "Obteniendo los subtítulos"}
    </p>
    <p :if={@video.status == :failed} class="text-sm break-words text-error">{@video.error}</p>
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

  defp periods, do: [{"Corto", :short_term}, {"Largo", :long_term}]

  defp stance(assigns) do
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
  def stance_text(:bullish, "Dollar"), do: "fuerte"
  def stance_text(:bearish, "Dollar"), do: "débil"
  def stance_text(:bullish, "Liquidity"), do: "sube"
  def stance_text(:bearish, "Liquidity"), do: "baja"
  def stance_text(:bullish, _), do: "alcista"
  def stance_text(:bearish, _), do: "bajista"
  def stance_text(:neutral, _), do: "neutral"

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
        <dt class="font-semibold">{spanish_topic(topic)}</dt>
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
                {label} plazo: {stance_text(stance, topic)}
              </p>
              <p :for={{channel, view} <- views} class="mt-1.5 leading-snug">
                <span class="font-semibold">{speaker(channel, view)}:</span>
                {view.headline || view.view}
              </p>
            </div>
          </div>
        </dd>
        <dd
          :if={Enum.all?(periods(), fn {_, p} -> !recent_stances(@outlook, topic, p, @date) end)}
          class="mt-2 text-xs text-base-content/70"
        >
          Sin opiniones recientes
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

  defp speaker(_channel, %{guest: guest}) when is_binary(guest), do: "#{guest} (invitado)"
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
              {spanish_topic(topic)}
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
                  <span class="block px-3 py-3 text-base-content/60">Sin opinión</span>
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
                      {topic.headline || topic.view}
                    </span>
                    <span :if={topic.guest} class="block text-xs font-semibold">
                      Invitado: {topic.guest}
                    </span>
                    <span class="block text-xs text-base-content/70">{spanish_date(video.published_on)}
                    <span :if={old?(video, @date)}>
                      · hace {div(Date.diff(@date, video.published_on), 7)} semanas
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
        aria-label="Más información"
        aria-describedby={@id}
        class="cursor-help rounded-full p-1 align-middle text-base-content/70 hover:text-base-content"
      >
        <.icon name="hero-information-circle-mini" class="block size-4" />
      </button>
      <span
        id={@id}
        role="tooltip"
        class={[
          "invisible absolute top-full z-40 rounded-lg border border-base-300 bg-base-100 p-3 text-sm font-normal text-base-content opacity-0 shadow-lg transition-opacity group-focus-within/hint:visible group-focus-within/hint:opacity-100 group-hover/hint:visible group-hover/hint:opacity-100",
          @class
        ]}
      >
        {@text}
      </span>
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
      aria-label={"Reproducir desde #{clock(@seconds)}"}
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

  @spanish_months ~w(ene feb mar abr may jun jul ago sept oct nov dic)

  @doc "Whether the video is more than 4 weeks older than the date."
  def old?(video, date) do
    video.published_on != nil and Date.diff(date, video.published_on) > 28
  end

  def spanish_date(nil), do: nil

  def spanish_date(date),
    do: "#{date.day} #{spanish_month(date)} #{date.year}"

  def spanish_month(date), do: Enum.at(@spanish_months, date.month - 1)

  def spanish_topic("Gold"), do: "Oro"
  def spanish_topic("Emerging markets"), do: "Mercados emergentes"
  def spanish_topic("Dollar"), do: "Dólar"
  def spanish_topic("Liquidity"), do: "Liquidez"
  def spanish_topic(topic), do: topic

  defp topic_hint("Dollar") do
    "Si espera que el dólar se haga más fuerte o más débil frente a otras monedas, como el euro. " <>
      "Un dólar fuerte suele ser malo para el oro y el bitcoin."
  end

  defp topic_hint("Liquidity") do
    "Si espera que haya más o menos dinero circulando en los mercados. " <>
      "Más liquidez suele ser buena para la bolsa, el oro y el bitcoin."
  end

  defp topic_hint(_topic), do: nil

  defp stance_icon(:bullish), do: "hero-arrow-trending-up-mini"
  defp stance_icon(:bearish), do: "hero-arrow-trending-down-mini"
  defp stance_icon(:neutral), do: "hero-minus-mini"

  attr :counts, :map, required: true
  attr :paused?, :boolean, required: true
  attr :usage, Phoenix.LiveView.AsyncResult, required: true
  attr :settings, Phoenix.HTML.Form, required: true

  def queue(assigns) do
    counts = assigns.counts
    pending = for status <- [:queued, :processing, :redo], do: Map.get(counts, status, 0)
    assigns = assign(assigns, pending: Enum.sum(pending), failed: Map.get(counts, :failed, 0))

    ~H"""
    <div id="queue" role="status" class="mt-4 text-sm">
      <p :if={@pending > 0} class="flex items-center gap-2 font-semibold">
        <span :if={not @paused?} class="loading loading-spinner loading-xs"></span>
        {if @pending == 1,
          do: "Queda 1 vídeo por procesar",
          else: "Quedan #{@pending} vídeos por procesar"}
      </p>
      <p :if={@paused?} id="paused" class="mt-1 text-base-content/70">
        En pausa por un límite de uso. Se reintenta solo cada media hora.
      </p>
      <p :if={@pending == 0 and @counts != %{}} class="text-base-content/70">
        No queda ningún vídeo por procesar
      </p>
      <p :if={@failed > 0} class="mt-1 text-error">
        {if @failed == 1, do: "1 vídeo ha fallado", else: "#{@failed} vídeos han fallado"}
      </p>
      <button
        :if={@failed > 0}
        id="retry-failed"
        phx-click="retry_failed"
        data-confirm="Se resumirán de nuevo con tu plan de Claude, que puede llegar a su límite. ¿Continuar?"
        class="btn btn-sm mt-2"
      >
        {if @failed == 1, do: "Reintentarlo", else: "Reintentar los #{@failed}"}
      </button>
    </div>

    <section id="claude-usage" class="mt-6 max-w-xl text-sm">
      <h2 class="font-semibold">Uso de tu plan de Claude</h2>
      <.async_result :let={usage} assign={@usage}>
        <:loading>
          <p class="mt-1 text-base-content/70">Consultando...</p>
        </:loading>
        <:failed>
          <p class="mt-1 text-base-content/70">No se ha podido consultar.</p>
        </:failed>
        <div class="mt-2 grid gap-4 sm:grid-cols-2">
          <.usage_window label="Sesión de 5 horas" window={usage.session} />
          <.usage_window label="Semana" window={usage.week} />
        </div>
      </.async_result>
      <.form for={@settings} id="settings-form" phx-submit="save_settings" class="mt-4">
        <label for="session-limit">Parar los vídeos cuando la sesión de 5 horas llegue al</label>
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
          <button class="btn btn-sm" phx-disable-with="Guardando...">Guardar</button>
        </div>
        <p class="mt-1 text-base-content/70">
          El resto queda libre para ti. Con 0 no se procesa ningún vídeo.
        </p>
      </.form>
    </section>
    """
  end

  attr :label, :string, required: true
  attr :window, :map, required: true

  defp usage_window(assigns) do
    ~H"""
    <div>
      <p class="flex justify-between">
        <span>{@label}</span>
        <span class="font-semibold tabular-nums">{@window.percent} %</span>
      </p>
      <progress
        class={[
          "progress mt-1 w-full",
          if(@window.percent >= 90, do: "progress-error", else: "progress-primary")
        ]}
        value={@window.percent}
        max="100"
        aria-label={@label}
      />
      <p class="text-xs text-base-content/70">{renews(@window.resets_at)}</p>
    </div>
    """
  end

  defp renews(resets_at) do
    minutes = DateTime.diff(resets_at, DateTime.utc_now(), :minute)

    cond do
      minutes <= 0 -> "Ya se ha renovado"
      minutes < 60 -> "Se renueva en #{minutes} min"
      minutes < 24 * 60 -> "Se renueva en #{div(minutes, 60)} h #{rem(minutes, 60)} min"
      true -> "Se renueva en #{div(minutes, 1440)} d #{minutes |> rem(1440) |> div(60)} h"
    end
  end

  attr :current, :atom, required: true

  def admin_tabs(assigns) do
    ~H"""
    <nav
      class="mb-8 flex gap-4 overflow-x-auto border-b whitespace-nowrap sm:gap-6 border-base-300"
      aria-label="Administración"
    >
      <.link
        :for={
          {label, tab, path} <- [
            {"Vídeos", :videos, ~p"/admin"},
            {"Canales", :channels, ~p"/admin/channels"},
            {"Cola de procesamiento", :queue, ~p"/admin/queue"}
          ]
        }
        navigate={path}
        aria-current={tab == @current && "page"}
        class={[
          "border-b-2 pb-2 font-semibold",
          if(tab == @current,
            do: "border-primary",
            else: "border-transparent text-base-content/70 hover:text-base-content"
          )
        ]}
      >
        {label}
      </.link>
    </nav>
    """
  end
end
