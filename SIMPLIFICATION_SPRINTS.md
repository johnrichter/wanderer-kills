# WandererKills Simplification - Sprint Plan

## Overview
This document breaks down the simplification recommendations into 2-week sprints, preserving the event streaming functionality which is actively used for WebSocket and SSE features.

---

## Sprint 1: Test Infrastructure & Quick Wins (Weeks 1-2)

### Goals
- Reduce test complexity without losing coverage
- Remove unused features and configurations
- Consolidate redundant modules

### Tasks

#### Test Infrastructure (5 days)
- [ ] Merge 3 test case modules into 1 configurable module
  - Create `WandererKills.TestCase` with options: `async`, `mocks`, `clear_indexes`
  - Migrate existing tests to use new unified test case
- [ ] Remove redundant subscription index tests
  - Keep only pattern-based tests (`*_unified_test.exs`)
  - Delete verbose individual test files
- [ ] Consolidate test helpers from ~10 to ~4 modules
  - Merge overlapping functionality
  - Create clear, focused helper modules

#### Configuration Cleanup (3 days)
- [ ] Remove unused feature flags
  - Delete smart_rate_limiting configuration
  - Delete request_coalescing configuration
- [ ] Move ship type IDs from config to data file
  - Create `priv/data/ship_types.json`
  - Update ship type loader to read from file
- [ ] Simplify rate limiter config to basic token bucket

#### Module Consolidation (2 days)
- [ ] Merge 5 health check modules into 1 configurable module
  - Create `Core.Observability.HealthCheck` with check types
  - Remove individual health check modules
- [ ] Merge Domain context into Core
  - Move 5 domain modules to `Core.Models`
  - Update all references
  - Remove Domain boundary configuration

### Deliverables
- Simplified test suite with same coverage
- Cleaner configuration without unused features
- Reduced module count by ~15 modules

---

## Sprint 2: Simplify Processing Pipeline (Weeks 3-4)

### Goals
- Reduce pipeline complexity from 6 to 3 stages
- Remove unnecessary abstractions
- Maintain data quality and enrichment

### Tasks

#### Pipeline Consolidation (6 days)
- [ ] Merge Parser and Validator into single validation stage
  - Create `Pipeline.Validation` combining both responsibilities
  - Remove separate Parser and Validator modules
- [ ] Merge DataBuilder and Enricher into single enrichment stage
  - Create `Pipeline.Enrichment` handling all data augmentation
  - Remove separate DataBuilder and Enricher modules
- [ ] Remove Coordinator pattern
  - Move coordination logic directly into UnifiedProcessor
  - Simplify pipeline orchestration

#### Simplify UnifiedProcessor (3 days)
- [ ] Refactor to use 3-stage pipeline
  - Validate → Enrich → Store
  - Remove intermediate transformation steps
- [ ] Simplify error handling and monitoring
  - Consolidate error types
  - Streamline telemetry events

#### Update Tests (1 day)
- [ ] Update pipeline tests for new structure
- [ ] Ensure coverage remains comprehensive

### Deliverables
- Simplified 3-stage processing pipeline
- Reduced processing overhead
- Clearer data flow

---

## Sprint 3: Cache and Storage Optimization (Weeks 5-6)

### Goals
- Simplify caching strategy while preserving event streaming
- Reduce cache namespace complexity
- Optimize storage patterns

### Tasks

#### Cache Simplification (5 days)
- [ ] Reduce cache namespaces from 8 to 4
  - Keep: killmails, systems, esi_data, ship_types
  - Merge related namespaces
- [ ] Simplify cache key patterns
  - Remove complex prefix logic
  - Use simple, consistent key formats
- [ ] Create clear cache strategy documentation
  - When to use ETS vs Cachex
  - TTL guidelines

#### Storage Optimization (3 days)
- [ ] Review and optimize ETS table usage
  - Ensure event streaming tables are efficient
  - Document table purposes clearly
- [ ] Simplify storage interfaces
  - Remove unused storage methods
  - Consolidate similar operations

#### Core.Client Removal (2 days)
- [ ] Remove Core.Client facade
  - Update all callers to use modules directly
  - Remove unnecessary indirection

### Deliverables
- Simplified caching with clear patterns
- Optimized storage while preserving event streaming
- Reduced abstraction layers

---

## Sprint 4: Module Reorganization (Weeks 7-8)

### Goals
- Consolidate related modules
- Reduce Core module count
- Improve module cohesion

### Tasks

#### Core Module Consolidation (5 days)
- [ ] Merge Core.Support utilities
  - Combine small utility modules
  - Create focused utility modules
- [ ] Consolidate ship type modules
  - Create single `Core.ShipTypes` feature module
  - Remove separate CSV, Parser, Validator modules
- [ ] Reduce Core from 45 to ~25 modules
  - Group related functionality
  - Remove single-function modules

#### HTTP Client Consolidation (3 days)
- [ ] Merge HTTP client abstractions
  - Combine Http.Client and ESI.Client patterns
  - Create unified external API interface
- [ ] Simplify retry and backoff logic
  - Use consistent patterns across all clients

#### Documentation Update (2 days)
- [ ] Update architecture documentation
- [ ] Create module dependency diagram
- [ ] Update CLAUDE.md with new structure

### Deliverables
- Reduced Core module count by ~40%
- Clearer module organization
- Updated documentation

---

## Sprint 5: API Context Consolidation (Weeks 9-10)

### Goals
- Merge Subs and Web contexts into unified API context
- Maintain clear separation between subscription management and web interface
- Preserve WebSocket and SSE functionality

### Tasks

#### Context Merger (6 days)
- [ ] Create new API context structure
  ```
  api/
  ├── web/       # Phoenix controllers, views
  ├── channels/  # WebSocket channels
  ├── sse/       # Server-sent events
  └── subs/      # Subscription management
  ```
- [ ] Move Subs modules to API context
- [ ] Update boundary configuration
- [ ] Fix all module references

#### Subscription Simplification (3 days)
- [ ] Review subscription manager for simplification opportunities
- [ ] Ensure WebSocket and SSE event streaming unchanged
- [ ] Optimize broadcaster patterns

#### Integration Testing (1 day)
- [ ] Comprehensive testing of WebSocket functionality
- [ ] Verify SSE streaming works correctly
- [ ] Load test subscription system

### Deliverables
- Unified API context
- Preserved event streaming functionality
- Reduced from 5 to 3 contexts

---

## Sprint 6: Final Optimization & Cleanup (Weeks 11-12)

### Goals
- Address any remaining complexity
- Performance validation
- Documentation and knowledge transfer

### Tasks

#### Remaining Simplifications (4 days)
- [ ] Flatten remaining nested configurations
- [ ] Remove any dead code identified during refactoring
- [ ] Simplify error handling patterns
- [ ] Review and optimize telemetry events

#### Performance Validation (3 days)
- [ ] Benchmark processing pipeline performance
- [ ] Validate WebSocket connection handling
- [ ] Ensure SSE streaming performance maintained
- [ ] Memory usage analysis

#### Documentation & Handoff (3 days)
- [ ] Complete architecture documentation
- [ ] Create migration guide for any breaking changes
- [ ] Update all README files
- [ ] Conduct knowledge transfer session

### Deliverables
- Fully simplified codebase
- Performance validation report
- Complete documentation

---

## Success Metrics

### Per Sprint
- Sprint 1: 15 fewer modules, 30% less test code
- Sprint 2: Pipeline stages reduced from 6 to 3
- Sprint 3: Cache namespaces reduced from 8 to 4
- Sprint 4: Core modules reduced from 45 to 25
- Sprint 5: Contexts reduced from 5 to 3
- Sprint 6: Total modules ~70 (from 115)

### Overall
- Module count: 115 → ~70 (40% reduction)
- Test execution time: 20-30% faster
- Configuration lines: 50% reduction
- Maintained: All WebSocket and SSE functionality
- Improved: Developer onboarding time

## Risk Management

### Critical Paths
- Sprint 2: Pipeline changes must maintain data integrity
- Sprint 3: Cache changes must not impact event streaming
- Sprint 5: API consolidation must preserve WebSocket/SSE

### Mitigation Strategies
- Feature flags for gradual rollout of major changes
- Comprehensive testing before each sprint completion
- Performance benchmarks at each sprint boundary
- Rollback plans for each major change

## Notes
- Each sprint includes ~1 day buffer for unexpected issues
- Event streaming functionality is preserved throughout
- Focus on simplification without losing capabilities
- Regular stakeholder demos at sprint boundaries