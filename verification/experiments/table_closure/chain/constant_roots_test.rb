# frozen_string_literal: true

require "minitest/autorun"
require_relative "constant_roots"

class ConstantRootsTest < Minitest::Test
  def lookup(code,shadow: false,original: "new")
    modules = { "Shop" => { "itself" => ["<Shop>"], "own" => { "new" => ["/app/shop.rb",1,original] } } }
    modules["Branch::Shop"] = {} if shadow
    Chain::ConstantRoots.lookup(Prism.parse(code).value.statements.body.first,modules)
  end

  def test_reference_and_initial_dispatch
    assert_equal :app, lookup("Shop.new.price")
    assert_equal :ambiguous, lookup("Shop.new",shadow: true)
    assert_equal :app, lookup("::Shop.new",shadow: true)
    assert_equal :unlocated, lookup("Shop.new",original: "create")
    assert_equal :unlocated, lookup("Shop.price")
    assert_equal :unknown, lookup("Market.new")
  end
end
