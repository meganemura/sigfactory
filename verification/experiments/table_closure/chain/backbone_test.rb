# frozen_string_literal: true

require "minitest/autorun"
require_relative "backbone"

class BackboneTest < Minitest::Test
  def test_external_choice_changes_entire_cycle_but_preserves_literal
    g = Chain::Graph.new
    g.add(:x, :pass, stop: :external)
    g.add(:y, :pass, source: :x)
    g.add(:x, :pass, source: :y)
    g.add(:y, :pass, literal: "::String")
    g.add(:z, :return, literal: "nil")
    audit = Chain::Backbone.new(g).audit
    assert_equal({ one: 1 }, audit[:fixed])
    assert_equal 2, audit[:nonempty_pair]
    assert_equal 2, audit[:common_atoms]
    assert_equal 2, audit[:formerly_equal]
  end
end
