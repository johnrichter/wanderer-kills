defmodule WandererKills.Ingest.CircuitBreakerMonitor do
  @moduledoc """
  Monitors the RedisQ circuit breaker and triggers alerts or recovery actions
  when the circuit remains open for too long.
  """

  use GenServer
  require Logger

  alias WandererKills.Ingest.RedisQ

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
    now = System.monotonic_time(:millisecond)

    # Calculate human-readable durations
    circuit_open_duration =
      if state.circuit_opened_at do
        duration_ms = now - state.circuit_opened_at
        format_duration(duration_ms)
      else
        nil
      end

    time_since_last_alert =
      if state.last_alert_sent_at do
        duration_ms = now - state.last_alert_sent_at
        format_duration(duration_ms)
      else
        nil
      end

    status = %{
      circuit_opened_at: state.circuit_opened_at,
      circuit_open_duration: circuit_open_duration,
      last_alert_sent_at: state.last_alert_sent_at,
      time_since_last_alert: time_since_last_alert,
      consecutive_open_checks: state.consecutive_open_checks,
      monitoring: true
    }

    {:reply, status, state}
  end

  # Private functions

  defp schedule_check do
    interval = get_config(:check_interval_ms, 60_000)
    Process.send_after(self(), :check_circuit, interval)
  end

  defp check_circuit_status(state) do
    # Use cached version to avoid blocking
    case RedisQ.get_circuit_status_cached() do
      {:ok, %{circuit_state: :open} = circuit_status} ->
        handle_open_circuit(state, circuit_status)

      {:ok, %{circuit_state: circuit_state}} when circuit_state in [:closed, :half_open] ->
        handle_closed_circuit(state)

      _ ->
        # Unknown response, just continue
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
    threshold = get_config(:alert_threshold_ms, 600_000)

    open_duration_ms >= threshold and
      (state.last_alert_sent_at == nil or
         System.monotonic_time(:millisecond) - state.last_alert_sent_at >= threshold)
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

  defp get_config(key, default) do
    Application.get_env(:wanderer_kills, :circuit_breaker_monitor, [])
    |> Keyword.get(key, default)
  end

  defp format_duration(ms) do
    seconds = div(ms, 1000)
    minutes = div(seconds, 60)
    hours = div(minutes, 60)

    cond do
      hours > 0 ->
        "#{hours}h #{rem(minutes, 60)}m"

      minutes > 0 ->
        "#{minutes}m #{rem(seconds, 60)}s"

      true ->
        "#{seconds}s"
    end
  end
end
