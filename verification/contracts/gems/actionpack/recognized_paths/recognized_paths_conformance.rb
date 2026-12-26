# frozen_string_literal: true

# Asks a route set of its own for the parameters of a path: one with a key,
# one without, one of an engine's routes, and one that no route takes. It
# hands the contract how each call ended. It loads no application.

require_relative "../../../conformance"

module RecognizedPathsConformance
end

Contracts::Conformance.run("recognized_paths", application: false, plan: :required) do |check|
  require "action_controller"
  require "rails/engine"

  Object.const_set(:SigfactoryRecognizedController, Class.new(ActionController::Base))
  engine = RecognizedPathsConformance.const_set(:Engine, Class.new(Rails::Engine) { isolate_namespace RecognizedPathsConformance })
  RecognizedPathsConformance.const_set(:SigfactoryRecognizedController, Class.new(ActionController::Base))
  engine.routes.draw { get "labels/:id", to: "sigfactory_recognized#show" }
  routes = ActionDispatch::Routing::RouteSet.new
  routes.draw do
    mount engine => "/engine"
    get "orders", to: "sigfactory_recognized#index"
    get "orders/:id", to: "sigfactory_recognized#show"
  end

  ended = lambda do |path|
    given = check.observing { routes.recognize_path(path) }
    [given.instance_of?(Hash) ? "hash" : "other", given]
  rescue ActionController::RoutingError
    ["raised", nil]
  end
  calls = { "a_path" => ended.("/orders"), "a_path_with_a_key" => ended.("/orders/7"), "a_path_of_an_engine" => ended.("/engine/labels/7"), "a_path_no_route_takes" => ended.("/parcels") }
  check.holds("the parameters are the route's own") { calls.fetch("a_path_with_a_key").last == { controller: "sigfactory_recognized", action: "show", id: "7" } }
  check.saw(paths: calls.transform_values(&:first))
end
