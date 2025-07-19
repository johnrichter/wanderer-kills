# Start the Phoenix server with debug output

IO.puts("🚀 Starting Phoenix Server...")

# Ensure the application is loaded
Application.ensure_all_started(:wanderer_kills)

# Check if endpoint is already running
if Process.whereis(WandererKills.Api.Web.Endpoint) do
  IO.puts("✅ Endpoint already running")
else
  IO.puts("❌ Endpoint not found, starting manually...")
  
  # Start the endpoint
  case WandererKills.Api.Web.Endpoint.start_link([]) do
    {:ok, pid} ->
      IO.puts("✅ Endpoint started: #{inspect(pid)}")
    {:error, {:already_started, pid}} ->
      IO.puts("✅ Endpoint already started: #{inspect(pid)}")
    {:error, reason} ->
      IO.puts("❌ Failed to start endpoint: #{inspect(reason)}")
  end
end

# Wait a moment for the server to fully start
Process.sleep(2000)

# Check if it's listening
IO.puts("\n🔍 Checking server status...")
case :httpc.request(:get, {~c"http://localhost:4004/ping", []}, [], []) do
  {:ok, {{_, 200, _}, _, body}} ->
    IO.puts("✅ Server is responding: #{body}")
  {:error, reason} ->
    IO.puts("❌ Server not responding: #{inspect(reason)}")
end

# Check WebSocket endpoint
IO.puts("\n🔍 Checking WebSocket endpoint...")
case :httpc.request(:get, {~c"http://localhost:4004/websocket", []}, [], []) do
  {:ok, {{_, status, _}, _, body}} ->
    IO.puts("✅ WebSocket info endpoint: Status #{status}")
    case Jason.decode(body) do
      {:ok, json} -> IO.puts("   #{inspect(json, pretty: true)}")
      _ -> IO.puts("   #{body}")
    end
  {:error, reason} ->
    IO.puts("❌ WebSocket endpoint not responding: #{inspect(reason)}")
end

# Keep the script running
IO.puts("\n⏳ Server should be running. Press Ctrl+C to exit.")
Process.sleep(:infinity)