defmodule FinanfluencerWeb.Admin do
  @moduledoc """
  The login of the `/admin` pages. It also tells pages whether they were opened through
  them, which is set once on mount from the `live_session`, so a public page cannot gain it.

  The `:auth` setting is the username and password, `:closed` to hide the pages, or nil to
  leave them open, as in development.
  """
  use FinanfluencerWeb, :verified_routes

  import Plug.Conn, except: [assign: 3]
  import Phoenix.Component, only: [assign: 2, assign: 3]
  require Phoenix.LiveView
  alias Finanfluencer.{ClaudeUsage, Settings}

  def on_mount(:public, _params, _session, socket),
    do: {:cont, socket |> assign(admin?: false, usage: nil) |> reload_when_outdated()}

  def on_mount(:admin, _params, session, socket) do
    if logged_in?(session["admin"]),
      do: {:cont, socket |> assign(:admin?, true) |> track_usage() |> reload_when_outdated()},
      else: {:halt, Phoenix.LiveView.redirect(socket, to: ~p"/admin/login")}
  end

  # The header of the admin pages shows the usage and the limit, which is part of the videos.
  # An open page never asks Claude on its own, as that spends the plan.
  defp track_usage(socket) do
    if Phoenix.LiveView.connected?(socket), do: ClaudeUsage.subscribe()

    socket
    |> load_usage()
    |> Phoenix.LiveView.attach_hook(:usage, :handle_info, fn
      :usage_changed, socket -> {:halt, load_usage(socket)}
      {:video_changed, nil}, socket -> {:cont, load_usage(socket)}
      _message, socket -> {:cont, socket}
    end)
  end

  defp load_usage(socket) do
    limit = Settings.get().session_limit

    Phoenix.LiveView.assign_async(socket, :usage, fn ->
      with {:ok, usage} <- ClaudeUsage.get(), do: {:ok, %{usage: Map.put(usage, :limit, limit)}}
    end)
  end

  # A tab left open during a deploy would show the new page with the old styles.
  defp reload_when_outdated(socket) do
    if Phoenix.LiveView.static_changed?(socket),
      do: Phoenix.LiveView.push_event(socket, "reload", %{}),
      else: socket
  end

  def hide_when_closed(conn, _opts) do
    if auth() == :closed, do: conn |> send_resp(404, "Not Found") |> halt(), else: conn
  end

  def require_login(conn, _opts) do
    if conn |> get_session(:admin) |> logged_in?(),
      do: conn,
      else: conn |> Phoenix.Controller.redirect(to: ~p"/admin/login") |> halt()
  end

  def open?, do: auth() != :closed

  def password?, do: is_list(auth())

  def valid_login?(username, password) do
    password?() and
      Plug.Crypto.secure_compare(username, auth()[:username]) and
      Plug.Crypto.secure_compare(password, auth()[:password])
  end

  def log_in(conn) do
    id = Base.url_encode64(:crypto.strong_rand_bytes(12))

    conn
    |> configure_session(renew: true)
    |> clear_session()
    |> put_session(:admin, fingerprint())
    |> put_session(:live_socket_id, "admin:#{id}")
  end

  @doc "Also closes the admin pages open in other tabs."
  def log_out(conn) do
    if id = get_session(conn, :live_socket_id),
      do: FinanfluencerWeb.Endpoint.broadcast(id, "disconnect", %{})

    conn |> configure_session(renew: true) |> clear_session()
  end

  defp logged_in?(saved) do
    case auth() do
      nil -> true
      :closed -> false
      _ -> is_binary(saved) and Plug.Crypto.secure_compare(saved, fingerprint())
    end
  end

  # Changing the password logs everyone out.
  defp fingerprint do
    key = FinanfluencerWeb.Endpoint.config(:secret_key_base)
    data = "#{auth()[:username]}:#{auth()[:password]}"
    :hmac |> :crypto.mac(:sha256, key, data) |> Base.encode64()
  end

  defp auth, do: Application.get_env(:finanfluencer, :auth)
end
