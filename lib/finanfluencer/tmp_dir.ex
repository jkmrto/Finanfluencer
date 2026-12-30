defmodule Finanfluencer.TmpDir do
  def with_dir(fun) do
    name = "finanfluencer-#{Base.url_encode64(:crypto.strong_rand_bytes(9))}"
    dir = Path.join(System.tmp_dir!(), name)
    File.mkdir_p!(dir)

    try do
      fun.(dir)
    after
      File.rm_rf!(dir)
    end
  end
end
