# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("application_routes", on: :archives, dependencies_of: %w[railties]) do |check|
  require "rails"

  check.observing do
    app = Class.new(Rails::Application)
    first = Rails.application.routes
    other = app.new
    other.instance_variable_set(:@routes, 7)
    check.saw(stock: ActionDispatch::Routing::RouteSet === first, retained: first.equal?(Rails.application.routes),
              other: other.routes == 7)
  end
end
