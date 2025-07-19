# WandererKills Cache Strategy Documentation

## Overview

This document outlines the simplified caching strategy implemented in Sprint 3, which reduced cache complexity while maintaining performance and preserving event streaming functionality.

## Cache Architecture

### Simplified Namespace System

**Before (8 namespaces):**
- `killmails` (5min TTL)
- `systems` (1hr TTL)  
- `characters` (24hr TTL)
- `corporations` (24hr TTL)
- `alliances` (24hr TTL)
- `ship_types` (24hr TTL)
- `groups` (24hr TTL)
- `character_extraction` (5min TTL)

**After (4 namespaces):**
- `killmails` - Killmail data (5min TTL)
- `systems` - System-related data (1hr TTL)
- `esi_data` - All ESI data: characters, corps, alliances, ships (24hr TTL)
- `temp_data` - Temporary processing data (5min TTL)

### Cache Key Format

**Simplified Format:** `namespace:identifier`

**Examples:**
- `killmails:123456789` - Killmail data
- `systems:30000142` - System data
- `esi_data:character:12345` - Character data
- `esi_data:corporation:98765` - Corporation data
- `esi_data:alliance:54321` - Alliance data
- `esi_data:ship:587` - Ship type data
- `esi_data:group:25` - Ship group data
- `temp_data:extraction:67890` - Temporary extraction data

## Cache Strategy by Data Type

### 1. Hot Data (Short TTL)

**Killmails (5min TTL)**
- Frequently accessed during active periods
- Short TTL to ensure fresh data for real-time subscriptions
- Keys: `killmails:{killmail_id}`

**Temporary Data (5min TTL)**
- Processing artifacts, character extraction results
- Short TTL for cleanup of intermediate data
- Keys: `temp_data:{type}:{id}`

### 2. System Data (Medium TTL)

**Systems (1hr TTL)**
- System information, recent killmails, fetch timestamps
- Medium TTL balances freshness with API efficiency
- Keys: `systems:{system_id}`

### 3. External API Data (Long TTL)

**ESI Data (24hr TTL)**
- Character, corporation, alliance, ship type information
- Long TTL since this data changes infrequently
- All consolidated under `esi_data` namespace
- Keys: `esi_data:{type}:{id}`

## Cache Interface

### Core Operations

```elixir
# Basic operations
Cache.get(namespace, id)
Cache.put(namespace, id, value)
Cache.delete(namespace, id)
Cache.exists?(namespace, id)

# Convenience functions for ESI data
Cache.get_character(character_id)
Cache.put_character(character_id, data)
Cache.get_corporation(corp_id)
Cache.put_corporation(corp_id, data)
Cache.get_alliance(alliance_id)
Cache.put_alliance(alliance_id, data)
Cache.get_ship_type(ship_type_id)
Cache.put_ship_type(ship_type_id, data)

# Batch operations
Cache.get_many(namespace, ids)
Cache.clear_namespace(namespace)

# Statistics and monitoring
Cache.stats()
Cache.size()
Cache.namespace_stats(namespace)
```

## Storage vs Cache Strategy

### When to Use ETS (Direct Storage)
- **Killmail storage**: Hot data with event streaming requirements
- **Subscription indexes**: High-frequency lookups requiring sub-microsecond performance
- **Real-time counters**: System kill counts, client offsets

### When to Use Cachex (Cache Layer)
- **ESI API responses**: External data with defined TTLs
- **Processed results**: Enriched data that's expensive to compute
- **Temporary artifacts**: Processing intermediates with cleanup needs

### Event Streaming Preservation

The simplified cache strategy maintains full compatibility with event streaming:

**ETS Tables (Preserved):**
- `:killmails` - Primary killmail storage
- `:system_killmails` - System-killmail associations
- `:system_kill_counts` - Kill count statistics
- `:system_fetch_timestamps` - Fetch timestamp tracking
- `:killmail_events` - Event streaming (if enabled)
- `:client_offsets` - Client consumption tracking (if enabled)
- `:counters` - Event sequence counters (if enabled)

**Cache Integration:**
- Cache layer sits above ETS storage
- No interference with event streaming operations
- WebSocket and SSE functionality fully preserved

## Performance Characteristics

### Cache Hit Ratios (Expected)
- **ESI Data**: 95%+ (data changes infrequently)
- **Killmails**: 70-80% (depends on access patterns)
- **Systems**: 85-90% (moderate change frequency)
- **Temp Data**: 60-70% (short-lived processing data)

### Memory Usage
- **Reduced overhead**: Fewer namespace prefixes
- **Better locality**: Related ESI data grouped together
- **Efficient TTLs**: Automatic cleanup of stale data

## Migration Notes

### Code Changes Required
1. **ESI Client Updates**: Modified to use new convenience functions
2. **Cache Key Updates**: Simplified key format throughout codebase
3. **Namespace Consolidation**: All ESI data moved to single namespace

### Backward Compatibility
- **API Unchanged**: External interfaces remain the same
- **Event Streaming Intact**: No changes to WebSocket/SSE functionality
- **Storage Preserved**: All ETS operations continue as before

## Monitoring and Observability

### Cache Metrics
```elixir
# Overall cache statistics
Cache.stats()
#=> %{hit_rate: 0.85, size: 15420, ...}

# Namespace-specific statistics  
Cache.namespace_stats(:esi_data)
#=> %{
#     namespace: :esi_data,
#     entry_count: 1250,
#     total_size_bytes: 2048576,
#     ttl: 86400000
#   }
```

### Health Checks
- Cache availability and responsiveness
- Namespace size monitoring
- TTL effectiveness analysis
- Hit ratio tracking by namespace

## Best Practices

### Key Design
1. **Consistent Format**: Always use `namespace:identifier`
2. **Clear Hierarchy**: Use `:` separators for sub-types (e.g., `esi_data:character:123`)
3. **Avoid Deep Nesting**: Maximum 3 levels (`namespace:type:id`)

### TTL Strategy
1. **Match Data Volatility**: Shorter TTL for frequently changing data
2. **Balance API Costs**: Longer TTL for expensive external API calls
3. **Consider Access Patterns**: Frequently accessed data can have shorter TTL

### Error Handling
1. **Graceful Degradation**: Cache misses should not break functionality
2. **Fallback Strategies**: Always have source-of-truth fallback
3. **Monitoring**: Track cache failures and degraded performance

## Future Considerations

### Potential Optimizations
1. **Cache Warming**: Pre-populate frequently accessed data
2. **Smart Invalidation**: Invalidate related entries on updates
3. **Adaptive TTLs**: Adjust TTLs based on access patterns
4. **Distributed Caching**: Consider Redis for multi-node setups

### Scaling Considerations
1. **Memory Limits**: Monitor total cache size vs available memory
2. **Eviction Policies**: Current LRU policy works well for most use cases
3. **Namespace Isolation**: Each namespace can be scaled independently

## Conclusion

The simplified 4-namespace cache strategy provides:
- **50% reduction** in namespace complexity
- **Clearer data organization** with logical groupings
- **Preserved functionality** including event streaming
- **Better maintainability** with consistent patterns
- **Improved monitoring** with namespace-specific metrics

The strategy balances simplicity with performance, making the cache system easier to understand and maintain while preserving all existing functionality.