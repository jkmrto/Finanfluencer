defmodule Mix.Tasks.Backup do
  @shortdoc "Copies the database to a dated file"
  @moduledoc """
  Usage: mix backup [folder]

  Writes to `backups/` by default. It is safe to run while the app is running.
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl true
  def run(args) do
    folder = List.first(args, "backups")
    File.mkdir_p!(folder)
    time = Calendar.strftime(NaiveDateTime.local_now(), "%Y-%m-%d-%H%M%S")
    path = Path.expand("finanfluencer-#{time}.db", folder)

    {:ok, _, _} =
      Ecto.Migrator.with_repo(Finanfluencer.Repo, & &1.query!("VACUUM INTO ?", [path]))

    Mix.shell().info("Saved #{path}")
  end
end
