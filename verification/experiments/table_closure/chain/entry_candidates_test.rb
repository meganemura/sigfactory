# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_candidates"

class EntryCandidatesTest < Minitest::Test
  def test_wrong_receiver_remains_a_candidate_and_wrong_keyword_does_not_bind
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def sell(item: nil); end
        def initialize(price); end
      end
      other.sell(item: 1)
      other.sell(cost: 2)
      other.sell
      Shop.new(params[:price])
    RUBY
    keys = %w[p:::Shop#sell(item) p:::Shop#initialize(price)]
    hits = Chain::EntryCandidates.new.candidates(tree,keys)
    assert_equal %i[default literal unbound], hits.fetch(keys.first).sort
    assert_equal [:boundary], hits.fetch(keys.last)
  end
end
