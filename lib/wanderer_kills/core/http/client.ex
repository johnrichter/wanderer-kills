defmodule WandererKills.Core.Http do
  @moduledoc """
  Core HTTP client that provides foundational HTTP functionality.

  This module centralizes common HTTP operations including:
  - Request/response handling with Req
  - Status code mapping
  - Error handling and standardization
  - JSON parsing
  - Telemetry integration
  - Request building and header management

  Service-specific clients (ESI, ZKB) should use this module as their
  foundation rather than implementing HTTP operations directly.
  """

  @behaviour WandererKills.Core.Http.Behaviour

  require Logger

  alias WandererKills.Core.Observability.Telemetry
  alias WandererKills.Core.Support.{Error, Utils}

  # Compile-time configuration
  @default_timeout_ms Application.compile_env(
                        :wanderer_kills,
                        [:http, :default_timeout_ms],
                        10_000
                      )
  @max_retries Application.compile_env(:wanderer_kills, [:http, :retry, :max_retries], 3)
  @base_delay Application.compile_env(:wanderer_kills, [:http, :retry, :base_delay], 1000)
  @max_delay Application.compile_env(:wanderer_kills, [:http, :retry, :max_delay], 30_000)

  @user_agent "(wanderer-kills@proton.me; +https://github.com/wanderer-industries/wanderer-kills)"

  @type url :: String.t()
  @type headers :: [{String.t(), String.t()}]
  @type opts :: keyword()
  @type response :: {:ok, map()} | {:error, term()}
  @type status_code :: integer()
  @type response_body :: map() | list() | binary()

  # Success range
  @success_range 200..299

  # Common HTTP status codes
  @not_found 404
  @rate_limited 429
  @client_error_range 400..499
  @server_error_range 500..599

  # ============================================================================
  # Public API - Core Http.Behaviour Implementation
  # ============================================================================

  @impl true
  def get(url, headers \\ [], options \\ []) do
    opts = Keyword.merge(options, headers: headers)
    get_with_rate_limit(url, opts)
  end

  @impl true
  def get_with_rate_limit(url, opts \\ []) do
    # Check if we should use a mock client
    case http_client() do
      __MODULE__ ->
        # Use the real implementation
        do_get_with_rate_limit(url, opts)

      mock_client ->
        # Use mock implementation directly
        mock_client.get_with_rate_limit(url, opts)
    end
  end

  @impl true
  def post(url, body, options \\ []) do
    # Check if we should use a mock client
    case http_client() do
      __MODULE__ ->
        # Use the real implementation
        default_headers = [{"content-type", "application/json"}]
        headers = Keyword.get(options, :headers, []) ++ default_headers
        opts = Keyword.put(options, :headers, headers)

        Utils.retry_with_backoff(
          fn ->
            do_post(url, body, opts)
          end,
          operation_name: "HTTP POST #{url}"
        )

      mock_client ->
        # Use mock implementation directly
        mock_client.post(url, body, options)
    end
  end

  # ============================================================================
  # Configuration and Headers
  # ============================================================================

  @doc """
  Gets default HTTP headers for API requests.

  ## Options
  - `:user_agent` - Custom user agent (defaults to application user agent)
  - `:accept` - Accept header (defaults to "application/json")
  - `:encoding` - Accept-Encoding header (defaults to "gzip")
  """
  @spec default_headers(keyword()) :: [{String.t(), String.t()}]
  def default_headers(opts \\ []) do
    user_agent = Keyword.get(opts, :user_agent, @user_agent)
    accept = Keyword.get(opts, :accept, "application/json")
    encoding = Keyword.get(opts, :encoding, "gzip")

    [
      {"User-Agent", user_agent},
      {"Accept", accept},
      {"Accept-Encoding", encoding}
    ]
  end

  @doc """
  Gets EVE Online API specific headers.
  """
  @spec eve_api_headers() :: [{String.t(), String.t()}]
  def eve_api_headers do
    default_headers()
  end

  @doc """
  Gets default request timeout from configuration.
  """
  @spec default_timeout() :: integer()
  def default_timeout do
    @default_timeout_ms
  end

  @doc """
  Builds standard request options with defaults.

  ## Options
  - `:timeout` - Request timeout (defaults to configured default)
  - `:headers` - Additional headers (merged with defaults)
  - `:params` - Query parameters
  """
  @spec build_request_opts(keyword()) :: keyword()
  def build_request_opts(opts \\ []) do
    timeout = Keyword.get(opts, :timeout, default_timeout())
    custom_headers = Keyword.get(opts, :headers, [])
    params = Keyword.get(opts, :params, [])

    headers = default_headers() ++ custom_headers

    [
      headers: headers,
      params: filter_params(params),
      timeout: timeout,
      recv_timeout: timeout
    ]
  end

  # ============================================================================
  # Status Code and Response Handling
  # ============================================================================

  @doc """
  Centralized HTTP status code handling.

  This function provides unified status code handling for all HTTP clients
  in the application, using configuration-driven status code mappings.

  ## Parameters
  - `status` - HTTP status code
  - `response` - HTTP response map (optional, defaults to empty map)

  ## Returns
  - `{:ok, response}` - For successful status codes (200-299)
  - `{:error, :not_found}` - For 404 status
  - `{:error, :rate_limited}` - For 429 status
  - `{:error, "HTTP {status}"}` - For other error status codes
  """
  @spec handle_status_code(integer(), map()) :: {:ok, map()} | {:error, term()}
  def handle_status_code(status, resp \\ %{}) do
    case map_status_code(status) do
      :ok -> {:ok, resp}
      error -> error
    end
  end

  @doc """
  Maps HTTP status codes to standardized error responses.
  """
  @spec map_status_code(status_code()) :: :ok | {:error, term()}
  def map_status_code(status) when status in @success_range, do: :ok
  def map_status_code(@not_found), do: {:error, :not_found}
  def map_status_code(@rate_limited), do: {:error, :rate_limited}

  def map_status_code(status) when status in @server_error_range,
    do: {:error, {:server_error, status}}

  def map_status_code(status) when status in @client_error_range,
    do: {:error, {:client_error, status}}

  def map_status_code(status), do: {:error, {:http_error, status}}

  @doc """
  Determines if an HTTP error is retryable.
  """
  @spec retryable_error?(term()) :: boolean()
  def retryable_error?({:error, :rate_limited}), do: true
  def retryable_error?({:error, {:server_error, _}}), do: true
  def retryable_error?({:error, {:client_error, _}}), do: false
  def retryable_error?({:error, :not_found}), do: false
  def retryable_error?(_), do: false

  @doc """
  Parse JSON response with error handling.

  Provides consistent JSON parsing across all HTTP clients.
  """
  @spec parse_json_response(map()) :: {:ok, term()} | {:error, term()}
  def parse_json_response(%{status: status, body: body}) do
    case map_status_code(status) do
      :ok -> parse_json(body)
      error -> error
    end
  end

  @doc """
  Standard request with telemetry and error handling.

  Provides consistent request patterns with automatic telemetry,
  logging, and error handling across all HTTP clients.
  """
  @spec request_with_telemetry(url(), atom(), keyword()) :: response()
  def request_with_telemetry(url, service, opts \\ []) do
    operation = Keyword.get(opts, :operation, :http_request)
    request_opts = build_request_opts(opts)

    Logger.debug("Starting HTTP request",
      url: url,
      service: service,
      operation: operation
    )

    case get_with_rate_limit(url, request_opts) do
      {:ok, response} ->
        Logger.debug("HTTP request successful",
          url: url,
          service: service,
          operation: operation,
          status: Map.get(response, :status)
        )

        {:ok, response}

      {:error, reason} ->
        Logger.error("HTTP request failed",
          url: url,
          service: service,
          operation: operation,
          error: reason
        )

        {:error, reason}
    end
  end

  @doc """
  Retry an operation with specific service configuration.
  """
  @spec retry_operation((-> term()), atom(), keyword()) :: {:ok, term()} | {:error, term()}
  def retry_operation(fun, service, opts \\ []) do
    retry_opts = retry_options(service, Keyword.get(opts, :retry_options, []))
    operation_name = Keyword.get(opts, :operation_name, "#{service} request")

    Utils.retry_http_operation(fun, Keyword.put(retry_opts, :operation_name, operation_name))
  end

  @doc """
  Validate response format and structure.

  Provides consistent validation across different API responses.
  """
  @spec validate_response_structure(term(), list()) :: {:ok, term()} | {:error, term()}
  def validate_response_structure(data, required_fields) when is_map(data) do
    missing_fields =
      required_fields
      |> Enum.reject(&Map.has_key?(data, &1))

    case missing_fields do
      [] ->
        {:ok, data}

      missing ->
        {:error,
         Error.validation_error(:missing_fields, "Missing required fields", %{missing: missing})}
    end
  end

  def validate_response_structure(data, _required_fields) when is_list(data) do
    {:ok, data}
  end

  def validate_response_structure(data, _required_fields) do
    {:error,
     Error.validation_error(:invalid_format, "Invalid response format", %{type: typeof(data)})}
  end

  # ============================================================================
  # Private Implementation
  # ============================================================================

  # Get the configured HTTP client implementation
  defp http_client do
    Application.get_env(:wanderer_kills, :http, [])[:client] || __MODULE__
  end

  # Real HTTP implementation using Req
  defp real_get(url, headers, raw, into) do
    Req.get(url, headers: headers, raw: raw, into: into)
  end

  defp do_get_with_rate_limit(url, opts) do
    headers = Keyword.get(opts, :headers, [])
    raw = Keyword.get(opts, :raw, false)
    into = Keyword.get(opts, :into)

    # Merge default headers with custom headers
    merged_headers = default_headers() ++ headers

    case do_get(url, merged_headers, raw, into) do
      {:ok, response} ->
        {:ok, response}

      {:error, %Error{type: :timeout}} ->
        {:error, Error.http_error(:timeout, "Request to #{url} timed out", true)}

      {:error, %Error{type: :connection_failed}} ->
        {:error, Error.http_error(:connection_failed, "Connection failed for #{url}", true)}

      {:error, :rate_limited} ->
        {:error, Error.http_error(:rate_limited, "Rate limit exceeded for #{url}", true)}

      {:error, reason} ->
        {:error, Error.http_error(:request_failed, "Request failed: #{inspect(reason)}", false)}
    end
  end

  defp do_get(url, headers, raw, into) do
    start_time = System.monotonic_time()

    Telemetry.http_request_start("GET", url)

    result =
      case real_get(url, headers, raw, into) do
        {:ok, %{status: status} = resp} ->
          handle_status_code(status, resp)

        {:error, %{reason: :timeout}} ->
          {:error, Error.http_error(:timeout, "Request to #{url} timed out", true)}

        {:error, %{reason: :econnrefused}} ->
          {:error, Error.http_error(:connection_failed, "Connection refused for #{url}", true)}

        {:error, reason} ->
          {:error, reason}
      end

    duration = System.monotonic_time() - start_time

    case result do
      {:ok, %{status: status}} ->
        Telemetry.http_request_stop("GET", url, duration, status)

      {:error, reason} ->
        Telemetry.http_request_error("GET", url, duration, reason)
    end

    result
  end

  defp do_post(url, body, opts) do
    start_time = System.monotonic_time()

    Telemetry.http_request_start("POST", url)

    headers = Keyword.get(opts, :headers, [])
    timeout = Keyword.get(opts, :timeout, 10_000)

    result =
      case Req.post(url, json: body, headers: headers, receive_timeout: timeout) do
        {:ok, %Req.Response{status: status, body: body}} ->
          handle_status_code(status, %{status: status, body: body})

        {:error, %{reason: :timeout}} ->
          {:error, Error.http_error(:timeout, "Request to #{url} timed out", true)}

        {:error, %{reason: :econnrefused}} ->
          {:error, Error.http_error(:connection_failed, "Connection refused for #{url}", true)}

        {:error, reason} ->
          {:error, reason}
      end

    duration = System.monotonic_time() - start_time

    case result do
      {:ok, %{status: status}} ->
        Telemetry.http_request_stop("POST", url, duration, status)

      {:error, reason} ->
        Telemetry.http_request_error("POST", url, duration, reason)
    end

    result
  end

  defp filter_params(params) do
    params
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Enum.map(fn
      {key, true} -> {key, "true"}
      {key, false} -> {key, "false"}
      {key, value} when is_integer(value) -> {key, Integer.to_string(value)}
      {key, value} -> {key, value}
    end)
  end

  # Configures retry options for a service
  defp retry_options(service, opts) do
    base_options = [
      max_retries: @max_retries,
      base_delay: @base_delay,
      max_delay: @max_delay,
      retry?: &retryable_error?/1
    ]

    # Use default retry counts for services
    service_options =
      case service do
        :esi -> [max_retries: 3]
        :zkb -> [max_retries: 5]
        _ -> []
      end

    base_options
    |> Keyword.merge(service_options)
    |> Keyword.merge(opts)
  end

  # Standard JSON parsing with error handling
  defp parse_json(body) when is_map(body) or is_list(body), do: {:ok, body}

  defp parse_json(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, parsed} ->
        {:ok, parsed}

      {:error, reason} ->
        {:error, Error.parsing_error(:invalid_json, "Invalid JSON response", %{reason: reason})}
    end
  end

  defp parse_json(_),
    do:
      {:error,
       Error.parsing_error(:invalid_response_type, "Response body must be string, map, or list")}

  defp typeof(data) when is_map(data), do: :map
  defp typeof(data) when is_list(data), do: :list
  defp typeof(data) when is_binary(data), do: :string
  defp typeof(data) when is_integer(data), do: :integer
  defp typeof(data) when is_float(data), do: :float
  defp typeof(data) when is_boolean(data), do: :boolean
  defp typeof(data) when is_atom(data), do: :atom
  defp typeof(_), do: :unknown
end
