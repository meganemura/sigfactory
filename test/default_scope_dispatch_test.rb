# frozen_string_literal: true

require_relative "test_helper"

class DefaultScopeDispatchTest < Minitest::Test
  def test_a_default_extension_can_replace_where_inside_enum_and_named_scopes
    facts = Shop.facts
    order = facts.model("Order")
    unknown = Sigfactory::Facts::Untyped.new(subject: "grouped relation",
      reason: "its default scope may extend the relation", fix: nil, library: nil)
    render = lambda do |model|
      input = facts.with(models: facts.models.map { _1.name == "Order" ? model : _1 })
      Sigfactory::Signatures.of(input, Shop.declarations, Shop.outlines).fetch("order.rbs")
    end
    plain = render.call(order)
    changed = render.call(order.with(untyped: order.untyped + [unknown]))
    %w[pending not_pending placed].each do |name|
      pattern = /^  def (?:self\.)?#{name}: /
      assert_equal 4, plain.lines.grep(pattern).size
      assert_equal 4, changed.lines.grep(pattern).size
      plain.lines.grep(pattern).each { |line| refute_match(/ -> untyped$/, line) }
      changed.lines.grep(pattern).each { |line| assert_match(/ -> untyped$/, line) }
    end
    assert_equal plain.lines.grep(/def pending\?:/), changed.lines.grep(/def pending\?:/)
    RBS::Parser.parse_signature(changed)
  end
end
