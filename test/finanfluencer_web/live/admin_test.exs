defmodule FinanfluencerWeb.AdminTest do
  use FinanfluencerWeb.ConnCase
  import Phoenix.LiveViewTest
  alias Finanfluencer.{ClaudeUsage, Videos}

  @moduletag :capture_log

  setup do
    {:ok, video} = Videos.add_video("https://youtu.be/TL7I7KduGrk")
    %{video: video}
  end

  test "the public page only has the table", %{conn: conn, video: video} do
    Videos.process(video.id)
    {:ok, view, _} = live(conn, ~p"/")
    assert has_element?(view, "#outlook")
    for id <- ~w(#add-video #claude-usage #videos), do: refute(has_element?(view, id))
    assert has_element?(view, "#admin-link")
  end

  test "visitors keep the summary while the video is done again", %{conn: conn, video: video} do
    Videos.process(video.id)
    {:ok, view, _} = live(conn, ~p"/videos/#{video}")

    video.id |> Videos.get_video!() |> Videos.retry_video()
    assert Videos.get_video!(video.id).status == :queued
    _ = :sys.get_state(view.pid)
    assert has_element?(view, "#topics-heading")
    refute has_element?(view, "[role=status]")
  end

  test "public visitors can read a finished video but not change it", %{conn: conn, video: video} do
    assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/videos/#{video}") end

    Videos.process(video.id)
    {:ok, view, _} = live(conn, ~p"/videos/#{video}")
    refute has_element?(view, "button", "Borrar")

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
    refute conn |> get(~p"/") |> html_response(200) =~ "admin-link"
  end

  describe "with a password" do
    setup do
      Application.put_env(:finanfluencer, :auth, username: "me", password: "secret")
      on_exit(fn -> Application.delete_env(:finanfluencer, :auth) end)
    end

    test "the admin pages ask for it", %{conn: conn, video: video} do
      for path <- [~p"/admin", ~p"/admin/videos/#{video}", ~p"/admin/channels"],
          do: assert(conn |> get(path) |> redirected_to() == ~p"/admin/login")

      assert conn |> get(~p"/") |> html_response(200)
      assert conn |> get(~p"/admin/login") |> html_response(200) =~ "login"

      wrong = post(conn, ~p"/admin/login", username: "me", password: "no")
      assert html_response(wrong, 401) =~ "login-error"
      assert wrong |> get(~p"/admin") |> redirected_to() == ~p"/admin/login"
    end

    test "logging out closes the open pages", %{conn: conn} do
      conn = post(conn, ~p"/admin/login", username: "me", password: "secret")
      assert redirected_to(conn) == ~p"/admin"

      {:ok, view, _} = live(conn, ~p"/admin")
      assert has_element?(view, "#logout")

      FinanfluencerWeb.Endpoint.subscribe(get_session(conn, :live_socket_id))
      conn = delete(conn, ~p"/admin/logout")
      assert_receive %{event: "disconnect"}
      assert conn |> get(~p"/admin") |> redirected_to() == ~p"/admin/login"
    end

    test "changing it logs everyone out", %{conn: conn} do
      conn = post(conn, ~p"/admin/login", username: "me", password: "secret")
      Application.put_env(:finanfluencer, :auth, username: "me", password: "new")
      assert conn |> get(~p"/admin") |> redirected_to() == ~p"/admin/login"
    end
  end

  test "retries the failed videos", %{conn: conn, video: video} do
    Videos.fail(video.id, "Claude: You've hit your 5-hour limit")
    {:ok, view, _} = live(conn, ~p"/admin/queue")
    view |> element("#retry-failed") |> render_click()
    refute has_element?(view, "#retry-failed")
    assert %{status: :queued, error: nil} = Videos.get_video(video.id)
  end

  test "every admin page shows the Claude usage in its header and keeps it up to date",
       %{conn: conn, video: video} do
    {:ok, usage} = Finanfluencer.FakeSummarizer.usage()
    on_exit(fn -> ClaudeUsage.put(usage) end)

    for path <- [~p"/admin", ~p"/admin/channels", ~p"/admin/queue", ~p"/admin/videos/#{video}"] do
      put_usage(usage)
      {:ok, view, _} = live(conn, path)
      render_async(view)
      assert has_element?(view, "#claude-usage-percent", "24 %")
      assert has_element?(view, "#claude-usage-detail", "13 %")

      put_usage(put_in(usage.session.percent, 50))
      render_async(view)
      assert has_element?(view, "#claude-usage-percent", "50 %")
    end
  end

  test "changes the usage limit and keeps it", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/admin/queue")
    view |> form("#settings-form", settings: %{session_limit: 40}) |> render_submit()
    assert Finanfluencer.Settings.get().session_limit == 40
    render_async(view)
    assert has_element?(view, "#claude-usage-detail", "40 %")

    view |> form("#settings-form", settings: %{session_limit: 101}) |> render_submit()
    assert has_element?(view, "#session-limit.input-error")
    assert Finanfluencer.Settings.get().session_limit == 40
  end

  test "the queue tab counts the pending videos of each influencer", %{conn: conn, video: video} do
    Videos.process(video.id)
    Videos.redo([video.id])

    for id <- ~w(aaaaaaaaaaa bbbbbbbbbbb),
        do: Videos.add_video("https://youtu.be/#{id}", %{channel: "Ana"})

    {:ok, view, _} = live(conn, ~p"/admin/queue")
    assert cells(view) == [["Ana", "2", "0", "2"], ["Test Channel", "0", "1", "1"]]

    for v <- Videos.list_unfinished(), do: Videos.process(v.id)
    _ = :sys.get_state(view.pid)
    assert has_element?(view, "#queue-empty")
  end

  test "a paused queue says why and can be resumed", %{conn: conn, video: video} do
    {:ok, usage} = Finanfluencer.FakeSummarizer.usage()
    on_exit(fn -> ClaudeUsage.put(usage) end)
    put_usage(put_in(usage.session.percent, 93))

    worker = start_supervised!(Videos.Worker)
    {:paused, timer} = :sys.get_state(worker)

    {:ok, view, _} = live(conn, ~p"/admin/queue")
    assert has_element?(view, "#queue-paused", "93 %")

    resume = fn ->
      view |> element("#resume-queue") |> render_click()
      # The first call waits for the retry to be queued, and the second for the video.
      _ = :sys.get_state(worker)
      state = :sys.get_state(worker)
      _ = :sys.get_state(view.pid)
      state
    end

    # Resuming reads the usage again, which is 24 %, and replaces the scheduled retry.
    Finanfluencer.Settings.update(%{session_limit: 20})
    assert {:paused, new_timer} = resume.()
    assert has_element?(view, "#queue-paused", "24 %")
    refute Process.read_timer(timer)
    assert Process.read_timer(new_timer)

    Finanfluencer.Settings.update(%{session_limit: 75})
    assert resume.() == :running
    assert has_element?(view, "#queue-empty")
    assert Videos.get_video(video.id).status == :done
  end

  test "doing videos again leaves part of the week free", %{video: video} do
    {:ok, usage} = Finanfluencer.FakeSummarizer.usage()
    on_exit(fn -> ClaudeUsage.put(usage) end)
    Videos.process(video.id)
    assert [%{price: 5000.0, deadline: nil}] = Videos.get_video!(video.id).targets
    assert Videos.redo_all() == 1

    put_usage(put_in(usage.week.percent, 70))
    assert Videos.process(video.id) == :paused
    assert %{redo: true, status: :done} = Videos.get_video!(video.id)

    {:ok, new} = Videos.add_video("https://youtu.be/aaaaaaaaaaa")
    assert %{status: :done} = Videos.process(new.id)

    put_usage(put_in(usage.week.percent, 69))
    assert %{redo: false, error: nil} = Videos.process(video.id)
  end

  # Reading it back waits until it is saved and announced.
  defp put_usage(usage) do
    ClaudeUsage.put(usage)
    {:ok, ^usage} = ClaudeUsage.get()
  end

  defp cells(view) do
    for row <-
          view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query("#queue-table tbody tr") do
      for cell <- LazyHTML.query(row, "th, td"), do: cell |> LazyHTML.text() |> String.trim()
    end
  end
end
