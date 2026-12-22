# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("environment_reader", on: :archives, dependencies_of: %w[railties]) do |check|
  require "rails"

  check.observing do
    stock = Rails.env.instance_of?(ActiveSupport::EnvironmentInquirer)
    Rails.env = "preview"
    check.saw(stock: stock, custom: Rails.env.preview? == true, negative: Rails.env.development? == false)
  end
end
