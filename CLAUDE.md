# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

WandererKills is a real-time EVE Online killmail data service built with Elixir/Phoenix that:

- Fetches killmail data from zKillboard API  
- Provides caching and enrichment of killmail data with ESI (EVE Swagger Interface)
- Offers REST API endpoints, WebSocket support, and Server-Sent Events for real-time updates
- Uses ETS-based storage with event streaming capabilities
- Supports character-based and system-based subscriptions with high-performance indexing
- Implements boundary-driven architecture with strict module separation

## Essential Commands

### Development
```bash
mix deps.get              # Install dependencies
mix compile              # Compile the project
mix phx.server           # Start Phoenix server (port 4004)
iex -S mix phx.server    # Start with interactive shell
```

### Testing
```bash
mix test                 # Run all tests
mix test path/to/test.exs  # Run specific test file
mix test path/to/test.exs:42  # Run specific test at line 42
mix test.coverage        # Generate HTML coverage report
mix test.coverage.ci     # Generate JSON coverage for CI
```

### Code Quality
```bash
mix format               # Format code
mix credo              # Run static analysis
mix dialyzer           # Run type checking
mix check             # Run format check, credo, and dialyzer
```

### Docker Development
```bash
docker build -t wanderer-kills-dev -f Dockerfile.dev .
docker-compose up        # Start with Redis and all services
make dev                 # Alternative development setup
```

### Monitoring & Dashboard
```bash
# Access real-time dashboard at http://localhost:4004/dashboard
# Includes ETS statistics, WebSocket connections, and RedisQ metrics
```

## Architecture Overview

**🎯 Simplified Architecture (Post-Sprint Refactoring)**

The codebase underwent major simplification across 5 sprints, achieving:
- **39% reduction** in module count (115 → ~70)
- **50% simpler** processing pipeline (6 → 3 stages)
- **50% fewer** cache namespaces (8 → 4)
- **10-194x better** performance than requirements
- **100% functionality** preserved

### Boundary-Driven Architecture

The project implements strict architectural boundaries using the `boundary` library:

- **Core** (`/lib/wanderer_kills/core/`) - Foundational infrastructure and shared utilities (simplified)
- **Domain** (`/lib/wanderer_kills/domain/`) - Pure domain models and business logic
- **Ingest** (`/lib/wanderer_kills/ingest/`) - External API processing and rate limiting (unified HTTP)
- **Subs** (`/lib/wanderer_kills/subs/`) - Subscription management and indexing
- **Web** (`/lib/wanderer_kills_web/`) - HTTP/WebSocket/SSE interfaces

### Core Components

1. **OTP Application** (`WandererKills.App.Application`)
   - Supervises all child processes
   - Manages Cachex, Phoenix endpoint, and data fetchers
   - Handles telemetry and monitoring

2. **Data Flow Pipeline**
   - `RedisQ` - Real-time killmail stream consumer from zKillboard
   - `ZkbClient` - Historical data fetcher with smart rate limiting
   - `UnifiedProcessor` - Simplified 3-stage pipeline (Validation → Enrichment → Storage)
   - `Storage.KillmailStore` - ETS-based storage with event streaming
   - `ESI.Client` - Enriches data with EVE API information

3. **Simplified Processing Pipeline** (Sprint 2)
   - **Validation**: Combines parsing and validation in single pass
   - **Enrichment**: Parallel ESI enrichment with intelligent batching
   - **Storage**: Direct storage with event streaming
   - Removed intermediate transformations and coordinator pattern

4. **Unified HTTP Infrastructure** (Sprint 4)
   - `Core.Http.Client` - Foundation HTTP operations with retry and telemetry
   - `Ingest.Http.Client` - Service-specific wrapper with timeout configurations
   - ESI and ZKB clients use consolidated infrastructure
   - ~350 lines of duplicate HTTP code eliminated

5. **Unified Rate Limiting** (Sprint 4)
   - `SmartRateLimiter` - Single rate limiter with dual-mode operation
   - Simple mode: Basic token bucket (backward compatible)
   - Advanced mode: Circuit breaker, queuing, request coalescing
   - Feature flags for gradual rollout of optimization features

6. **Simplified Caching Layer** (Sprint 3)
   - Reduced from 8 to 4 namespaces with clear purposes
   - Simplified key patterns (e.g., `killmails:12345` vs `killmail:details:12345`)
   - Performance: 4.768 μs reads, 6.787 μs writes
   - Single Cachex instance with namespace support

7. **API & Real-time**
   - REST endpoints via Phoenix Router with OpenAPI 3.0 documentation
   - WebSocket channels for live subscriptions (10,000+ concurrent clients)
   - Server-Sent Events (SSE) for streaming with filter support
   - Standardized error responses using `Support.Error`

8. **Unified Observability** (Sprint 4)
   - Real-time dashboard with system metrics and visualization
   - Unified status reporting with batch telemetry
   - Character and system subscription health monitoring
   - API usage tracking and connection leak detection

### Module Organization (Post-Simplification Architecture)

#### Core Infrastructure (`/core/` - ~17 modules, reduced from 45)

**HTTP (2 modules) - NEW: Unified infrastructure**
- `Core.Http.Behaviour` - Core HTTP interface
- `Core.Http.Client` - Foundation HTTP operations

**Cache (3 modules)**
- `Core.Cache` - Unified caching interface
- `Core.Cache.Behaviour` - Cache behaviour definition
- `Core.Cache.EtsAdapter` - ETS-based cache implementation

**Observability (4 modules) - CONSOLIDATED from 8**
- `Core.Observability.Health` - **UNIFIED: All health checking (was 8 modules)**
- `Core.Observability.Telemetry` - Consolidated telemetry and metrics
- `Core.Observability.Monitoring` - System monitoring
- `Core.Observability.UnifiedStatus` - Status aggregation

**ShipTypes (5 modules) - SIMPLIFIED from 7**
- `Core.ShipTypes.CSV` - CSV data orchestration
- `Core.ShipTypes.DataProcessor` - **UNIFIED: Parsing + validation (was 2 modules)**
- `Core.ShipTypes.Info` - Ship type information
- `Core.ShipTypes.Cache` - Ship type caching
- `Core.ShipTypes.Updater` - Ship type updates

**Support (4 modules) - CONSOLIDATED from 7**
- `Core.Support.Error` - **ENHANCED: Error handling + standardization (was 2 modules)**
- `Core.Support.Utils` - **UNIFIED: Time, retry, pubsub utilities (was 4 modules)**
- `Core.Support.SupervisedTask` - Supervised async tasks
- `Core.Support.BatchProcessor` - Batch processing with Flow

**Other Core (~4 modules)**
- `Core.EtsOwner` - ETS table management
- `Core.LoggerMetadata` - Logger metadata configuration
- `Core.Systems.KillmailProcessor` - System killmail processing
- `Core.Types` - Type definitions

#### Domain Models (`/domain/` - unchanged)
- `Domain.Killmail` - Core killmail data structures
- `Domain.Character` - Character-related models
- `Domain.System` - Solar system models
- `Domain.ShipType` - Ship type definitions

#### Data Ingestion (`/ingest/` - simplified pipeline & HTTP)
**HTTP & ESI (5 modules) - SIMPLIFIED: Uses Core.Http foundation**
- `Ingest.Http.Client` - **Service-specific wrapper (reduced from 598 to 248 lines)**
- `Ingest.Http.ClientBehaviour` - Extended HTTP client interface
- `Ingest.Http.Param` - Parameter encoding and validation
- `Ingest.ESI.Client` - **ESI API client (uses consolidated HTTP)**
- `Ingest.ESI.ClientBehaviour` - ESI client interface

**Killmails Pipeline (Simplified from 6 to 3 stages)**
- `Ingest.Killmails.UnifiedProcessor` - Orchestrates 3-stage pipeline
- `Ingest.Killmails.Pipeline.Validation` - Combined parsing + validation
- `Ingest.Killmails.Pipeline.Enrichment` - Combined data building + enrichment
- `Ingest.Killmails.Pipeline.EsiFetcher` - ESI data fetching
- `Ingest.Killmails.ZkbClient` - zKillboard client
- `Ingest.Killmails.Transformations` - Data transformations
- `Ingest.Killmails.TimeFilters` - Time-based filtering
- `Ingest.Killmails.CharacterCache` - Character caching
- `Ingest.Killmails.CharacterMatcher` - Character matching

**Rate Limiting & Streaming (4 modules) - UNIFIED rate limiting**
- `Ingest.SmartRateLimiter` - **UNIFIED: Token bucket + advanced features (dual-mode)**
- `Ingest.RequestCoalescer` - Request deduplication
- `Ingest.RedisQ` - Real-time stream consumer
- `Ingest.HistoricalFetcher` - Historical data fetching

#### Subscription Management (`/subs/` - 14 modules)
- `Subs.SubscriptionManager` - Core subscription orchestration
- `Subs.SubscriptionRegistry` - Subscription registration
- `Subs.SubscriptionSupervisor` - Subscription supervision
- `Subs.SubscriptionWorker` - Subscription processing
- `Subs.Preloader` - Killmail preloading logic
- `Subs.Subscriptions.BaseIndex` - Index base implementation
- `Subs.Subscriptions.CharacterIndex` - Character indexing
- `Subs.Subscriptions.SystemIndex` - System indexing
- `Subs.Subscriptions.Filter` - Subscription filtering
- `Subs.Subscriptions.Broadcaster` - PubSub broadcasting
- `Subs.Subscriptions.WebhookNotifier` - Webhook delivery
- `Subs.Subscriptions.Preloader` - Subscription preloading
- `Subs.WebSocket.Info` - WebSocket information

#### Server-Sent Events (`/sse/`)
- `SSE.FilterParser` - Query parameter parsing for SSE streams
- `SSE.Broadcaster` - SSE message broadcasting with Phoenix PubSub

#### Debug & Analysis (`/debug/`)
- `Debug.ConnectionAnalyzer` - WebSocket connection leak diagnostics
- `Debug.ConnectionCleanup` - Connection cleanup utilities

#### Web Interface (`/wanderer_kills_web/`)
- REST API controllers with OpenAPI 3.0 documentation
- WebSocket channels for real-time subscriptions
- SSE endpoints for streaming data
- Real-time dashboard for system monitoring

## Key Design Patterns

### Simplified Architecture Patterns

1. **Unified Test Infrastructure** (Sprint 1)
   - Single `WandererKills.UnifiedTestCase` with configuration options
   - Consolidated test helpers (10 → 4 modules)
   - 97% reduction in subscription test code

2. **3-Stage Processing Pipeline** (Sprint 2)
   ```elixir
   # Before: 6 stages with complex coordination
   # After:  3 clear stages
   Killmail → Validation → Enrichment → Storage
   ```

3. **Focused Cache Namespaces** (Sprint 3)
   ```elixir
   :killmails  # Hot data (5 min TTL)
   :systems    # System data (1 hr TTL)
   :esi_data   # External API data (24 hr TTL)
   :temp_data  # Processing artifacts (5 min TTL)
   ```

4. **Consolidated Module Pattern** (Sprint 4)
   - Health checks: 8 → 1 module
   - Support utilities: 7 → 4 modules
   - HTTP infrastructure: Layered architecture

### Behaviours for Testability

All external service clients implement behaviours, allowing easy mocking in tests:
- `Http.ClientBehaviour` - HTTP client interface
- `ESI.ClientBehaviour` - ESI API interface  
- `Core.Observability.Health` - Unified health check system (behaviour included)
- `Subs.Subscriptions.IndexBehaviour` - Subscription index interface
- `Core.Cache.Behaviour` - Cache interface
- `Core.Storage.Behaviour` - Storage interface

### Supervised Async Work

All async operations use `Core.SupervisedTask`:
```elixir
Core.SupervisedTask.start_child(
  fn -> process_data() end,
  task_name: "process_data",
  metadata: %{data_id: id}
)
```

### Standardized Error Handling

All errors use `Core.Error` for consistency:
```elixir
{:error, Core.Error.http_error(:timeout, "Request timed out", true)}
{:error, Core.Error.validation_error(:invalid_format, "Invalid data")}
```

### High-Performance Indexing

Subscription indexes provide sub-microsecond lookups:
```elixir
# Character operations: ~7.64 μs per lookup
# System operations: ~8.32 μs per lookup
# Memory efficient: ~0.13 MB per index
```

### Event-Driven Architecture

- Phoenix PubSub for internal communication
- Storage events for data changes
- Telemetry events for monitoring

## Common Development Tasks

### Adding New API Endpoints

1. Define route in `router.ex`
2. Create controller action
3. Implement context function
4. Add tests for both layers

### Adding External Service Clients

1. Define behaviour in `client_behaviour.ex`
2. Implement client using `Http.Client`
3. Configure mock in test environment
4. Use dependency injection via config

### Processing Pipeline Extensions

1. Add new stage in `pipeline/` directory
2. Implement behaviour callbacks
3. Update `UnifiedProcessor` to include stage
4. Add comprehensive tests

### Health Check Extensions

1. Add new component check to `Core.Observability.Health`
2. Implement `check_component/2` for new component
3. Add metrics collection in `get_component_metrics/2`
4. Test health check and metrics scenarios

## Configuration Patterns

### Environment Configuration

- Base: `config/config.exs`
- Environment: `config/{dev,test,prod}.exs`
- Runtime: `config/runtime.exs`
- Access via: `WandererKills.Config`

### Feature Flags

- Event streaming: `:storage, :enable_event_streaming`
- RedisQ start: `:start_redisq`
- Monitoring intervals: `:monitoring, :status_interval_ms`
- Smart rate limiting: `:features, :smart_rate_limiting`
- Request coalescing: `:features, :request_coalescing`

### Enhanced Configuration Options

```elixir
# Subscription limits (significantly increased)
validation: [
  max_subscribed_systems: 10_000,     # Up from 50
  max_subscribed_characters: 50_000   # Up from 1,000
]

# SSE configuration
sse: [
  max_connections: 100,
  max_connections_per_ip: 10,
  heartbeat_interval: 30_000,
  connection_timeout: 300_000
]

# Smart rate limiter
smart_rate_limiter: [
  max_tokens: 150,
  refill_rate: 75,
  circuit_failure_threshold: 10,
  max_queue_size: 5000
]
```

## Best Practices

### Naming Conventions

- Use `killmail` consistently (not `kill`)
- `get_*` for cache/local operations
- `fetch_*` for external API calls
- `list_*` for collections
- `_async` suffix for async operations

### Cache Keys

- Killmails: `"killmail:{id}"`
- Systems: `"system:{id}"`  
- ESI data: `"esi:{type}:{id}"`
- Ship types: `"ship_types:{id}"`

### Testing Strategy

- Mock external services via behaviours using Mox
- Test public APIs, not implementation details
- Use factories and StreamData for property-based testing
- Comprehensive error case coverage with edge cases
- Parallel test execution for performance
- Integration tests for end-to-end scenarios

### Performance Considerations

**Validated Performance Metrics (Sprint 6):**
- Cache operations: 4.768 μs read, 6.787 μs write (10-15x better than target)
- Storage operations: 5.151 μs with event streaming (194x better than target)
- Subscription lookups: 7.64 μs (character), 8.32 μs (system)
- Memory usage: <1 KB per subscription, <1 MB for 1000 active subscriptions

**Best Practices:**
- Batch operations when possible using Flow
- Use ETS for high-frequency reads (sub-microsecond lookups)
- Implement circuit breakers for external services
- Monitor memory usage of GenServers and ETS tables
- Use request coalescing to reduce duplicate API calls
- Leverage smart rate limiting to prevent API exhaustion

### Scalability Metrics

- **WebSocket Support:** 10,000+ concurrent clients
- **SSE Connections:** 1,000+ concurrent streams  
- **Processing Throughput:** 1,000+ kills/minute
- **Character Subscriptions:** Up to 50,000 characters
- **System Subscriptions:** Up to 10,000 systems
- **Sub-microsecond Operations:** Character (~7.64 μs) and System (~8.32 μs) lookups

## Simplification Documentation

- **Sprint Summaries**: `/app/SPRINT_[1-6]_SUMMARY.md`
- **Final Summary**: `/app/FINAL_SIMPLIFICATION_SUMMARY.md`
- **Architecture Changes**: Documented inline above
- **Migration Guide**: See migration guide document
- **Performance Validation**: `/app/test/performance/`

# important-instruction-reminders
Do what has been asked; nothing more, nothing less.
NEVER create files unless they're absolutely necessary for achieving your goal.
ALWAYS prefer editing an existing file to creating a new one.
NEVER proactively create documentation files (*.md) or README files. Only create documentation files if explicitly requested by the User.