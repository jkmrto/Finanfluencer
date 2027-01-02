defmodule FinanfluencerWeb.LocaleTest do
  use FinanfluencerWeb.ConnCase
  import Phoenix.LiveViewTest
  alias Finanfluencer.Videos

  defp html_tag(conn) do
    conn |> get(~p"/") |> html_response(200) |> LazyHTML.from_document() |> LazyHTML.query("html")
  end

  defp language(conn), do: conn |> html_tag() |> LazyHTML.attribute("lang")
  defp source(conn), do: conn |> html_tag() |> LazyHTML.attribute("data-locale-source")

  test "follows the browser by default", %{conn: conn} do
    for {header, locale} <- [
          {"en-GB,en;q=0.9,es;q=0.8", "en"},
          {"es-ES,es;q=0.9,en;q=0.8", "es"},
          {"fr,es;q=0.3,en;q=0.7", "en"},
          {"en;q=0,de", "es"},
          {"fr", "es"},
          {";;q=,", "es"}
        ] do
      conn = put_req_header(conn, "accept-language", header)
      assert {header, language(conn)} == {header, [locale]}
      assert source(conn) == ["system"]
    end

    assert language(conn) == ["es"]
  end

  test "the chosen language wins over the browser", %{conn: conn} do
    conn = conn |> put_req_header("accept-language", "en") |> put_req_cookie("locale", "es")
    assert language(conn) == ["es"]
    assert source(conn) == ["user"]
  end

  test "ignores a language that does not exist", %{conn: conn} do
    conn = put_req_cookie(conn, "locale", "xx")
    assert language(conn) == ["es"]
    assert source(conn) == ["system"]
  end

  test "connected pages and their errors are in the chosen language", %{conn: conn} do
    {:ok, video} = Videos.add_video("https://youtu.be/TL7I7KduGrk")
    Videos.process(video.id)
    conn = put_req_cookie(conn, "locale", "en")

    {:ok, view, _} = live(conn, ~p"/admin")
    assert has_element?(view, "#locale-toggle button[data-locale=en]")
    assert has_element?(view, "#outlook-heading", "What they expect")
    assert has_element?(view, "#outlook th", "Gold")

    view |> form("#add-video", url: "https://example.com") |> render_submit()
    assert has_element?(view, "#url-error", "not a link to a YouTube video")
  end

  test "the headlines are in the language of the page", %{conn: conn} do
    {:ok, video} = Videos.add_video("https://youtu.be/TL7I7KduGrk")
    Videos.process(video.id)

    for {locale, headline} <- [{"es", "Subirá un 10 %"}, {"en", "Up 10% by June"}] do
      {:ok, view, _} = conn |> put_req_cookie("locale", locale) |> live(~p"/")
      assert has_element?(view, "#outlook td", headline)
    end
  end

  test "translates old headlines once, keeping the rest of the view", %{conn: conn} do
    {:ok, video} = Videos.add_video("https://youtu.be/TL7I7KduGrk")
    %{topics: [topic]} = video = Videos.process(video.id)

    video
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.put_embed(:topics, [%{topic | headline_en: nil}])
    |> Finanfluencer.Repo.update!()

    {:ok, view, _} = conn |> put_req_cookie("locale", "en") |> live(~p"/")
    assert has_element?(view, "#outlook td", "Subirá un 10 %")

    assert Videos.translate_headlines() == {:ok, 1}
    assert [translated] = Videos.get_video!(video.id).topics
    assert translated == %{topic | headline_en: "EN Subirá un 10 %"}
    _ = :sys.get_state(view.pid)
    assert has_element?(view, "#outlook td", "EN Subirá un 10 %")

    assert Videos.translate_headlines() == {:ok, 0}
  end

  test "the login page is in the chosen language", %{conn: conn} do
    conn = conn |> put_req_cookie("locale", "en") |> get(~p"/admin/login")
    assert html_response(conn, 200) =~ "Password"
  end

  # A text without a translation would show up in Spanish.
  test "every text is in English" do
    po = Expo.PO.parse_file!("priv/gettext/en/LC_MESSAGES/default.po")

    for message <- po.messages do
      # Gettext guesses these from similar texts, so they need a check.
      refute Expo.Message.has_flag?(message, "fuzzy"), inspect(message.msgid)
      texts = if is_map(message.msgstr), do: Map.values(message.msgstr), else: [message.msgstr]
      for text <- texts, do: assert(IO.iodata_to_binary(text) != "", inspect(message.msgid))
    end
  end
end
