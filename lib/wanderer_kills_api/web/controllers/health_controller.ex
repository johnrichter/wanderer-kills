defmodule WandererKills.Api.Web.HealthController do
  @moduledoc """
  Health check and monitoring endpoints.

  Provides simple health checks, detailed status information,
  and metrics for monitoring systems.
  """

  use WandererKillsWeb, :controller

  alias WandererKills.Core.Observability.{Health, UnifiedStatus}

  @doc """
  Simple ping endpoint for basic health checks.
  """
  @spec ping(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def ping(conn, _params) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, "pong")
  end

  @doc """
  Detailed health check with component status.
  """
  @spec health(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def health(conn, _params) do
    case Health.check_health() do
      {:ok, health_status} ->
        status_code = if health_status.healthy, do: 200, else: 503
        response = Map.put(health_status, :timestamp, DateTime.utc_now() |> DateTime.to_iso8601())

        conn
        |> put_status(status_code)
        |> json(response)

      {:error, reason} ->
        response = %{
          error: "Health check failed",
          reason: inspect(reason),
          timestamp: DateTime.utc_now() |> DateTime.to_iso8601()
        }

        conn
        |> put_status(503)
        |> json(response)
    end
  end

  @doc """
  Status endpoint with detailed service information.
  """
  @spec status(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def status(conn, _params) do
    status = UnifiedStatus.get_status()
    
    # Format response similar to what Status.get_service_status() would have returned
    response = %{
      metrics: status,
      summary: build_status_summary(status),
      timestamp: DateTime.utc_now() |> DateTime.to_iso8601()
    }
    
    json(conn, response)
  end
  
  defp build_status_summary(metrics) do
    %{
      api_requests_per_minute:
        get_in(metrics, [:api, :zkillboard, :requests_per_minute]) +
          get_in(metrics, [:api, :esi, :requests_per_minute]),
      active_subscriptions: get_in(metrics, [:websocket, :connections_active]) || 0,
      killmails_stored: get_in(metrics, [:storage, :killmails_count]) || 0,
      cache_hit_rate: get_in(metrics, [:cache, :hit_rate]) || 0.0,
      memory_usage_mb: get_in(metrics, [:system, :memory_mb]) || 0.0,
      uptime_hours: get_in(metrics, [:system, :uptime_hours]) || 0.0,
      processing_lag_seconds:
        get_in(metrics, [:processing, :redisq_last_killmail_ago_seconds]) || 0,
      active_preload_tasks: get_in(metrics, [:preload, :active_tasks]) || 0
    }
  end

  @doc """
  Metrics endpoint for monitoring systems.
  """
  @spec metrics(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def metrics(conn, _params) do
    {:ok, metrics} = Health.get_metrics()
    json(conn, metrics)
  end
end
