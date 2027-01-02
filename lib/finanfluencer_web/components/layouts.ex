defmodule FinanfluencerWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use FinanfluencerWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :admin?, :boolean, default: false, doc: "whether the page is part of the admin panel"

  attr :usage, :any, default: nil, doc: "the async usage of Claude, on the admin pages"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="relative border-b border-base-300">
      <div class="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-2 px-4 py-3 sm:px-6">
        <.link navigate={~p"/"} class="text-lg font-bold tracking-tight">Finanfluencer</.link>
        <div class="flex items-center gap-2 sm:gap-4">
          <.usage_bar :if={@usage} usage={@usage} />
          <.link
            :if={FinanfluencerWeb.Admin.open?()}
            id="admin-link"
            href={~p"/admin"}
            class={["btn btn-sm", @admin? && "max-sm:hidden"]}
          >
            Admin
          </.link>
          <.link
            :if={@admin? and FinanfluencerWeb.Admin.password?()}
            id="logout"
            href={~p"/admin/logout"}
            method="delete"
            aria-label={gettext("Cerrar sesión")}
            title={gettext("Cerrar sesión")}
            class="group btn btn-ghost btn-sm transition-colors hover:border-error/30 hover:bg-error/10 hover:text-error max-sm:btn-square"
          >
            <.icon
              name="hero-arrow-right-start-on-rectangle-mini"
              class="size-4 transition-transform group-hover:translate-x-0.5 motion-reduce:transition-none"
            />
            <span class="max-sm:hidden">{gettext("Cerrar sesión")}</span>
          </.link>
          <.locale_toggle />
          <.theme_toggle />
        </div>
      </div>
    </header>

    <main class="mx-auto max-w-6xl px-4 py-8 sm:px-6">
      {render_slot(@inner_block)}
    </main>

    <.flash_group flash={@flash} />
    """
  end

  defp usage_bar(assigns) do
    ~H"""
    <div id="claude-usage" class="group/usage text-sm sm:relative">
      <button
        type="button"
        aria-describedby="claude-usage-detail"
        class="flex cursor-help items-center gap-x-1.5 gap-y-1 rounded-md px-1.5 py-1 transition-colors hover:bg-base-200 max-sm:flex-col-reverse max-sm:text-xs"
      >
        <.icon name="hero-bolt-mini" class="size-4 text-base-content/70 max-sm:hidden" />
        <span class="sr-only">{gettext("Uso de Claude en la sesión de 5 horas:")}</span>
        <.async_result :let={usage} assign={@usage}>
          <:loading><span class="loading loading-spinner loading-xs"></span></:loading>
          <:failed>
            <span aria-hidden="true">–</span><span class="sr-only">{gettext("no disponible")}</span>
          </:failed>
          <span class="relative h-1.5 w-10 rounded-full bg-base-300 sm:h-2 sm:w-20" aria-hidden="true">
            <span
              class={[
                "absolute inset-y-0 left-0 rounded-full transition-[width]",
                if(usage.session.percent >= 90, do: "bg-error", else: "bg-primary")
              ]}
              style={"width: #{min(usage.session.percent, 100)}%"}
            ></span>
            <span
              class="absolute -inset-y-0.5 w-0.5 -translate-x-1/2 bg-base-content"
              style={"left: #{usage.limit}%"}
            ></span>
          </span>
          <span id="claude-usage-percent" class="font-semibold tabular-nums">
            {usage.session.percent} %
          </span>
        </.async_result>
      </button>
      <div
        id="claude-usage-detail"
        role="tooltip"
        class="pointer-events-none invisible absolute top-full right-0 z-40 mt-1 w-64 max-sm:inset-x-4 max-sm:w-auto rounded-lg border border-base-300 bg-base-100 p-3 opacity-0 shadow-lg transition-opacity group-focus-within/usage:visible group-focus-within/usage:opacity-100 group-hover/usage:visible group-hover/usage:opacity-100"
      >
        <p class="font-semibold">{gettext("Uso de tu plan de Claude")}</p>
        <.async_result :let={usage} assign={@usage}>
          <:loading>{gettext("Consultando...")}</:loading>
          <:failed>{gettext("No se ha podido consultar.")}</:failed>
          <dl class="mt-2 space-y-2">
            <div :for={
              {label, window} <- [
                {gettext("Sesión de 5 horas"), usage.session},
                {gettext("Semana"), usage.week}
              ]
            }>
              <dt class="flex justify-between">
                {label} <span class="font-semibold tabular-nums">{window.percent} %</span>
              </dt>
              <dd class="text-xs text-base-content/70">{renews(window.resets_at)}</dd>
            </div>
          </dl>
          <p class="mt-2 border-t border-base-300 pt-2 text-xs text-base-content/70">
            {gettext(
              "Los vídeos paran al %{limit} % de la sesión, en la marca de la barra. Se cambia en la pestaña de la cola.",
              limit: usage.limit
            )}
          </p>
        </.async_result>
      </div>
    </div>
    """
  end

  defp renews(resets_at) do
    minutes = DateTime.diff(resets_at, DateTime.utc_now(), :minute)

    cond do
      minutes <= 0 ->
        gettext("Ya se ha renovado")

      minutes < 60 ->
        gettext("Se renueva en %{time}", time: "#{minutes} min")

      minutes < 24 * 60 ->
        gettext("Se renueva en %{time}", time: "#{div(minutes, 60)} h #{rem(minutes, 60)} min")

      true ->
        gettext("Se renueva en %{time}",
          time: "#{div(minutes, 1440)} d #{minutes |> rem(1440) |> div(60)} h"
        )
    end
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("No hay conexión")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Intentando reconectar")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Algo ha fallado")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Intentando reconectar")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Switches the language between the one of the browser, Spanish and English.

  `FinanfluencerWeb.Locale` reads the choice, and root.html.heex marks it in <html>.
  """
  def locale_toggle(assigns) do
    ~H"""
    <div
      id="locale-toggle"
      role="group"
      aria-label={gettext("Idioma")}
      class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full"
    >
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[lang=es]_&]:left-1/3 [[lang=en]_&]:left-2/3 [[data-locale-source=system]_&]:!left-0" />

      <button
        class="relative flex size-8 cursor-pointer items-center justify-center"
        phx-click={JS.dispatch("phx:set-locale")}
        data-locale="system"
        aria-label={gettext("Idioma del navegador")}
        title={gettext("Idioma del navegador")}
      >
        <.icon name="hero-language-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        :for={{locale, name} <- [{"es", "Español"}, {"en", "English"}]}
        class="relative flex size-8 cursor-pointer items-center justify-center text-xs font-semibold uppercase opacity-75 hover:opacity-100"
        phx-click={JS.dispatch("phx:set-locale")}
        data-locale={locale}
        aria-label={name}
        title={name}
      >
        {locale}
      </button>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
