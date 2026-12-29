# frozen_string_literal: true

require "minitest/autorun"
require_relative "reviews"

class ReviewsTest < Minitest::Test
  def status(args)
    tree = Prism.parse("redirect_to(#{args})")
    assert tree.success?
    Chain::Reviews.status(tree.value.statements.body.first)
  end

  def test_first_hash_and_unknown_conversion
    assert_equal :default, status('"/", notice: note')
    assert_equal :integer, status('"/", status: 302')
    assert_equal :symbol, status('{status: :found}, status: 301')
    assert_equal :custom, status('{status: value}, status: 301')
    assert_equal :unknown_first, status('shop_path, status: 301')
    assert_equal :dynamic, status('"/", **opts')
  end

  def test_two_sites_one_body
    scan = Chain::Reviews.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse('class ShopController; def run(x) = x ? redirect_to("/") : redirect_to(shop_path); end').value)
    scan.build
    report = scan.audit({})
    assert_equal 1, report[:rows]
    assert_equal 2, report[:sites]
    assert_equal 4, report[:local]
    assert_equal 2, report[:shared]
    assert_equal({default: 1, unknown_first: 1}, report[:statuses])
  end

  def test_route_spelling_is_not_sufficient
    scan = Chain::Reviews.new
    call = Prism.parse("redirect_to(shop_path)").value.statements.body.first
    facts = {"route_extensions" => [], "route_overrides" => {}, "named_route_helpers" => []}
    assert_equal :not_named, scan.route(call, facts)
    facts["named_route_helpers"] << "shop_path"
    assert_equal :default, scan.route(call, facts)
    facts["route_overrides"]["shop_path"] = [""]
    assert_equal :override, scan.route(call, facts)
  end
end
