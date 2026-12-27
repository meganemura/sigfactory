# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("date_markers", application: false, plan: :required) do |check|
  require "active_support"
  require "active_support/core_ext/date/acts_like"
  require "active_support/core_ext/date_time/acts_like"
  require "active_support/core_ext/time/acts_like"
  require "active_support/time_with_zone"
  require "active_support/values/time_zone"

  zoned = ActiveSupport::TimeWithZone.new(Time.utc(2000), ActiveSupport::TimeZone["UTC"])
  calls = [Date.new(2000), DateTime.new(2000), Time.utc(2000), zoned].flat_map do |value|
    %i[acts_like_date? acts_like_time?].filter_map do |name|
      next unless value.class.public_instance_methods(false).include?(name)

      ["#{value.class}##{name}", value.method(name)]
    end
  end.to_h
  root = Gem.loaded_specs.fetch("activesupport").full_gem_path
  gave = check.observing { calls.transform_values { |method| method.call { raise "unexpected yield" } } }
  files = check.observing { calls.transform_values { _1.source_location&.first&.delete_prefix("#{root}/") } }
  check.holds("each owner supplies its own zero-argument marker") do
    calls.size == 5 && calls.all? { |key, method| method.owner.name == key.split("#").first && method.parameters.empty? }
  end
  check.saw(gave:, files:)
end
