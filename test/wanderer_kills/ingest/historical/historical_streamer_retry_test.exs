defmodule WandererKills.Ingest.Historical.HistoricalStreamerRetryTest do
  use WandererKills.DataCase, async: false
  import Mox

  alias WandererKills.Ingest.Historical.HistoricalStreamer
  alias WandererKills.Ingest.Http.Client.Mock, as: HttpClientMock

  @moduletag :capture_log

  setup do
    # Set up mox for cross-process calls
    set_mox_global()

    # Configure with custom retry settings
    test_config = %{
      enabled: true,
      start_date: "20240101",
      daily_limit: 10,
      batch_size: 5,
      batch_interval_ms: 100,
      max_retries: 2,
      retry_delay_ms: 50
    }

    Application.put_env(:wanderer_kills, :historical_streaming, test_config)

    on_exit(fn ->
      Application.delete_env(:wanderer_kills, :historical_streaming)
    end)

    %{config: test_config}
  end

  describe "retry configuration" do
    test "respects max_retries configuration on fetch failures" do
      # Set up expectations - it should try 3 times total (1 initial + 2 retries)
      HttpClientMock
      |> expect(:get_with_rate_limit, 3, fn
        "https://zkb.test.local/history/20240101.json", [timeout: 1000] ->
          {:error, :timeout}
      end)

      {:ok, pid} = HistoricalStreamer.start_link([])

      # Wait for retries to happen
      Process.sleep(200)

      # Should still be alive after retries
      assert Process.alive?(pid)

      GenServer.stop(pid)
    end

    test "uses configured retry_delay_ms between attempts" do
      test_pid = self()
      call_times = []

      HttpClientMock
      |> expect(:get_with_rate_limit, 3, fn
        "https://zkb.test.local/history/20240101.json", [timeout: 1000] ->
          send(test_pid, {:fetch_attempted, System.monotonic_time(:millisecond)})
          {:error, :network_error}
      end)

      {:ok, pid} = HistoricalStreamer.start_link([])

      # Collect the timing of attempts
      call_times =
        Enum.map(1..3, fn _ ->
          receive do
            {:fetch_attempted, time} -> time
          after
            1000 -> nil
          end
        end)
        |> Enum.reject(&is_nil/1)

      # Verify we got 3 attempts
      assert length(call_times) == 3

      # Check delays between attempts (should be around 50ms)
      if length(call_times) >= 2 do
        [time1, time2 | _] = call_times
        delay = time2 - time1
        # Allow some variance (30-70ms)
        assert delay >= 30 and delay <= 70, "Delay was #{delay}ms, expected ~50ms"
      end

      GenServer.stop(pid)
    end

    test "advances to next day after max retries exceeded" do
      historical_data_day1 = %{}

      historical_data_day2 = %{
        "123456" => "hash123"
      }

      # Expect 3 failures for day 1, then success for day 2
      HttpClientMock
      |> expect(:get_with_rate_limit, fn
        "https://zkb.test.local/history/20240101.json", [timeout: 1000] ->
          {:error, :server_error}
      end)
      |> expect(:get_with_rate_limit, fn
        "https://zkb.test.local/history/20240101.json", [timeout: 1000] ->
          {:error, :server_error}
      end)
      |> expect(:get_with_rate_limit, fn
        "https://zkb.test.local/history/20240101.json", [timeout: 1000] ->
          {:error, :server_error}
      end)
      |> expect(:get_with_rate_limit, fn
        "https://zkb.test.local/history/20240102.json", [timeout: 1000] ->
          {:ok, %{body: historical_data_day2}}
      end)

      {:ok, pid} = HistoricalStreamer.start_link([])

      # Wait for retries and advancement
      Process.sleep(300)

      # Check status - should have moved to day 2
      status = HistoricalStreamer.status()
      assert status.current_date >= ~D[2024-01-02]

      GenServer.stop(pid)
    end
  end
end
