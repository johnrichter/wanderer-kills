# TODO: Valid Unfixed Issues

This document contains validated issues from the codebase that still need to be addressed. Issues are organized by priority and impact.

## High Priority / Performance Impact

### 1. Dynamic Atom Creation Risk
**File:** `lib/wanderer_kills/core/observability/metrics.ex:324-332`
**Issue:** The `safe_atom/1` function uses `String.to_atom/1` to create new atoms dynamically, which risks exhausting the BEAM atom table if given untrusted input.
**Solution:** Implement an allow-list or an ETS cache to store and reuse atoms for known metric names, preventing unbounded atom creation from arbitrary or user-supplied strings.
**Complexity:** High - requires careful design to prevent atom table exhaustion

### 2. Performance Issue with Subscription List Polling
**File:** `lib/wanderer_kills/subs/websocket/info.ex:91-94`
**Issue:** The call to `SubscriptionManager.list_subscriptions/0` happens on every status poll, which may cause performance issues if the subscription list grows large.
**Solution:** Implement caching or rate-limiting for the subscription list retrieval to reduce per-request allocations and improve efficiency, ensuring the cached data is refreshed appropriately to maintain accuracy.
**Complexity:** Medium - requires cache invalidation strategy

### 3. Rate Limiting Improvements
**File:** `lib/wanderer_kills/ingest/historical_fetcher.ex:485-492`
**Issue:** Hard-coded 60s sleep on rate-limit is a blunt, fixed delay.
**Solution:** If zkillboard returns a Retry-After header or the limiter exposes the expected wait, leverage that for faster recovery and less idle time.
**Example:**
```elixir
{:error, %Error{type: :rate_limit, retry_after: ms}} ->
  Logger.warning("Rate limited, waiting #{ms} ms", system_id: system_id)
  Process.sleep(ms)
  :retry
```
**Complexity:** Medium - requires HTTP header parsing and fallback logic

## Medium Priority / Code Quality

### 4. Configuration Optimization
**File:** `lib/wanderer_kills/ingest/esi/client.ex:495-496`
**Issue:** The call to `Application.get_env/3` is performed every time the function runs, causing repeated look-ups.
**Note:** This was intentionally not applied due to test compatibility issues with compile-time resolution. Runtime configuration access remains for testability.
**Complexity:** Low - but requires solving test compatibility

## Error Handling & Observability

### 5. Enhanced Error Logging
**File:** `lib/wanderer_kills/core/observability/statistics.ex:324-326`
**Issue:** The rescue block catches all exceptions and returns `{:error, error}` without logging, which reduces visibility into failures.
**Solution:** Add proper logging inside the rescue block to record the error details before returning the error tuple.
**Complexity:** Low - add logging

### 6. Stack Trace Preservation
**File:** `lib/wanderer_kills/ingest/killmails/time_filters.ex:316-318`
**Issue:** The current rescue block catches exceptions but discards the stack trace, hindering debugging.
**Solution:** Wrap the `Enum.filter` call inside an explicit `try ... rescue` block that re-raises the error with the original stack trace or propagates it properly.
**Complexity:** Medium - requires careful exception handling

### 7. ETS Access Error Logging
**File:** `lib/wanderer_kills/core/observability/unified_status.ex:490-492`
**Issue:** The rescue clause in `safe_ets_info/2` silently swallows errors when accessing ETS info, which can hide issues.
**Solution:** Modify the rescue block to log a debug or warning message with the error details before returning 0.
**Complexity:** Low - add logging

### 8. Safe Apply Error Logging
**File:** `lib/wanderer_kills/core/observability/unified_status.ex:469-473`
**Issue:** The `safe_apply/4` function currently rescues and catches all exceptions silently, which hinders debugging.
**Solution:** Modify the rescue block to log a warning message including the error details before returning the default value.
**Complexity:** Low - add logging

## Code Structure & Maintainability

### 9. Code Duplication Removal
**File:** `lib/wanderer_kills/ingest/killmails/enrichment/batch_enricher.ex:50-67`
**Issue:** The rescue and catch blocks contain duplicated code for logging errors and returning error tuples.
**Solution:** Refactor by extracting the common logging and error tuple construction logic into a private helper function.
**Complexity:** Low - extract common function

## Code Style & Minor Issues

### 10. Module Reference Cleanup
**File:** `lib/wanderer_kills/core/observability/telemetry.ex:86`
**Issue:** The alias `__MODULE__` should be removed to prevent potential name collisions with the `:telemetry` library.
**Solution:** Instead of aliasing `__MODULE__`, use the full module name or `__MODULE__` directly in function captures.
**Complexity:** Low - replace alias with direct references

### 11. Telemetry Alias Consistency
**File:** `lib/wanderer_kills/ingest/killmails/character_cache.ex:192-196`
**Issue:** The rescue block calls `:telemetry.execute/3` directly to emit a bypass event, but the module already aliases Telemetry.
**Solution:** Replace the direct call to `:telemetry.execute/3` with a consistent telemetry pattern.
**Complexity:** Low - use existing pattern

### 12. Test Pattern Matching
**File:** `test/support/shared_contexts.ex:139`
**Issue:** The call to `KillmailStore.clear/0` currently ignores its result silently, which can hide errors during test setup.
**Solution:** Modify the code to explicitly match the result of `KillmailStore.clear/0`.
**Complexity:** Low - add pattern matching

## Error Handling Improvements

### 13. Broader Exception Catching
**File:** `lib/wanderer_kills/ingest/killmails/batch_processor.ex:324-330`
**Issue:** The current rescue clause only catches `ArgumentError`, but `CharacterCache.extract_characters_cached/1` can also raise `:exit` or other runtime errors like ETS table crashes.
**Solution:** Broaden the rescue clause to catch all exceptions or errors that might occur during extraction, or refactor to return result tuples.
**Complexity:** Medium - requires analysis of possible exceptions

### 14. Test Exception Handling Improvement
**File:** `test/wanderer_kills/subscriptions/base_index_test.exs:45-57`
**Issue:** The `safe_clear/0` function currently rescues all exceptions and catches all exits, which hides legitimate errors.
**Solution:** Modify the rescue clause to only catch expected exceptions and re-raise unexpected ones.
**Complexity:** Medium - requires understanding of expected vs unexpected errors

## Architecture Issues

### 15. Metrics Collection Timing
**File:** `lib/wanderer_kills/core/observability/monitoring.ex:163-166, 173-176, 183-186`
**Issue:** The functions call `Metrics.increment_*` immediately after an asynchronous `GenServer.cast`, which can cause metrics to increment even if the cast fails.
**Solution:** Move the `Metrics.increment_*` calls inside the GenServer `handle_cast` callbacks.
**Complexity:** Medium - requires understanding of GenServer lifecycle

---

## Summary

- **Total Valid Issues:** 15
- **High Priority:** 3
- **Medium Priority:** 1
- **Error Handling:** 4
- **Code Quality:** 7

## Notes

- Items are ordered by priority and impact
- Many of these changes should be done incrementally with proper testing
- Some items may require coordination with other team members for architecture decisions
- Consider creating separate PRs for groups of related changes rather than one massive PR