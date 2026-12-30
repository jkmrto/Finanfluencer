defmodule FinanfluencerWeb.AdminTest do
  use FinanfluencerWeb.ConnCase
  import Phoenix.LiveViewTest
  alias Finanfluencer.Videos

  @moduletag :capture_log

  setup do
    {:ok, video} = Videos.add_video("https://youtu.be/TL7I7KduGrk")
    %{video: video}
  end

  test "the public page only has the table", %{conn: conn, video: video} do
    Videos.process(video.id)
    {:ok, view, _} = live(conn, ~p"/")
    assert has_element?(view, "#outlook")
    for id <- ~w(#add-video #queue #videos), do: refute(has_element?(view, id))
  end

  test "public visitors can read a finished video but not change it", %{conn: conn, video: video} do
    assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/videos/#{video}") end

    Videos.process(video.id)
    {:ok, view, _} = live(conn, ~p"/videos/#{video}")
    refute has_element?(view, "button", "Delete")

    Process.flag(:trap_exit, true)
    catch_exit(render_click(view, "delete", %{}))
    assert Videos.get_video(video.id)
  end

  test "public visitors cannot add videos", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/")
    Process.flag(:trap_exit, true)
    catch_exit(render_click(view, "add", %{"url" => "https://youtu.be/bbbbbbbbbbb"}))
    assert [_] = Videos.list_videos()
  end

  test "the admin pages are closed when no password is set", %{conn: conn, video: video} do
    Application.put_env(:finanfluencer, :auth, :closed)
    on_exit(fn -> Application.delete_env(:finanfluencer, :auth) end)

    assert conn |> get(~p"/admin") |> response(404)
    assert conn |> get(~p"/admin/videos/#{video}") |> response(404)
    assert conn |> get(~p"/") |> html_response(200)
  end

  test "the admin pages ask for the password", %{conn: conn, video: video} do
    Application.put_env(:finanfluencer, :auth, username: "me", password: "secret")
    on_exit(fn -> Application.delete_env(:finanfluencer, :auth) end)

    assert conn |> get(~p"/admin") |> response(401)
    assert conn |> get(~p"/admin/videos/#{video}") |> response(401)
    assert conn |> get(~p"/admin/channels") |> response(401)
    assert conn |> get(~p"/") |> html_response(200)

    wrong = put_req_header(conn, "authorization", Plug.BasicAuth.encode_basic_auth("me", "no"))
    assert wrong |> get(~p"/admin") |> response(401)

    right =
      put_req_header(conn, "authorization", Plug.BasicAuth.encode_basic_auth("me", "secret"))

    assert right |> get(~p"/admin") |> html_response(200)
  end
end
