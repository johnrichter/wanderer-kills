defmodule WandererKills.Ingest.Http.Client do
  @moduledoc """
  Ingest-specific HTTP client that extends Core.Http functionality.

  This module provides ingest-specific HTTP operations by building upon
  the foundational Core.Http module. It adds:
    - Service-specific timeout configurations (ESI, ZKB)
    - Ingest-specific retry strategies
    - Custom parameter handling for external APIs
    - Service-specific error handling patterns

  ## Usage

      # Basic GET request with rate limiting
      {:ok, response} = WandererKills.Ingest.Http.Client.get_with_rate_limit("https://api.example.com/data")

      # GET request with custom options
      opts = [
        params: [query: "value"],
        headers: [{"authorization", "Bearer token"}],
        timeout: 5000
      ]
      {:ok, response} = WandererKills.Ingest.Http.Client.get_with_rate_limit("https://api.example.com/data", opts)

  ## Architecture

  This module implements the Core.Http.Behaviour and delegates most operations
  to WandererKills.Core.Http, while adding ingest-specific customizations.
  """

  @behaviour WandererKills.Core.Http.Behaviour
  @behaviour WandererKills.Ingest.Http.ClientBehaviour

  require Logger

  alias WandererKills.Core.Http
  alias WandererKills.Ingest.Http.Param

  # Ingest-specific configuration
  @esi_timeout_ms Application.compile_env(:wanderer_kills, [:esi, :request_timeout_ms], 30_000)
  @zkb_timeout_ms Application.compile_env(:wanderer_kills, [:zkb, :request_timeout_ms], 15_000)

  @type url :: String.t()
  @type headers :: [{String.t(), String.t()}]
  @type opts :: keyword()
  @type response :: {:ok, map()} | {:error, term()}

  # Get the configured HTTP client implementation
  defp http_client do
    Application.get_env(:wanderer_kills, :http, [])[:client] || __MODULE__
  end

  # ============================================================================
  # Ingest-specific HTTP Configuration
  # ============================================================================

  @doc """
  Gets default HTTP headers for API requests.
  """
  @spec default_headers(keyword()) :: [{String.t(), String.t()}]
  def default_headers(opts \\ []) do
    Http.default_headers(opts)
  end

  @doc """
  Gets EVE Online API specific headers.
  """
  @spec eve_api_headers() :: [{String.t(), String.t()}]
  def eve_api_headers do
    Http.eve_api_headers()
  end

  @doc """
  Gets default request timeout from configuration.
  """
  @spec default_timeout() :: integer()
  def default_timeout do
    Http.default_timeout()
  end

  @doc """
  Gets ESI-specific timeout from configuration.
  """
  @spec esi_timeout() :: integer()
  def esi_timeout do
    @esi_timeout_ms
  end

  @doc """
  Gets ZKB-specific timeout from configuration.
  """
  @spec zkb_timeout() :: integer()
  def zkb_timeout do
    @zkb_timeout_ms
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
    Http.build_request_opts(opts)
  end

  # ============================================================================
  # Core.Http.Behaviour Implementation
  # ============================================================================

  @impl true
  def get(url, headers \\ [], options \\ []) do
    case http_client() do
      __MODULE__ ->
        Http.get(url, headers, options)

      mock_client ->
        mock_client.get(url, headers, options)
    end
  end

  @impl true
  def get_with_rate_limit(url, opts \\ []) do
    case http_client() do
      __MODULE__ ->
        Http.get_with_rate_limit(url, opts)

      mock_client ->
        mock_client.get_with_rate_limit(url, opts)
    end
  end

  @impl true
  def post(url, body, options \\ []) do
    case http_client() do
      __MODULE__ ->
        Http.post(url, body, options)

      mock_client ->
        mock_client.post(url, body, options)
    end
  end

  # ============================================================================
  # Ingest-specific HTTP utilities
  # ============================================================================

  @impl WandererKills.Ingest.Http.ClientBehaviour
  def build_zkb_request_opts(opts \\ []) do
    opts
    |> Keyword.put_new(:timeout, @zkb_timeout_ms)
    |> build_request_opts()
  end

  @impl WandererKills.Ingest.Http.ClientBehaviour
  def build_esi_request_opts(opts \\ []) do
    opts
    |> Keyword.put_new(:timeout, @esi_timeout_ms)
    |> build_request_opts()
  end

  @doc """
  Centralized HTTP status code handling.
  Delegates to Core.Http for consistency.
  """
  @spec handle_status_code(integer(), map()) :: {:ok, map()} | {:error, term()}
  def handle_status_code(status, resp \\ %{}) do
    Http.handle_status_code(status, resp)
  end

  # ============================================================================
  # Consolidated Utility Functions (delegated to Core.Http)
  # ============================================================================

  @doc """
  Standard request with telemetry and error handling.
  Delegates to Core.Http for consistency.
  """
  @spec request_with_telemetry(url(), atom(), keyword()) :: response()
  def request_with_telemetry(url, service, opts \\ []) do
    Http.request_with_telemetry(url, service, opts)
  end

  @doc """
  Parse JSON response with error handling.
  Delegates to Core.Http for consistency.
  """
  @spec parse_json_response(map()) :: {:ok, term()} | {:error, term()}
  def parse_json_response(response) do
    Http.parse_json_response(response)
  end

  @doc """
  Retry an operation with specific service configuration.
  Delegates to Core.Http for consistency.
  """
  @spec retry_operation((-> term()), atom(), keyword()) :: {:ok, term()} | {:error, term()}
  def retry_operation(fun, service, opts \\ []) do
    Http.retry_operation(fun, service, opts)
  end

  @doc """
  Validate response format and structure.
  Delegates to Core.Http for consistency.
  """
  @spec validate_response_structure(term(), list()) :: {:ok, term()} | {:error, term()}
  def validate_response_structure(data, required_fields) do
    Http.validate_response_structure(data, required_fields)
  end

  # ============================================================================
  # Ingest-specific parameter handling
  # ============================================================================

  @impl WandererKills.Ingest.Http.ClientBehaviour
  def build_zkb_params(opts) do
    Param.process_params(opts ++ [no_items: true],
      key_transform: :snake_to_camel,
      validator: &zkb_param_validator/2
    )
  end

  @impl WandererKills.Ingest.Http.ClientBehaviour
  def build_esi_params(opts) do
    Param.process_params(opts, key_transform: :identity)
  end

  # ZKB-specific parameter validation
  defp zkb_param_validator(:page, page) when is_integer(page) and page > 0, do: true

  defp zkb_param_validator(:limit, limit) when is_integer(limit) and limit > 0 and limit <= 200,
    do: true

  defp zkb_param_validator(:start_time, start_time) when is_binary(start_time), do: true
  defp zkb_param_validator(:end_time, end_time) when is_binary(end_time), do: true

  defp zkb_param_validator(:past_seconds, seconds) when is_integer(seconds) and seconds > 0,
    do: true

  defp zkb_param_validator(:no_items, no_items) when is_boolean(no_items), do: true
  defp zkb_param_validator(_, _), do: false
end
