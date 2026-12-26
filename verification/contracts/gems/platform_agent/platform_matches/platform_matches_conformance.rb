# frozen_string_literal: true

# Asks a class of its own below the locked PlatformAgent whether a
# pattern matches a phone, a desktop, and no user agent, and hands the
# contract the answers.

require_relative "../../../conformance"

Contracts::Conformance.run("platform_matches", on: :archives, dependencies_of: %w[platform_agent activesupport]) do |check|
  require "active_support"
  require "active_support/core_ext/module/delegation"
  require "platform_agent"
  platform = Class.new(PlatformAgent) { def handheld? = match?(/iPhone/) }
  agents = { "phone" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", "desktop" => "Mozilla/5.0 (X11; Linux x86_64)", "none" => nil }
  check.saw(matches: agents.transform_values { |agent| check.observing { platform.new(agent).handheld? }.inspect })
end
