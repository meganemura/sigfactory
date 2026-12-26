# frozen_string_literal: true

# Draws routes on an engine of its own and calls their helpers through
# routes.url_helpers: a path, a URL, and a direct helper for each kind of
# value its block may give. It hands the contract the class of each answer,
# whether a second read gave the same route set and module, and whether the
# module made for no paths answers one.

require_relative "../../../conformance"

module ApplicationRoutesConformance
  class Parcel
    def to_model = self
    def model_name = Struct.new(:name, :singular_route_key, :route_key).new("Parcel", "parcel", "parcels")
    def persisted? = true
    def to_param = "7"
  end
end

Contracts::Conformance.run("application_routes", plan: :required) do |check|
  require "rails"
  require "action_controller"

  engine = Class.new(Rails::Engine) { def self.called_from = __dir__ }.instance
  given = { text: "https://example.test/a", options: { controller: "parcels", action: "show", id: 7, host: "example.test" }, symbol: :depot,
            list: [:depot], model: ApplicationRoutesConformance::Parcel.new }
  engine.routes.draw do
    default_url_options host: "example.test"
    get "/parcels/:id", to: "parcels#show", as: :parcel
    get "/depot", to: "depots#show", as: :depot
    given.each { |name, value| direct(:"to_#{name}") { value } }
  end

  check.observing do
    helpers = engine.routes.url_helpers
    kind = ->(name, *arguments) { helpers.public_send(name, *arguments).class.name }
    options = { host: "example.test" }
    check.saw(
      same_set: engine.routes.equal?(engine.routes), same_module: helpers.equal?(engine.routes.url_helpers(true)),
      path: kind.(:parcel_path, 7), url: kind.(:parcel_url, 7, options),
      direct: given.keys.flat_map { |name| [kind.(:"to_#{name}_path", options), kind.(:"to_#{name}_url", options)] }.uniq,
      polymorphic: [kind.(:polymorphic_path, given.fetch(:model)), kind.(:polymorphic_url, given.fetch(:model), options)].uniq,
      without_paths: engine.routes.url_helpers(false).respond_to?(:parcel_path)
    )
    check.holds("a direct helper whose block gives an object with no route raises") do
      engine.routes.draw { direct(:to_nowhere) { Object.new } }
      helpers.to_nowhere_url
      false
    rescue NoMethodError
      true
    end
  end
end
