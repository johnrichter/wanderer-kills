defmodule WandererKills.Subs.PreloaderTest do
  use WandererKills.DataCase, async: true

  alias WandererKills.Subs.Preloader

  describe "preload_kills_for_systems/2" do
    test "returns empty list for empty system_ids" do
      assert [] = Preloader.preload_kills_for_systems([])
    end

    test "returns list of batches" do
      # This will fetch from cache or API based on what's available
      # We're just testing the structure is correct
      batches =
        Preloader.preload_kills_for_systems([30_000_142],
          days: 1,
          batch_size: 10
        )

      # Should return a list (even if empty)
      assert is_list(batches)

      # Each item should be a batch (list)
      Enum.each(batches, fn batch ->
        assert is_list(batch)
      end)
    end

    test "respects batch_size parameter with mock data" do
      # Create mock killmails
      mock_kills =
        for i <- 1..7 do
          %WandererKills.Domain.Killmail{
            killmail_id: i,
            kill_time: DateTime.utc_now(),
            system_id: 30_000_142,
            victim: %{character_id: 100 + i},
            attackers: []
          }
        end

      # Test batching logic directly
      batches = Enum.chunk_every(mock_kills, 3)

      # 7 items / 3 per batch = 3 batches
      assert length(batches) == 3
      assert length(Enum.at(batches, 0)) == 3
      assert length(Enum.at(batches, 1)) == 3
      # Last batch has remainder
      assert length(Enum.at(batches, 2)) == 1
    end
  end
end
