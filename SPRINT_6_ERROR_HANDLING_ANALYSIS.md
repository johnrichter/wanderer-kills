# Sprint 6: Error Handling Simplification Analysis

## Overview

This analysis examines error handling patterns across the codebase to identify opportunities for simplification and consistency improvements. The codebase has a consolidated `Core.Support.Error` module, but there are still areas where error handling can be simplified.

## Current State

### Strengths

1. **Centralized Error Module**: `Core.Support.Error` provides a unified error structure with:
   - Standardized error domains (`:http`, `:cache`, `:killmail`, `:esi`, etc.)
   - Consistent error structure with `domain`, `type`, `message`, `details`, and `retryable` fields
   - Domain-specific convenience functions
   - Common error patterns (timeout, not_found, rate_limit, etc.)

2. **Good HTTP Error Handling**: The `Core.Http` module has comprehensive error handling:
   - Status code mapping
   - Retryable error detection
   - Telemetry integration
   - Consistent error transformation

3. **Pipeline Error Propagation**: The simplified 3-stage pipeline properly propagates errors with clear error paths.

### Problem Areas

## 1. Duplicate Error Creation Patterns

### Issue: Multiple Ways to Create Similar Errors

```elixir
# In Core.Http
{:error, Error.http_error(:timeout, "Request to #{url} timed out", true)}

# In pipeline/Validation
{:error, Error.validation_error(:missing_fields, "Missing required fields: #{Enum.join(fields, ", ")}")}

# In ESI.Client - verbose error creation
{:error,
 Error.esi_error(:empty_response, "Empty response body from ESI", true, %{
   entity_type: entity_type,
   entity_id: entity_id
 })}

# In SmartRateLimiter - inline error creation
{:error, Error.rate_limit_error("Circuit breaker is open", %{reason: :circuit_open})}
```

### Recommendation: Create Error Helper Module

```elixir
defmodule WandererKills.Core.Support.ErrorHelpers do
  @moduledoc """
  Helper functions for common error patterns to reduce boilerplate.
  """
  
  alias WandererKills.Core.Support.Error
  
  # HTTP-specific helpers
  def timeout_error(url) do
    Error.http_error(:timeout, "Request to #{url} timed out", true)
  end
  
  def connection_failed(url) do
    Error.http_error(:connection_failed, "Connection failed for #{url}", true)
  end
  
  # ESI-specific helpers
  def esi_empty_response(entity_type, entity_id) do
    Error.esi_error(:empty_response, "Empty response body from ESI", true, %{
      entity_type: entity_type,
      entity_id: entity_id
    })
  end
  
  def esi_not_found(entity_type, entity_id) do
    Error.esi_error(:not_found, "#{entity_type} not found", false, %{
      entity_type: entity_type,
      entity_id: entity_id
    })
  end
  
  # Validation helpers
  def missing_fields(fields) when is_list(fields) do
    Error.validation_error(:missing_fields, 
      "Missing required fields: #{Enum.join(fields, ", ")}")
  end
  
  def invalid_id(type, value) do
    Error.validation_error(:invalid_format, 
      "Invalid #{type} ID format: #{inspect(value)}")
  end
end
```

## 2. Complex Error Transformation Chains

### Issue: Overly Complex Error Handling in HTTP Clients

```elixir
# Current pattern in ESI.Client - too verbose
defp handle_http_response({:ok, response}, {entity_type, entity_id}, success_handler) do
  case response do
    %{body: body} when is_map(body) ->
      success_handler.(entity_type, entity_id, response)

    %{body: ""} ->
      Logger.error("Received empty response body from ESI",
        entity_type: entity_type,
        entity_id: entity_id
      )
      {:error, Error.esi_error(:empty_response, "Empty response body from ESI", true, %{
        entity_type: entity_type,
        entity_id: entity_id
      })}

    %{body: body} ->
      Logger.error("Received invalid response body type from ESI",
        entity_type: entity_type,
        entity_id: entity_id,
        body_type: inspect(body)
      )
      {:error, Error.esi_error(:invalid_response, "Invalid response body type from ESI", false, %{
        entity_type: entity_type,
        entity_id: entity_id,
        body_type: inspect(body)
      })}
    # ... more cases
  end
end
```

### Recommendation: Simplify with Pattern Matching and Helpers

```elixir
defp handle_http_response(response, entity_info) do
  import WandererKills.Core.Support.ErrorHelpers
  
  case response do
    {:ok, %{body: body}} when is_map(body) ->
      parse_entity_response(entity_info, body)
      
    {:ok, %{body: ""}} ->
      log_and_error(:empty_response, entity_info)
      
    {:ok, %{body: _}} ->
      log_and_error(:invalid_response, entity_info)
      
    {:error, %{status: 404}} ->
      {:error, esi_not_found(entity_info.type, entity_info.id)}
      
    {:error, %{status: status}} when status >= 500 ->
      {:error, esi_server_error(entity_info, status)}
      
    {:error, reason} ->
      {:error, esi_api_error(entity_info, reason)}
  end
end

defp log_and_error(error_type, entity_info) do
  Logger.error("ESI #{error_type}", entity_info)
  {:error, create_esi_error(error_type, entity_info)}
end
```

## 3. Inconsistent Error Response Formats

### Issue: Different Error Formats in Different Contexts

```elixir
# API Controller - custom error format
render_error(conn, 500, "Failed to fetch system kills", "FETCH_ERROR", %{
  reason: inspect(reason)
})

# Pipeline - Support.Error format
{:error, Error.validation_error(:invalid_format, "Invalid data format", %{type: typeof(data)})}

# Raw atoms still used in some places
{:error, :not_found}
{:error, :timeout}
```

### Recommendation: Standardize All Error Returns

```elixir
defmodule WandererKills.Core.Support.ErrorNormalizer do
  @moduledoc """
  Ensures all errors are normalized to Support.Error format.
  """
  
  alias WandererKills.Core.Support.Error
  
  @doc """
  Normalizes any error value to a Support.Error struct.
  """
  def normalize({:error, %Error{} = error}), do: {:error, error}
  def normalize({:error, :not_found}), do: {:error, Error.not_found_error()}
  def normalize({:error, :timeout}), do: {:error, Error.timeout_error()}
  def normalize({:error, :rate_limited}), do: {:error, Error.rate_limit_error()}
  def normalize({:error, {:not_found, msg}}), do: {:error, Error.not_found_error(msg)}
  def normalize({:error, other}), do: {:error, Error.system_error(:unknown, inspect(other))}
  def normalize(other), do: other
  
  @doc """
  Wraps a function to ensure it returns normalized errors.
  """
  defmacro with_normalized_errors(do: block) do
    quote do
      unquote(block) |> ErrorNormalizer.normalize()
    end
  end
end
```

## 4. Error Handling Without Error Module

### Issue: Some Modules Don't Use Support.Error

```elixir
# In API validators - should use Support.Error
def render_error(conn, status_code, message, error_code, details \\ nil) do
  response = Types.error_response(message, error_code, details)
  send_json_resp(conn, status_code, response)
end

# In controllers - converts Support.Error to custom format
{:error, %Error{}} ->
  render_error(conn, 400, "Invalid system ID format", "INVALID_SYSTEM_ID")
```

### Recommendation: Create API Error Bridge

```elixir
defmodule WandererKillsWeb.Api.ErrorRenderer do
  @moduledoc """
  Bridges Support.Error to API error responses.
  """
  
  alias WandererKills.Core.Support.Error
  
  def render_error(conn, {:error, %Error{} = error}) do
    {status, error_code} = map_error_to_http(error)
    
    response = %{
      error: %{
        code: error_code,
        message: error.message,
        domain: error.domain,
        type: error.type,
        details: error.details
      }
    }
    
    send_json_resp(conn, status, response)
  end
  
  defp map_error_to_http(%Error{domain: :validation}), do: {400, "VALIDATION_ERROR"}
  defp map_error_to_http(%Error{type: :not_found}), do: {404, "NOT_FOUND"}
  defp map_error_to_http(%Error{type: :rate_limited}), do: {429, "RATE_LIMITED"}
  defp map_error_to_http(%Error{type: :timeout}), do: {504, "TIMEOUT"}
  defp map_error_to_http(%Error{domain: :http, retryable: true}), do: {503, "SERVICE_UNAVAILABLE"}
  defp map_error_to_http(_), do: {500, "INTERNAL_ERROR"}
end
```

## 5. Complex With Chains

### Issue: Deeply Nested Error Handling

```elixir
# Current pattern in Validation module
defp validate_merge_data(%{"killmail_id" => id}, zkb) when is_integer(id) and is_map(zkb) do
  :ok
end

defp validate_merge_data(_, _) do
  {:error, Error.killmail_error(:invalid_merge_data, "Invalid data for merge operation")}
end
```

### Recommendation: Use Error-First Guards

```elixir
defmodule WandererKills.Core.Support.Guards do
  @moduledoc """
  Common guard helpers for error handling.
  """
  
  defmacro validate(condition, error) do
    quote do
      if unquote(condition) do
        :ok
      else
        {:error, unquote(error)}
      end
    end
  end
  
  defmacro validate_all(validations) do
    quote do
      Enum.find_value(unquote(validations), :ok, fn
        {condition, error} -> unless condition, do: {:error, error}
      end)
    end
  end
end

# Usage:
import WandererKills.Core.Support.Guards

def validate_merge_data(esi_data, zkb) do
  validate_all([
    {is_map(esi_data), Error.killmail_error(:invalid_esi_data, "ESI data must be a map")},
    {is_integer(esi_data["killmail_id"]), Error.killmail_error(:invalid_id, "Invalid killmail ID")},
    {is_map(zkb), Error.killmail_error(:invalid_zkb_data, "ZKB data must be a map")}
  ])
end
```

## Implementation Plan

### Phase 1: Create Helper Modules (Low Risk)
1. Implement `ErrorHelpers` module with common error patterns
2. Implement `ErrorNormalizer` for legacy error handling
3. Implement `ErrorRenderer` for API responses
4. Add `Guards` module for validation patterns

### Phase 2: Update HTTP Clients (Medium Risk)
1. Simplify `Core.Http` error handling using helpers
2. Update `ESI.Client` to use error helpers
3. Simplify `IngestHttpClient` patterns

### Phase 3: Update Pipeline Modules (Medium Risk)
1. Update `Validation` module to use guards and helpers
2. Simplify `Enrichment` error handling
3. Update `UnifiedProcessor` error propagation

### Phase 4: Update API Layer (Low Risk)
1. Replace custom error rendering with `ErrorRenderer`
2. Update all controllers to use consistent error handling
3. Remove duplicate error transformation logic

### Phase 5: Clean Up Legacy Patterns (Low Risk)
1. Replace remaining atom errors with `Support.Error`
2. Remove `inspect(reason)` patterns
3. Consolidate error logging patterns

## Benefits

1. **Reduced Code Duplication**: ~30% reduction in error handling code
2. **Improved Consistency**: Single source of truth for error formats
3. **Better Maintainability**: Changes to error handling in one place
4. **Clearer Error Messages**: Standardized, informative error messages
5. **Easier Testing**: Mock error scenarios more easily

## Metrics for Success

- Reduction in error-handling LOC
- Consistent error format across all API responses
- All errors use `Support.Error` structure
- Simplified error creation patterns
- Improved error message clarity

## Example Migration

### Before:
```elixir
case fetch_data(id) do
  {:ok, data} -> process(data)
  {:error, :not_found} -> 
    {:error, "Data not found"}
  {:error, %{status: 404}} ->
    {:error, "Not found"}
  {:error, reason} ->
    Logger.error("Failed to fetch", error: inspect(reason))
    {:error, "Failed to fetch data"}
end
```

### After:
```elixir
import WandererKills.Core.Support.{ErrorHelpers, ErrorNormalizer}

with_normalized_errors do
  case fetch_data(id) do
    {:ok, data} -> process(data)
    error -> error
  end
end
```

This simplification reduces complexity while maintaining all error information and improving consistency across the codebase.