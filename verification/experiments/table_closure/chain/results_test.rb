# frozen_string_literal: true

require "minitest/autorun"
require_relative "results"

class ResultsTest < Minitest::Test
  def test_results_do_not_escape_their_use
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def price = params[:amount].to_i
        def title = params[:item].to_i.to_s
        def discount = params[:coupon]&.to_i
        def display = price
        def exists(x) = x.present?
      end
    RUBY
    modules = { "Shop" => { "class" => true, "objects" => [Chain::Params::STRONG] },
                Chain::Params::STRONG => { "methods" => { "params" => 0 } } }
    scan = Chain::Results.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    scan.build
    capture_io { scan.report(tree, modules, {}) }
    types = Chain::Results::CONVERT
    local = scan.compare(types, {"m:::Shop#price" => [:typed, "::String"]}, restricted: true)
    assert_equal 1, local[:edges]
    assert_equal 2, local[:gained]
    assert_equal 1, local[:downstream]
    assert_equal 1, local[:checks][:different]
    assert_equal 3, scan.compare(types, {}, restricted: false)[:gained]
    assert_equal 1, scan.compare(Chain::Results::BOOLEAN, {}, restricted: false)[:gained]
  end
end
