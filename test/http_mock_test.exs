defmodule HttpMockTest do
  use ExUnit.Case, async: true

  setup do
    if Code.ensure_loaded?(Mox) do
      Mox.verify_on_exit!(self())
    end

    :ok
  end

  test "HTTP client mock implements both behaviours correctly" do
    # Set up the mock
    Mox.expect(WandererKills.Ingest.Http.Client.Mock, :get, fn url, headers, opts ->
      assert url == "https://example.com/test"
      assert headers == []
      assert opts == []
      {:ok, %{"status" => "success"}}
    end)

    Mox.expect(WandererKills.Ingest.Http.Client.Mock, :get_with_rate_limit, fn url, opts ->
      assert url == "https://example.com/rate-limited"
      assert opts == [timeout: 5000]
      {:ok, %{"rate_limited" => true}}
    end)

    Mox.expect(WandererKills.Ingest.Http.Client.Mock, :post, fn url, body, opts ->
      assert url == "https://example.com/post"
      assert body == %{"test" => "data"}
      assert opts == []
      {:ok, %{"posted" => true}}
    end)

    Mox.expect(WandererKills.Ingest.Http.Client.Mock, :build_zkb_request_opts, fn opts ->
      assert opts == [custom: true]
      [timeout: 30_000, recv_timeout: 30_000, custom: true]
    end)

    Mox.expect(WandererKills.Ingest.Http.Client.Mock, :build_esi_request_opts, fn opts ->
      assert opts == [custom: false]
      [timeout: 10_000, recv_timeout: 10_000, custom: false]
    end)

    Mox.expect(WandererKills.Ingest.Http.Client.Mock, :build_zkb_params, fn params ->
      assert params == [page: 1]
      [page: 1, no_items: true]
    end)

    Mox.expect(WandererKills.Ingest.Http.Client.Mock, :build_esi_params, fn params ->
      assert params == [datasource: "tranquility"]
      params
    end)

    # Call the mock functions to verify they work
    assert {:ok, %{"status" => "success"}} =
             WandererKills.Ingest.Http.Client.Mock.get("https://example.com/test", [], [])

    assert {:ok, %{"rate_limited" => true}} =
             WandererKills.Ingest.Http.Client.Mock.get_with_rate_limit(
               "https://example.com/rate-limited",
               timeout: 5000
             )

    assert {:ok, %{"posted" => true}} =
             WandererKills.Ingest.Http.Client.Mock.post(
               "https://example.com/post",
               %{"test" => "data"},
               []
             )

    assert [timeout: 30_000, recv_timeout: 30_000, custom: true] =
             WandererKills.Ingest.Http.Client.Mock.build_zkb_request_opts(custom: true)

    assert [timeout: 10_000, recv_timeout: 10_000, custom: false] =
             WandererKills.Ingest.Http.Client.Mock.build_esi_request_opts(custom: false)

    assert [page: 1, no_items: true] =
             WandererKills.Ingest.Http.Client.Mock.build_zkb_params(page: 1)

    assert [datasource: "tranquility"] =
             WandererKills.Ingest.Http.Client.Mock.build_esi_params(datasource: "tranquility")
  end
end
