# frozen_string_literal: true

# The contract of Rails.application.routes.url_helpers: the module whose
# route helpers each give a String. README.md beside this file says what it
# stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# type, and writes the route set and the module it names from the routes of
# the booted app. It loads no gem; application_routes_conformance.rb loads
# Railties.

require_relative "../../../contract"

module Contracts
  class ApplicationRoutes < Contract
    about "Rails.application.routes gives the application's route set, whose url_helpers is a module that answers each route helper with a String."
    after "configure_block"

    stands_on "railties", "lib/rails/engine.rb" => [
      "Rails::Engine#routes: @routes ||= config.route_set_class.new_with_config(config)"
    ]
    stands_on "actionpack", "lib/action_dispatch/routing/route_set.rb" => [
      "ActionDispatch::Routing::RouteSet#url_helpers: @url_helpers_with_paths ||= generate_url_helpers(true)",
      "ActionDispatch::Routing::RouteSet#generate_url_helpers: extend url_helpers",
      "ActionDispatch::Routing::RouteSet#generate_url_helpers: extend path_helpers"
    ]
    at_run_time "the class of the route set and the module that answers each helper", guarded: "the gem names the application only where the booted app's routes is Rails' own route set and each helper is the def that the set's own modules hold"
    at_run_time "the methods of the module that url_helpers gives", assumed: "only Rails and the routes put a method in the module"
    observed_by "application_routes_conformance"

    # With a block, routes keeps the block and may give nil.
    TYPE = "() -> ::Sigfactory::ApplicationRoutes | () { (?) -> untyped } -> untyped"
    gives "%{application}#routes", TYPE, expands: "application_routes", answered_by: "Rails::Engine",
      by: ["Rails::Engine#routes", "ActionDispatch::Routing::RouteSet#url_helpers", "ActionDispatch::Routing::RouteSet#generate_url_helpers"], makes: "ActionDispatch::Routing::RouteSet", closed: true

    # What the conformance must see: one route set, one module, the class
    # that each helper gives, and a module with no path helper where the
    # call asks for none.
    SEEN = { "same_set" => true, "same_module" => true, "path" => "String", "url" => "String", "direct" => ["String"], "polymorphic" => ["String"], "without_paths" => false }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      classes = [seen.fetch("path"), seen.fetch("url"), *seen.fetch("direct"), *seen.fetch("polymorphic")]
      lean.decide "agrees", lean.list(classes.map { lean.string(_1) }), *%w[same_set same_module without_paths].map { (seen.fetch(_1) == true).to_s },
        about: "Each helper gave a String, a second read gave the same set and module, and the module with no paths answered no path helper."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  def helpers: () -> singleton(::Helpers)\nend\nmodule Helpers\n  def self.order_path: (*untyped, **untyped) -> ::String\nend\n")
      probe.accepts "desk.helpers.order_path(7).bytesize", desk: "::Desk", as: "::Integer"
      probe.refuses "desk.helpers.order_path(7)", desk: "::Desk", as: "::Integer"
    end
  end
end
