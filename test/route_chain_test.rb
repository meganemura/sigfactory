# frozen_string_literal: true

require_relative "test_helper"

class RouteChainTest < Minitest::Test
  def test_only_a_surviving_application_contract_can_name_the_route_set
    original = ENV["SIGFACTORY_ROUTE_CHAIN"]
    ENV["SIGFACTORY_ROUTE_CHAIN"] = "1"
    facts = Shop.facts
    template = facts.namespaces.find { _1.name == "ApplicationCable" }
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

  def test_shipped_application_contract_feeds_the_emitted_routes
    original = ENV["SIGFACTORY_ROUTE_CHAIN"]
    ENV["SIGFACTORY_ROUTE_CHAIN"] = "1"
    facts = Shop.facts
    template = facts.namespaces.find { _1.name == "ApplicationCable" }
    application = Sigfactory::Facts::Method.new(name: "application", singleton: true, visibility: "public", attribute_writer: false, parameters: [])
    rails = template.with(name: "Rails", kind: "module", superclass: nil, defined_methods: [application])
    routes = template.with(name: "ActionDispatch::Routing::RouteSet", kind: "class", superclass: nil, defined_methods: [])
    outside = facts.outside.find { _1.namespace.name == "Shop::Application" }
    input = facts.with(outside: facts.outside + [outside.with(namespace: rails), outside.with(namespace: routes)], route_helpers: ["article_path"])
    files = Sigfactory::Signatures.of(input, Sigfactory::Declarations.new, [], Sigfactory::Contracts.shipped,
                                    written: { "H_routes" => "checked" })
    assert_includes files.fetch("rails.rbs"), "def self.application: () -> ::Sigfactory::RoutedApplication"
    assert_includes files.fetch("_application_routes.rbs"), "class RoutedApplication < ::Shop::Application"
    assert_includes files.fetch("_route_helpers.rbs"), "def article_path: (*untyped, **untyped) -> ::String"
  ensure
    ENV["SIGFACTORY_ROUTE_CHAIN"] = original
  end
end
