# Test script to run in IEx
IO.puts("Testing endpoint...")

# Check if endpoint is running
endpoint_pid = Process.whereis(WandererKills.Api.Web.Endpoint)
IO.puts("Endpoint PID: #{inspect(endpoint_pid)}")

# Try HTTP request
case :httpc.request(:get, {~c"http://localhost:4004/ping", []}, [], []) do
  {:ok, {{_, status, _}, _, body}} ->
    IO.puts("HTTP Status: #{status}, Body: #{body}")
  {:error, reason} ->
    IO.puts("HTTP Error: #{inspect(reason)}")
end

# Check listening ports
{output, _} = System.cmd("lsof", ["-i", ":4004"], stderr_to_stdout: true)
IO.puts("\nPort 4004 status:")
IO.puts(output)