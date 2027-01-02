defmodule FinanfluencerWeb.Locale do
  @moduledoc """
  The language of the page. The switch in the header saves it in a cookie, and without one
  the page follows the browser.
  """
  import Plug.Conn

  @locales ~w(es en)

  def init(opts), do: opts

  def call(conn, _opts) do
    conn = fetch_cookies(conn)
    chosen = if conn.cookies["locale"] in @locales, do: conn.cookies["locale"]
    locale = chosen || from_browser(conn)
    Gettext.put_locale(FinanfluencerWeb.Gettext, locale)

    conn
    |> assign(:locale_source, if(chosen, do: "user", else: "system"))
    |> put_session(:locale, locale)
  end

  # A LiveView runs in its own process, which needs the language too.
  def on_mount(:default, _params, session, socket) do
    Gettext.put_locale(FinanfluencerWeb.Gettext, session["locale"] || "es")
    {:cont, socket}
  end

  # Such as "en-GB,en;q=0.9,es;q=0.8".
  defp from_browser(conn) do
    conn
    |> get_req_header("accept-language")
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.map(&parse/1)
    |> Enum.filter(fn {locale, quality} -> locale in @locales and quality > 0 end)
    |> Enum.max_by(&elem(&1, 1), fn -> {"es", 1.0} end)
    |> elem(0)
  end

  defp parse(language) do
    [tag | params] =
      language |> String.downcase() |> String.split(";") |> Enum.map(&String.trim/1)

    quality =
      with "q=" <> value <- List.first(params, "q=1"), {number, _} <- Float.parse(value) do
        number
      else
        _ -> 0.0
      end

    {tag |> String.split("-") |> hd(), quality}
  end
end
