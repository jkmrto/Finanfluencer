defmodule FinanfluencerWeb.SessionHTML do
  use FinanfluencerWeb, :html

  def new(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.form
        for={%{}}
        id="login"
        action={~p"/admin/login"}
        lang="es"
        class="mx-auto mt-8 max-w-sm space-y-4"
      >
        <h1 class="text-xl font-bold">Entrar</h1>
        <p :if={@error} id="login-error" role="alert" class="text-sm text-error">{@error}</p>
        <label class="block">
          <span class="mb-1 block font-semibold">Usuario</span>
          <input type="text" name="username" autocomplete="username" required class="input w-full" />
        </label>
        <label class="block">
          <span class="mb-1 block font-semibold">Contraseña</span>
          <input
            type="password"
            name="password"
            autocomplete="current-password"
            required
            class="input w-full"
          />
        </label>
        <button class="btn btn-primary w-full">Entrar</button>
      </.form>
    </Layouts.app>
    """
  end
end
