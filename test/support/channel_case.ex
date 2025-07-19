defmodule WandererKills.Api.Web.ChannelCase do
  @moduledoc """
  This module defines the test case to be used by
  channel tests.

  DEPRECATED: Use WandererKills.UnifiedTestCase with type: :channel instead
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      # Import conveniences for testing with channels
      import Phoenix.ChannelTest
      import WandererKills.Api.Web.ChannelCase

      # The default endpoint for testing
      @endpoint WandererKills.Api.Web.Endpoint
    end
  end

  setup _tags do
    :ok
  end
end
