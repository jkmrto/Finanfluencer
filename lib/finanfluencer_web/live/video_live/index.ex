defmodule FinanfluencerWeb.VideoLive.Index do
  use FinanfluencerWeb, :live_view

  import FinanfluencerWeb.VideoComponents
  alias Finanfluencer.{ClaudeUsage, Settings, Videos}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Videos.subscribe()

    {:ok,
     socket
     |> assign(
       page_title: "Qué esperan los influencers",
       form: to_form(%{"url" => ""}),
       error: nil,
       settings: to_form(Settings.change(Settings.get()))
     )
     |> load_usage()}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    topic = if params["topic"] in Videos.topics(), do: params["topic"]

    {:noreply,
     socket |> assign(topic: topic, picked: parse_week(params["week"])) |> load_videos()}
  end

  @impl true
  def handle_event("add", %{"url" => url}, %{assigns: %{admin?: true}} = socket) do
    case Videos.add_video(url) do
      {:ok, video} ->
        {:noreply, push_navigate(socket, to: ~p"/admin/videos/#{video}")}

      {:error, message} ->
        {:noreply, assign(socket, form: to_form(%{"url" => url}), error: message)}
    end
  end

  def handle_event("retry_failed", _params, %{assigns: %{admin?: true}} = socket) do
    Videos.retry_failed()
    {:noreply, load_videos(socket)}
  end

  def handle_event("save_settings", %{"settings" => attrs}, %{assigns: %{admin?: true}} = socket) do
    case Videos.update_settings(attrs) do
      {:ok, settings} ->
        {:noreply,
         socket
         |> assign(settings: to_form(Settings.change(settings)))
         |> put_flash(:info, "Límite guardado")}

      {:error, changeset} ->
        {:noreply, assign(socket, settings: to_form(changeset))}
    end
  end

  def handle_event("week", %{"index" => index}, socket) do
    week = Date.add(socket.assigns.first_week, 7 * String.to_integer(index))
    {:noreply, push_patch(socket, to: table_path(socket.assigns, week: week), replace: true)}
  end

  @impl true
  def handle_info({:video_changed, _id}, socket),
    do: {:noreply, socket |> load_videos() |> load_usage()}

  defp load_usage(%{assigns: %{admin?: false}} = socket), do: socket

  defp load_usage(socket) do
    assign_async(socket, :usage, fn ->
      with {:ok, usage} <- ClaudeUsage.get(), do: {:ok, %{usage: usage}}
    end)
  end

  defp load_videos(%{assigns: %{topic: topic, picked: picked}} = socket) do
    videos = Videos.list_videos()

    entries =
      for video <- videos,
          picked == nil or in_week?(video, picked),
          view <- [Enum.find(video.topics, &(&1.name == topic))],
          topic == nil or view != nil,
          do: {video, view}

    assign(
      socket,
      [
        entries: entries,
        counts: Videos.count(videos),
        paused?: Videos.paused?()
      ] ++
        outlook(videos, socket.assigns.picked)
    )
  end

  # Every influencer keeps their row, so the table does not jump between weeks.
  defp outlook(videos, picked) do
    latest = Videos.outlook(videos)

    dates =
      for {_, views} <- latest, {_, {video, _}} <- views, date = video.published_on, do: date

    if dates == [] do
      [outlook: [], rows: []]
    else
      channels = Enum.map(latest, &elem(&1, 0))

      first =
        for(v <- videos, v.channel in channels, v.topics != [], date = v.published_on, do: date)
        |> Enum.min(Date)
        |> Date.beginning_of_week()

      last = dates |> Enum.max(Date) |> Date.beginning_of_week()
      week = clamp(picked || last, first, last)
      sunday = Date.add(week, 6)

      then =
        videos
        |> Enum.filter(&(&1.published_on && not Date.after?(&1.published_on, sunday)))
        |> Videos.outlook()
        |> Map.new()

      [
        outlook: latest,
        rows: for(channel <- channels, do: {channel, Map.get(then, channel, %{})}),
        first_week: first,
        last_week: last,
        week: week,
        date: Enum.min([sunday, Date.utc_today()], Date)
      ]
    end
  end

  defp in_week?(%{published_on: nil}, _week), do: false
  defp in_week?(video, week), do: Date.beginning_of_week(video.published_on) == week

  defp clamp(week, first, last), do: Enum.min([Enum.max([week, first], Date), last], Date)

  defp parse_week(param) do
    case Date.from_iso8601(param || "") do
      {:ok, date} -> Date.beginning_of_week(date)
      _ -> nil
    end
  end

  defp table_path(assigns, changes) do
    query =
      for {key, value} <- Keyword.merge([topic: assigns.topic, week: assigns.picked], changes),
          value,
          do: {key, to_string(value)}

    if assigns.admin?, do: ~p"/admin?#{query}", else: ~p"/?#{query}"
  end

  # The first week of each month, with its position on the line. Beyond a year there is only
  # room for one label per quarter, and January shows the year.
  defp months(first, last) do
    weeks = div(Date.diff(last, first), 7)
    long? = weeks > 53

    for index <- 0..weeks,
        monday = Date.add(first, 7 * index),
        monday.day <= 7,
        not long? or rem(monday.month, 3) == 1 do
      label = if long? and monday.month == 1, do: monday.year, else: spanish_month(monday)
      {label, Float.round(index / max(weeks, 1) * 100, 2)}
    end
  end

  defp topics_with_views(outlook) do
    Enum.filter(Videos.topics(), fn topic ->
      Enum.any?(outlook, fn {_channel, views} -> is_map_key(views, topic) end)
    end)
  end

  defp outlook_hint do
    "Corto: los 3 meses siguientes al vídeo. Largo: a partir de ahí. Las opiniones de más de " <>
      "4 semanas aparecen atenuadas y no cuentan en el resumen por activo. Pasa el cursor por " <>
      "el resumen, o púlsalo, para ver quién lo dice. Pulsa una opinión para abrir su vídeo, o " <>
      "un nombre para ver cómo ha cambiado."
  end

  attr :first, Date, required: true
  attr :last, Date, required: true
  attr :week, Date, required: true

  defp week_line(assigns) do
    assigns =
      assign(assigns,
        index: div(Date.diff(assigns.week, assigns.first), 7),
        max: div(Date.diff(assigns.last, assigns.first), 7)
      )

    ~H"""
    <div
      :if={@max > 0}
      id="week-bar"
      class="sticky top-0 z-30 -mx-4 mt-3 border-b border-base-300 bg-base-100 px-4 pt-3 pb-2 sm:-mx-6 sm:px-6"
    >
      <div class="flex items-center justify-between gap-2">
        <p class="font-semibold">
          Semana del <span id="week">{spanish_date(@week)}</span>
          <span :if={@week == @last} class="hidden font-normal text-base-content/70 sm:inline">(la más reciente)</span>
        </p>
        <div class="flex gap-2">
          <button
            phx-click="week"
            phx-value-index={@index - 1}
            disabled={@index == 0}
            class="btn btn-sm"
          >
            Anterior
          </button>
          <button
            phx-click="week"
            phx-value-index={@index + 1}
            disabled={@index == @max}
            class="btn btn-sm"
          >
            Siguiente
          </button>
        </div>
      </div>
      <form id="week-line" phx-change="week" phx-submit="week" class="mt-2">
        <input
          type="range"
          name="index"
          min="0"
          max={@max}
          value={@index}
          aria-label="Semana"
          aria-valuetext={"Semana del #{spanish_date(@week)}"}
          class="range range-primary range-sm w-full"
        />
        <div class="relative mx-2 h-5 text-xs text-base-content/70" aria-hidden="true">
          <span
            :for={{month, x} <- months(@first, @last)}
            class="absolute -translate-x-1/2"
            style={"left: #{x}%"}
          >
            {month}
          </span>
        </div>
      </form>
    </div>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} admin?={@admin?}>
      <.admin_tabs :if={@admin?} current={:videos} />

      <.form :if={@admin?} for={@form} id="add-video" phx-submit="add">
        <label for="url" class="mb-2 block font-semibold">Resumir un vídeo de YouTube</label>
        <div class="flex flex-col gap-2 sm:flex-row">
          <input
            type="text"
            inputmode="url"
            id="url"
            name="url"
            value={@form[:url].value}
            placeholder="https://www.youtube.com/watch?v=..."
            autocomplete="off"
            required
            aria-describedby={@error && "url-error"}
            class={["input w-full sm:flex-1", @error && "input-error"]}
          />
          <button class="btn btn-primary" phx-disable-with="Añadiendo...">Resumir</button>
        </div>
        <p :if={@error} id="url-error" class="mt-2 text-sm text-error">{@error}</p>
      </.form>

      <.queue :if={@admin?} counts={@counts} paused?={@paused?} usage={@usage} settings={@settings} />

      <section :if={@outlook != []} class="contents" aria-labelledby="outlook-heading">
        <h2 id="outlook-heading" class={["text-xl font-bold", @admin? && "mt-10"]}>
          {if @picked && @week != @last_week, do: "Qué esperaban", else: "Qué esperan"}
        </h2>
        <p class="relative mt-1 text-sm text-base-content/70">
          La última opinión de cada influencer sobre cada activo.
          <.hint id="outlook-hint" text={outlook_hint()} class="left-0 w-80 max-w-full" />
        </p>
        <.week_line first={@first_week} last={@last_week} week={@week} />
        <.consensus outlook={@rows} topics={topics_with_views(@outlook)} date={@date} />
        <.outlook_table outlook={@rows} topics={topics_with_views(@outlook)} date={@date} />
        <p class="mt-4 text-sm text-base-content/70">
          Resúmenes hechos con IA a partir de vídeos públicos de YouTube. Pueden contener errores
          y no son consejos de inversión.
        </p>
      </section>

      <.video_list :if={@admin?} {assigns} />
    </Layouts.app>
    """
  end

  defp video_list(assigns) do
    ~H"""
    <nav class="mt-10 flex flex-wrap gap-2" aria-label="Filtrar por activo">
      <.link
        :for={
          {label, topic} <- [
            {"Todos los vídeos", nil} | Enum.map(Videos.topics(), &{spanish_topic(&1), &1})
          ]
        }
        patch={table_path(assigns, topic: topic)}
        aria-current={topic == @topic && "page"}
        class={["btn btn-sm", if(topic == @topic, do: "btn-neutral", else: "btn-ghost")]}
      >
        {label}
      </.link>
    </nav>

    <p :if={@picked} id="week-filter" class="mt-4 text-sm">
      Vídeos de la semana del {spanish_date(@picked)}.
      <.link patch={table_path(assigns, week: nil)} class="link">Ver todas las semanas</.link>
    </p>

    <p :if={@entries == []} class="mt-8 text-base-content/70">
      {cond do
        @topic && @picked -> "Ningún vídeo de esa semana opina sobre #{spanish_topic(@topic)}."
        @topic -> "Todavía ningún vídeo opina sobre #{spanish_topic(@topic)}."
        @picked -> "No hay vídeos esa semana."
        true -> "Todavía no hay vídeos. Pega un enlace arriba para tener el primer resumen."
      end}
    </p>

    <ul id="videos" class="mt-4 divide-y divide-base-300">
      <li :for={{video, view} <- @entries} id={"video-#{video.id}"}>
        <.link
          navigate={~p"/admin/videos/#{video}"}
          class="group flex flex-col gap-4 py-5 sm:flex-row"
        >
          <img
            src={"https://i.ytimg.com/vi/#{video.youtube_id}/mqdefault.jpg"}
            alt=""
            loading="lazy"
            class="aspect-video w-full rounded-lg bg-base-200 object-cover sm:w-44 sm:self-start"
          />
          <div class="min-w-0 flex-1 space-y-1.5">
            <h2 class="font-semibold leading-snug group-hover:underline">
              {video.title || "youtu.be/#{video.youtube_id}"}
            </h2>
            <.meta video={video} />
            <.status video={video} />
            <%= if view do %>
              <.stances topic={view} />
              <p class="text-sm">{view.view}</p>
            <% else %>
              <p class="line-clamp-2 text-sm">{video.summary}</p>
              <div class="flex flex-wrap gap-x-6 gap-y-2 pt-1">
                <div :for={topic <- video.topics} class="flex items-center gap-2">
                  <span class="text-xs font-semibold whitespace-nowrap">{spanish_topic(topic.name)}</span>
                  <.stances topic={topic} />
                </div>
              </div>
            <% end %>
          </div>
        </.link>
      </li>
    </ul>
    """
  end
end
