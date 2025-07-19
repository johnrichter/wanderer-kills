defmodule WandererKills.Api.Boundary do
  @moduledoc """
  Boundary definition for the unified API context.

  The API context combines Web, SSE, and Subscription functionality into a unified
  interface for external communication. It handles HTTP API endpoints, WebSocket 
  connections, Server-Sent Events, and subscription management.

  This unified context was created to consolidate related functionality that was
  previously scattered across Web, SSE, and Subs contexts.

  ## Responsibilities
  - HTTP REST API endpoints and validation
  - WebSocket channel management and real-time communication
  - Server-Sent Events (SSE) streaming
  - Subscription management and lifecycle
  - Killmail filtering, indexing, and delivery
  - Broadcasting to multiple subscription types
  - Request validation, logging, and monitoring
  - Health check endpoints

  ## Internal Organization
  - `web/`: Phoenix controllers, views, router, and HTTP handling
  - `channels/`: WebSocket channels for real-time communication
  - `sse/`: Server-Sent Events streaming and filtering
  - `subs/`: Subscription management, indexing, and broadcasting

  ## Dependencies
  - Core: For storage, caching, error handling, observability, and utilities
  - Domain: For killmail models, data structures, and filtering
  - Ingest: For character matching, batch processing, and data enrichment

  ## Public API
  Only the following modules should be used by other contexts:
  """

  use Boundary,
    deps: [
      WandererKills.Core,
      WandererKills.Domain,
      WandererKills.Ingest
    ],
    exports: [
      # Phoenix Web Infrastructure
      WandererKills.Api.Web.Endpoint,
      WandererKills.Api.Web.Router,
      WandererKills.Api.Web.UserSocket,

      # API utilities and validation
      WandererKills.Api.Web.Api.Validators,
      WandererKills.Api.Web.Shared.Parsers,

      # WebSocket Channels
      WandererKills.Api.Channels.KillmailChannel,
      WandererKills.Api.Channels.HeartbeatMonitor,

      # Server-Sent Events
      WandererKills.Api.Sse.Broadcaster,
      WandererKills.Api.Sse.FilterParser,

      # Subscription Management
      WandererKills.Api.Subs.SubscriptionManager,
      WandererKills.Api.Subs.SubscriptionRegistry,
      WandererKills.Api.Subs.Preloader,

      # Subscription Indices and Filtering
      WandererKills.Api.Subs.Subscriptions.CharacterIndex,
      WandererKills.Api.Subs.Subscriptions.SystemIndex,
      WandererKills.Api.Subs.Subscriptions.Filter,
      WandererKills.Api.Subs.Subscriptions.Broadcaster
    ]
end
