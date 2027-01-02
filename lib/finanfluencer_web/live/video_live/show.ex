defmodule FinanfluencerWeb.VideoLive.Show do
  use FinanfluencerWeb, :live_view

  import FinanfluencerWeb.VideoComponents
  alias Finanfluencer.Videos

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    if connected?(socket), do: Videos.subscribe()
    admin? = socket.assigns.admin?
    video = if admin?, do: Videos.get_video!(id), else: Videos.get_done_video!(id)
    {:ok, socket |> assign(:home, if(admin?, do: ~p"/admin", else: ~p"/")) |> assign_video(video)}
  end

  @impl true
  def handle_event("retry", _params, %{assigns: %{admin?: true}} = socket) do
    {:noreply, assign_video(socket, Videos.retry_video(socket.assigns.video))}
  end

  def handle_event("delete", _params, %{assigns: %{admin?: true}} = socket) do
    Videos.delete_video(socket.assigns.video)
    {:noreply, push_navigate(socket, to: socket.assigns.home)}
  end

  @impl true
  def handle_info({:video_changed, id}, %{assigns: %{video: %{id: id}}} = socket) do
    case Videos.get_video(id) do
      nil -> {:noreply, push_navigate(socket, to: socket.assigns.home)}
      %{status: :done} = video -> {:noreply, assign_video(socket, video)}
      video when socket.assigns.admin? -> {:noreply, assign_video(socket, video)}
      # Visitors keep the summary they are reading while the video is done again.
      _ -> {:noreply, socket}
    end
  end

  def handle_info({:video_changed, _id}, socket), do: {:noreply, socket}

  defp assign_video(socket, video) do
    assign(socket, video: video, page_title: video.title || gettext("Vídeo nuevo"))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} admin?={@admin?} usage={@usage}>
      <.link navigate={@home} class="link text-sm">{if @admin?,
        do: gettext("Todos los vídeos"),
        else: gettext("Volver a la tabla")}</.link>

      <div class="mt-4 space-y-1">
        <h1 class="text-2xl font-bold leading-tight text-balance">
          {@video.title || "youtu.be/#{@video.youtube_id}"}
        </h1>
        <.meta video={@video} />
      </div>

      <div id="player" phx-update="ignore" class="mt-5">
        <iframe
          id="youtube-player"
          src={"https://www.youtube-nocookie.com/embed/#{@video.youtube_id}?enablejsapi=1"}
          title={gettext("Reproductor de vídeo")}
          allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
          referrerpolicy="strict-origin-when-cross-origin"
          class="aspect-video w-full max-w-4xl rounded-lg bg-base-200"
        ></iframe>
      </div>

      <div :if={@video.status != :done} class="mt-6 space-y-3" role="status">
        <.status video={@video} />
      </div>

      <div :if={@video.status == :done} class="mt-8 space-y-10">
        <p class="max-w-prose text-lg leading-relaxed">{@video.summary}</p>

        <section :if={@video.topics != []} aria-labelledby="topics-heading">
          <h2 id="topics-heading" class="text-xl font-bold">
            {gettext("Qué espera de cada activo")}
          </h2>
          <div class="mt-4 grid gap-4 sm:grid-cols-2">
            <div :for={topic <- @video.topics} class="rounded-lg border border-base-300 p-4">
              <div class="space-y-2">
                <h3 class="font-semibold">{topic_name(topic.name)}</h3>
                <.stances topic={topic} />
              </div>
              <p :if={topic.guest} class="mt-1 text-xs font-semibold">
                {gettext("Invitado: %{guest}", guest: topic.guest)}
              </p>
              <p class="mt-2 text-sm leading-relaxed">{topic.view}</p>
              <p class="mt-2"><.timestamp video={@video} seconds={topic.seconds} /></p>
            </div>
          </div>
        </section>

        <section aria-labelledby="points-heading">
          <h2 id="points-heading" class="text-xl font-bold">{gettext("Puntos principales")}</h2>
          <ol class="mt-4 space-y-6">
            <li
              :for={point <- @video.points}
              class="grid gap-x-4 gap-y-1 sm:grid-cols-[4.5rem_1fr]"
            >
              <.timestamp video={@video} seconds={point.seconds} />
              <div class="max-w-prose">
                <h3 class="font-semibold">{point.title}</h3>
                <p class="mt-1 leading-relaxed text-base-content/85">{point.detail}</p>
              </div>
            </li>
          </ol>
        </section>
      </div>

      <div
        :if={@admin? and @video.status in [:done, :failed]}
        class="mt-10 flex gap-2 border-t border-base-300 pt-4"
      >
        <button phx-click="retry" class="btn btn-sm">
          {if @video.status == :failed, do: gettext("Reintentar"), else: gettext("Resumir de nuevo")}
        </button>
        <button
          phx-click="delete"
          data-confirm={gettext("¿Borrar este vídeo y su resumen?")}
          class="btn btn-ghost btn-sm text-error"
        >
          {gettext("Borrar")}
        </button>
      </div>
    </Layouts.app>
    """
  end
end
