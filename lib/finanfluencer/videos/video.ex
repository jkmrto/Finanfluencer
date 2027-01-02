defmodule Finanfluencer.Videos.Video do
  use Ecto.Schema
  import Ecto.Changeset

  schema "videos" do
    field :youtube_id, :string
    field :status, Ecto.Enum, values: [:queued, :processing, :done, :failed], default: :queued
    field :error, :string
    # Summarized again when nothing else is queued. Until then, the old summary stays.
    field :redo, :boolean, default: false
    field :title, :string
    field :channel, :string
    field :duration, :integer
    field :published_on, :date
    field :summary, :string
    # Large, so only loaded when a query selects them.
    field :description, :string, load_in_query: false
    field :transcript, :string, load_in_query: false

    embeds_many :points, Point, primary_key: false, on_replace: :delete do
      field :title, :string
      field :detail, :string
      field :seconds, :integer
    end

    embeds_many :topics, Topic, primary_key: false, on_replace: :delete do
      field :name, :string
      field :short_term, Ecto.Enum, values: [:bullish, :bearish, :neutral, :not_stated]
      field :long_term, Ecto.Enum, values: [:bullish, :bearish, :neutral, :not_stated]
      field :headline, :string
      field :headline_en, :string
      field :guest, :string
      field :view, :string
      field :seconds, :integer
    end

    # Exact prices that the speaker expects an asset to reach.
    embeds_many :targets, Target, primary_key: false, on_replace: :delete do
      field :topic, :string
      field :price, :float
      field :deadline, :date
      field :statement, :string
      field :statement_en, :string
      field :guest, :string
      field :seconds, :integer
    end

    timestamps(type: :utc_datetime)
  end

  @doc "Whether the speaker gives an opinion for at least one period."
  def opinion?(topic), do: {topic.short_term, topic.long_term} != {:not_stated, :not_stated}

  def changeset(video, attrs) do
    video
    |> cast(attrs, [
      :status,
      :error,
      :redo,
      :title,
      :channel,
      :duration,
      :published_on,
      :summary,
      :description,
      :transcript
    ])
    |> cast_embed(:points, with: &point_changeset/2)
    |> cast_embed(:topics, with: &topic_changeset/2)
    |> cast_embed(:targets, with: &target_changeset/2)
  end

  defp target_changeset(target, attrs) do
    target
    |> cast(attrs, [:topic, :price, :deadline, :statement, :statement_en, :guest, :seconds])
    |> validate_required([:topic, :price, :statement, :seconds])
  end

  defp point_changeset(point, attrs) do
    point
    |> cast(attrs, [:title, :detail, :seconds])
    |> validate_required([:title, :detail, :seconds])
  end

  defp topic_changeset(topic, attrs) do
    topic
    |> cast(attrs, [
      :name,
      :short_term,
      :long_term,
      :headline,
      :headline_en,
      :guest,
      :view,
      :seconds
    ])
    |> validate_required([:name, :short_term, :long_term, :view, :seconds])
  end
end
