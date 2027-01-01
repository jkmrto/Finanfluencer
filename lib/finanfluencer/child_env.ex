defmodule Finanfluencer.ChildEnv do
  @moduledoc "Keeps the secrets of the app away from the programs it runs."

  @allowed ~w(PATH HOME USER LANG TMPDIR UV_CACHE_DIR DISABLE_AUTOUPDATER)

  @doc "The `:env` option for `System.cmd/3` that removes every variable not needed."
  def only(extra \\ []) do
    for {name, _} <- System.get_env(), name not in @allowed, name not in extra, do: {name, nil}
  end
end
