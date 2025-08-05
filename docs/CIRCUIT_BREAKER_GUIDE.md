# Circuit Breaker Guide for WandererKills

## Overview

The WandererKills application now includes a circuit breaker pattern to prevent infinite retry loops when external services (like zkillredisq.stream) become unavailable. This guide explains how it works and how to configure it.

## How It Works

### Circuit States

1. **CLOSED** (Normal Operation)
   - All requests proceed normally
   - Errors are counted but don't affect operation
   - System operates at full capacity

2. **OPEN** (Service Protected)
   - After 10 consecutive errors (configurable)
   - All requests are immediately rejected
   - No calls to the failing service
   - Remains open for 5 minutes before attempting recovery

3. **HALF-OPEN** (Testing Recovery)
   - After the reset timeout expires
   - Allows one request through to test if service recovered
   - Success → returns to CLOSED state
   - Failure → returns to OPEN state

### Key Features

- **Automatic Recovery**: Circuit automatically attempts to recover after timeout
- **Health Check Integration**: Circuit state is exposed via `/health` endpoint
- **Monitoring**: Circuit breaker monitor tracks prolonged outages
- **Telemetry**: Emits events for monitoring systems

## Configuration

Add these settings to your config file:

```elixir
config :wanderer_kills, :redisq,
  # Maximum consecutive errors before opening circuit
  max_consecutive_errors: 10,
  
  # Time to wait before attempting recovery (ms)
  circuit_reset_timeout_ms: 300_000, # 5 minutes
  
  # Existing retry configuration
  initial_backoff_ms: 1_000,
  max_backoff_ms: 30_000,
  backoff_factor: 2
```

## Monitoring

### Health Check Endpoint

The `/health` endpoint now includes circuit breaker status:

```bash
curl http://localhost:4000/health
```

Response includes:
```json
{
  "healthy": false,
  "circuit_breaker": {
    "circuit_state": "open",
    "consecutive_errors": 10,
    "max_consecutive_errors": 10,
    "circuit_opened_at": 1234567890,
    "circuit_reset_timeout_ms": 300000
  }
}
```

### Circuit Breaker Monitor

The monitor checks circuit status every minute and:
- Logs warnings when circuit is open
- Sends alerts after 10 minutes of continuous open state
- Tracks recovery when circuit closes

### Logs to Watch

```
[RedisQ] Circuit breaker opening after 10 consecutive errors
[CircuitBreakerMonitor] Circuit breaker is OPEN
[CircuitBreakerMonitor] ALERT: Circuit breaker has been open for 10 minutes!
[RedisQ] Circuit breaker timeout expired - attempting to reset to half-open state
[RedisQ] Circuit breaker reset to closed state after successful request
```

## Operational Procedures

### When Circuit Opens

1. **Check External Service**: Verify zkillredisq.stream is accessible
2. **Review Logs**: Look for error patterns before circuit opened
3. **Monitor Recovery**: Circuit will auto-recover after 5 minutes
4. **Manual Intervention**: If needed, restart the application

### Preventing Circuit Opens

1. **Network Issues**: Ensure stable network connectivity
2. **Service Availability**: Monitor external service uptime
3. **Timeout Settings**: Adjust HTTP timeout if needed
4. **Error Thresholds**: Tune max_consecutive_errors based on your needs

### Manual Recovery

If automatic recovery fails:

1. **Verify Service**: Ensure external service is truly available
2. **Check Configuration**: Verify URLs and credentials
3. **Restart Application**: Last resort to reset all state

## Metrics and Alerting

The circuit breaker emits telemetry events:

```elixir
:telemetry.execute(
  [:wanderer_kills, :circuit_breaker, :alert],
  %{duration_ms: duration},
  %{consecutive_checks: count}
)
```

You can attach handlers to these events for custom alerting:

```elixir
:telemetry.attach(
  "circuit-breaker-alerts",
  [:wanderer_kills, :circuit_breaker, :alert],
  &MyApp.handle_circuit_alert/4,
  nil
)
```

## Troubleshooting

### Circuit Won't Close

- Check if external service is truly available
- Review error logs for unexpected error types
- Verify network connectivity and DNS resolution
- Check for rate limiting from external service

### Frequent Circuit Opens

- Increase max_consecutive_errors threshold
- Review timeout settings (may be too aggressive)
- Check for intermittent network issues
- Consider implementing request retry at HTTP client level

### Performance Impact

- Open circuit reduces load on failing services
- Immediate rejection reduces resource usage
- Monitor memory usage during extended outages
- Consider implementing request queuing for critical operations