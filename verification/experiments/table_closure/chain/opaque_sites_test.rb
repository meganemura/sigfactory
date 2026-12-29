# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_sites"

class OpaqueSitesTest < Minitest::Test
  def test_matching_names_do_not_prove_dispatch
    scan = Chain::OpaqueSites.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def save(x) = x
        def run
          save(1)
          @total = 1
        end
      end
      class Market
        def save(x) = x
      end
    RUBY
    ids = %w[Shop Market].map { |name| "p:::#{name}#save(x)" }
    keys = ids + %w[m:::Shop#run v:::Shop@total missing]
    labels,duplicates = Chain::OpaqueSites.partition(scan.sites(keys))
    assert_equal [:ambiguous_dispatch,:ambiguous_dispatch,:shared_span,:shared_span,:unindexed],labels.values
    assert_equal 2,duplicates
  end
end
