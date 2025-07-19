defmodule WandererKills.Api.Subs.SubscriptionSupervisor do
  @moduledoc """
  Unified supervisor and registry for managing subscription worker processes.

  Combines DynamicSupervisor functionality with Registry operations for
  simplified architecture while maintaining the same fault tolerance.
  Each subscription is supervised individually and can be restarted
  independently without affecting other subscriptions.
  """

  use DynamicSupervisor
  require Logger

  alias WandererKills.Api.Subs.SubscriptionWorker

  @type subscription_id :: String.t()
  @registry_name WandererKills.Api.Subs.SubscriptionRegistry

  # ============================================================================
  # Client API
  # ============================================================================

  @doc """
  Starts the subscription supervisor with integrated registry.
  """
  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(init_args) do
    case Registry.start_link(keys: :unique, name: @registry_name) do
      {:ok, _registry_pid} ->
        DynamicSupervisor.start_link(__MODULE__, init_args, name: __MODULE__)

      {:error, {:already_started, _}} ->
        DynamicSupervisor.start_link(__MODULE__, init_args, name: __MODULE__)

      error ->
        Logger.error("[ERROR] Failed to start subscription registry: #{inspect(error)}")
        error
    end
  end

  @doc """
  Starts a new subscription worker.
  """
  @spec start_subscription(map()) :: DynamicSupervisor.on_start_child()
  def start_subscription(subscription) do
    child_spec = {SubscriptionWorker, subscription}

    case DynamicSupervisor.start_child(__MODULE__, child_spec) do
      {:ok, pid} = result ->
        Logger.debug("[DEBUG] Started subscription worker",
          subscription_id: subscription["id"],
          pid: inspect(pid)
        )

        result

      {:error, {:already_started, pid}} ->
        Logger.debug("[DEBUG] Subscription worker already running",
          subscription_id: subscription["id"],
          pid: inspect(pid)
        )

        {:ok, pid}

      {:error, reason} = error ->
        Logger.error("[ERROR] Failed to start subscription worker",
          subscription_id: subscription["id"],
          error: inspect(reason)
        )

        error
    end
  end

  @doc """
  Stops a subscription worker using the integrated registry.
  """
  @spec stop_subscription(subscription_id()) :: :ok | {:error, :not_found}
  def stop_subscription(subscription_id) do
    case lookup_subscription(subscription_id) do
      {:ok, pid} ->
        DynamicSupervisor.terminate_child(__MODULE__, pid)

        Logger.debug("[DEBUG] Stopped subscription worker",
          subscription_id: subscription_id,
          pid: inspect(pid)
        )

        :ok

      :error ->
        Logger.debug("[DEBUG] Subscription worker not found",
          subscription_id: subscription_id
        )

        {:error, :not_found}
    end
  end

  @doc """
  Looks up a subscription worker process using the integrated registry.
  """
  @spec lookup_subscription(subscription_id()) :: {:ok, pid()} | :error
  def lookup_subscription(subscription_id) do
    case Registry.lookup(@registry_name, subscription_id) do
      [{pid, _}] -> {:ok, pid}
      [] -> :error
    end
  end

  @doc """
  Returns the registry name for process registration.
  """
  @spec registry_name() :: atom()
  def registry_name, do: @registry_name

  @doc """
  Lists all running subscription workers using the registry.
  """
  @spec list_subscriptions() :: [subscription_id()]
  def list_subscriptions do
    Registry.select(@registry_name, [{{:"$1", :_, :_}, [], [:"$1"]}])
  end

  @doc """
  Gets statistics about running subscription workers.
  """
  @spec get_stats() :: map()
  def get_stats do
    children = DynamicSupervisor.which_children(__MODULE__)

    stats =
      Enum.reduce(children, %{total: 0, webhook: 0, websocket: 0}, fn
        {_, pid, _, _}, acc when is_pid(pid) ->
          type =
            case SubscriptionWorker.get_subscription_type(pid) do
              {:ok, type} -> type
              _ -> :unknown
            end

          %{
            acc
            | total: acc.total + 1,
              webhook: if(type == :webhook, do: acc.webhook + 1, else: acc.webhook),
              websocket: if(type == :websocket, do: acc.websocket + 1, else: acc.websocket)
          }

        _, acc ->
          acc
      end)

    Map.put(stats, :active_workers, stats.total)
  end

  @doc """
  Counts the number of running subscription workers.
  """
  @spec count_subscriptions() :: non_neg_integer()
  def count_subscriptions do
    DynamicSupervisor.count_children(__MODULE__).active
  end

  # ============================================================================
  # Supervisor Callbacks
  # ============================================================================

  @impl true
  def init(_init_args) do
    Logger.debug("[DEBUG] SubscriptionSupervisor starting")

    DynamicSupervisor.init(
      strategy: :one_for_one,
      max_restarts: 5,
      max_seconds: 30
    )
  end
end
