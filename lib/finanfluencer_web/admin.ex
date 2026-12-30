defmodule FinanfluencerWeb.Admin do
  @moduledoc """
  Tells pages whether they were opened through the password-protected `/admin` routes.
  It is set once on mount from the `live_session`, so a public page cannot gain it.
  """
  import Phoenix.Component, only: [assign: 3]

  def on_mount(mode, _params, _session, socket) when mode in [:admin, :public],
    do: {:cont, assign(socket, :admin?, mode == :admin)}
end
