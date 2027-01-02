defmodule FinanfluencerWeb.Router do
  use FinanfluencerWeb, :router

  import FinanfluencerWeb.Admin, only: [hide_when_closed: 2, require_login: 2]

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {FinanfluencerWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug FinanfluencerWeb.Locale
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", FinanfluencerWeb do
    pipe_through :browser

    live_session :public,
      on_mount: [FinanfluencerWeb.Locale, {FinanfluencerWeb.Admin, :public}] do
      live "/", VideoLive.Index
      live "/videos/:id", VideoLive.Show
      live "/influencers/:channel", InfluencerLive
      live "/predictions", PredictionLive
      live "/ranking", RankingLive
    end
  end

  scope "/admin", FinanfluencerWeb do
    pipe_through [:hide_when_closed, :browser]

    get "/login", SessionController, :new
    post "/login", SessionController, :create
    delete "/logout", SessionController, :delete
  end

  scope "/admin", FinanfluencerWeb do
    pipe_through [:hide_when_closed, :browser, :require_login]

    live_session :admin, on_mount: [FinanfluencerWeb.Locale, {FinanfluencerWeb.Admin, :admin}] do
      live "/", VideoLive.Index
      live "/videos/:id", VideoLive.Show
      live "/channels", ChannelLive.Index
      live "/queue", QueueLive.Index
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", FinanfluencerWeb do
  #   pipe_through :api
  # end
end
