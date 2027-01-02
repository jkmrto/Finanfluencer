defmodule FinanfluencerWeb.QueueLive.Index do
  use FinanfluencerWeb, :live_view

  import FinanfluencerWeb.VideoComponents
  alias Finanfluencer.{Settings, Videos}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Videos.subscribe()

    {:ok,
     socket
     |> assign(
       page_title: gettext("Cola de procesamiento"),
       settings: to_form(Settings.change(Settings.get()))
     )
     |> load_queue()}
  end

  @impl true
  def handle_event("retry_failed", _params, socket) do
    Videos.retry_failed()
    {:noreply, load_queue(socket)}
  end

  def handle_event("save_settings", %{"settings" => attrs}, socket) do
    case Videos.update_settings(attrs) do
      {:ok, settings} ->
        {:noreply,
         socket
         |> assign(settings: to_form(Settings.change(settings)))
         |> put_flash(:info, gettext("Límite guardado"))}

      {:error, changeset} ->
        {:noreply, assign(socket, settings: to_form(changeset))}
    end
  end

  def handle_event("resume", _params, socket) do
    Videos.resume()

    message =
      gettext("Reintentando ahora. Si el límite sigue superado, la cola volverá a la pausa.")

    {:noreply, put_flash(socket, :info, message)}
  end

  @impl true
  def handle_info({:video_changed, _id}, socket), do: {:noreply, load_queue(socket)}

  defp load_queue(socket) do
    videos = Videos.list_unfinished()

    rows =
      videos
      |> Enum.group_by(& &1.channel)
      |> Enum.map(fn {channel, videos} ->
        redo = Enum.count(videos, & &1.redo)
        %{channel: channel, new: length(videos) - redo, redo: redo, total: length(videos)}
      end)
      |> Enum.sort_by(&{-&1.total, &1.channel})

    assign(socket,
      rows: rows,
      new: rows |> Enum.map(& &1.new) |> Enum.sum(),
      redo: rows |> Enum.map(& &1.redo) |> Enum.sum(),
      total: length(videos),
      current: List.first(videos),
      pause_reason: Enum.find_value(videos, & &1.error),
      queue: Videos.queue_state(),
      failed: Videos.list_failed()
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} admin?={@admin?} usage={@usage}>
      <.admin_tabs current={:queue} queue={@queue} />

      <div>
        <h1 class="text-xl font-bold">{gettext("Cola de procesamiento")}</h1>

        <p :if={@total == 0} id="queue-empty" class="mt-2 text-base-content/70">
          {gettext("No queda ningún vídeo por procesar.")}
        </p>

        <div :if={@total > 0}>
          <div
            :if={elem(@queue, 0) == :paused}
            id="queue-paused"
            class="mt-3 flex max-w-3xl flex-wrap items-center justify-between gap-x-6 gap-y-3 rounded-lg border border-base-300 bg-base-200 p-3 text-sm"
          >
            <div class="min-w-0 break-words">
              <p class="font-semibold">{gettext("En pausa")}</p>
              <p>{@pause_reason && translate_error({@pause_reason, []})}</p>
              <p class="mt-1 text-base-content/70">
                {gettext("Se reintenta solo cada media hora. El límite se cambia más abajo.")}
              </p>
            </div>
            <button
              id="resume-queue"
              phx-click="resume"
              phx-disable-with={gettext("Reanudando...")}
              class="btn btn-sm btn-primary"
            >
              <.icon name="hero-play-mini" class="size-4" /> {gettext("Reanudar ahora")}
            </button>
          </div>
          <p
            :if={elem(@queue, 0) == :busy}
            id="queue-current"
            class="mt-2 flex items-start gap-2 text-sm"
          >
            <span class="loading loading-spinner loading-xs mt-0.5 shrink-0"></span>
            <span class="min-w-0 break-words">
              {gettext("Procesando")}: {@current.title || gettext("vídeo sin título todavía")}
            </span>
          </p>

          <div class="mt-4 max-w-3xl overflow-hidden rounded-lg border border-base-300">
            <table id="queue-table" class="w-full text-sm tabular-nums">
              <thead class="bg-base-200">
                <tr>
                  <th scope="col" class="px-3 py-2 text-left font-semibold">Influencer</th>
                  <th scope="col" class="px-3 py-2 text-right font-semibold">{gettext("Nuevos")}</th>
                  <th scope="col" class="px-3 py-2 text-right font-semibold">
                    {gettext("Por rehacer")}
                  </th>
                  <th scope="col" class="px-3 py-2 text-right font-semibold">Total</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-base-300">
                <tr :for={row <- @rows}>
                  <th scope="row" class="px-3 py-2 text-left font-normal break-words">
                    {row.channel || gettext("Sin identificar todavía")}
                  </th>
                  <td class="px-3 py-2 text-right">{row.new}</td>
                  <td class="px-3 py-2 text-right">{row.redo}</td>
                  <td class="px-3 py-2 text-right font-semibold">{row.total}</td>
                </tr>
              </tbody>
              <tfoot class="border-t border-base-300 bg-base-200 font-semibold">
                <tr>
                  <th scope="row" class="px-3 py-2 text-left">Total</th>
                  <td class="px-3 py-2 text-right">{@new}</td>
                  <td class="px-3 py-2 text-right">{@redo}</td>
                  <td class="px-3 py-2 text-right">{@total}</td>
                </tr>
              </tfoot>
            </table>
          </div>
          <p class="mt-3 text-sm text-base-content/70">
            {gettext(
              "Los nuevos van primero. Los que se rehacen mantienen su resumen hasta tener el nuevo."
            )}
          </p>
        </div>

        <section :if={@failed != []} id="failed" class="mt-10 max-w-3xl">
          <div class="flex items-center justify-between gap-4">
            <h2 class="font-semibold text-error">
              {ngettext("1 vídeo ha fallado", "%{count} vídeos han fallado", length(@failed))}
            </h2>
            <button
              id="retry-failed"
              phx-click="retry_failed"
              data-confirm={
                gettext(
                  "Se resumirán de nuevo con tu plan de Claude, que puede llegar a su límite. ¿Continuar?"
                )
              }
              class="btn btn-sm"
            >
              {gettext("Reintentar")}
            </button>
          </div>
          <ul class="mt-2 divide-y divide-base-300 text-sm">
            <li :for={video <- @failed} class="py-2">
              <.link navigate={~p"/admin/videos/#{video}"} class="font-medium hover:underline">
                {video.title || "youtu.be/#{video.youtube_id}"}
              </.link>
              <p class="break-words text-base-content/70">{translate_error({video.error, []})}</p>
            </li>
          </ul>
        </section>

        <.limit_form settings={@settings} />
      </div>
    </Layouts.app>
    """
  end
end
