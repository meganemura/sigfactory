# frozen_string_literal: true

require "minitest/autorun"
require_relative "locked_returns"

class LockedReturnsTest < Minitest::Test
  def test_registry_versions_only
    text = <<~LOCK
      GIT
        specs:
          local (1.0)
      GEM
        specs:
          shop (2.0-x86_64-linux)
            cart (>= 1)
          cart (1.0)
      PATH
        specs:
          other (1.0)
    LOCK
    assert_equal Set["shop-2.0-x86_64-linux","cart-1.0"],Chain::LockedReturns.specs(text)
  end
end
