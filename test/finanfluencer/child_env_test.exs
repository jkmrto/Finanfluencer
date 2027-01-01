defmodule Finanfluencer.ChildEnvTest do
  use ExUnit.Case, async: true

  alias Finanfluencer.ChildEnv

  test "programs only receive the variables they need" do
    System.put_env("CHILD_ENV_TEST_SECRET", "secret")
    on_exit(fn -> System.delete_env("CHILD_ENV_TEST_SECRET") end)

    {output, 0} = System.cmd("env", [], env: ChildEnv.only())
    refute output =~ "CHILD_ENV_TEST_SECRET"
    assert output =~ "PATH="

    {output, 0} = System.cmd("env", [], env: ChildEnv.only(["CHILD_ENV_TEST_SECRET"]))
    assert output =~ "CHILD_ENV_TEST_SECRET=secret"
  end
end
