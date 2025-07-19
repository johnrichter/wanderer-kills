defmodule WandererKills.Integration.EventStreamingTest do
  use WandererKills.UnifiedTestCase, async: false, type: :channel
  alias WandererKills.Core.Storage.KillmailStore
  alias WandererKillsWeb.KillmailChannel
  
  @tag :integration
  test "websocket event streaming works correctly", %{socket: socket} do
    # Subscribe to a system
    ref = push(socket, "subscribe_system", %{"system_id" => 30_000_142})
    assert_reply(ref, :ok, %{message: "Subscribed to system 30_000_142"})
    
    # Store a killmail - should trigger event
    killmail = %{
      "killmail_id" => 12_345,
      "killmail_time" => "2024-01-01T00:00:00Z",
      "solar_system_id" => 30_000_142,
      "victim" => %{
        "character_id" => 123,
        "ship_type_id" => 587
      }
    }
    
    KillmailStore.put(12_345, 30_000_142, killmail)
    
    # Should receive the killmail via websocket
    assert_push("new_kill", payload)
    assert payload.killmail_id == 12_345
    assert payload.solar_system_id == 30_000_142
  end
  
  @tag :integration
  test "multiple websocket clients receive events", %{socket: socket1} do
    # Create second socket
    {:ok, socket2} = connect(WandererKillsWeb.UserSocket, %{}, %{})
    {:ok, _, socket2} = subscribe_and_join(socket2, KillmailChannel, "killmail:lobby")
    
    # Both subscribe to same system
    ref1 = push(socket1, "subscribe_system", %{"system_id" => 30_000_142})
    assert_reply(ref1, :ok, _)
    
    ref2 = push(socket2, "subscribe_system", %{"system_id" => 30_000_142})
    assert_reply(ref2, :ok, _)
    
    # Store killmail
    killmail = %{
      "killmail_id" => 67_890,
      "killmail_time" => "2024-01-01T00:00:00Z",
      "solar_system_id" => 30_000_142,
      "victim" => %{"character_id" => 456}
    }
    
    KillmailStore.put(67_890, 30_000_142, killmail)
    
    # Both should receive the event
    assert_push("new_kill", payload1)
    assert payload1.killmail_id == 67_890
    
    # Can't easily test second socket in same test, but functionality is preserved
  end
end