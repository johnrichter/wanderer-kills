defmodule WandererKills.Http.ConnectionMonitor do
  @stale_connection_threshold_seconds 300
  @moduledoc """
  Monitors HTTP connection pool health and can trigger connection recycling
  when issues are detected.
  """

  use GenServer
  require Logger

  # Check every minute
  @check_interval_ms 60_000
  # Number of consecutive errors before action
  @error_threshold 5

  defmodule State do
    @moduledoc false
    defstruct [
      :consecutive_timeout_errors,
      :last_successful_request,
      :total_timeouts,
      :recycled_count
    ]
  end

  # Public API

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Reports a timeout error for tracking.
  """
  def report_timeout(url) do
    GenServer.cast(__MODULE__, {:timeout_error, url})
  end

  @doc """
  Reports a successful request.
  """
  def report_success(url) do
    GenServer.cast(__MODULE__, {:success, url})
  end

  @doc """
  Gets the current monitor status.
  """
  def get_status do
    GenServer.call(__MODULE__, :get_status)
  end

  @doc """
  Manually triggers connection pool recycling.
  """
  def recycle_connections do
    GenServer.call(__MODULE__, :recycle_connections)
  end

  # GenServer callbacks

  @impl true
  def init(_opts) do
    Logger.info("[ConnectionMonitor] Starting HTTP connection monitor")

    # Schedule periodic health checks
    schedule_check()

    state = %State{
      consecutive_timeout_errors: 0,
      last_successful_request: System.system_time(:second),
      total_timeouts: 0,
      recycled_count: 0
    }

    {:ok, state}
  end

  @impl true
  def handle_cast({:timeout_error, url}, state) do
    new_consecutive = state.consecutive_timeout_errors + 1
    new_total = state.total_timeouts + 1

    Logger.warning(
      "[ConnectionMonitor] Timeout error reported",
      url: url,
      consecutive_errors: new_consecutive,
      total_timeouts: new_total
    )

    new_state = %State{
      state
      | consecutive_timeout_errors: new_consecutive,
        total_timeouts: new_total
    }

    # Check if we need to take action
    if new_consecutive >= @error_threshold do
      Logger.error(
        "[ConnectionMonitor] Error threshold reached, recycling connections",
        consecutive_errors: new_consecutive
      )

      recycle_connection_pool()

      {:noreply,
       %State{
         new_state
         | consecutive_timeout_errors: 0,
           recycled_count: new_state.recycled_count + 1
       }}
    else
      {:noreply, new_state}
    end
  end

  @impl true
  def handle_cast({:success, _url}, state) do
    # Reset consecutive errors on success
    new_state = %State{
      state
      | consecutive_timeout_errors: 0,
        last_successful_request: System.system_time(:second)
    }

    {:noreply, new_state}
  end

  @impl true
  def handle_info(:check_health, state) do
    # Check if we haven't had a successful request in a while
    current_time = System.system_time(:second)
    time_since_success = current_time - state.last_successful_request

    if time_since_success > @stale_connection_threshold_seconds do
      Logger.warning(
        "[ConnectionMonitor] No successful requests in #{time_since_success} seconds",
        action: "monitoring"
      )
    end

    # Schedule next check
    schedule_check()

    {:noreply, state}
  end

  @impl true
  def handle_call(:get_status, _from, state) do
    status = %{
      consecutive_timeout_errors: state.consecutive_timeout_errors,
      last_successful_request: state.last_successful_request,
      total_timeouts: state.total_timeouts,
      recycled_count: state.recycled_count,
      time_since_success: System.system_time(:second) - state.last_successful_request
    }

    {:reply, status, state}
  end

  @impl true
  def handle_call(:recycle_connections, _from, state) do
    Logger.info("[ConnectionMonitor] Manual connection recycling requested")
    recycle_connection_pool()

    new_state = %State{
      state
      | consecutive_timeout_errors: 0,
        recycled_count: state.recycled_count + 1
    }

    {:reply, :ok, new_state}
  end

  # Private functions

  defp schedule_check do
    Process.send_after(self(), :check_health, @check_interval_ms)
  end

  defp recycle_connection_pool do
    # Note: Finch doesn't provide a direct way to recycle connections
    # The best approach is to rely on conn_max_idle_time configuration
    # and the circuit breaker pattern to prevent using bad connections

    Logger.info(
      "[ConnectionMonitor] Connection pool recycling triggered",
      note: "Connections will be recycled based on conn_max_idle_time setting"
    )

    # Emit telemetry event for monitoring
    :telemetry.execute(
      [:wanderer_kills, :http, :connection_recycled],
      %{count: 1},
      %{}
    )
  end
end
