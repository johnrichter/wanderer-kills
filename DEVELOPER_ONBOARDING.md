# WandererKills Developer Onboarding Guide

Welcome to the WandererKills codebase! This guide will help you understand the simplified architecture and get productive quickly.

## Project Overview

WandererKills is a real-time EVE Online killmail data service that:
- Streams killmail data from zKillboard
- Enriches data with EVE Swagger Interface (ESI) 
- Provides REST, WebSocket, and Server-Sent Events APIs
- Handles 10,000+ concurrent connections
- Processes 1,000+ killmails per minute

## Quick Start

```bash
# Install dependencies
mix deps.get

# Start the application
iex -S mix phx.server

# Run tests
mix test

# Check code quality
mix check
```

Access the dashboard at http://localhost:4004/dashboard

## Simplified Architecture

The codebase was recently simplified by 39%, making it easier to understand and contribute to.

### Core Concepts

#### 1. Three-Stage Processing Pipeline

```
Killmail Data → Validation → Enrichment → Storage
```

- **Validation**: Parses and validates killmail structure
- **Enrichment**: Fetches additional data from ESI APIs
- **Storage**: Persists to ETS with event streaming

#### 2. Four Cache Namespaces

```elixir
:killmails  # Hot killmail data (5 min TTL)
:systems    # System data (1 hour TTL)
:esi_data   # External API data (24 hour TTL)
:temp_data  # Processing artifacts (5 min TTL)
```

#### 3. Unified Infrastructure

- **HTTP**: Layered architecture with `Core.Http.Client` foundation
- **Health**: Single `Health` module for all health checks
- **Testing**: Unified `UnifiedTestCase` for all test types
- **Errors**: Standardized with `Core.Support.Error`

## Key Modules to Understand

### 1. Data Flow Entry Points

**Real-time Stream:**
```elixir
WandererKills.Ingest.RedisQ
# Consumes zKillboard RedisQ stream
# Pushes to UnifiedProcessor
```

**Historical Fetcher:**
```elixir
WandererKills.Ingest.Killmails.ZkbClient
# Fetches historical data
# Rate-limited API calls
```

### 2. Processing Pipeline

**Orchestrator:**
```elixir
WandererKills.Ingest.Killmails.UnifiedProcessor
# Manages the 3-stage pipeline
# Handles both full and partial killmails
```

**Pipeline Stages:**
```elixir
# Stage 1: Validation
WandererKills.Ingest.Killmails.Pipeline.Validation

# Stage 2: Enrichment  
WandererKills.Ingest.Killmails.Pipeline.Enrichment

# Stage 3: Storage (built into UnifiedProcessor)
WandererKills.Core.Storage.KillmailStore
```

### 3. API Layer

**REST Controllers:**
```elixir
WandererKillsWeb.KillsController      # Killmail endpoints
WandererKillsWeb.HealthController     # Health checks
WandererKillsWeb.DashboardController  # Real-time dashboard
```

**WebSocket Channels:**
```elixir
WandererKillsWeb.KillmailsChannel
# Real-time killmail streaming
# Subscription management
```

**Server-Sent Events:**
```elixir
WandererKillsWeb.SSEController
# HTTP streaming with filters
```

### 4. Subscription System

**Indexes for Fast Lookups:**
```elixir
# ~7.64 μs lookups
WandererKills.Subs.Subscriptions.CharacterIndex

# ~8.32 μs lookups  
WandererKills.Subs.Subscriptions.SystemIndex
```

## Common Development Tasks

### Adding a New API Endpoint

1. **Add route** in `router.ex`:
```elixir
get "/api/v1/kills/:id", KillsController, :show
```

2. **Implement controller action**:
```elixir
def show(conn, %{"id" => id}) do
  case KillmailStore.get(id) do
    {:ok, killmail} -> json(conn, killmail)
    {:error, :not_found} -> send_resp(conn, 404, "Not found")
  end
end
```

3. **Add tests**:
```elixir
use WandererKills.UnifiedTestCase, type: :integration

test "GET /api/v1/kills/:id returns killmail" do
  # Test implementation
end
```

### Working with the Cache

```elixir
# Simple cache operations
alias WandererKills.Core.Cache

# Get cached data
Cache.get(:killmails, killmail_id)

# Store with TTL
Cache.put(:systems, system_id, data)

# Batch operations
Cache.get_many(:killmails, [id1, id2, id3])
```

### Adding ESI Data Enrichment

1. **Add to ESI.Client**:
```elixir
def fetch_ship_info(ship_type_id) do
  get("/universe/types/#{ship_type_id}/")
end
```

2. **Use in Enrichment pipeline**:
```elixir
# In Pipeline.Enrichment
defp enrich_ship_data(killmail) do
  ship_info = ESI.Client.fetch_ship_info(ship_type_id)
  # Add to killmail data
end
```

### Error Handling Patterns

```elixir
# Use standardized errors
alias WandererKills.Core.Support.Error

# Create errors
{:error, Error.validation_error(:invalid_format, "Invalid killmail ID")}
{:error, Error.http_error(:timeout, "ESI request timed out", true)}

# Handle errors
case process_killmail(data) do
  {:ok, result} -> 
    # Success path
  {:error, %Error{retryable: true} = error} ->
    # Retry logic
  {:error, error} ->
    # Log and handle
end
```

## Testing Patterns

### Unit Tests

```elixir
use WandererKills.UnifiedTestCase

test "validates killmail structure" do
  invalid_data = %{"invalid" => "structure"}
  assert {:error, %Error{type: :invalid_format}} = 
    Validation.validate(invalid_data)
end
```

### Integration Tests

```elixir
use WandererKills.UnifiedTestCase, 
  type: :integration,
  clear_indexes: true

test "full killmail processing pipeline" do
  # Test complete flow
end
```

### WebSocket Tests

```elixir
use WandererKills.UnifiedTestCase, type: :channel

test "subscribes to system updates" do
  {:ok, _, socket} = subscribe_and_join(socket, "killmails:lobby", %{})
  # Test WebSocket functionality
end
```

## Performance Considerations

### Key Metrics

- **Cache operations**: <10 μs (4.768 μs read, 6.787 μs write)
- **Storage operations**: <10 μs with event streaming
- **Subscription lookups**: <10 μs
- **Memory per subscription**: <1 KB

### Best Practices

1. **Batch Operations**: Use `Flow` for parallel processing
2. **Efficient Lookups**: Use ETS-based indexes
3. **Smart Caching**: Leverage the 4-namespace cache strategy
4. **Rate Limiting**: Built into HTTP clients

## Architecture Boundaries

The codebase uses `boundary` to enforce clean architecture:

```
Core ← Domain ← Ingest ← Subs ← Web
```

- **Core**: Can't depend on anything
- **Domain**: Can only use Core
- **Ingest**: Can use Core and Domain
- **Subs**: Can use Core, Domain, and Ingest
- **Web**: Can use everything

## Debugging Tips

### Real-time Dashboard

Access http://localhost:4004/dashboard for:
- ETS table statistics
- WebSocket connections
- Processing metrics
- Health status

### Useful IEx Commands

```elixir
# Check subscription stats
WandererKills.Subs.Subscriptions.CharacterIndex.get_stats()

# View cache namespaces
WandererKills.Core.Cache.get_all_namespaces()

# Check health
WandererKills.Core.Observability.Health.check_all()

# Manual killmail processing
data = %{...}
WandererKills.Ingest.Killmails.UnifiedProcessor.process_killmail(data)
```

## Contributing Guidelines

1. **Follow Patterns**: Use existing patterns for consistency
2. **Test Coverage**: Maintain high test coverage
3. **Performance**: Consider performance impact
4. **Documentation**: Update docs for significant changes
5. **Code Quality**: Run `mix check` before committing

### Before Submitting PR

```bash
# Format code
mix format

# Run static analysis
mix credo

# Run type checking  
mix dialyzer

# Run all tests
mix test

# Check everything
mix check
```

## Resources

- **Detailed Architecture**: See [CLAUDE.md](CLAUDE.md) for comprehensive architecture documentation
- **API Documentation**: See [docs/API_AND_INTEGRATION_GUIDE.md](docs/API_AND_INTEGRATION_GUIDE.md)
- **Performance Guide**: See [docs/PERFORMANCE.md](docs/PERFORMANCE.md) for validated metrics
- **Client Integration**: See [docs/ELIXIR_CLIENT_GUIDE.md](docs/ELIXIR_CLIENT_GUIDE.md)
- **Docker Setup**: See [DOCKER.md](DOCKER.md) for container configuration

## Getting Help

1. Check existing patterns in the codebase
2. Review test examples for usage patterns
3. Use the dashboard for real-time debugging
4. Consult CLAUDE.md for architectural decisions

## Next Steps

1. Run the application and explore the dashboard
2. Run the test suite to see examples
3. Try making a small change (e.g., add a new API endpoint)
4. Explore the WebSocket functionality
5. Review the simplified pipeline flow

Welcome to WandererKills! The simplified architecture makes it easier than ever to contribute.