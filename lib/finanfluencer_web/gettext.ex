defmodule FinanfluencerWeb.Gettext do
  @moduledoc """
  The texts are written in Spanish in the code, and `priv/gettext/en` has them in English.
  After changing one, run `mix gettext.extract --merge` and translate what is new.
  """
  use Gettext.Backend, otp_app: :finanfluencer, default_locale: "es"
end
