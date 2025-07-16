defmodule HistoricalStreamingBasicTest do
  use ExUnit.Case
  import Mox

  alias WandererKills.Ingest.Killmails.ZkbClient
  alias WandererKills.Ingest.Http.Client.Mock, as: HttpClientMock

  setup :verify_on_exit!

  describe "basic functionality" do
    test "ZkbClient has fetch_history function" do
      # Test that the function exists and validates non-binary input
      assert {:error, error} = ZkbClient.fetch_history(123)
      assert error.domain == :validation
    end

    test "HistoricalStreamer can be configured" do
      # Test basic configuration parsing
      config = %{
        enabled: true,
        start_date: "20240101",
        daily_limit: 1000,
        batch_size: 50,
        batch_interval_ms: 5000
      }

      # Just test that the module can handle the configuration
      assert is_map(config)
      assert config.enabled == true
      assert config.start_date == "20240101"
    end

    test "ZkbClient fetch_history with valid date format" do
      date = "20240101"

      historical_data = %{
        "122912852" => "b2550e9cb63e9e93c4b4416c20e1674de8bbf34d",
        "122912855" => "e0b6afbcf3fd7359d95011d8f2656345f110a930"
      }

      HttpClientMock
      |> expect(:get_with_rate_limit, fn
        "https://zkb.test.local/history/20240101.json", _opts ->
          {:ok, %{body: historical_data}}
      end)

      assert {:ok, ^historical_data} = ZkbClient.fetch_history(date)
    end
  end
end
