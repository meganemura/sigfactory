# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_routes"

class EntryRoutesTest < Minitest::Test
  def route(src,view = false)
    params = Prism.parse("def perform(price, tax); end").value.statements.body.first.parameters
    call = Prism.parse(src).value.statements.body.first
    Chain::EntryRoutes.route(["::ShopJob",false,"perform"],call,params,view)
  end

  def test_routes_are_candidates_not_dispatch_proofs
    assert_equal :view,route("perform(1, 2)",true)
    assert_equal :shape,route("perform(1)")
    assert_equal :job,route("ShopJob.perform_later(1, 2)")
    assert_nil route("OtherJob.perform_later(1, 2)")
    assert_equal :registration,route("before_action :perform")
    assert_equal :forward,route("public_send(:perform, 1, 2)")
    assert_equal :mention,route("log(:perform)")
  end
end
