# Debug script to check WebSocket setup

IO.puts("🔍 Debugging WebSocket Configuration")
IO.puts("=====================================")

# Check if endpoint is started
endpoint_pid = Process.whereis(WandererKills.Api.Web.Endpoint)
IO.puts("\n1. Endpoint Process: #{inspect(endpoint_pid)}")

if endpoint_pid do
  # Get endpoint config
  config = Application.get_env(:wanderer_kills, WandererKills.Api.Web.Endpoint)
  IO.puts("2. Endpoint Config: #{inspect(config)}")
  
  # Check if HTTP server is running
  http_config = Keyword.get(config, :http, [])
  IO.puts("3. HTTP Config: #{inspect(http_config)}")
  
  # Check socket configuration
  socket_handlers = WandererKills.Api.Web.Endpoint.__sockets__()
  IO.puts("\n4. Socket Handlers:")
  Enum.each(socket_handlers, fn {path, socket_module, opts} ->
    IO.puts("   Path: #{path}")
    IO.puts("   Module: #{inspect(socket_module)}")
    IO.puts("   Options: #{inspect(opts)}")
  end)
  
  # Check if channel is properly configured
  IO.puts("\n5. Channel Configuration:")
  try do
    channels = WandererKills.Api.Web.UserSocket.__channel__(:channels)
    Enum.each(channels, fn {pattern, module, _opts} ->
      IO.puts("   Pattern: #{pattern}")
      IO.puts("   Module: #{inspect(module)}")
    end)
  rescue
    e ->
      IO.puts("   Error getting channels: #{inspect(e)}")
  end
  
  # Check Phoenix.PubSub
  pubsub_pid = Process.whereis(WandererKills.PubSub)
  IO.puts("\n6. PubSub Process: #{inspect(pubsub_pid)}")
  
  # Check subscription components
  IO.puts("\n7. Subscription Components:")
  components = [
    {WandererKills.Api.Subs.SubscriptionManager, "SubscriptionManager"},
    {WandererKills.Api.Subs.Subscriptions.CharacterIndex, "CharacterIndex"},
    {WandererKills.Api.Subs.Subscriptions.SystemIndex, "SystemIndex"},
    {WandererKills.Api.Channels.HeartbeatMonitor, "HeartbeatMonitor"}
  ]
  
  Enum.each(components, fn {module, name} ->
    pid = Process.whereis(module)
    IO.puts("   #{name}: #{inspect(pid)}")
  end)
  
  # Try to make a test HTTP request
  IO.puts("\n8. Testing HTTP endpoint:")
  case :httpc.request(:get, {'http://localhost:4004/ping', []}, [], []) do
    {:ok, {{_, status, _}, _, body}} ->
      IO.puts("   Status: #{status}")
      IO.puts("   Body: #{body}")
    {:error, reason} ->
      IO.puts("   Error: #{inspect(reason)}")
  end
else
  IO.puts("❌ Endpoint is not running!")
  
  # Check if it's in the supervision tree
  IO.puts("\n9. Checking supervision tree:")
  children = Supervisor.which_children(WandererKills.Supervisor)
  endpoint_child = Enum.find(children, fn 
    {WandererKills.Api.Web.Endpoint, _, _, _} -> true
    _ -> false
  end)
  
  IO.puts("   Endpoint in supervisor: #{inspect(endpoint_child)}")
  
  # Try to start it manually
  IO.puts("\n10. Attempting to start endpoint manually:")
  case WandererKills.Api.Web.Endpoint.start_link([]) do
    {:ok, pid} ->
      IO.puts("   ✅ Started successfully: #{inspect(pid)}")
    {:error, reason} ->
      IO.puts("   ❌ Failed to start: #{inspect(reason)}")
  end
end

IO.puts("\n✅ Debug complete")