# frozen_string_literal: true

require "minitest/autorun"
require_relative "terminal_bodies"

class TerminalBodiesTest < Minitest::Test
  def shape(body)
    node = Prism.parse("def sale; #{body}; end").value.statements.body.first
    Chain::TerminalBodies.shape(node)
  end

  def test_nil_tail_screen
    assert_equal :nil_exit, shape("submit; nil")
    refute_equal :nil_exit, shape("return 1 if ready?; nil")
    refute_equal :nil_exit, shape("items.each { return 1 }; nil")
    refute_equal :nil_exit, shape("yield; nil")
    refute_equal :nil_exit, shape("submit; nil; rescue; true")
  end
end
