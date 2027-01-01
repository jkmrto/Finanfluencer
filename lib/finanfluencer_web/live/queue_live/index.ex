defmodule FinanfluencerWeb.QueueLive.Index do
  use FinanfluencerWeb, :live_view

  import FinanfluencerWeb.VideoComponents
  alias Finanfluencer.Videos

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Videos.subscribe()
    {:ok, socket |> assign(page_title: "Cola de procesamiento") |> load_queue()}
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
      paused?: Videos.paused?()
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} admin?={@admin?}>
      <.admin_tabs current={:queue} />

      <div lang="es">
        <h1 class="text-xl font-bold">Cola de procesamiento</h1>

        <p :if={@total == 0} id="queue-empty" class="mt-2 text-base-content/70">
          No queda ningún vídeo por procesar.
        </p>

        <div :if={@total > 0}>
          <p :if={@paused?} id="queue-paused" class="mt-2 text-sm">
            En pausa por un límite de uso. Se reintenta solo cada media hora.
          </p>
          <p :if={not @paused?} id="queue-current" class="mt-2 flex items-start gap-2 text-sm">
            <span class="loading loading-spinner loading-xs mt-0.5 shrink-0"></span>
            <span class="min-w-0 break-words">
              Procesando: {@current.title || "vídeo sin título todavía"}
            </span>
          </p>

          <div class="mt-4 max-w-3xl overflow-hidden rounded-lg border border-base-300">
            <table id="queue-table" class="w-full text-sm tabular-nums">
              <thead class="bg-base-200">
                <tr>
                  <th scope="col" class="px-3 py-2 text-left font-semibold">Influencer</th>
                  <th scope="col" class="px-3 py-2 text-right font-semibold">Nuevos</th>
                  <th scope="col" class="px-3 py-2 text-right font-semibold">Por rehacer</th>
                  <th scope="col" class="px-3 py-2 text-right font-semibold">Total</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-base-300">
                <tr :for={row <- @rows}>
                  <th scope="row" class="px-3 py-2 text-left font-normal break-words">
                    {row.channel || "Sin identificar todavía"}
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
            Los nuevos van primero. Los que se rehacen mantienen su resumen hasta tener el nuevo.
          </p>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
