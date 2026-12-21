# frozen_string_literal: true

require_relative "test_helper"

class RouteChainTest < Minitest::Test
  def test_only_a_surviving_application_contract_can_name_the_route_set
    original = ENV["SIGFACTORY_ROUTE_CHAIN"]
    ENV["SIGFACTORY_ROUTE_CHAIN"] = "1"
    facts = Shop.facts
    template = facts.namespaces.first
    app = template.with(name: "Example::Application", superclass: "Rails::Application", defined_methods: [])
    routes = template.with(name: "ActionDispatch::Routing::RouteSet", superclass: nil, defined_methods: [])
    render = lambda do |application, evidence, contract|
      input = facts.with(namespaces: facts.namespaces + [application, routes], route_helpers: ["article_path"])
      writer = Sigfactory::Signatures::Writer.new(input, Shop.declarations, files: false, written: evidence)
      key = ["Rails::<<self", "application"]
      contracts = writer.instance_variable_get(:@contracted)
      contracts[key] = contract if contract
      writer.send(:route_chain)
    end
    evidence = { "H_routes" => "checked" }
    contract = "() -> ::Example::Application"
    text = render.call(app, evidence, contract)
    assert_includes text, "class RoutedApplication < ::Example::Application"
    assert_includes text, "def url_helpers: () -> singleton(::Sigfactory::ApplicationHelpers)"
    assert_includes text, "extend ::Sigfactory::RoutePathHelpers"
    RBS::Parser.parse_signature(text)
    assert_nil render.call(app, {}, contract)
    assert_nil render.call(app, evidence, nil)
    assert_nil render.call(app.with(superclass: "Rails::Engine"), evidence, contract)
    method = Sigfactory::Facts::Method.new(name: "routes", singleton: false, visibility: "public", attribute_writer: false, parameters: [])
    assert_nil render.call(app.with(defined_methods: [method]), evidence, contract)
    ENV.delete("SIGFACTORY_ROUTE_CHAIN")
    assert_nil render.call(app, evidence, contract)
  ensure
    ENV["SIGFACTORY_ROUTE_CHAIN"] = original
  end
end
