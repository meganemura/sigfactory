# frozen_string_literal: true

# Sets the zone of the process each way Time.zone= takes one and reads
# Time.zone, Time.current, and a zone's own now and at, on the bundle's
# own Active Support. It puts back the zone and the default it found.

require_relative "../../../conformance"

Contracts::Conformance.run("zone_times", plan: :required) do |check|
  require "active_support/all"

  own = ActiveSupport::IsolatedExecutionState[:time_zone]
  default = Time.zone_default
  zones, classes = check.observing do
    Time.zone_default = Time.find_zone!("UTC")
    settings = { "default" => nil, "own" => "Asia/Tokyo", "nil" => nil, "false" => false }
    zones = settings.to_h do |name, given|
      Time.zone = given
      check.holds("Time.current is in the zone Time.zone gives for #{name}") do
        Time.current.instance_of?(ActiveSupport::TimeWithZone) && Time.current.time_zone == Time.zone
      end
      [name, Time.zone.name]
    end
    called = { "zone" => Time.zone, "current" => Time.current, "now" => Time.zone.now, "at" => Time.zone.at(0), "local" => Time.zone.local(2024, 3, 10, 2, 30), "today" => Time.zone.today, "tomorrow" => Time.zone.tomorrow, "yesterday" => Time.zone.yesterday,
      "Date.current" => Date.current, "Date.tomorrow" => Date.tomorrow, "Date.yesterday" => Date.yesterday, "DateTime.current" => DateTime.current }
    [zones, called.transform_values { Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(_1)) }]
  ensure
    ActiveSupport::IsolatedExecutionState[:time_zone] = own
    Time.zone_default = default
  end
  check.holds("the day is a Date with no zone at all") do
    Time.zone_default = Time.zone = nil
    [Date.current, Date.tomorrow, Date.yesterday].all? { _1.instance_of?(Date) }
  ensure
    ActiveSupport::IsolatedExecutionState[:time_zone] = own
    Time.zone_default = default
  end
  check.holds("an unknown zone raises") do
    Time.find_zone!("no zone")
  rescue ArgumentError
    true
  end
  check.saw(zones:, classes:)
end
