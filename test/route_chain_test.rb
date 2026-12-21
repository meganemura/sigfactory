# frozen_string_literal: true

require_relative "test_helper"

class RouteChainTest < Minitest::Test
  def test_unchecked_lib_mutation_withdraws_the_premise_and_invalidates_cached_results
    old = ENV["SIGFACTORY_ROUTE_CHAIN"]
    ENV["SIGFACTORY_ROUTE_CHAIN"] = "1"
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir, contracts: [])
      checked = { "app/helpers/path.rb" => "Rails.application.routes.url_helpers.article_path" }
      key = -> { workspace.results_key(Shop.facts, checked.keys) }
      before = key.call
      assert workspace.route_inventory_stable?(checked)
      Probe.write(dir, "lib/route_clear.rb", "Rails.application.routes.clear!")
      refute workspace.route_inventory_stable?(checked)
      changed = key.call
      refute_equal before, changed
      Probe.write(dir, "lib/route_clear.rb", "Rails.application.routes")
      assert workspace.route_inventory_stable?(checked)
      refute_equal changed, key.call
      ENV.delete("SIGFACTORY_ROUTE_CHAIN")
      assert_empty workspace.route_inventory_files
    end
  ensure
    ENV["SIGFACTORY_ROUTE_CHAIN"] = old
  end

  def test_visible_mutation_invalidates_the_inventory_even_on_aliases
    stable = Sigfactory::Workspace.method(:route_inventory_stable?)
    assert stable.call("Rails.application.routes.url_helpers.article_path(1)")
    assert stable.call("# routes.clear!\nitems.clear")
    [
      "s = Rails.application.routes; s.clear!",
      "s.public_send(:clear!)", 's.send("clear!")', 's.send("clear\x21")',
      "s.draw { }", "s.named_routes.clear", "def self.routes = other",
      "Rails.application.instance_variable_set(:@routes, replacement)",
      "app.remove_instance_variable(selector)", "@routes ||= other",
      "@routes, other = pair", "self.routes = other", "def broken("
    ].each { |source| refute stable.call(source), source }
  end

  def test_only_a_surviving_application_contract_can_name_the_route_set
    original = ENV["SIGFACTORY_ROUTE_CHAIN"]
    ENV["SIGFACTORY_ROUTE_CHAIN"] = "1"
    facts = Shop.facts
    template = facts.namespaces.find { _1.name == "ApplicationCable" }
    app = template.with(name: "Example::Application", kind: "class", superclass: "Rails::Application", defined_methods: [])
    routes = template.with(name: "ActionDispatch::Routing::RouteSet", kind: "class", superclass: nil, defined_methods: [])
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
    assert_includes text, "def class: () -> singleton(::Example::Application)"
    assert_includes text, "def class: () -> singleton(::ActionDispatch::Routing::RouteSet)"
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
    assert_fresh_routes(files.fetch("_application_routes.rbs")) if Sigfactory::ScarpProject.available?
  ensure
    ENV["SIGFACTORY_ROUTE_CHAIN"] = original
  end

  def assert_fresh_routes(chain)
    require "scarp"
    require "open3"
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "Steepfile"), <<~STEEP)
        target :probe do
          check "probe.rb"
          signature "probe.rbs"
        end
      STEEP
      File.write(File.join(dir, "probe.rb"), <<~SOURCE)
        class Probe
          def direct = app.routes.url_helpers.article_path(1)
          def fresh = app.routes.class.new.url_helpers.article_path(1)
          def another = app.class.new.routes.url_helpers.article_path(1)
          def disabled = app.routes.url_helpers(false).article_path(1)
        end
      SOURCE
      File.write(File.join(dir, "probe.rbs"), <<~RBS)
        module Shop
          class Application
            def routes: () -> untyped
          end
        end
        module ActionDispatch
          module Routing
            class RouteSet
              def url_helpers: () -> untyped
            end
          end
        end
        module Sigfactory
          module RoutePathHelpers
            def article_path: (Integer) -> String
          end
          module RouteUrlHelpers
          end
        end
        #{chain}
        class Probe
          def app: () -> Sigfactory::RoutedApplication
          def direct: () -> untyped
          def fresh: () -> untyped
          def another: () -> untyped
          def disabled: () -> untyped
        end
      RBS
      out, err, status = Open3.capture3(Scarp.command_env, Scarp.executable, "check", "--format=json", "--results", chdir: dir)
      assert status.success?, err + out
      file = JSON.parse(out).fetch("files").find { _1["path"] == "probe.rb" }
      assert_empty file.fetch("diagnostics")
      types = file.fetch("results").to_h { [_1.fetch("method_name"), _1.fetch("body_type")] }
      assert_equal({ "direct" => "::String", "fresh" => "untyped", "another" => "untyped", "disabled" => "untyped" }, types)
    end
  end
end
