defmodule WandererKills.Ingest.Http.ClientBehaviour do
  @moduledoc """
  Ingest-specific HTTP client behaviour that extends Core.Http.Behaviour.

  This behaviour adds ingest-specific operations for external API interactions
  while maintaining compatibility with the core HTTP interface.

  ## Implementation Notes

  Implementations of this behaviour should:
  - Implement the Core.Http.Behaviour interface
  - Handle service-specific configurations (ESI, ZKB timeouts)
  - Provide parameter encoding/validation for external APIs
  - Return standardized error responses using `WandererKills.Core.Support.Error`
  - Emit telemetry events for monitoring

  ## Example Implementation

      defmodule MyIngestHttpClient do
        @behaviour WandererKills.Ingest.Http.ClientBehaviour
        @behaviour WandererKills.Core.Http.Behaviour

        @impl WandererKills.Core.Http.Behaviour
        def get(url, headers, options) do
          # Implementation with retries and error handling
        end
      end
  """

  # This behaviour extends the Core.Http.Behaviour
  # Implementations should also implement @behaviour WandererKills.Core.Http.Behaviour

  @doc """
  Builds ZKB-specific request options with proper timeouts and parameters.
  """
  @callback build_zkb_request_opts(keyword()) :: keyword()

  @doc """
  Builds ESI-specific request options with proper timeouts and parameters.
  """
  @callback build_esi_request_opts(keyword()) :: keyword()

  @doc """
  Builds ZKB-specific query parameters with validation.
  """
  @callback build_zkb_params(keyword()) :: keyword()

  @doc """
  Builds ESI-specific query parameters.
  """
  @callback build_esi_params(keyword()) :: keyword()
end
