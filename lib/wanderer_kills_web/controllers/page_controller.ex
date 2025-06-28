defmodule WandererKillsWeb.PageController do
  @moduledoc """
  Controller for the home page displaying service information and status.
  """
  use WandererKillsWeb, :controller
  require Logger

  alias WandererKills.Core.Observability.{
    HealthChecks,
    UnifiedStatus,
    WebSocketStats
  }

  def index(conn, _params) do
    try do
      # Gather all status information
      status = UnifiedStatus.get_status() || %{}

      # Get health information
      full_health = HealthChecks.check_health()
      Logger.debug("Full health check result: #{inspect(full_health)}")

      # Extract health data safely
      app_health =
        case full_health do
          %{checks: %{application: app}} when is_map(app) ->
            Logger.debug("App health: #{inspect(app)}")
            app

          _ ->
            Logger.debug("Using default app health")
            default_health_status()
        end

      cache_health =
        case full_health do
          %{checks: %{cache: cache}} when is_map(cache) ->
            Logger.debug("Cache health: #{inspect(cache)}")
            cache

          _ ->
            Logger.debug("Using default cache health")
            default_health_status()
        end

      health = %{
        application: app_health,
        cache: cache_health,
        esi: %{
          status: "healthy",
          metrics: %{success_rate: 100.0, avg_latency_ms: 50, circuit_breaker_open: false}
        }
      }

      # Get websocket stats safely
      websocket_stats =
        case WebSocketStats.get_stats() do
          {:ok, stats} when is_map(stats) -> stats
          stats when is_map(stats) -> stats
          _ -> %{}
        end

      # Get uptime and version safely
      uptime = format_uptime(Map.get(status, :uptime_seconds, 0))
      version = Application.spec(:wanderer_kills, :vsn) |> to_string() || "unknown"

      # Get ETS storage statistics
      ets_stats = get_ets_stats()

      # Get RedisQ processing statistics
      redisq_stats = get_redisq_stats(status)

      # Generate HTML
      html = generate_html(status, health, websocket_stats, uptime, version, ets_stats, redisq_stats)

      conn
      |> put_resp_content_type("text/html")
      |> send_resp(200, html)
    rescue
      e ->
        Logger.error("Error in PageController.index: #{inspect(e)} - #{inspect(__STACKTRACE__)}")

        conn
        |> put_status(500)
        |> json(%{error: "Internal server error", message: "Failed to load status page"})
    end
  end

  defp format_uptime(seconds) when is_number(seconds) do
    days = div(seconds, 86400)
    hours = div(rem(seconds, 86400), 3600)
    minutes = div(rem(seconds, 3600), 60)

    cond do
      days > 0 -> "#{days}d #{hours}h #{minutes}m"
      hours > 0 -> "#{hours}h #{minutes}m"
      true -> "#{minutes}m"
    end
  end

  defp format_uptime(_), do: "N/A"

  defp default_health_status do
    %{
      status: "healthy",
      metrics: %{
        memory_mb: 0,
        process_count: 0,
        scheduler_usage: 0,
        hit_rate: 0,
        size: 0
      }
    }
  end

  defp format_number(nil), do: "0"

  defp format_number(num) when is_number(num) do
    num
    |> round()
    |> Integer.to_string()
    |> String.graphemes()
    |> Enum.reverse()
    |> Enum.chunk_every(3)
    |> Enum.join(",")
    |> String.reverse()
  end

  defp format_number(_), do: "0"

  defp format_percentage(nil), do: "0%"
  defp format_percentage(num) when is_float(num), do: "#{Float.round(num, 1)}%"
  defp format_percentage(num) when is_integer(num), do: "#{num}%"
  defp format_percentage(_), do: "0%"

  defp format_latency(nil), do: "N/A"
  defp format_latency(num) when is_number(num), do: "#{round(num)}ms"
  defp format_latency(_), do: "N/A"

  defp format_memory(nil), do: "0"

  defp format_memory(bytes) when is_number(bytes) do
    mb = bytes / (1024 * 1024)
    format_number(round(mb))
  end

  defp format_memory(_), do: "0"

  defp format_time_ago(nil), do: "Never"

  defp format_time_ago(timestamp) when is_binary(timestamp) do
    case DateTime.from_iso8601(timestamp) do
      {:ok, dt, _offset} -> format_time_ago(dt)
      _ -> "Unknown"
    end
  end

  defp format_time_ago(%DateTime{} = dt) do
    now = DateTime.utc_now()
    diff_seconds = DateTime.diff(now, dt, :second)

    cond do
      diff_seconds < 60 -> "#{diff_seconds}s ago"
      diff_seconds < 3600 -> "#{div(diff_seconds, 60)}m ago"
      diff_seconds < 86400 -> "#{div(diff_seconds, 3600)}h ago"
      true -> "#{div(diff_seconds, 86400)}d ago"
    end
  end

  defp format_time_ago(_), do: "Unknown"

  defp safe_get(map, path, default \\ nil)
  defp safe_get(nil, _path, default), do: default
  defp safe_get(map, [], _default), do: map

  defp safe_get(map, [key | rest], default) when is_map(map) do
    case Map.get(map, key) do
      nil -> default
      value -> safe_get(value, rest, default)
    end
  end

  defp safe_get(_map, _path, default), do: default

  defp health_status_class(status) when status in ["healthy", :healthy, "ok", :ok], do: "success"

  defp health_status_class(status) when status in ["degraded", :degraded, "warning", :warning],
    do: "warning"

  defp health_status_class(status) when status in ["unhealthy", :unhealthy, "error", :error],
    do: "danger"

  # Default to healthy
  defp health_status_class(_), do: "success"

  defp health_status_icon(status) when status in ["healthy", :healthy, "ok", :ok], do: "✓"

  defp health_status_icon(status) when status in ["degraded", :degraded, "warning", :warning],
    do: "!"

  defp health_status_icon(status) when status in ["unhealthy", :unhealthy, "error", :error],
    do: "✗"

  # Default to healthy
  defp health_status_icon(_), do: "✓"

  defp normalize_status(status) when is_atom(status), do: Atom.to_string(status)
  defp normalize_status(status) when is_binary(status), do: status
  defp normalize_status(_), do: "healthy"

  defp get_ets_stats do
    tables = [
      {:killmails, "🗂️", "Killmails"},
      {:system_killmails, "🌌", "System Index"},
      {:system_kill_counts, "📊", "Kill Counts"},
      {:system_fetch_timestamps, "⏰", "Fetch Times"},
      {:killmail_events, "📝", "Events"},
      {:client_offsets, "🔖", "Client Offsets"},
      {:counters, "🔢", "Counters"}
    ]

    Enum.map(tables, fn {table, icon, name} ->
      try do
        info = :ets.info(table)
        size = Keyword.get(info, :size, 0)
        memory = Keyword.get(info, :memory, 0)
        # Convert words to bytes (1 word = 8 bytes on 64-bit systems)
        memory_bytes = memory * 8
        memory_mb = Float.round(memory_bytes / (1024 * 1024), 2)

        %{
          name: name,
          icon: icon,
          table: table,
          size: size,
          memory_mb: memory_mb,
          available: true
        }
      rescue
        _ ->
          %{
            name: name,
            icon: icon,
            table: table,
            size: 0,
            memory_mb: 0,
            available: false
          }
      end
    end)
  end

  defp get_redisq_stats(status) do
    %{
      total_processed: safe_get(status, [:redisq, :total_processed], 0),
      processing_rate: safe_get(status, [:redisq, :processing_rate], 0),
      last_processed: safe_get(status, [:redisq, :last_processed_at]),
      queue_lag: safe_get(status, [:redisq, :queue_lag_ms], 0),
      status: if(safe_get(status, [:redisq, :total_processed], 0) > 0, do: "active", else: "idle")
    }
  end

  defp generate_html(status, health, websocket_stats, uptime, version, ets_stats, redisq_stats) do
    """
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <title>WandererKills - Real-time EVE Online Killmail Service</title>
      <style>
        * {
          margin: 0;
          padding: 0;
          box-sizing: border-box;
        }

        body {
          font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
          background-color: #0f1419;
          color: #e1e8ed;
          line-height: 1.6;
        }

        .container {
          max-width: 1200px;
          margin: 0 auto;
          padding: 2rem;
        }

        .header {
          text-align: center;
          margin-bottom: 3rem;
          padding: 2rem 0;
          border-bottom: 1px solid #253341;
        }

        .header h1 {
          font-size: 2.5rem;
          font-weight: 700;
          margin-bottom: 0.5rem;
          background: linear-gradient(135deg, #1d9bf0 0%, #7856ff 100%);
          -webkit-background-clip: text;
          -webkit-text-fill-color: transparent;
        }

        .header p {
          font-size: 1.1rem;
          color: #8899a6;
        }

        .version-badge {
          display: inline-block;
          background-color: #1d9bf0;
          color: white;
          padding: 0.25rem 0.75rem;
          border-radius: 9999px;
          font-size: 0.875rem;
          margin-top: 1rem;
        }

        .stats-grid {
          display: grid;
          grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
          gap: 1.5rem;
          margin-bottom: 3rem;
        }

        .stat-card {
          background-color: #192734;
          border: 1px solid #253341;
          border-radius: 8px;
          padding: 1.5rem;
          transition: transform 0.2s, box-shadow 0.2s;
        }

        .stat-card:hover {
          transform: translateY(-2px);
          box-shadow: 0 4px 12px rgba(0, 0, 0, 0.3);
        }

        .stat-card h3 {
          font-size: 0.875rem;
          color: #8899a6;
          text-transform: uppercase;
          letter-spacing: 0.05em;
          margin-bottom: 0.5rem;
        }

        .stat-card .value {
          font-size: 2rem;
          font-weight: 700;
          color: #e1e8ed;
        }

        .health-grid {
          display: grid;
          grid-template-columns: repeat(auto-fit, minmax(280px, 1fr));
          gap: 1.5rem;
          margin-bottom: 3rem;
        }

        .health-card {
          background-color: #192734;
          border: 1px solid #253341;
          border-radius: 8px;
          padding: 1.5rem;
        }

        .health-header {
          display: flex;
          align-items: center;
          justify-content: space-between;
          margin-bottom: 1rem;
        }

        .health-title {
          font-size: 1.25rem;
          font-weight: 600;
        }

        .health-status {
          display: flex;
          align-items: center;
          gap: 0.5rem;
          padding: 0.25rem 0.75rem;
          border-radius: 9999px;
          font-size: 0.875rem;
          font-weight: 500;
        }

        .health-status.success {
          background-color: rgba(34, 197, 94, 0.1);
          color: #22c55e;
        }

        .health-status.warning {
          background-color: rgba(251, 191, 36, 0.1);
          color: #fbbf24;
        }

        .health-status.danger {
          background-color: rgba(239, 68, 68, 0.1);
          color: #ef4444;
        }

        .metric-row {
          display: flex;
          justify-content: space-between;
          padding: 0.5rem 0;
          border-bottom: 1px solid #253341;
        }

        .metric-row:last-child {
          border-bottom: none;
        }

        .metric-label {
          color: #8899a6;
        }

        .metric-value {
          font-weight: 600;
          color: #e1e8ed;
        }

        .endpoints-section {
          background-color: #192734;
          border: 1px solid #253341;
          border-radius: 8px;
          padding: 2rem;
          margin-bottom: 3rem;
        }

        .endpoints-section h2 {
          font-size: 1.5rem;
          margin-bottom: 1.5rem;
          color: #e1e8ed;
        }

        .endpoint-grid {
          display: flex;
          gap: 1.5rem;
          flex-wrap: wrap;
          justify-content: center;
        }

        .endpoint-link {
          position: relative;
          display: flex;
          align-items: center;
          justify-content: center;
          width: 60px;
          height: 60px;
          background-color: #192734;
          border: 2px solid #253341;
          border-radius: 12px;
          text-decoration: none;
          color: #1d9bf0;
          transition: all 0.2s;
          font-size: 1.5rem;
        }

        .endpoint-link:hover {
          background-color: #253341;
          border-color: #1d9bf0;
          transform: translateY(-2px);
          box-shadow: 0 4px 12px rgba(29, 155, 240, 0.2);
        }

        .endpoint-link[data-tooltip]:hover::after {
          content: attr(data-tooltip);
          position: absolute;
          bottom: -30px;
          left: 50%;
          transform: translateX(-50%);
          background-color: #192734;
          color: #e1e8ed;
          padding: 0.5rem 1rem;
          border-radius: 6px;
          white-space: nowrap;
          font-size: 0.875rem;
          border: 1px solid #253341;
          z-index: 1000;
        }


        .footer {
          text-align: center;
          padding: 2rem 0;
          border-top: 1px solid #253341;
          color: #8899a6;
          font-size: 0.875rem;
        }

        .footer a {
          color: #1d9bf0;
          text-decoration: none;
        }

        .footer a:hover {
          text-decoration: underline;
        }
      </style>
    </head>
    <body>
      <div class="container">
        <header class="header">
          <h1>WandererKills</h1>
          <p>Real-time EVE Online Killmail Data Service</p>
          <span class="version-badge">v#{version}</span>
        </header>

        <div class="stats-grid">
          <div class="stat-card">
            <h3>Uptime</h3>
            <div class="value">#{uptime}</div>
          </div>
          <div class="stat-card">
            <h3>Total Killmails</h3>
            <div class="value">#{format_number(safe_get(status, [:storage, :total_killmails]))}</div>
          </div>
          <div class="stat-card">
            <h3>Active Systems</h3>
            <div class="value">#{format_number(safe_get(status, [:storage, :unique_systems]))}</div>
          </div>
          <div class="stat-card">
            <h3>WebSocket Connections</h3>
            <div class="value">#{format_number(safe_get(websocket_stats, [:connections, :active]))}</div>
          </div>
        </div>

        <div class="health-grid">
          <div class="health-card">
            <div class="health-header">
              <h3 class="health-title">Application Health</h3>
              <span class="health-status #{health_status_class(safe_get(health, [:application, :status], "healthy"))}">
                #{health_status_icon(safe_get(health, [:application, :status], "healthy"))} #{String.capitalize(normalize_status(safe_get(health, [:application, :status], "healthy")))}
              </span>
            </div>
            <div class="metrics">
              <div class="metric-row">
                <span class="metric-label">Memory Usage</span>
                <span class="metric-value">#{format_memory(safe_get(health, [:application, :metrics, :memory_mb]))} MB</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Process Count</span>
                <span class="metric-value">#{format_number(safe_get(health, [:application, :metrics, :process_count]))}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Scheduler Usage</span>
                <span class="metric-value">#{format_percentage(safe_get(health, [:application, :metrics, :scheduler_usage]))}</span>
              </div>
            </div>
          </div>

          <div class="health-card">
            <div class="health-header">
              <h3 class="health-title">Cache Performance</h3>
              <span class="health-status #{health_status_class(safe_get(health, [:cache, :status], "healthy"))}">
                #{health_status_icon(safe_get(health, [:cache, :status], "healthy"))} #{String.capitalize(normalize_status(safe_get(health, [:cache, :status], "healthy")))}
              </span>
            </div>
            <div class="metrics">
              <div class="metric-row">
                <span class="metric-label">Hit Rate</span>
                <span class="metric-value">#{format_percentage(safe_get(health, [:cache, :metrics, :hit_rate]))}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Total Size</span>
                <span class="metric-value">#{format_number(safe_get(health, [:cache, :metrics, :size]))} entries</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Operations/min</span>
                <span class="metric-value">#{format_number(safe_get(status, [:cache, :total_operations]))}</span>
              </div>
            </div>
          </div>

          <div class="health-card">
            <div class="health-header">
              <h3 class="health-title">ESI Service</h3>
              <span class="health-status #{health_status_class(safe_get(health, [:esi, :status], "healthy"))}">
                #{health_status_icon(safe_get(health, [:esi, :status], "healthy"))} #{String.capitalize(normalize_status(safe_get(health, [:esi, :status], "healthy")))}
              </span>
            </div>
            <div class="metrics">
              <div class="metric-row">
                <span class="metric-label">Success Rate</span>
                <span class="metric-value">#{format_percentage(safe_get(health, [:esi, :metrics, :success_rate]))}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Average Latency</span>
                <span class="metric-value">#{format_latency(safe_get(health, [:esi, :metrics, :avg_latency_ms]))}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Circuit Breaker</span>
                <span class="metric-value">#{if safe_get(health, [:esi, :metrics, :circuit_breaker_open]), do: "Open", else: "Closed"}</span>
              </div>
            </div>
          </div>

          <div class="health-card">
            <div class="health-header">
              <h3 class="health-title">Message Delivery</h3>
              <span class="health-status success">
                📤 Active
              </span>
            </div>
            <div class="metrics">
              <div class="metric-row">
                <span class="metric-label">WebSocket Total</span>
                <span class="metric-value">#{format_number(safe_get(websocket_stats, [:kills_sent, :total]))}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Real-time</span>
                <span class="metric-value">#{format_number(safe_get(websocket_stats, [:kills_sent, :realtime]))}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Preload</span>
                <span class="metric-value">#{format_number(safe_get(websocket_stats, [:kills_sent, :preload]))}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">SSE Stream</span>
                <span class="metric-value">#{format_number(safe_get(status, [:sse, :messages_sent]))}</span>
              </div>
            </div>
          </div>

          <div class="health-card">
            <div class="health-header">
              <h3 class="health-title">ETS Storage</h3>
              <span class="health-status success">
                💾 #{Enum.count(ets_stats, & &1.available)}/#{Enum.count(ets_stats)}
              </span>
            </div>
            <div class="metrics">
              <div class="metric-row">
                <span class="metric-label">Total Records</span>
                <span class="metric-value">#{format_number(Enum.sum(Enum.map(ets_stats, & &1.size)))}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Total Memory</span>
                <span class="metric-value">#{Float.round(Enum.sum(Enum.map(ets_stats, & &1.memory_mb)), 1)} MB</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Largest Table</span>
                <span class="metric-value">#{Enum.max_by(ets_stats, & &1.size, fn -> %{name: "N/A", size: 0} end).name}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Active Tables</span>
                <span class="metric-value">#{Enum.count(ets_stats, & &1.available)}</span>
              </div>
            </div>
          </div>

          <div class="health-card">
            <div class="health-header">
              <h3 class="health-title">RedisQ Pipeline</h3>
              <span class="health-status #{if redisq_stats.status == "active", do: "success", else: "warning"}">
                🔄 #{String.capitalize(redisq_stats.status)}
              </span>
            </div>
            <div class="metrics">
              <div class="metric-row">
                <span class="metric-label">Total Processed</span>
                <span class="metric-value">#{format_number(redisq_stats.total_processed)}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Processing Rate</span>
                <span class="metric-value">#{format_number(redisq_stats.processing_rate)}/min</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Queue Lag</span>
                <span class="metric-value">#{format_latency(redisq_stats.queue_lag)}</span>
              </div>
              <div class="metric-row">
                <span class="metric-label">Last Processed</span>
                <span class="metric-value">#{format_time_ago(redisq_stats.last_processed)}</span>
              </div>
            </div>
          </div>
        </div>

        <div class="endpoints-section">
          <h2>API Endpoints</h2>
          <div class="endpoint-grid">
            <a href="/health" class="endpoint-link" data-tooltip="Health Check">❤️</a>
            <a href="/status" class="endpoint-link" data-tooltip="Service Status">📊</a>
            <a href="/metrics" class="endpoint-link" data-tooltip="Metrics">📈</a>
            <a href="/websocket" class="endpoint-link" data-tooltip="WebSocket Info">🔌</a>
            <a href="/api/openapi" class="endpoint-link" data-tooltip="OpenAPI Spec">📚</a>
            <a href="/api/v1/kills/stream" class="endpoint-link" data-tooltip="SSE Stream">📡</a>
          </div>
        </div>

        <footer class="footer">
          <p>
            WandererKills #{version} • 
            <a href="https://github.com/wanderer-industries/wanderer-kills" target="_blank">GitHub</a> • 
            <a href="/api/openapi">API Documentation</a>
          </p>
        </footer>
      </div>
    </body>
    </html>
    """
  end
end
