# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

# Topics to track in every video
config :finanfluencer, topics: ["Gold", "S&P 500", "Bitcoin", "Emerging markets"]

# Channels checked for new videos
config :finanfluencer,
  channels: [
    "@Misterpuertas",
    "@HectorChamizo",
    "channel/UCPQ2dheMajZPnIleYZHzblg",
    "channel/UCGBuHt_WnA9W9VlIE7FOowA"
  ]

config :finanfluencer,
  ecto_repos: [Finanfluencer.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :finanfluencer, FinanfluencerWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: FinanfluencerWeb.ErrorHTML, json: FinanfluencerWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Finanfluencer.PubSub,
  live_view: [signing_salt: "YmpUGhsw"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  finanfluencer: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.3",
  finanfluencer: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
