defmodule WandererKills.TestHelpers do
  @moduledoc """
  Consolidated test helper module providing common utilities for tests.

  This module merges functionality from:
  - General helpers
  - Cache helpers
  - ETS helpers
  - Data helpers (basic utilities)
  """

  import ExUnit.Assertions, only: [assert: 2]

  alias WandererKills.TestFactory

  # ============================================================================
  # Cache Helpers
  # ============================================================================

  @doc """
  Clears all caches used in the application.
  """
  def clear_all_caches do
    # Clear Cachex cache
    case Process.whereis(:wanderer_cache) do
      nil ->
        :ok

      _pid ->
        Cachex.clear(:wanderer_cache)
        :ok
    end

    # Clear any ETS tables if they exist
    clear_ets_tables()
  end

  @doc """
  Clears a specific cache namespace.
  """
  def clear_cache_namespace(namespace) do
    case Process.whereis(:wanderer_cache) do
      nil ->
        :ok

      _pid ->
        # Get all keys for the namespace and delete them
        stream = Cachex.stream(:wanderer_cache, [])

        stream
        |> Stream.filter(fn {key, _} -> String.starts_with?(key, "#{namespace}:") end)
        |> Stream.each(fn {key, _} -> Cachex.del(:wanderer_cache, key) end)
        |> Stream.run()

        :ok
    end
  end

  # ============================================================================
  # ETS Helpers
  # ============================================================================

  @doc """
  Clears all ETS tables used by the application.
  """
  def clear_ets_tables do
    tables = [
      :killmails,
      :system_killmails,
      :system_kill_counts,
      :system_fetch_timestamps,
      :killmail_events,
      :client_offsets,
      :counters,
      :character_subscriptions,
      :system_subscriptions,
      :ship_types
    ]

    Enum.each(tables, &clear_ets_table/1)
  end

  defp clear_ets_table(table_name) do
    case :ets.whereis(table_name) do
      :undefined ->
        :ok

      _tid ->
        :ets.delete_all_objects(table_name)
        :ok
    end
  rescue
    _ -> :ok
  end

  @doc """
  Waits for an ETS table to exist, useful in async tests.
  """
  def wait_for_ets_table(table_name, timeout \\ 1000) do
    deadline = System.monotonic_time(:millisecond) + timeout

    Stream.repeatedly(fn ->
      case :ets.whereis(table_name) do
        :undefined ->
          Process.sleep(10)
          :retry

        tid ->
          {:ok, tid}
      end
    end)
    |> Stream.take_while(fn
      :retry -> System.monotonic_time(:millisecond) < deadline
      _ -> false
    end)
    |> Enum.reduce(:retry, fn
      {:ok, tid}, _ -> {:ok, tid}
      :retry, _ -> :retry
    end)
    |> case do
      {:ok, tid} -> {:ok, tid}
      :retry -> {:error, :timeout}
    end
  end

  # ============================================================================
  # Mock Setup
  # ============================================================================

  @doc """
  Sets up common mocks for testing.
  """
  def setup_mocks do
    # HTTP client mocks - simple default implementations
    Mox.stub(WandererKills.Ingest.Http.Client.Mock, :get, fn _url, _headers, _opts ->
      {:ok, %{"data" => "mock_response"}}
    end)

    Mox.stub(WandererKills.Ingest.Http.Client.Mock, :get_with_rate_limit, fn _url, _opts ->
      {:ok, %{"data" => "mock_response"}}
    end)

    Mox.stub(WandererKills.Ingest.Http.Client.Mock, :post, fn _url, _body, _opts ->
      {:ok, %{"data" => "mock_response"}}
    end)

    # ESI client mocks - simple default implementations
    Mox.stub(EsiClientMock, :get_character, fn _character_id ->
      {:ok, %{"name" => "Test Character"}}
    end)

    Mox.stub(EsiClientMock, :get_ship_type, fn _ship_type_id ->
      {:ok, %{"name" => "Test Ship", "group_id" => 25}}
    end)

    :ok
  end

  @doc """
  Sets up a specific mock expectation.
  """
  def expect_mock(mock_module, function_name, return_value) do
    Mox.expect(mock_module, function_name, fn _ -> return_value end)
  end

  def expect_mock(mock_module, function_name, arity, return_value) do
    case arity do
      0 -> Mox.expect(mock_module, function_name, fn -> return_value end)
      1 -> Mox.expect(mock_module, function_name, fn _ -> return_value end)
      2 -> Mox.expect(mock_module, function_name, fn _, _ -> return_value end)
      3 -> Mox.expect(mock_module, function_name, fn _, _, _ -> return_value end)
      4 -> Mox.expect(mock_module, function_name, fn _, _, _, _ -> return_value end)
      5 -> Mox.expect(mock_module, function_name, fn _, _, _, _, _ -> return_value end)
      _ -> raise ArgumentError, "expect_mock/4 only supports arities 0-5"
    end
  end

  # ============================================================================
  # Data Generation Helpers
  # ============================================================================

  @doc """
  Generates a random system ID.
  """
  def random_system_id, do: TestFactory.random_system_id()

  @doc """
  Generates a random character ID.
  """
  def random_character_id, do: TestFactory.random_character_id()

  @doc """
  Generates a random killmail ID.
  """
  def random_killmail_id, do: TestFactory.random_killmail_id()

  @doc """
  Creates a test killmail with the given ID.
  """
  def create_test_killmail(id \\ nil) do
    TestFactory.build_killmail(id || random_killmail_id())
  end

  @doc """
  Creates multiple test killmails.
  """
  def create_test_killmails(count) do
    Enum.map(1..count, fn _ -> create_test_killmail() end)
  end

  @doc """
  Generates test data of specified type.
  """
  def generate_test_data(:killmail, killmail_id) do
    TestFactory.build_killmail(killmail_id)
  end

  def generate_test_data(:system_killmail, system_id) do
    [
      TestFactory.build_killmail(random_killmail_id(), %{solar_system_id: system_id}),
      TestFactory.build_killmail(random_killmail_id(), %{solar_system_id: system_id})
    ]
  end

  # ============================================================================
  # Process Helpers
  # ============================================================================

  @doc """
  Waits for a GenServer to be registered with a given name.
  """
  def wait_for_process(name, timeout \\ 1000) do
    deadline = System.monotonic_time(:millisecond) + timeout

    Stream.repeatedly(fn ->
      case Process.whereis(name) do
        nil ->
          Process.sleep(10)
          :retry

        pid ->
          {:ok, pid}
      end
    end)
    |> Stream.take_while(fn
      :retry -> System.monotonic_time(:millisecond) < deadline
      _ -> false
    end)
    |> Enum.reduce(:retry, fn
      {:ok, pid}, _ -> {:ok, pid}
      :retry, _ -> :retry
    end)
    |> case do
      {:ok, pid} -> {:ok, pid}
      :retry -> {:error, :timeout}
    end
  end

  @doc """
  Ensures a process is stopped if it exists.
  """
  def ensure_process_stopped(name) do
    case Process.whereis(name) do
      nil ->
        :ok

      pid ->
        Process.exit(pid, :kill)
        wait_for_process_death(name)
    end
  end

  defp wait_for_process_death(name, timeout \\ 100) do
    deadline = System.monotonic_time(:millisecond) + timeout

    Stream.repeatedly(fn ->
      case Process.whereis(name) do
        nil ->
          :ok

        _ ->
          Process.sleep(5)
          :retry
      end
    end)
    |> Stream.take_while(fn
      :retry -> System.monotonic_time(:millisecond) < deadline
      _ -> false
    end)
    |> Enum.reduce(:retry, fn
      :ok, _ -> :ok
      :retry, _ -> :retry
    end)
  end

  # ============================================================================
  # Test Environment Setup
  # ============================================================================

  @doc """
  Sets up a clean test environment with all common operations.
  """
  def setup_test_environment do
    clear_all_caches()
    clear_ets_tables()
    setup_mocks()
    :ok
  end

  @doc """
  Captures log messages during test execution.
  """
  defmacro capture_log(block) do
    quote do
      ExUnit.CaptureLog.capture_log(fn -> unquote(block) end)
    end
  end

  @doc """
  Asserts that a log message was produced.
  """
  def assert_log_contains(log_output, expected) do
    assert log_output =~ expected,
           "Expected log to contain '#{expected}', but got: #{log_output}"
  end
end
