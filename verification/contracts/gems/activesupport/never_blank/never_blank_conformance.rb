# frozen_string_literal: true

# Calls blank? and present? on a value of each owner with the bundle's own
# Active Support, and hands the contract what each gave and the file Ruby
# names for each method. It loads Active Support alone, and no
# application.

require_relative "../../../conformance"

Contracts::Conformance.run("never_blank", application: false, plan: :required) do |check|
  require "date"
  require "active_support"
  require "active_support/core_ext/object/blank"
  require "active_support/core_ext/date/blank"
  require "active_support/core_ext/date_time/blank"
  require "active_support/time_with_zone"
  require "active_support/values/time_zone"

  zoned = ActiveSupport::TimeWithZone.new(Time.utc(2000), ActiveSupport::TimeZone["UTC"])
  values = { "Numeric" => 1, "Time" => Time.utc(2000), "Date" => Date.new(2000), "DateTime" => DateTime.new(2000),
             "ActiveSupport::TimeWithZone" => zoned }
  root = Gem.loaded_specs.fetch("activesupport").full_gem_path
  gave = check.observing { values.transform_values { [_1.blank?, _1.present?] } }
  files = check.observing do
    values.transform_values do |value|
      %i[blank? present?].map { value.method(_1).source_location&.first&.delete_prefix("#{root}/") }
    end
  end
  check.holds("each method is the owner's own") do
    values.all? { |owner, value| %i[blank? present?].all? { value.method(_1).owner.name == owner } }
  end
  check.holds("each method takes no argument") do
    values.values.all? do |value|
      %i[blank? present?].all? do |name|
        value.public_send(name, 1)
        false
      rescue ArgumentError
        true
      end
    end
  end
  check.saw(gave:, files:)
end
