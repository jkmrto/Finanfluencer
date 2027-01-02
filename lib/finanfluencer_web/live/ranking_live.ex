defmodule FinanfluencerWeb.RankingLive do
  use FinanfluencerWeb, :live_view

  import FinanfluencerWeb.VideoComponents
  alias Finanfluencer.{Predictions, Prices, Videos}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Videos.subscribe()
      Prices.subscribe()
    end

    {:ok, socket |> assign(page_title: gettext("Quién acierta más")) |> load()}
  end

  @impl true
  def handle_info(_changed, socket), do: {:noreply, load(socket)}

  defp load(socket) do
    {ranked, rest} = Predictions.list() |> Predictions.ranking() |> Enum.split_with(& &1.ranked?)

    socket
    |> assign(ranked?: ranked != [], rest?: rest != [])
    |> stream(:ranked, Enum.with_index(ranked, 1),
      reset: true,
      dom_id: fn {_row, position} -> "ranked-#{position}" end
    )
    |> stream(:rest, Enum.with_index(rest, 1),
      reset: true,
      dom_id: fn {_row, index} -> "unranked-#{index}" end
    )
  end

  defp percent(count, total), do: round(count / total * 100)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.public_tabs current={:ranking} />

      <h1 class="text-xl font-bold">{gettext("Quién acierta más")}</h1>
      <p class="mt-1 max-w-prose text-sm text-base-content/70">
        {gettext(
          "Cada predicción de que un precio subirá o bajará se compara con lo que pasó: a los 3 meses las de corto plazo y al año las de largo."
        )}
      </p>

      <p :if={!@ranked?} id="ranking-empty" class="mt-8 text-base-content/70">
        {gettext("Todavía nadie tiene %{count} predicciones comprobadas.",
          count: Predictions.min_calls()
        )}
      </p>

      <ol id="ranking" phx-update="stream" class="mt-6 max-w-3xl space-y-3">
        <li
          :for={{id, {row, position}} <- @streams.ranked}
          id={id}
          class="rounded-lg border border-base-300 p-4"
        >
          <div class="flex items-baseline gap-3">
            <span class="text-lg font-bold text-base-content/60 tabular-nums">{position}</span>
            <h2 class="min-w-0 flex-1 font-semibold break-words">
              <.link navigate={~p"/influencers/#{row.channel}"} class="hover:underline">{row.channel}</.link>
            </h2>
            <span class="text-2xl font-bold tabular-nums">{percent(row.hits, row.total)} %</span>
          </div>
          <div class="relative mt-3 h-2 rounded-full bg-base-300" aria-hidden="true">
            <span
              class="absolute inset-y-0 left-0 rounded-full bg-primary"
              style={"width: #{percent(row.hits, row.total)}%"}
            ></span>
            <span
              class="absolute -inset-y-1 w-0.5 -translate-x-1/2 bg-base-content"
              style={"left: #{percent(row.always_up, row.total)}%"}
            ></span>
          </div>
          <div class="mt-3 flex flex-wrap justify-between gap-x-6 gap-y-1 text-sm">
            <.link
              navigate={
                ~p"/predictions?#{[channel: row.channel, kind: "direction", status: "checked"]}"
              }
              class="link"
            >
              {ngettext("1 acierto de %{total}", "%{count} aciertos de %{total}", row.hits,
                total: row.total
              )}
            </.link>
            <.link
              :if={row.targets > 0}
              navigate={~p"/predictions?#{[channel: row.channel, kind: "target", status: "checked"]}"}
              class="link"
            >
              {gettext("Precios exactos: %{hits} de %{total}",
                hits: row.targets_hit,
                total: row.targets
              )}
            </.link>
            <span class="text-base-content/70">
              {gettext("Diciendo siempre que sube: %{percent} %",
                percent: percent(row.always_up, row.total)
              )}
            </span>
          </div>
        </li>
      </ol>

      <section id="unranked" class={["mt-8 max-w-3xl", !@rest? && "hidden"]}>
        <h2 class="font-semibold">{gettext("Sin posición todavía")}</h2>
        <p class="mt-1 text-sm text-base-content/70">
          {gettext(
            "Hacen falta %{count} predicciones comprobadas. Con menos, el resultado puede ser suerte.",
            count: Predictions.min_calls()
          )}
        </p>
        <ul id="unranked-list" phx-update="stream" class="mt-2 divide-y divide-base-300 text-sm">
          <li
            :for={{id, {row, _index}} <- @streams.rest}
            id={id}
            class="flex flex-wrap justify-between gap-x-6 gap-y-1 py-2"
          >
            <.link navigate={~p"/predictions?#{[channel: row.channel]}"} class="link">{row.channel}</.link>
            <span class="text-base-content/70">
              <span :if={row.total > 0} class="font-semibold text-base-content">
                {ngettext("1 acierto de %{total}", "%{count} aciertos de %{total}", row.hits,
                  total: row.total
                )} ·
              </span>
              {ngettext("1 pendiente", "%{count} pendientes", row.open)}
            </span>
          </li>
        </ul>
      </section>

      <div class="mt-8 max-w-prose space-y-2 text-sm text-base-content/70">
        <p>
          {gettext(
            "La marca de la barra es lo que se habría acertado diciendo siempre que el precio sube. Quien no la supera no ha mejorado eso."
          )}
        </p>
        <p>
          {gettext(
            "Los precios exactos van aparte y no cambian la posición. Aciertan si el cierre llega a ese precio dentro del plazo, que es de un año si no dijo otro."
          )}
        </p>
        <p>
          {gettext(
            "Repetir lo mismo cuenta una sola vez hasta que se comprueba. No cuentan las opiniones neutrales, las de los invitados ni las de liquidez, que no tiene precio."
          )}
        </p>
        <p>
          {gettext(
            "Las opiniones las extrae una IA de los vídeos y puede equivocarse. Acertar en el pasado no garantiza acertar en el futuro, y esto no es un consejo de inversión."
          )}
        </p>
      </div>
    </Layouts.app>
    """
  end
end
