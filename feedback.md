In lib/wanderer_kills/ingest/killmails/batch_processor.ex around lines 76 to 77,
replace the equality check "matching_killmails == []" with pattern matching to
check for an empty list. Use a pattern match like "[] = matching_killmails" or
match directly in a function clause or case statement to handle the empty list
scenario more idiomatically.

In lib/wanderer_kills/ingest/killmails/batch_processor.ex around lines 34 to 53,
the current implementation uses Enum.reduce to process character IDs
sequentially, which can be a performance bottleneck for large datasets. To
improve performance, refactor the code to use Task.async_stream for concurrent
processing of CharacterIndex.find_subscriptions_for_character calls, collecting
results concurrently and then merging them into the subscription_character_map.

In lib/wanderer_kills/core/observability/monitoring.ex around lines 466 to 470,
the function get_cache_stats_internal/1 calls Cache.stats() assuming it always
returns a map, but it should handle possible errors. Modify the function to
catch any exceptions or error tuples from Cache.stats() and return a safe
default map or an error indication, ensuring the function does not crash and
handles failures gracefully.

In lib/wanderer_kills/core/observability/monitoring.ex around lines 82 to 84,
the report_status_now/0 function uses GenServer.cast which is asynchronous and
does not guarantee message delivery. To address this, add a synchronous version
of the function using GenServer.call to ensure the message is received and
handled, or update the documentation of report_status_now/0 to clearly state
that it is asynchronous and does not guarantee delivery.

In lib/wanderer_kills/core/observability/monitoring.ex around lines 52 to 60,
remove the commented-out module attributes @report_interval_ms and
@default_api_metrics entirely instead of leaving them commented out, as they are
unused and clutter the code.

In the .gitignore file at line 37, the entry "node_modules" should have a
trailing slash added to it to indicate it is a directory and maintain style
consistency with other entries. Update the line to "node_modules/" to clearly
specify ignoring the directory.

In docs/ELIXIR_CLIENT_GUIDE.md around lines 361 to 362, the function
get_event_type() is called but not defined anywhere. Define the get_event_type()
function appropriately in the code or replace the call with a valid function or
value that returns the expected event type to fix the undefined function
reference error.

In docs/ELIXIR_CLIENT_GUIDE.md around lines 760 to 766, the markdown formatting
is incorrect for the list and link. Fix the markdown by ensuring the list items
are properly formatted with consistent bullet points and spacing, and verify the
link to the API & Integration Guide is correctly formatted as a markdown link
with square brackets for the text and parentheses for the URL.

In lib/wanderer_kills/core/cache.ex around lines 143 to 146, the put_character
function returns :ok or an error tuple, while other put operations return {:ok,
boolean()} or error tuples. To fix this inconsistency, modify the put_character
function to return {:ok, boolean()} on success, matching the other put
operations, by adjusting the return value accordingly.

In lib/wanderer_kills/core/cache.ex around lines 232 to 244, the get_or_set
function handles both {:ok, value} tuples and raw values returned from the
callback, but this behavior is not clearly documented. Add clear documentation
comments above the function explaining that the callback can return either {:ok,
value}, {:error, reason}, or a raw value, and describe how each case is handled
to improve code clarity and maintainability.

In lib/wanderer_kills/core/cache.ex around lines 410 to 417, the stream
filtering logic that checks if keys start with the namespace prefix should be
extracted into a separate private function to improve readability and avoid
duplication. Create a private function that takes the stream and namespace and
returns the filtered stream, then use this function inside
calculate_cachex_namespace_stats to replace the inline Stream.filter call.

In lib/wanderer_kills/core/cache.ex around lines 410 to 417, the stream
filtering logic that checks if keys start with the namespace prefix should be
extracted into a separate private function to improve readability and avoid
duplication. Create a private function that takes the stream and namespace and
returns the filtered stream, then use this function inside
calculate_cachex_namespace_stats to replace the inline Stream.filter call.

In lib/wanderer_kills/core/observability/metrics.ex around lines 1227 to 1237,
the current safe_metric_atom function dynamically creates atoms which risks atom
table exhaustion. Refactor this by implementing a registry (e.g., a Map or ETS
table) of allowed metric names and only convert strings to atoms if they exist
in this registry. This avoids creating new atoms dynamically and ensures only
predefined atoms are used.

In lib/wanderer_kills/core/observability/monitoring.ex around lines 461 to 471,
the catch clause is unreachable because the rescue clause already handles all
exceptions. Remove the entire catch clause starting at line 468 to eliminate
dead code and keep only the rescue block for error handling.
In lib/wanderer_kills/core/observability/metrics.ex around lines 1237 to 1242,
the function reconcile_websocket_connection_stats/1 is currently a placeholder
with no implementation. Add a TODO comment inside the function to clearly
indicate that this is a planned feature for future enhancement, or alternatively
create an issue in the project tracker referencing this function to ensure the
reconciliation of WebSocket connection stats is implemented later.

In lib/wanderer_kills/core/observability/metrics.ex around lines 403 to 408, the
code assumes build_metric_name always returns {:ok, atom}, but if
safe_metric_atom returns :invalid_metric, metrics get recorded under a generic
invalid name causing silent failures. Modify the functions to handle the
{:error, reason} tuple returned by build_metric_name, and in the calling code
check the result before incrementing counters, logging or returning early if the
metric name is invalid. Apply similar changes to lines 415-423 and 429-432 to
ensure all metric name usages handle invalid cases properly.

In lib/wanderer_kills/core/cache.ex around lines 462 to 480, replace the use of
Enum.uniq with MapSet to improve performance when handling unique values.
Convert the list to a MapSet, add the new element, then convert back to a list
before storing. This change applies to both add_active_system and
add_system_killmail functions to ensure uniqueness more efficiently.

In lib/wanderer_kills/core/cache.ex around lines 324 to 340, the functions stats
and size return default empty values on error without logging, which can hide
failures. Modify both functions to log an error message when the cache_adapter
call returns an error before returning the default value, ensuring failures are
visible for monitoring and debugging.


In lib/wanderer_kills/core/cache.ex around lines 207 to 216, the get_many
function fetches cache entries sequentially, which can be slow for large ID
lists. Refactor the function to use Task.async_stream to fetch each ID
concurrently, collecting results into a map. This will improve performance by
parallelizing the cache fetch operations while preserving the existing behavior
of including only successful fetches.

lib/wanderer_kills/core/cache.ex (1)
157-163: Fix inconsistent return types in put_corporation and put_alliance.

Similar to put_character, these functions return :ok | error() instead of {:ok, boolean()} | error(), creating API inconsistency.

-  @spec put_corporation(integer(), map()) :: {:ok, boolean()} | error()
+  @spec put_corporation(integer(), map()) :: {:ok, boolean()} | error()
  def put_corporation(corp_id, corp_data) when is_integer(corp_id) do
-    case put(:esi_data, "corporation:#{corp_id}", corp_data) do
-      {:ok, _} -> :ok
-      error -> error
-    end
+    put(:esi_data, "corporation:#{corp_id}", corp_data)
  end

-  @spec put_alliance(integer(), map()) :: {:ok, boolean()} | error()
+  @spec put_alliance(integer(), map()) :: {:ok, boolean()} | error()
  def put_alliance(alliance_id, alliance_data) when is_integer(alliance_id) do
-    case put(:esi_data, "alliance:#{alliance_id}", alliance_data) do
-      {:ok, _} -> :ok
-      error -> error
-    end
+    put(:esi_data, "alliance:#{alliance_id}", alliance_data)
  end
Also applies to: 176-182




lib/wanderer_kills/core/cache.ex (1)
116-124: Consider propagating errors in exists? function.

The function currently returns false for all errors, which could mask underlying cache issues. Consider returning a result tuple to distinguish between "key doesn't exist" and "cache error occurred".

-  @spec exists?(namespace(), id()) :: boolean()
+  @spec exists?(namespace(), id()) :: {:ok, boolean()} | error()
  def exists?(namespace, id) when is_atom(namespace) do
    key = build_key(namespace, id)

    case cache_adapter().exists?(@cache_name, key) do
-      {:ok, exists} -> exists
-      {:error, _reason} -> false
+      {:ok, exists} -> {:ok, exists}
+      {:error, reason} -> 
+        Logger.error("Cache exists? failed", namespace: namespace, id: id, error: reason)
+        {:error, Error.cache_error(:exists_failed, "Failed to check existence", %{reason: reason})}
    end
  end
lib/wanderer_kills/core/storage/memory_monitor.ex (1)
181-189: Fix handling of :undefined values from ETS info calls

The pipeline failures indicate an arithmetic error when :ets.info returns :undefined (not nil). While the change on line 189 handles nil values, ETS actually returns :undefined when a table doesn't exist.

Apply this fix to properly handle both nil and :undefined:

-      {:killmails, :ets.info(:killmails, :memory) || 0},
-      {:system_killmails, :ets.info(:system_killmails, :memory) || 0},
-      {:system_kill_counts, :ets.info(:system_kill_counts, :memory) || 0},
-      {:system_fetch_timestamps, :ets.info(:system_fetch_timestamps, :memory) || 0},
-      {:killmail_events, :ets.info(:killmail_events, :memory) || 0},
-      {:client_offsets, :ets.info(:client_offsets, :memory) || 0}
+      {:killmails, safe_ets_memory(:killmails)},
+      {:system_killmails, safe_ets_memory(:system_killmails)},
+      {:system_kill_counts, safe_ets_memory(:system_kill_counts)},
+      {:system_fetch_timestamps, safe_ets_memory(:system_fetch_timestamps)},
+      {:killmail_events, safe_ets_memory(:killmail_events)},
+      {:client_offsets, safe_ets_memory(:client_offsets)}
And add this helper function:

defp safe_ets_memory(table_name) do
  case :ets.info(table_name, :memory) do
    :undefined -> 0
    nil -> 0
    memory -> memory
  end
end
♻️ Duplicate 