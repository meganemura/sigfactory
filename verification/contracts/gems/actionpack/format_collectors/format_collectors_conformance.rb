# frozen_string_literal: true

# Calls respond_to on a controller of its own, inside a request made
# here, with and without a variant, and says what its block got.

require_relative "../../../conformance"

Contracts::Conformance.run("format_collectors", plan: :required) do |check|
  require "action_controller"

  given = []
  controller = Class.new(ActionController::Base) do
    define_method(:pick) { respond_to { |format| given << format; format.any { nil } } }
  end
  root = Gem.loaded_specs.fetch("actionpack").full_gem_path
  check.holds("a controller answers respond_to with MimeResponds of the locked file") do
    method = controller.instance_method(:respond_to)
    method.owner == ActionController::MimeResponds && method.source_location&.first == File.join(root, "lib/action_controller/metal/mime_responds.rb")
  end

  calls = check.observing do
    { "plain" => nil, "variant" => :phone }.to_h do |name, variant|
      made = controller.new
      made.set_request!(ActionDispatch::Request.new(Rack::MockRequest.env_for("/")).tap { _1.variant = variant if variant })
      made.set_response!(ActionDispatch::Response.new)
      made.pick
      [name, given.last.class.name]
    end
  end
  check.saw(calls:, again: given.size == 2 && !given[0].equal?(given[1]))
end
