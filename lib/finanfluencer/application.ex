defmodule Finanfluencer.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children =
      [
        FinanfluencerWeb.Telemetry,
        Finanfluencer.Repo,
        {Ecto.Migrator,
         repos: Application.fetch_env!(:finanfluencer, :ecto_repos), skip: skip_migrations?()},
        {DNSCluster, query: Application.get_env(:finanfluencer, :dns_cluster_query) || :ignore},
        {Phoenix.PubSub, name: Finanfluencer.PubSub},
        Finanfluencer.ClaudeUsage,
        # Start to serve requests, typically the last entry
        FinanfluencerWeb.Endpoint
      ] ++ worker() ++ checker() ++ prices()

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Finanfluencer.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    FinanfluencerWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp worker do
    if Application.get_env(:finanfluencer, :start_worker, true),
      do: [Finanfluencer.Videos.Worker, Finanfluencer.Channels.Importer],
      else: []
  end

  defp checker do
    if Application.get_env(:finanfluencer, :check_channels, false),
      do: [Finanfluencer.Channels.Checker],
      else: []
  end

  defp prices do
    if Application.get_env(:finanfluencer, :update_prices, true),
      do: [Finanfluencer.Prices.Updater],
      else: []
  end

  defp skip_migrations?() do
    # By default, sqlite migrations are run when using a release
    System.get_env("RELEASE_NAME") == nil
  end
end
