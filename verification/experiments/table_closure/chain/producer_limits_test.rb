# frozen_string_literal: true

require "minitest/autorun"
require_relative "producer_limits"

class ProducerLimitsTest < Minitest::Test
  def source(body)
    node = Prism.parse("def sell; #{body}; end").value.statements.body.first
    modules = { "Shop" => { "objects" => ["Shop"], "methods" => { "price" => ["shop.rb",1,"price"] } } }
    Chain::ProducerLimits.producer(node,"::Shop",false,modules)
  end

  def test_lookup_and_exits
    assert_equal :located, source("self.price").first
    assert_equal :unlocated, source("cost").first
    assert_equal :receiver, source("item.price").first
    assert_nil source("return cost if sale?; price")
    assert_equal :located, source("return nil if sale?; price").first
  end

  def test_width_is_per_producer
    buckets = { [:located,1] => (1..7).to_a, [:located,2] => [8,9], [:receiver,3] => [10] }
    assert_equal({ wide: 7, located: 2 }, Chain::ProducerLimits.repeated(buckets).values.tally)
  end
end
