defmodule Finanfluencer.ClaudeUsageTest do
  use ExUnit.Case, async: true
  alias Finanfluencer.ClaudeUsage

  test "reads the usage from Claude's events" do
    windows = %{
      "five_hour" => %{"utilization" => 0.24, "resetsAt" => 1_798_647_600},
      "seven_day" => %{"utilization" => 0.13, "resetsAt" => 1_799_064_000}
    }

    events = [
      %{"type" => "system"},
      %{"type" => "rate_limit_event", "rate_limit_info" => %{"unifiedWindows" => windows}},
      %{"type" => "result"}
    ]

    assert %{session: %{percent: 24, resets_at: ~U[2026-12-30 16:20:00Z]}, week: %{percent: 13}} =
             ClaudeUsage.from_events(events)

    assert ClaudeUsage.from_events([%{"type" => "result"}]) == nil
  end
end
