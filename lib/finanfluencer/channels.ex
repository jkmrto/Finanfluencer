defmodule Finanfluencer.Channels do
  @moduledoc "Finds new videos about the tracked assets on the followed channels."

  alias Finanfluencer.Videos

  @asset ~r"\boro\b|\bgold\b|bitcoin|\bbtc\b|s&p|\bsp ?500|emergentes|\bchina\b"iu
  @market ~r"\bbolsas?\b|wall street|mercados?\b|\brally|correcci[oó]n|nasdaq|crash|desplome|ca[ií]das?\b|m[aá]ximos|bajista|alcista|volatilidad|recesi[oó]n|rebote"iu
  @other ~r"\b\d+ acciones|inmobiliari|vivienda"iu

  def check do
    Videos.retry_missing_captions()

    for channel <- Application.fetch_env!(:finanfluencer, :channels),
        {:ok, latest} <- [youtube().latest(channel)],
        video <- latest |> newer_than_known() |> Enum.reverse(),
        relevant?(video.title) do
      {:ok, video} = Videos.add_video("https://youtu.be/#{video.id}")
      video
    end
  end

  # Titles that only name single stocks or housing are left out unless they name an asset.
  def relevant?(title) do
    title = String.replace(title, ~r"\|\s*wall street\b.*$"iu, "")
    title =~ @asset or (title =~ @market and not (title =~ @other))
  end

  # The list is newest first. Older videos were already considered, even if left out.
  defp newer_than_known(latest) do
    known = latest |> Enum.map(& &1.id) |> Videos.known_youtube_ids()
    Enum.take_while(latest, &(&1.id not in known))
  end

  defp youtube, do: Application.get_env(:finanfluencer, :youtube, Finanfluencer.YouTube)
end
