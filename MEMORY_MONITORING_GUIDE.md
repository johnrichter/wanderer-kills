# Memory Monitoring Guide

This guide explains how to use the memory analysis and monitoring tools added to WandererKills.

## Quick Start

### 1. Interactive Memory Analysis

From an IEx session:

```elixir
# Start the application
iex -S mix phx.server

# Run comprehensive memory analysis
WandererKills.Debug.MemoryAnalyzer.report()

# Get raw analysis data (for programmatic use)
analysis = WandererKills.Debug.MemoryAnalyzer.analyze()

# Compare with pre-simplification baseline
comparison = WandererKills.Debug.MemoryAnalyzer.compare_with_baseline()
```

### 2. Continuous Memory Monitoring

Use the monitoring script to track memory over time:

```bash
# Monitor every 10 seconds for 5 minutes (default)
elixir scripts/memory_monitor.exs

# Monitor every 5 seconds for 10 minutes
elixir scripts/memory_monitor.exs 5 10

# Monitor every 30 seconds for 1 hour
elixir scripts/memory_monitor.exs 30 60
```

The script generates a CSV file with timestamps for further analysis.

### 3. Built-in Memory Monitoring

Check current memory statistics:

```elixir
# Get memory monitor stats
WandererKills.Core.Storage.MemoryMonitor.get_memory_stats()

# Trigger immediate memory check
WandererKills.Core.Storage.MemoryMonitor.check_memory_now()

# Force cleanup
WandererKills.Core.Storage.CleanupWorker.cleanup_now()
```

## Memory Thresholds

Configure memory thresholds via environment variables:

```bash
# Set warning threshold (MB)
export MEMORY_THRESHOLD_MB=1000

# Set emergency cleanup threshold (MB)
export EMERGENCY_MEMORY_THRESHOLD_MB=1500

# Set killmail retention (days)
export KILLMAIL_RETENTION_DAYS=2
```

## Understanding the Output

### Memory Analysis Report Sections

1. **System Memory Summary**
   - Total memory usage
   - Process memory
   - ETS table memory
   - Binary heap usage

2. **ETS Table Details**
   - Size (number of entries)
   - Memory usage in MB
   - Memory per entry

3. **Process Categories**
   - GenServers
   - WebSocket connections
   - Supervisors

4. **Subscription Indexes**
   - Character index stats
   - System index stats

5. **Recommendations**
   - Monitoring suggestions
   - Optimization opportunities

### Key Metrics to Watch

1. **ETS Memory Growth**
   - Normal: < 500 MB
   - Warning: 500-1000 MB
   - Critical: > 1000 MB

2. **Killmail Storage**
   - Entries should stabilize based on retention
   - Memory per killmail: 0.5-1 KB (normal)

3. **WebSocket Connections**
   - Memory per connection: 10-20 KB
   - Total should scale linearly

4. **Subscription Indexes**
   - Sub-microsecond lookup performance
   - Memory per entry: 100-200 bytes

## Troubleshooting High Memory Usage

### 1. Check for Memory Leaks

```elixir
# Look for tables with unexpected growth
WandererKills.Debug.MemoryAnalyzer.analyze().ets_tables
|> Enum.filter(& &1[:exists])
|> Enum.sort_by(& &1[:memory_mb], :desc)

# Check for high message queues
Process.list()
|> Enum.map(fn pid -> 
  {pid, Process.info(pid, :message_queue_len)} 
end)
|> Enum.filter(fn {_, info} -> 
  info && elem(info, 1) > 100 
end)
```

### 2. Emergency Cleanup

If memory usage is critically high:

```elixir
# Force immediate cleanup
WandererKills.Core.Storage.CleanupWorker.cleanup_now()

# Check what was cleaned
WandererKills.Core.Storage.MemoryMonitor.get_memory_stats()
```

### 3. Analyze Growth Patterns

Use the CSV output from the monitoring script:

```bash
# Generate a monitoring report
elixir scripts/memory_monitor.exs 30 60

# The script will output statistics showing:
# - Min/Max/Average memory usage
# - Process count variations
# - Table size changes
```

## Performance Impact

The memory analysis tools have minimal overhead:

- `MemoryAnalyzer`: < 10ms per analysis
- `MemoryMonitor`: Checks every 30 seconds by default
- Monitoring script: Negligible CPU usage

## Integration with Monitoring Systems

Export metrics to external monitoring:

```elixir
# Get metrics in a format suitable for Prometheus/Grafana
metrics = WandererKills.Debug.MemoryAnalyzer.analyze()

# Convert to metrics format
[
  {"wanderer_kills_memory_total_mb", metrics.system.total_mb},
  {"wanderer_kills_ets_memory_mb", metrics.system.ets_mb},
  {"wanderer_kills_killmail_count", 
    Enum.find(metrics.ets_tables, & &1.name == :killmails)[:size] || 0}
]
```

## Best Practices

1. **Regular Monitoring**
   - Run analysis daily in production
   - Set up alerts for threshold breaches
   - Track trends over time

2. **Proactive Management**
   - Adjust retention periods based on usage
   - Monitor subscription growth
   - Plan for peak usage periods

3. **Optimization**
   - Use the comparison tool after changes
   - Validate memory impact of new features
   - Test under realistic load conditions