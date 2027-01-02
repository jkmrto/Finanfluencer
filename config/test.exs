import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :finanfluencer, Finanfluencer.Repo,
  database: Path.expand("../finanfluencer_test.db", __DIR__),
  pool_size: 5,
  pool: Ecto.Adapters.SQL.Sandbox

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :finanfluencer, FinanfluencerWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: Base.encode64(:crypto.strong_rand_bytes(48)),
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

config :finanfluencer,
  start_worker: false,
  update_prices: false,
  prices_req_options: [plug: {Req.Test, Finanfluencer.Prices}, retry: false],
  youtube: Finanfluencer.FakeYouTube,
  summarizer: Finanfluencer.FakeSummarizer
