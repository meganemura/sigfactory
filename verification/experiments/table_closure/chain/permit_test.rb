# frozen_string_literal: true

require "minitest/autorun"
require_relative "permit"

class PermitTest < Minitest::Test
  def test_receiver_paths_are_distinct
    scan = Chain::Permit.new(:origin).initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def title = params.permit(:title)
        def item = params.require(:item).permit(:label)
        def price(x) = x.permit(:price)
        def display = title
        def safe = params&.permit(:title)
      end
    RUBY
    scan.build
    assert_equal({inputs: 3, sites: 3, paths: {params: 1, required: 1, other: 1}, full: 4, pure: 4}, scan.report)
  end

  def test_fallback_requires_a_complete_chain
    base = { "method_missing" => 0 }
    modules = {
      "Shop" => { "objects" => %w[Shop BasicObject], "methods" => {} },
      "BasicObject" => { "methods" => base }
    }
    assert_equal :default_missing, Chain::Permit.route(modules, "Shop")
    modules["Shop"]["methods"]["method_missing"] = 0
    assert_equal :unknown, Chain::Permit.route(modules, "Shop")
    modules["Shop"]["methods"]["permit"] = 0
    assert_equal :alternative, Chain::Permit.route(modules, "Shop")
    modules["Shop"]["objects"].unshift("Missing")
    assert_equal :unknown, Chain::Permit.route(modules, "Shop")
  end

  def test_unrecognized_source_is_rejected
    assert_raises(KeyError) { Chain::Permit.audit(".", __FILE__) }
  end
end
