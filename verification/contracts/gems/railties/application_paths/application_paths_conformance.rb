# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("application_paths", on: :archives, dependencies_of: %w[railties]) do |check|
  require "rails"

  check.observing do
    Class.new(Rails::Application)
    root = Rails.root
    public_path = Rails.public_path
    Rails.application.config.root = Dir.pwd
    check.saw(root: root.is_a?(Pathname), public_path: public_path.is_a?(Pathname),
              normalized: Rails.root.is_a?(Pathname) && Rails.root.to_s == File.expand_path(Dir.pwd))
  end
end
