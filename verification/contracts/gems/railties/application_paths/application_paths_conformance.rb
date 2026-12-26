# frozen_string_literal: true

# Reads the root and the public folder of an application on the installed
# Railties, before and after writes of the root.
#
# Boundary: it makes an application of its own and touches no file.

require_relative "../../../conformance"

Contracts::Conformance.run("application_paths", application: false, plan: :required) do |check|
  require "logger"
  require "rails"

  check.observing do
    Class.new(Rails::Application)
    found = Rails.root.class.name
    public_path = [Rails.public_path.class.name]
    config = Rails.application.config
    written = ["/tmp", Pathname.new(".")].map do |value|
      config.root = value
      Rails.root.class.name
    end
    refused = begin
      config.root = nil
      false
    rescue TypeError
      Rails.root.is_a?(Pathname)
    end
    Rails.application.paths.add "public", with: "static"
    public_path << Rails.public_path.class.name
    check.saw(found: found, written: written, refused: refused, public: public_path, by_hand: Rails::Engine::Configuration.new.root.class.name)
  end
end
