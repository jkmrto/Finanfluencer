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

    live "/", VideoLive.Index
    live "/videos/:id", VideoLive.Show
    live "/influencers/:channel", InfluencerLive
  end

  # Other scopes may use custom stacks.
  # scope "/api", FinanfluencerWeb do
  #   pipe_through :api
  # end
end
