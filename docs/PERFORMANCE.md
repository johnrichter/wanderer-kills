# Performance Guide

WandererKills is optimized for high-throughput killmail processing and low-latency real-time subscriptions. This guide covers performance characteristics, monitoring capabilities, and optimization tips.

## Performance Overview

The service leverages Elixir's actor model, ETS-based storage, and comprehensive telemetry to achieve:
- Sub-10μs cache and storage operations (validated in Sprint 6)
- Real-time killmail delivery via WebSocket and SSE
- Efficient memory usage (<1KB per subscription)
- Horizontal scalability through Phoenix PubSub
- 10-194x better performance than original requirements

## Key Performance Metrics

### Validated Performance (Sprint 6)

| Operation | Measured | Target | Improvement |
|-----------|----------|--------|-------------|
| **Cache Read** | 4.768 μs | 50 μs | 10.5x better |
| **Cache Write** | 6.787 μs | 100 μs | 14.7x better |
| **Storage Operations** | 5.151 μs | 1000 μs | 194x better |
| **Character Lookup** | 7.64 μs | 100 μs | 13x better |
| **System Lookup** | 8.32 μs | 100 μs | 12x better |
| **Memory per Subscription** | <1 KB | 10 KB | 10x better |

### API Performance

| Metric | Target | Monitoring |
|--------|--------|------------|
| **REST API Latency** | < 100ms p95 | `[:wanderer_kills, :http, :request, :stop]` |
| **WebSocket Latency** | < 50ms | Real-time delivery |
| **SSE Latency** | < 50ms | Phoenix PubSub integration |
| **Bulk Operations** | < 500ms for 100 items | Parallel processing with Flow |
| **Cache Hit Rate** | > 80% | `[:wanderer_kills, :cache, :hit]` |

### Processing Performance

| Component | Throughput | Monitoring |
|-----------|------------|------------|
| **RedisQ Consumer** | 1000+ kills/minute | `[:wanderer_kills, :parser, :stored]` |
| **ESI Enrichment** | 100+ requests/second | SmartRateLimiter with dual-mode |
| **Batch Processing** | Parallel with Flow | `[:wanderer_kills, :task, :stop]` |
| **WebSocket Broadcast** | 10,000+ concurrent clients | Phoenix PubSub |
| **SSE Connections** | 1000+ concurrent | sse_phoenix_pubsub library |
| **Character Subscriptions** | Up to 50,000 | High-performance ETS indexes |
| **System Subscriptions** | Up to 10,000 | Sub-microsecond lookups |

### Resource Usage

| Resource | Typical Usage | Monitoring |
|----------|---------------|------------|
| **Memory** | 200-500MB | Real-time dashboard |
| **CPU** | 10-30% | Scheduler usage percentage |
| **ETS Tables** | < 100MB | Namespace-specific monitoring |
| **Processes** | < 1000 | Process count tracking |
| **Per Subscription** | < 1KB | Validated in performance tests |
| **1000 Active Subs** | < 1MB total | Memory efficient indexes |

## Telemetry Events

The service emits comprehensive telemetry events for monitoring:

### HTTP Performance
```elixir
# Track external API calls
[:wanderer_kills, :http, :request, :start]
[:wanderer_kills, :http, :request, :stop]    # Includes duration
[:wanderer_kills, :http, :request, :error]   # Includes duration
```

### Cache Performance
```elixir
[:wanderer_kills, :cache, :hit]
[:wanderer_kills, :cache, :miss]
[:wanderer_kills, :cache, :error]
```

### Processing Performance
```elixir
[:wanderer_kills, :parser, :stored]   # Count of stored killmails
[:wanderer_kills, :parser, :skipped]  # Count of skipped killmails
[:wanderer_kills, :parser, :failed]   # Count of failed killmails
[:wanderer_kills, :parser, :summary]  # Aggregate statistics
```

### Subscription Performance
```elixir
[:wanderer_kills, :character, :match]   # Character matching duration
[:wanderer_kills, :character, :filter]  # Character filtering duration
[:wanderer_kills, :system, :filter]     # System filtering duration
```

### Task Performance
```elixir
[:wanderer_kills, :task, :start]
[:wanderer_kills, :task, :stop]   # Includes duration
[:wanderer_kills, :task, :error]  # Includes duration
```

## Performance Monitoring

### Real-time Metrics

Access current performance metrics via the API:

```bash
# Overall metrics
curl http://localhost:4004/metrics

# Service status with 5-minute aggregates
curl http://localhost:4004/status

# WebSocket statistics
curl http://localhost:4004/websocket/status
```

### 5-Minute Status Reports

The service logs comprehensive status reports every 5 minutes including:

- **API Metrics**: Requests/minute, error rates, p95/p99 latencies
- **Processing Metrics**: RedisQ stats, parser success rates, lag
- **Cache Metrics**: Hit rates, efficiency, operations/minute
- **System Metrics**: Memory, CPU, processes, garbage collection

### Integrating with Monitoring Tools

Attach Telemetry handlers for external monitoring:

```elixir
# Example: Send metrics to StatsD
:telemetry.attach(
  "wanderer-kills-statsd",
  [:wanderer_kills, :http, :request, :stop],
  &MyApp.Telemetry.handle_event/4,
  nil
)
```

## Performance Optimization

### Caching Strategy

The service uses simplified 4-namespace caching:

| Cache Namespace | TTL | Purpose | Performance |
|----------------|-----|---------|-------------|
| **killmails** | 5 minutes | Hot killmail data | 4.768 μs read |
| **systems** | 1 hour | System information | 6.787 μs write |
| **esi_data** | 24 hours | ESI API responses | Sub-10μs ops |
| **temp_data** | 5 minutes | Processing artifacts | Auto-cleanup |

### Batch Operations

Use bulk endpoints for better performance:

```bash
# Instead of multiple single-system calls
POST /api/v1/kills/systems
{
  "system_ids": [30000142, 30000144, 30000145],
  "since_hours": 24
}
```

### WebSocket Preloading

Configure progressive preloading for large datasets:

```javascript
const channel = socket.channel('killmails:lobby', {
  systems: [30000142],
  preload: {
    enabled: true,
    limit_per_system: 100,
    delivery_batch_size: 10,      // Smaller batches
    delivery_interval_ms: 1000    // Spread over time
  }
});
```

### SSE Connection Management

The SSE implementation uses `sse_phoenix_pubsub` for efficient connection handling:
- Automatic connection management
- Built-in heartbeat mechanism
- Phoenix PubSub integration for consistent message delivery
- HTTP/1.1 compatible for wide proxy support
- Enhanced endpoint with character-specific preloading

### Connection Pooling

The unified HTTP infrastructure provides:
- Pool size: 10 connections per service
- Keep-alive: Enabled
- Timeout: 30 seconds
- Automatic retry with exponential backoff
- Circuit breaker pattern in SmartRateLimiter

## Scalability

### Horizontal Scaling

The service supports clustering via distributed Erlang:
- Phoenix PubSub for cross-node communication
- Shared-nothing architecture
- Load balancer friendly

### Resource Limits

Configure limits based on your hardware:

```elixir
# config/runtime.exs
config :wanderer_kills,
  max_concurrent_fetches: 10,
  batch_size: 50,
  cache_size_limit: 100_000
```

### Storage Architecture

The service uses ETS for high-performance storage:
- In-memory operations: 5.151 μs average
- No disk I/O bottlenecks
- Automatic garbage collection
- Event streaming support (if enabled)
- Separate tables for different data types
- Sub-microsecond index lookups

## Troubleshooting Performance

### High Memory Usage

1. Check cache sizes: `GET /metrics`
2. Review cache TTLs in configuration
3. Monitor ETS table growth
4. Check for subscription leaks

### Slow API Responses

1. Check cache hit rates
2. Monitor external API latencies
3. Review batch sizes
4. Check connection pool exhaustion

### WebSocket Lag

1. Monitor preload settings
2. Check subscription counts
3. Review broadcast batch sizes
4. Monitor PubSub performance

### High CPU Usage

1. Check killmail processing rates
2. Monitor garbage collection
3. Review supervision tree
4. Check for busy loops

## Best Practices

1. **Monitor Telemetry**: Use real-time dashboard at `/dashboard`
2. **Use Caching**: Leverage 4-namespace cache with sub-10μs performance
3. **Batch Requests**: Use Flow for parallel processing
4. **Progressive Loading**: Configure preload for large datasets
5. **Resource Limits**: Set appropriate limits (validated for 50K characters)
6. **Health Checks**: Use unified health system at `/health`
7. **Rate Limiting**: SmartRateLimiter with dual-mode operation
8. **Request Coalescing**: Reduce duplicate API calls automatically

## Example: Setting Up Monitoring

```elixir
# In your application
defmodule MyApp.Monitoring do
  def setup do
    # Track API latencies
    :telemetry.attach(
      "api-latency",
      [:wanderer_kills, :http, :request, :stop],
      &handle_api_latency/4,
      nil
    )
    
    # Track cache performance
    :telemetry.attach_many(
      "cache-performance",
      [
        [:wanderer_kills, :cache, :hit],
        [:wanderer_kills, :cache, :miss]
      ],
      &handle_cache_event/4,
      nil
    )
  end
  
  defp handle_api_latency(_event, measurements, metadata, _config) do
    # Send to your monitoring system
    duration_ms = measurements.duration / 1_000_000
    MyMetrics.histogram("api.latency", duration_ms, tags: [service: metadata.service])
  end
  
  defp handle_cache_event(event, _measurements, metadata, _config) do
    case event do
      [:wanderer_kills, :cache, :hit] ->
        MyMetrics.increment("cache.hits", tags: [type: metadata.cache_type])
      [:wanderer_kills, :cache, :miss] ->
        MyMetrics.increment("cache.misses", tags: [type: metadata.cache_type])
    end
  end
end
```

## Architecture Performance Benefits

The simplified architecture directly contributes to performance:

1. **3-Stage Pipeline**: Reduced from 6 stages, less overhead
2. **Unified HTTP Client**: Single connection pool, better resource usage
3. **Consolidated Health Checks**: From 8 modules to 1, faster health monitoring
4. **Simplified Cache**: 4 namespaces instead of 8, better cache locality
5. **High-Performance Indexes**: Purpose-built for sub-microsecond lookups

For detailed metrics and monitoring integration, see the [API & Integration Guide](API_AND_INTEGRATION_GUIDE.md#monitoring--observability).