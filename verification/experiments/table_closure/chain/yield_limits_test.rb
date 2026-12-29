# frozen_string_literal: true

require "minitest/autorun"
require_relative "yield_limits"

class YieldLimitsTest < Minitest::Test
  def site(body)
    scan = Chain::YieldLimits.new
    scan.scan(Prism.parse("class Shop; def sell; #{body}; end; end").value)
    key, nodes = scan.defs.first
    read = ResponseRoute.nodes(nodes.first).grep(Prism::LocalVariableReadNode).first
    edge = Object.new
    scan.instance_variable_set(:@origins, { edge => [read, key] })
    scan.site(edge)&.name
  end

  def test_scope
    assert_equal :outer, site("outer { |x| inner { consume(x) } }")
    assert_equal :inner, site("outer { |x| inner { |x| consume(x) } }")
    assert_nil site("outer { |;x| consume(x) }")
    assert_nil site("outer { |x = 2| consume(x) }")
  end

  def test_shared_review
    g = Chain::Graph.new
    ids = %w[m p]
    ids.each { |id| g.add(id, :read, stop: :local_binding) }
    data = [[g, ids, Set.new, Set.new, [], {}]]
    runs = [[g, ids.to_h { |id| [id, ["gate"]] }]]
    copy, _, _, fees = Chain::YieldLimits.gate(data, runs, true).first
    assert_equal Set["gate"], fees
    model = Chain::Minimum.new(copy)
    assert_empty model.close([])
    assert_equal ids.to_set, model.close(fees) - fees
  end
end
