# frozen_string_literal: true

require "minitest/autorun"
require_relative "producer_links"

class ProducerLinksTest < Minitest::Test
  def links(body)
    tree = Prism.parse("class Shop; def sell(items, price: 2); #{body}; end; end").value
    scan = Chain::ProducerLinks.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(tree)
    scan.build
    scan.graph.rows.fetch("m:::Shop#sell").filter_map { |edge| scan.links[edge] }
  end

  def test_lexical_input
    assert_equal [:formal, "p:::Shop#sell(price)"], links("price").first.take(2)
    assert_empty links("price = 3; price")
    assert_empty links("binding.local_variable_set(:price, nil); price")
  end

  def test_value_flow_depends_on_the_callee
    assert_equal [:map, "v:::Shop@price"], links("items.map { @price }").first.take(2)
    assert_equal [:filter, "v:::Shop@items"], links("@items.select { @price }").first.take(2)
    assert_includes links("transaction { @price }").first.last, :rollback_nil
    assert_empty links("transaction { break 5; @price }")
    assert_empty links("items.map { |v| next 3 if v; @price }")
    assert_empty links("@items&.select { @price }")
  end
end
