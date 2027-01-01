defmodule FinanfluencerWeb.ChannelLive.Index do
  use FinanfluencerWeb, :live_view

  import FinanfluencerWeb.VideoComponents
  alias Finanfluencer.{Channels, ClaudeUsage, Settings, Videos}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Channels.subscribe()
      Videos.subscribe()
    end

    {:ok,
     socket
     |> assign(
       page_title: "Canales",
       url: "",
       months: "12",
       error: nil,
       settings: to_form(Settings.change(Settings.get()))
     )
     |> load_channels()
     |> load_usage()}
  end

  @impl true
  def handle_event("add", %{"url" => url, "months" => months}, socket) do
    case Channels.add_channel(url, String.to_integer(months)) do
      {:ok, _} -> {:noreply, socket |> assign(url: "", error: nil) |> load_channels()}
      {:error, message} -> {:noreply, assign(socket, url: url, months: months, error: message)}
    end
  end

  def handle_event("retry_failed", _params, socket) do
    Videos.retry_failed()
    {:noreply, load_channels(socket)}
  end

  def handle_event("save_settings", %{"settings" => attrs}, socket) do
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

  def handle_event("search", %{"id" => id}, socket) do
    channel = Enum.find(socket.assigns.channels, &(to_string(&1.id) == id))
    {:ok, _} = Channels.add_channel(channel.path, channel.months)
    {:noreply, load_channels(socket)}
  end

  def handle_event("delete", %{"id" => id}, socket) do
    Channels.delete_channel(id)
    {:noreply, load_channels(socket)}
  end

  @impl true
  def handle_info(_changed, socket), do: {:noreply, socket |> load_channels() |> load_usage()}

  defp load_usage(socket) do
    assign_async(socket, :usage, fn ->
      with {:ok, usage} <- ClaudeUsage.get(), do: {:ok, %{usage: usage}}
    end)
  end

  defp load_channels(socket) do
    videos = Videos.list_videos()

    assign(socket,
      channels: Channels.list_channels(),
      done: for(v <- videos, v.status == :done, do: v.channel) |> Enum.frequencies(),
      counts: Enum.frequencies_by(videos, & &1.status),
      paused?: Videos.paused?()
    )
  end

  defp period(1), do: "Último mes"
  defp period(3), do: "Últimos 3 meses"
  defp period(12), do: "Último año"

  defp videos(1), do: "1 vídeo"
  defp videos(count), do: "#{count} vídeos"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.admin_tabs current={:channels} />

      <div lang="es">
        <form id="add-channel" phx-submit="add">
          <label for="channel-url" class="mb-2 block font-semibold">Seguir un canal de YouTube</label>
          <div class="flex flex-col gap-2 sm:flex-row">
            <input
              type="text"
              inputmode="url"
              id="channel-url"
              name="url"
              value={@url}
              placeholder="https://www.youtube.com/@canal"
              autocomplete="off"
              required
              aria-describedby={if @error, do: "channel-error", else: "channel-help"}
              class={["input w-full sm:flex-1", @error && "input-error"]}
            />
            <select name="months" aria-label="Periodo" class="select w-full sm:w-44">
              <option
                :for={months <- Channels.periods()}
                value={months}
                selected={to_string(months) == @months}
              >
                {period(months)}
              </option>
            </select>
            <button class="btn btn-primary" phx-disable-with="Añadiendo...">Analizar</button>
          </div>
          <p :if={@error} id="channel-error" class="mt-2 text-sm text-error">{@error}</p>
          <p id="channel-help" class="mt-2 text-sm text-base-content/70">
            Se resume un vídeo por semana, sin contar tutoriales. Después, todos los nuevos.
            Un año son hasta 53 vídeos y puede agotar tu límite de Claude.
          </p>
        </form>

        <.queue counts={@counts} paused?={@paused?} usage={@usage} settings={@settings} />

        <h2 class="mt-10 text-xl font-bold">Canales que sigues</h2>
        <p :if={@channels == []} class="mt-4 text-base-content/70">Todavía no sigues ningún canal.</p>

        <ul id="channels" class="mt-2 divide-y divide-base-300">
          <li
            :for={channel <- @channels}
            id={"channel-#{channel.id}"}
            class="flex flex-col gap-3 py-4 sm:flex-row sm:items-center sm:justify-between"
          >
            <div class="min-w-0">
              <h3 class="font-semibold break-words">
                <.link
                  :if={@done[channel.name]}
                  navigate={~p"/influencers/#{channel.name}"}
                  class="hover:underline"
                >
                  {channel.name}
                </.link>
                <span :if={!@done[channel.name]}>{channel.name || channel.path}</span>
              </h3>
              <p class="text-sm text-base-content/70">
                {videos(Map.get(@done, channel.name, 0))} con resumen
                <span :if={channel.status == :ready && channel.added}>
                  · {videos(channel.added)} en la última búsqueda
                </span>
              </p>
              <p :if={channel.status == :searching} class="mt-1 flex items-center gap-2 text-sm">
                <span class="loading loading-spinner loading-xs"></span> Buscando vídeos...
              </p>
              <p :if={channel.status == :failed} class="mt-1 text-sm break-words text-error">
                {channel.error}
              </p>
            </div>
            <div class="flex shrink-0 gap-2">
              <button
                :if={channel.status == :failed}
                phx-click="search"
                phx-value-id={channel.id}
                class="btn btn-sm"
              >
                Reintentar
              </button>
              <button
                phx-click="delete"
                phx-value-id={channel.id}
                data-confirm="¿Dejar de seguir este canal? Sus vídeos se conservan."
                class="btn btn-ghost btn-sm text-error"
              >
                Dejar de seguir
              </button>
            </div>
          </li>
        </ul>
      </div>
    </Layouts.app>
    """
  end
end
