defmodule FinanfluencerWeb.PredictionLive do
  use FinanfluencerWeb, :live_view

  import FinanfluencerWeb.VideoComponents
  alias Finanfluencer.{Predictions, Prices, Videos}

  @periods %{"short" => :short_term, "long" => :long_term}
  @kinds %{"direction" => :direction, "target" => :target}
  @statuses %{"open" => [:open], "checked" => [:right, :wrong]}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Videos.subscribe()
      Prices.subscribe()
    end

    {:ok, assign(socket, page_title: gettext("Predicciones"))}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply,
     socket
     |> assign(
       topic: if(params["topic"] in Videos.topics(), do: params["topic"]),
       period: if(is_map_key(@periods, params["period"]), do: params["period"]),
       kind: if(is_map_key(@kinds, params["kind"]), do: params["kind"]),
       status: if(is_map_key(@statuses, params["status"]), do: params["status"]),
       channel: if(is_binary(params["channel"]), do: params["channel"])
     )
     |> load()}
  end

  @impl true
  def handle_info(_changed, socket), do: {:noreply, load(socket)}

  @impl true
  def handle_event("channel", %{"channel" => channel}, socket) do
    channel = if channel != "", do: channel
    {:noreply, push_patch(socket, to: list_path(socket.assigns, channel: channel))}
  end

  defp load(%{assigns: assigns} = socket) do
    %{topic: topic, period: period, kind: kind, status: status, channel: channel} = assigns
    all = Predictions.list()

    shown =
      Enum.filter(all, fn prediction ->
        # Exact prices have a deadline instead of a period.
        topic in [nil, prediction.topic.name] and
          channel in [nil, prediction.video.channel] and
          (period == nil or prediction[:period] == @periods[period]) and
          (kind == nil or prediction.kind == @kinds[kind]) and
          (status == nil or prediction.status in @statuses[status])
      end)

    names = MapSet.new(all, & &1.topic.name)

    socket
    |> assign(channels: all |> Enum.map(& &1.video.channel) |> Enum.uniq() |> Enum.sort())
    |> assign(form: to_form(%{"channel" => channel}))
    |> assign(empty?: shown == [], topics: Enum.filter(Videos.topics(), &(&1 in names)))
    |> stream(:predictions, Enum.with_index(shown),
      reset: true,
      dom_id: fn {_prediction, index} -> "prediction-#{index}" end
    )
  end

  defp list_path(assigns, changes) do
    query =
      for {key, value} <-
            Keyword.merge(
              [
                topic: assigns.topic,
                period: assigns.period,
                kind: assigns.kind,
                status: assigns.status,
                channel: assigns.channel
              ],
              changes
            ),
          value,
          do: {key, value}

    ~p"/predictions?#{query}"
  end

  attr :label, :string, required: true
  attr :options, :list, required: true, doc: "as `{label, path, current?}`"

  defp filter(assigns) do
    ~H"""
    <nav class="flex flex-wrap gap-2" aria-label={@label}>
      <.link
        :for={{label, path, current?} <- @options}
        patch={path}
        aria-current={current? && "page"}
        class={[
          "rounded-md px-3 py-1.5 text-xs font-semibold transition-colors",
          if(current?, do: "bg-neutral text-neutral-content", else: "hover:bg-base-200")
        ]}
      >
        {label}
      </.link>
    </nav>
    """
  end

  attr :id, :string, required: true
  attr :prediction, :map, required: true

  defp outcome(assigns) do
    ~H"""
    <div class="relative self-start text-sm sm:text-right" data-status={@prediction.status}>
      <p class={[
        "inline-flex items-center gap-1 font-semibold",
        @prediction.status == :right && "text-emerald-800 dark:text-emerald-300",
        @prediction.status == :wrong && "text-red-800 dark:text-red-300"
      ]}>
        <.icon name={outcome_icon(@prediction.status)} class="size-4" />
        {outcome_text(@prediction.status)}
        <.hint
          id={"why-#{@id}"}
          text={why(@prediction)}
          class="left-0 w-72 whitespace-pre-line text-left sm:right-0 sm:left-auto"
        />
      </p>
      <p class="text-xs text-base-content/70">
        <%= if @prediction.kind == :target do %>
          {target_text(@prediction)}
          <span :if={@prediction.status == :open} class="block">
            {gettext("Ahora está en %{price}", price: number(@prediction.last))}
          </span>
        <% end %>
        <%= if @prediction.kind == :direction and @prediction.status == :open do %>
          {gettext("Se comprueba el %{date}", date: date_text(@prediction.due))}
          <span :if={@prediction.change} class="block">
            {gettext("De momento, %{change}", change: change_text(@prediction.change))}
          </span>
        <% end %>
        <%= if @prediction.kind == :direction and @prediction.status != :open do %>
          {gettext("%{change} hasta el %{date}",
            change: change_text(@prediction.change),
            date: date_text(@prediction.due)
          )}
        <% end %>
      </p>
    </div>
    """
  end

  defp target_text(%{status: :right, reached: date}),
    do: gettext("Llegó el %{date}", date: date_text(date))

  defp target_text(%{status: :wrong, due: due}),
    do: gettext("No llegó antes del %{date}", date: date_text(due))

  defp target_text(%{status: :open, due: due}),
    do: gettext("Tiene hasta el %{date}", date: date_text(due))

  # What the prediction is compared with, the prices, and the reason for the result.
  defp why(%{topic: %{name: topic}} = prediction) do
    [
      gettext("Se compara con: %{market}.", market: market(topic)),
      prices_text(prediction),
      reason(prediction)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n")
  end

  defp market("Gold"), do: gettext("el futuro del oro en Nueva York, en dólares por onza (GC=F)")
  defp market("S&P 500"), do: gettext("el índice S&P 500 (^GSPC)")
  defp market("Bitcoin"), do: gettext("el bitcoin en dólares (BTC-USD)")
  defp market("Dollar"), do: gettext("el índice del dólar DXY (DX-Y.NYB)")

  defp market("Emerging markets"),
    do: gettext("el fondo cotizado de mercados emergentes de iShares (EEM)")

  defp market(topic), do: topic_name(topic)

  defp prices_text(%{change: nil}), do: nil

  defp prices_text(%{kind: :direction} = prediction) do
    until = if prediction.status == :open, do: gettext("ahora"), else: date_text(prediction.due)

    gettext("%{from_date}: %{from}. %{until}: %{to} (%{change}).",
      from_date: date_text(prediction.video.published_on),
      from: close_text(prediction.from),
      until: until,
      to: close_text(prediction.to),
      change: change_text(prediction.change)
    )
  end

  defp prices_text(%{kind: :target} = prediction) do
    gettext("%{from_date}: %{from}. Precio que dijo: %{price}.",
      from_date: date_text(prediction.video.published_on),
      from: close_text(prediction.from),
      price: close_text(prediction.price)
    )
  end

  defp reason(%{kind: :target, status: :right} = prediction),
    do:
      gettext("Acertó porque cerró en ese precio o lo pasó el %{date}.",
        date: date_text(prediction.reached)
      )

  defp reason(%{kind: :target, status: :wrong} = prediction),
    do:
      gettext("Falló porque ningún cierre llegó a ese precio hasta el %{date}.",
        date: date_text(prediction.due)
      )

  defp reason(%{kind: :target} = prediction),
    do:
      gettext("Acertará si algún cierre llega a ese precio hasta el %{date}.",
        date: date_text(prediction.due)
      )

  defp reason(%{stance: :bullish, status: :right}),
    do: gettext("Acertó porque dijo que subiría y subió.")

  defp reason(%{stance: :bullish, status: :wrong}),
    do: gettext("Falló porque dijo que subiría y no subió.")

  defp reason(%{stance: :bearish, status: :right}),
    do: gettext("Acertó porque dijo que bajaría y bajó.")

  defp reason(%{stance: :bearish, status: :wrong}),
    do: gettext("Falló porque dijo que bajaría y no bajó.")

  defp reason(%{from: nil}), do: nil

  defp reason(%{stance: :bullish} = prediction),
    do:
      gettext("Acertará si el %{date} cierra por encima de %{price}.",
        date: date_text(prediction.due),
        price: close_text(prediction.from)
      )

  defp reason(%{stance: :bearish} = prediction),
    do:
      gettext("Acertará si el %{date} cierra por debajo de %{price}.",
        date: date_text(prediction.due),
        price: close_text(prediction.from)
      )

  defp outcome_icon(:right), do: "hero-check-circle-mini"
  defp outcome_icon(:wrong), do: "hero-x-circle-mini"
  defp outcome_icon(:open), do: "hero-clock-mini"

  defp outcome_text(:right), do: gettext("Acertada")
  defp outcome_text(:wrong), do: gettext("Fallada")
  defp outcome_text(:open), do: gettext("Pendiente")

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.public_tabs current={:predictions} />

      <h1 class="text-xl font-bold">{gettext("Predicciones")}</h1>
      <p class="mt-1 max-w-prose text-sm text-base-content/70">
        {gettext("Lo que cada influencer dijo que pasaría con cada precio, y si acertó.")}
      </p>

      <div id="filters" class="mt-4 space-y-2">
        <.form for={@form} id="channel-form" phx-change="channel" class="max-w-xs">
          <.input
            field={@form[:channel]}
            type="select"
            prompt={gettext("Todos los influencers")}
            options={@channels}
            aria-label={gettext("Filtrar por influencer")}
            class="select w-full"
          />
        </.form>
        <.filter
          label={gettext("Filtrar por activo")}
          options={[
            {gettext("Todos los activos"), list_path(assigns, topic: nil), @topic == nil}
            | Enum.map(@topics, &{topic_name(&1), list_path(assigns, topic: &1), &1 == @topic})
          ]}
        />
        <.filter
          label={gettext("Filtrar por tipo")}
          options={[
            {gettext("Todo"), list_path(assigns, kind: nil), @kind == nil},
            {gettext("Sube o baja"), list_path(assigns, kind: "direction"), @kind == "direction"},
            {gettext("Precio exacto"), list_path(assigns, kind: "target", period: nil),
             @kind == "target"}
          ]}
        />
        <.filter
          label={gettext("Filtrar por plazo")}
          options={[
            {gettext("Todos los plazos"), list_path(assigns, period: nil), @period == nil}
            | for {period, label} <- [
                    {"short", term(:short_term)},
                    {"long", term(:long_term)}
                  ] do
                kind = if @kind != "target", do: @kind
                {label, list_path(assigns, period: period, kind: kind), @period == period}
              end
          ]}
        />
        <.filter
          label={gettext("Filtrar por resultado")}
          options={[
            {gettext("Todas"), list_path(assigns, status: nil), @status == nil},
            {gettext("Pendientes"), list_path(assigns, status: "open"), @status == "open"},
            {gettext("Comprobadas"), list_path(assigns, status: "checked"), @status == "checked"}
          ]}
        />
      </div>

      <p :if={@empty?} id="predictions-empty" class="mt-8 text-base-content/70">
        {gettext("No hay predicciones.")}
      </p>

      <ul id="predictions" phx-update="stream" class="mt-4 divide-y divide-base-300">
        <li
          :for={{id, {prediction, _index}} <- @streams.predictions}
          id={id}
          class="grid gap-x-6 gap-y-2 py-4 sm:grid-cols-[1fr_13rem]"
        >
          <div class="min-w-0 space-y-1.5">
            <p class="flex flex-wrap items-center gap-x-2 gap-y-1">
              <span class="text-sm font-semibold">{topic_name(prediction.topic.name)}</span>
              <.stance
                :if={prediction.kind == :direction}
                label={term(prediction.period)}
                value={prediction.stance}
                topic={prediction.topic.name}
              />
              <span
                :if={prediction.kind == :target}
                class="rounded-md bg-base-200 px-2 py-0.5 text-xs font-semibold tabular-nums"
              >
                {gettext("Precio")}: {number(prediction.price)}
              </span>
            </p>
            <.link navigate={~p"/videos/#{prediction.video}"} class="block hover:underline">
              {headline(prediction.topic) || prediction.topic.view}
            </.link>
            <p class="text-xs text-base-content/70">
              <.link
                navigate={~p"/influencers/#{prediction.video.channel}"}
                class="hover:underline"
              >{prediction.video.channel}</.link>
              · {date_text(prediction.video.published_on)}
            </p>
          </div>
          <.outcome id={id} prediction={prediction} />
        </li>
      </ul>

      <p class="mt-4 text-sm text-base-content/70">
        {gettext(
          "Resúmenes hechos con IA a partir de vídeos públicos de YouTube. Pueden contener errores y no son consejos de inversión."
        )}
      </p>
    </Layouts.app>
    """
  end
end
