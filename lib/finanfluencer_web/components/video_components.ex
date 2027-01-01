defmodule FinanfluencerWeb.VideoComponents do
  use FinanfluencerWeb, :html

  alias Finanfluencer.YouTube

  attr :video, :map, required: true

  def meta(assigns) do
    ~H"""
    <p class="text-sm text-base-content/70">
      {[@video.channel, date(@video.published_on), @video.duration && clock(@video.duration)]
      |> Enum.reject(&is_nil/1)
      |> Enum.join(" · ")}
    </p>
    """
  end

  attr :video, :map, required: true

  def status(assigns) do
    ~H"""
    <p :if={@video.status == :queued} class="text-sm text-base-content/70">Waiting in the queue</p>
    <p :if={@video.status == :processing} class="flex items-center gap-2 text-sm">
      <span class="loading loading-spinner loading-xs"></span>
      {if @video.duration, do: "Writing the summary", else: "Getting the captions"}
    </p>
    <p :if={@video.status == :failed} class="text-sm break-words text-error">{@video.error}</p>
    """
  end

  attr :topic, :map, required: true
  attr :lang, :string, default: "en", values: ~w(en es)

  def stances(assigns) do
    ~H"""
    <span class="flex flex-wrap gap-1.5">
      <.stance
        :if={@topic.short_term}
        label={if @lang == "es", do: "Corto", else: "Short"}
        value={@topic.short_term}
        lang={@lang}
        topic={@topic.name}
      />
      <.stance
        :if={@topic.long_term}
        label={if @lang == "es", do: "Largo", else: "Long"}
        value={@topic.long_term}
        lang={@lang}
        topic={@topic.name}
      />
    </span>
    """
  end

  defp stance(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-1 rounded-md px-2 py-0.5 text-xs font-semibold whitespace-nowrap",
      @value == :bullish && "bg-success/15 text-emerald-800 dark:text-emerald-300",
      @value == :bearish && "bg-error/15 text-red-800 dark:text-red-300",
      @value == :neutral && "bg-base-200 text-base-content/80",
      @value == :not_stated && "font-normal text-base-content/70"
    ]}>
      {@label}: <.icon :if={@value != :not_stated} name={stance_icon(@value)} class="size-3" />
      {stance_text(@value, @lang, @topic)}
    </span>
    """
  end

  @doc "The dollar is strong or weak and liquidity rises or falls. The rest is bullish or bearish."
  def stance_text(value, lang, topic)
  def stance_text(:bullish, "en", "Dollar"), do: "stronger"
  def stance_text(:bearish, "en", "Dollar"), do: "weaker"
  def stance_text(:bullish, "es", "Dollar"), do: "fuerte"
  def stance_text(:bearish, "es", "Dollar"), do: "débil"
  def stance_text(:bullish, "en", "Liquidity"), do: "rising"
  def stance_text(:bearish, "en", "Liquidity"), do: "falling"
  def stance_text(:bullish, "es", "Liquidity"), do: "sube"
  def stance_text(:bearish, "es", "Liquidity"), do: "baja"
  def stance_text(:not_stated, "en", _), do: "not stated"
  def stance_text(value, "en", _), do: value
  def stance_text(:bullish, "es", _), do: "alcista"
  def stance_text(:bearish, "es", _), do: "bajista"
  def stance_text(:neutral, "es", _), do: "neutral"
  def stance_text(:not_stated, "es", _), do: "sin indicar"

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
                      <.stances topic={topic} lang="es" />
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

  defp hint(assigns) do
    ~H"""
    <span class="group/hint">
      <button
        type="button"
        aria-label="Qué significa"
        aria-describedby={@id}
        class="cursor-help rounded-full p-1 align-middle text-base-content/70 hover:text-base-content"
      >
        <.icon name="hero-information-circle-mini" class="block size-4" />
      </button>
      <span
        id={@id}
        role="tooltip"
        class="invisible absolute top-full right-2 w-64 rounded-lg border border-base-300 bg-base-100 p-3 text-sm font-normal opacity-0 shadow-lg transition-opacity group-focus-within/hint:visible group-focus-within/hint:opacity-100 group-hover/hint:visible group-hover/hint:opacity-100"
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
      aria-label={"Play from #{clock(@seconds)}"}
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

  defp date(nil), do: nil
  defp date(date), do: Calendar.strftime(date, "%-d %b %Y")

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
    <div id="queue" lang="es" role="status" class="mt-4 text-sm">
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

    <section id="claude-usage" lang="es" class="mt-6 max-w-xl text-sm">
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
      lang="es"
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
      <.link
        :if={FinanfluencerWeb.Admin.password?()}
        id="logout"
        href={~p"/admin/logout"}
        method="delete"
        class="ml-auto pb-2 text-base-content/70 hover:text-base-content"
      >
        Cerrar sesión
      </.link>
    </nav>
    """
  end
end
