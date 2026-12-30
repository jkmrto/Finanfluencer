defmodule FinanfluencerWeb.Router do
  use FinanfluencerWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {FinanfluencerWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", FinanfluencerWeb do
    pipe_through :browser

    live_session :public, on_mount: {FinanfluencerWeb.Admin, :public} do
      live "/", VideoLive.Index
      live "/videos/:id", VideoLive.Show
      live "/influencers/:channel", InfluencerLive
    end
  end

  scope "/admin", FinanfluencerWeb do
    pipe_through [:require_password, :browser]

    live_session :admin, on_mount: {FinanfluencerWeb.Admin, :admin} do
      live "/", VideoLive.Index
      live "/videos/:id", VideoLive.Show
      live "/channels", ChannelLive.Index
    end
  end

  defp require_password(conn, _opts) do
    case Application.get_env(:finanfluencer, :auth) do
      nil -> conn
      :closed -> conn |> send_resp(404, "Not Found") |> halt()
      auth -> Plug.BasicAuth.basic_auth(conn, auth)
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", FinanfluencerWeb do
  #   pipe_through :api
  # end
end
