defmodule Finanfluencer.Repo do
  use Ecto.Repo,
    otp_app: :finanfluencer,
    adapter: Ecto.Adapters.SQLite3
end
