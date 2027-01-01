defmodule FinanfluencerWeb.ChannelLiveTest do
  use FinanfluencerWeb.ConnCase
  import Phoenix.LiveViewTest
  alias Finanfluencer.Channels

  test "adds a channel, shows its videos being queued and stops following it", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/admin/channels")

    view |> form("#add-channel", url: "https://example.com", months: "3") |> render_submit()
    assert has_element?(view, "#channel-error")

    view |> form("#add-channel", url: "youtube.com/@new", months: "3") |> render_submit()
    refute has_element?(view, "#channel-error")
    channel = Enum.find(Channels.list_channels(), &(&1.path == "@new"))
    assert %{months: 3} = channel
    assert has_element?(view, "#channel-#{channel.id}", "Buscando")

    Channels.import_videos(channel.id)
    assert has_element?(view, "#channel-#{channel.id}", "New Channel")
    assert has_element?(view, "#queue-badge[data-state=busy]")

    view |> element("#channel-#{channel.id} button", "Dejar de seguir") |> render_click()
    refute has_element?(view, "#channel-#{channel.id}")
  end
end
