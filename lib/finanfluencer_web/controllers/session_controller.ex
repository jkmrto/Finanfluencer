defmodule FinanfluencerWeb.SessionController do
  use FinanfluencerWeb, :controller

  alias FinanfluencerWeb.Admin

  def new(conn, _params), do: render_form(conn, nil)

  def create(conn, %{"username" => username, "password" => password}) do
    if Admin.valid_login?(username, password) do
      conn |> Admin.log_in() |> redirect(to: ~p"/admin")
    else
      conn
      |> put_status(401)
      |> render_form(gettext("El usuario o la contraseña no son correctos."))
    end
  end

  def delete(conn, _params), do: conn |> Admin.log_out() |> redirect(to: ~p"/")

  defp render_form(conn, error),
    do: render(conn, :new, page_title: gettext("Entrar"), error: error)
end
