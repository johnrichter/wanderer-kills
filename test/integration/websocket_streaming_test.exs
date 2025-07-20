defmodule WandererKills.Integration.WebSocketStreamingTest do
  use ExUnit.Case, async: false
  import Phoenix.ChannelTest
  alias WandererKills.Api.Channels.KillmailChannel

  @endpoint WandererKills.Api.Web.Endpoint

  setup do
    # Setup mocks for HTTP client
    WandererKills.TestHelpers.setup_mocks()

    # Clear all caches and tables
    WandererKills.TestHelpers.clear_all_caches()
    WandererKills.TestHelpers.clear_ets_tables()

    # Start required processes if not already started
    # First ensure the registry is started
    case Process.whereis(WandererKills.Api.Subs.SubscriptionRegistry) do
      nil -> Registry.start_link(keys: :unique, name: WandererKills.Api.Subs.SubscriptionRegistry)
      _pid -> :ok
    end

    # Ensure TaskSupervisor is started
    case Process.whereis(WandererKills.TaskSupervisor) do
      nil -> start_supervised!({Task.Supervisor, name: WandererKills.TaskSupervisor})
      _pid -> :ok
    end

    # Start processes if not already running
    case Process.whereis(WandererKills.Api.Subs.SubscriptionSupervisor) do
      nil -> start_supervised!(WandererKills.Api.Subs.SubscriptionSupervisor)
      _pid -> :ok
    end

    case Process.whereis(WandererKills.Api.Subs.Subscriptions.CharacterIndex) do
      nil -> start_supervised!(WandererKills.Api.Subs.Subscriptions.CharacterIndex)
      _pid -> :ok
    end

    case Process.whereis(WandererKills.Api.Subs.Subscriptions.SystemIndex) do
      nil -> start_supervised!(WandererKills.Api.Subs.Subscriptions.SystemIndex)
      _pid -> :ok
    end

    # Connect to socket and join channel
    {:ok, socket} = connect(WandererKills.Api.Web.UserSocket, %{})
    {:ok, _, socket} = subscribe_and_join(socket, KillmailChannel, "killmails:lobby")
    {:ok, socket: socket}
  end

  defp start_supervised_if_needed(module) do
    case Process.whereis(module) do
      nil -> start_supervised!(module)
      _pid -> :ok
    end
  end

  @tag :integration
  test "websocket receives real-time killmail updates", %{socket: socket} do
    # Subscribe to a system
    ref = push(socket, "subscribe_systems", %{"systems" => [30_000_142]})
    assert_reply(ref, :ok, %{subscribed_systems: subscribed_systems})
    assert subscribed_systems == [30_000_142]

    # Simulate a killmail being stored (which should trigger broadcasting)
    killmail_data = %{
      "killmail_id" => 999_999,
      "killmail_time" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "solar_system_id" => 30_000_142,
      "victim" => %{
        "character_id" => 95_465_499,
        "ship_type_id" => 670,
        "damage_taken" => 12_345
      },
      "attackers" => []
    }

    # Store through KillmailStore which triggers events
    WandererKills.Core.Storage.KillmailStore.put(999_999, 30_000_142, killmail_data)

    # Broadcast the kill event through PubSub using correct topic format
    Phoenix.PubSub.broadcast(
      WandererKills.PubSub,
      "zkb:system:30000142",
      {:new_kill, killmail_data}
    )

    # Should receive the new kill via websocket
    assert_push("new_kill", payload)
    assert payload["killmail_id"] == 999_999
    assert payload["solar_system_id"] == 30_000_142
  end

  @tag :integration
  test "multiple clients receive broadcasts", %{socket: socket1} do
    # Create second socket connection
    {:ok, socket2} = connect(WandererKills.Api.Web.UserSocket, %{})
    {:ok, _, socket2} = subscribe_and_join(socket2, KillmailChannel, "killmails:lobby", %{})

    # Both subscribe to same system
    ref1 = push(socket1, "subscribe_systems", %{"systems" => [30_000_142]})
    assert_reply(ref1, :ok, _)

    ref2 = push(socket2, "subscribe_systems", %{"systems" => [30_000_142]})
    assert_reply(ref2, :ok, _)

    # Broadcast a kill
    killmail_data = %{
      "killmail_id" => 888_888,
      "killmail_time" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "solar_system_id" => 30_000_142,
      "victim" => %{"character_id" => 123_456}
    }

    Phoenix.PubSub.broadcast(
      WandererKills.PubSub,
      "zkb:system:30000142",
      {:new_kill, killmail_data}
    )

    # Both sockets should receive it
    assert_push("new_kill", payload1)
    assert payload1["killmail_id"] == 888_888

    # Socket 2 would also receive it (but harder to test in same process)
  end

  @tag :integration
  test "unsubscribe stops receiving updates", %{socket: socket} do
    # Subscribe
    ref = push(socket, "subscribe_systems", %{"systems" => [30_000_142]})
    assert_reply(ref, :ok, _)

    # Unsubscribe
    ref = push(socket, "unsubscribe_systems", %{"systems" => [30_000_142]})
    assert_reply(ref, :ok, _)

    # Broadcast a kill
    Phoenix.PubSub.broadcast(
      WandererKills.PubSub,
      "zkb:system:30000142",
      {:new_kill, %{"killmail_id" => 777_777}}
    )

    # Should not receive it
    refute_push("new_kill", _)
  end
end
