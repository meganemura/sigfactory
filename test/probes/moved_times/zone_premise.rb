# frozen_string_literal: true

# Run with the Shop bundle. A readable value need not have a zone.
require "active_support/all"

utc = Time.utc(2025, 1, 1)
zone = ActiveSupport::TimeZone["Tokyo"]
period = zone.period_for_utc(utc)
value = ActiveSupport::TimeWithZone.new(utc, nil, nil, period)
raise unless value.to_s.is_a?(String) && (value + 1).instance_of?(Time)
raise unless (ActiveSupport::TimeWithZone.new(utc, zone) + 1).instance_of?(ActiveSupport::TimeWithZone)

# A write to a time's zone does not make an hour available on a Date.
value.instance_variable_set(:@time_zone, nil)
date = Date.today.beginning_of_month
raise unless date.year.is_a?(Integer)
begin
  date.hour
  raise "Date unexpectedly has an hour"
rescue NoMethodError => error
  raise unless error.name == :hour
end
