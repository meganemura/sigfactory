# frozen_string_literal: true

require "minitest/autorun"
require_relative "access"

class AccessTest < Minitest::Test
  def graph(body)
    scan = Chain::Access.new
    scan.scan(Prism.parse("class Shop; #{body}; end").value)
    scan.expand
  end

  def test_writer_to_reader
    g = graph("attr_accessor :item; def put; self.item = 1; end; def buy; item; end")
    answer = g.close.fetch("m:::Shop#buy")
    assert_equal "::Integer", answer.type
    assert_includes answer.requires, :accessor_contract
    assert_includes answer.requires, :after_initialization
    assert_includes answer.requires, :all_calls
  end

  def test_unseen_writer_blocks
    g = graph("attr_accessor :item; def initialize; @item = 1; end; def buy; item; end")
    refute g.close.key?("m:::Shop#buy")
  end

  def test_explicit_definition_and_bad_arity
    g = graph("attr_reader :item; def item; false; end; def buy; item; end")
    assert_equal "false", g.close.fetch("m:::Shop#buy").type
    g = graph("attr_reader :item; def initialize; @item = 1; end; def buy; item(2); end")
    refute g.close.key?("m:::Shop#buy")
  end
end
