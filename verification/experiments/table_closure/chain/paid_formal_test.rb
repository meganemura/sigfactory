# frozen_string_literal: true

require "minitest/autorun"
require_relative "paid_formal"
require_relative "absent_limits"

class PaidFormalTest < Minitest::Test
  def source(body)
    tree = Prism.parse("class Shop; def sell(price: 2); #{body}; end; end").value
    scan = Chain::PaidFormal.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(tree)
    scan.build
    scan.link(scan.graph).rows.fetch("m:::Shop#sell").filter_map(&:source)
  end

  def test_only_the_incoming_binding
    assert_equal ["p:::Shop#sell(price)"], source("price")
    assert_empty source("price = nil; price")
    assert_empty source("binding.local_variable_set(:price, nil); price")
  end

  def test_reference_does_not_prove_dispatch
    tree = Prism.parse("class Shop; register :sell; buy(1); end").value
    ids = %w[sell buy perform other].map { |name| "p:::Shop##{name}(x)" }
    assert_equal %i[symbol outside_body job_name no_reference], Chain::AbsentLimits.group(tree, ids).values
  end
end
