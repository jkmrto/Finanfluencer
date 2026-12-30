defmodule Finanfluencer.ChannelsTest do
  use Finanfluencer.DataCase
  alias Finanfluencer.{Channels, Videos}

  test "keeps only titles about the tracked assets or the market" do
    assert Channels.relevant?("El ORO rompe MÁXIMOS HISTÓRICOS | Wall Street 12-09-2025")
    assert Channels.relevant?("¿Puede seguir SUBIENDO la bolsa?")
    assert Channels.relevant?("Bitcoin entra en colapso")
    refute Channels.relevant?("Los ARANCELES no generan INFLACIÓN | Wall Street 12-06-2025")
    refute Channels.relevant?("3 acciones que van a explotar en bolsa")
    refute Channels.relevant?("Crisis de la vivienda: invertir en el mercado inmobiliario")
    refute Channels.relevant?("Cómo ahorrar tus primeros 100.000€")
  end

  test "adds the new related videos and stops at the first known one" do
    {:ok, _} = Videos.add_video("https://youtu.be/known000000")
    Channels.check()

    assert ["known000000", "goldnew0000"] =
             Videos.list_videos() |> Enum.sort_by(& &1.id) |> Enum.map(& &1.youtube_id)

    assert Channels.check() == []
  end

  test "a usage limit pauses the queue instead of failing the video" do
    {:ok, video} = Videos.add_video("https://youtu.be/ratelimited")
    assert Videos.process(video.id) == :paused
    assert Videos.get_video(video.id).status == :queued
    assert Videos.paused?()
  end
end
