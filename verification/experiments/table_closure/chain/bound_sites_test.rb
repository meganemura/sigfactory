# frozen_string_literal: true

require "minitest/autorun"
require_relative "bound_sites"

class BoundSitesTest < Minitest::Test
  def arguments(body)
    scan = Chain::BoundSites.new
    scan.load_tree(Prism.parse("class Shop; def sell(x); x; end; def run; #{body}; end; end").value)
    modules = { "Shop" => { "objects" => ["Shop"], "methods" => { "sell" => ["shop.rb",1,"sell"] } } }
    scan.single_arguments(modules)
  end

  def test_no_second_site_or_other_receiver
    assert_equal 1, arguments("sell(1)").size
    assert_empty arguments("sell(1); sell(2)")
    assert_empty arguments("other.sell(1)")
    assert_empty arguments("sell(*values)")
  end

  def test_local_literal_requires_adjacent_unique_assignment
    ["x = 1; x", "x = 1; x = 2; x", "x = 1; change(x); x"].each_with_index do |body,i|
      scan = Chain::BoundSites.new
      scan.load_tree(Prism.parse("class Shop; def sell; #{body}; end; end").value)
      key = scan.defs.keys.first
      roots, = scan.trace({scan.method_id(key) => [:unknown,:local_binding]}, {})
      assert_equal i.zero? ? 1 : 0, roots.size
    end
  end
end
