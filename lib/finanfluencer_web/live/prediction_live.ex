defmodule FinanfluencerWeb.PredictionLive do
  use FinanfluencerWeb, :live_view

  import FinanfluencerWeb.VideoComponents
  alias Finanfluencer.{Predictions, Videos}

  @statuses %{"open" => [:open], "checked" => [:right, :wrong]}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Videos.subscribe()
    {:ok, assign(socket, page_title: gettext("Predicciones"))}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply,
     socket
     |> assign(
       topic: if(params["topic"] in Videos.topics(), do: params["topic"]),
       status: if(is_map_key(@statuses, params["status"]), do: params["status"]),
       channel: if(is_binary(params["channel"]), do: params["channel"])
     )
     |> load()}
  end

  @impl true
  def handle_info({:video_changed, _id}, socket), do: {:noreply, load(socket)}

  defp load(%{assigns: %{topic: topic, status: status, channel: channel}} = socket) do
    all = Predictions.list()

    shown =
      Enum.filter(all, fn prediction ->
        topic in [nil, prediction.topic.name] and
          channel in [nil, prediction.video.channel] and
          (status == nil or prediction.status in @statuses[status])
      end)

    names = MapSet.new(all, & &1.topic.name)
    assign(socket, predictions: shown, topics: Enum.filter(Videos.topics(), &(&1 in names)))
  end

  defp list_path(assigns, changes) do
    query =
      for {key, value} <-
            Keyword.merge(
              [topic: assigns.topic, status: assigns.status, channel: assigns.channel],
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
        class={["btn btn-sm", if(current?, do: "btn-neutral", else: "btn-ghost")]}
      >
        {label}
      </.link>
    </nav>
    """
  end

  attr :prediction, :map, required: true

  defp outcome(assigns) do
    ~H"""
    <div class="text-sm sm:text-right" data-status={@prediction.status}>
      <p class={[
        "inline-flex items-center gap-1 font-semibold",
        @prediction.status == :right && "text-emerald-800 dark:text-emerald-300",
        @prediction.status == :wrong && "text-red-800 dark:text-red-300"
      ]}>
        <.icon name={outcome_icon(@prediction.status)} class="size-4" />
        {outcome_text(@prediction.status)}
      </p>
      <p class="text-xs text-base-content/70">
        <%= if @prediction.status == :open do %>
          {gettext("Se comprueba el %{date}", date: date_text(@prediction.due))}
          <span :if={@prediction.change} class="block">
            {gettext("De momento, %{change}", change: change_text(@prediction.change))}
          </span>
        <% else %>
          {gettext("%{change} hasta el %{date}",
            change: change_text(@prediction.change),
            date: date_text(@prediction.due)
          )}
        <% end %>
      </p>
    </div>
    """
  end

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
        <.filter
          label={gettext("Filtrar por activo")}
          options={[
            {gettext("Todos los activos"), list_path(assigns, topic: nil), @topic == nil}
            | Enum.map(@topics, &{topic_name(&1), list_path(assigns, topic: &1), &1 == @topic})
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

      <p :if={@channel} id="channel-filter" class="mt-4 text-sm">
        {gettext("Solo de %{channel}.", channel: @channel)}
        <.link patch={list_path(assigns, channel: nil)} class="link">{gettext("Ver las de todos")}</.link>
      </p>

      <p :if={@predictions == []} id="predictions-empty" class="mt-8 text-base-content/70">
        {gettext("No hay predicciones.")}
      </p>

      <ul id="predictions" class="mt-4 divide-y divide-base-300">
        <li
          :for={prediction <- @predictions}
          class="grid gap-x-6 gap-y-2 py-4 sm:grid-cols-[1fr_13rem]"
        >
          <div class="min-w-0 space-y-1.5">
            <p class="flex flex-wrap items-center gap-x-2 gap-y-1">
              <span class="text-sm font-semibold">{topic_name(prediction.topic.name)}</span>
              <.stance
                label={term(prediction.period)}
                value={prediction.stance}
                topic={prediction.topic.name}
              />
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
          <.outcome prediction={prediction} />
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
