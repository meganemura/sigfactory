# frozen_string_literal: true

require "minitest/autorun"
require_relative "pinned_dispatch"

class PinnedDispatchTest < Minitest::Test
  def test_exact_version_and_checkout
    lock = "    shop-tools (2.1.0)\n  revision: 0123456789abcdef0123456789abcdef01234567\n"
    assert Chain::PinnedDispatch.pinned?("/gems/shop-tools-2.1.0/lib/a.rb",lock)
    refute Chain::PinnedDispatch.pinned?("/gems/shop-tools-2.1/lib/a.rb",lock)
    assert Chain::PinnedDispatch.pinned?("/bundler/gems/shop-0123456789ab/lib/a.rb",lock)
    refute Chain::PinnedDispatch.pinned?("/bundler/gems/shop-111111111111/lib/a.rb",lock)
  end
end
