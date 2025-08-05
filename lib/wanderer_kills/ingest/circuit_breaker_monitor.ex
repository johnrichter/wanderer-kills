defmodule WandererKills.Ingest.CircuitBreakerMonitor do
  @moduledoc """
  Monitors the RedisQ circuit breaker and triggers alerts or recovery actions
  when the circuit remains open for too long.
  """

  use GenServer
  require Logger

  alias WandererKills.Ingest.RedisQ

  # Check every minute
  @check_interval_ms 60_000
  # Alert after 10 minutes
  @alert_threshold_ms 600_000

  defmodule State do
    @moduledoc false
    defstruct [
      :circuit_opened_at,
      :last_alert_sent_at,
      :consecutive_open_checks
    ]
  end

  # Public API

  @doc """
  Starts the circuit breaker monitor.
  """
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Gets the current monitor status.
  """
  def get_status do
    GenServer.call(__MODULE__, :get_status)
  end

  # GenServer callbacks

  @impl true
  def init(_opts) do
    Logger.info("[CircuitBreakerMonitor] Starting circuit breaker monitor")

    # Schedule first check
    schedule_check()

    state = %State{
      circuit_opened_at: nil,
      last_alert_sent_at: nil,
      consecutive_open_checks: 0
    }

    {:ok, state}
  end

  @impl true
  def handle_info(:check_circuit, state) do
    new_state = check_circuit_status(state)

    # Schedule next check
    schedule_check()

    {:noreply, new_state}
  end

  @impl true
  def handle_call(:get_status, _from, state) do
    status = %{
      circuit_opened_at: state.circuit_opened_at,
      last_alert_sent_at: state.last_alert_sent_at,
      consecutive_open_checks: state.consecutive_open_checks,
      monitoring: true
    }

    {:reply, status, state}
  end

  # Private functions

  defp schedule_check do
    Process.send_after(self(), :check_circuit, @check_interval_ms)
  end

  defp check_circuit_status(state) do
    # Use a shorter timeout to avoid blocking
    try do
      case GenServer.call(RedisQ, :get_circuit_status, 2000) do
        {:ok, %{circuit_state: :open} = circuit_status} ->
          handle_open_circuit(state, circuit_status)

        {:ok, %{circuit_state: circuit_state}} when circuit_state in [:closed, :half_open] ->
          handle_closed_circuit(state)

        _ ->
          # Unknown response, just continue
          state
      end
    catch
      :exit, {:timeout, _} ->
        Logger.warning(
          "[CircuitBreakerMonitor] Timeout getting circuit status - RedisQ might be busy"
        )

        state

      :exit, {:noproc, _} ->
        Logger.warning("[CircuitBreakerMonitor] RedisQ process not available")
        state

      kind, reason ->
        Logger.error(
          "[CircuitBreakerMonitor] Failed to get circuit status: #{kind} #{inspect(reason)}"
        )

        state
    end
  end

  defp handle_open_circuit(state, circuit_status) do
    now = System.monotonic_time(:millisecond)

    # Track when circuit first opened
    circuit_opened_at = state.circuit_opened_at || circuit_status.circuit_opened_at || now

    # Calculate how long circuit has been open
    open_duration_ms = now - circuit_opened_at

    # Update consecutive open checks
    consecutive_open_checks = state.consecutive_open_checks + 1

    Logger.warning(
      "[CircuitBreakerMonitor] Circuit breaker is OPEN",
      consecutive_errors: circuit_status.consecutive_errors,
      open_duration_ms: open_duration_ms,
      consecutive_open_checks: consecutive_open_checks
    )

    # Check if we should send an alert
    new_state = %State{
      state
      | circuit_opened_at: circuit_opened_at,
        consecutive_open_checks: consecutive_open_checks
    }

    if should_send_alert?(new_state, open_duration_ms) do
      send_alert(new_state, open_duration_ms)
      %State{new_state | last_alert_sent_at: now}
    else
      new_state
    end
  end

  defp handle_closed_circuit(state) do
    if state.circuit_opened_at do
      Logger.info(
        "[CircuitBreakerMonitor] Circuit breaker has recovered to CLOSED state",
        recovery_after_checks: state.consecutive_open_checks
      )
    end

    # Reset state
    %State{
      circuit_opened_at: nil,
      last_alert_sent_at: nil,
      consecutive_open_checks: 0
    }
  end

  defp should_send_alert?(state, open_duration_ms) do
    # Send alert if circuit has been open longer than threshold
    # and we haven't sent an alert recently
    open_duration_ms >= @alert_threshold_ms and
      (state.last_alert_sent_at == nil or
         System.monotonic_time(:millisecond) - state.last_alert_sent_at >= @alert_threshold_ms)
  end

  defp send_alert(state, open_duration_ms) do
    open_duration_minutes = div(open_duration_ms, 60_000)

    Logger.error(
      "[CircuitBreakerMonitor] ALERT: Circuit breaker has been open for #{open_duration_minutes} minutes!",
      consecutive_open_checks: state.consecutive_open_checks,
      action: "Manual intervention may be required"
    )

    # Here you could add additional alerting mechanisms:
    # - Send email/SMS alerts
    # - Post to monitoring systems
    # - Trigger automatic recovery attempts
    # - Restart the RedisQ process (last resort)

    # For now, we'll just log the alert
    :telemetry.execute(
      [:wanderer_kills, :circuit_breaker, :alert],
      %{duration_ms: open_duration_ms},
      %{consecutive_checks: state.consecutive_open_checks}
    )
  end
end
