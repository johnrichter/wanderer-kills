defmodule WandererKills.Core.Observability.TelemetryMetrics do
  @moduledoc """
  Telemetry metrics adapter for task tracking.

  This module provides compatibility for tests that expect specific task metrics tracking.
  It wraps the unified Telemetry module and adds specific task event handlers.
  """

  alias WandererKills.Core.Observability.Telemetry

  @doc """
  Starts the telemetry metrics system.
  """
  def start_link(opts \\ []) do
    # Ensure the main telemetry system is started
    with {:ok, pid} <- Telemetry.start_link(opts) do
      # Attach task-specific handlers
      attach_task_handlers()
      {:ok, pid}
    end
  end

  @doc """
  Reset all metrics to zero.
  """
  def reset_metrics do
    Telemetry.reset_metrics()

    # Initialize task-specific counters
    Telemetry.set_gauge(:tasks_started, 0)
    Telemetry.set_gauge(:tasks_completed, 0)
    Telemetry.set_gauge(:tasks_failed, 0)
    Telemetry.set_gauge(:preload_tasks_started, 0)
    Telemetry.set_gauge(:preload_tasks_completed, 0)
    Telemetry.set_gauge(:preload_tasks_failed, 0)
    Telemetry.set_gauge(:webhook_tasks_started, 0)
    Telemetry.set_gauge(:webhook_tasks_completed, 0)
    Telemetry.set_gauge(:webhook_tasks_failed, 0)
    Telemetry.set_gauge(:webhooks_sent, 0)
    Telemetry.set_gauge(:webhooks_failed, 0)
  end

  @doc """
  Get current metric values.
  """
  def get_metrics do
    Telemetry.get_metrics()
  end

  @doc """
  Get a specific metric value.
  """
  def get_metric(key, default \\ 0) do
    Telemetry.get_metric(key, default)
  end

  @doc """
  Attach task event handlers. Called automatically by start_link, but can be called
  manually if the Telemetry system is already running.
  """
  def attach_task_handlers do
    handler_id = "telemetry-metrics-task-handler"

    # Detach existing handler if it exists
    try do
      :telemetry.detach(handler_id)
    rescue
      _ -> :ok
    end

    # Attach handler for task events
    :telemetry.attach_many(
      handler_id,
      [
        [:wanderer_kills, :task, :start],
        [:wanderer_kills, :task, :stop],
        [:wanderer_kills, :task, :error]
      ],
      &handle_task_event/4,
      nil
    )
  end

  defp handle_task_event(event, _measurements, metadata, _config) do
    task_name = Map.get(metadata, :task_name, "")

    case event do
      [:wanderer_kills, :task, :start] ->
        # Increment general task counter
        Telemetry.increment_counter(:tasks_started)

        # Check for specific task types
        cond do
          String.contains?(task_name, "preload") ->
            Telemetry.increment_counter(:preload_tasks_started)

          String.contains?(task_name, "webhook") ->
            Telemetry.increment_counter(:webhook_tasks_started)

          true ->
            :ok
        end

      [:wanderer_kills, :task, :stop] ->
        # Increment general task counter
        Telemetry.increment_counter(:tasks_completed)

        # Check for specific task types
        cond do
          String.contains?(task_name, "preload") ->
            Telemetry.increment_counter(:preload_tasks_completed)

          String.contains?(task_name, "webhook") ->
            Telemetry.increment_counter(:webhook_tasks_completed)
            Telemetry.increment_counter(:webhooks_sent)

          true ->
            :ok
        end

      [:wanderer_kills, :task, :error] ->
        # Increment general task counter
        Telemetry.increment_counter(:tasks_failed)

        # Check for specific task types
        cond do
          String.contains?(task_name, "preload") ->
            Telemetry.increment_counter(:preload_tasks_failed)

          String.contains?(task_name, "webhook") ->
            Telemetry.increment_counter(:webhook_tasks_failed)
            Telemetry.increment_counter(:webhooks_failed)

          true ->
            :ok
        end
    end
  end
end
