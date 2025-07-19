defmodule WandererKills.Core.Http.Behaviour do
  @moduledoc """
  Core behaviour for HTTP client implementations.

  This behaviour defines the essential HTTP operations that all HTTP clients
  in the system must implement. It provides a consistent interface for:
  - Basic HTTP methods (GET, POST)
  - Rate limiting support
  - Standard error handling

  Service-specific clients (ESI, ZKB) should build upon this foundation
  and add their own domain-specific methods.
  """

  alias WandererKills.Core.Support.Error

  @typedoc "HTTP URL string"
  @type url :: String.t()

  @typedoc "HTTP headers as key-value pairs"
  @type headers :: [{String.t(), String.t()}]

  @typedoc """
  Request options:
  - `:params` - Query parameters (keyword list or map)
  - `:timeout` - Request timeout in milliseconds
  - `:headers` - Additional headers (merged with defaults)
  - `:raw` - If true, return raw response without JSON parsing
  - `:retries` - Number of retry attempts
  - `:recv_timeout` - Receive timeout in milliseconds
  """
  @type options :: keyword()

  @typedoc "HTTP response body (parsed JSON or raw binary)"
  @type response_body :: map() | list() | binary()

  @typedoc "Standard response tuple"
  @type response :: {:ok, response_body()} | {:error, Error.t() | term()}

  @doc """
  Performs a GET request.

  ## Parameters
  - `url` - The URL to request
  - `headers` - HTTP headers (optional, for backward compatibility)
  - `options` - Request options

  ## Returns
  - `{:ok, body}` - Successful response with parsed body
  - `{:error, error}` - Error with standardized error struct
  """
  @callback get(url(), headers(), options()) :: response()

  @doc """
  Performs a GET request with built-in rate limiting.

  This is the preferred method for external API calls as it handles
  rate limiting automatically.

  ## Parameters
  - `url` - The URL to request
  - `options` - Request options (headers should be in options)

  ## Returns
  - `{:ok, body}` - Successful response with parsed body
  - `{:error, error}` - Error with standardized error struct
  """
  @callback get_with_rate_limit(url(), options()) :: response()

  @doc """
  Performs a POST request with JSON body.

  ## Parameters
  - `url` - The URL to post to
  - `body` - The request body (will be JSON encoded)
  - `options` - Request options

  ## Returns
  - `{:ok, response_body}` - Successful response with parsed body
  - `{:error, error}` - Error with standardized error struct
  """
  @callback post(url(), map(), options()) :: response()
end
