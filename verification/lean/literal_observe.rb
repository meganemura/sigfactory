# frozen_string_literal: true

require "json"
require "date"
require "active_support"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/date/blank"
require "active_support/core_ext/date_time/blank"
require "active_support/time_with_zone"
require "active_support/values/time_zone"

zoned = ActiveSupport::TimeWithZone.new(Time.utc(2000), ActiveSupport::TimeZone["UTC"])
values = { "Numeric" => 1, "Time" => Time.utc(2000), "Date" => Date.new(2000),
           "DateTime" => DateTime.new(2000), "ActiveSupport::TimeWithZone" => zoned }
gave = values.to_h do |owner, receiver|
  pair = %i[blank? present?].map do |name|
    method = receiver.public_method(name)
    raise "#{owner}##{name}" unless method.owner.name == owner && method.parameters.empty?
    method.call
  end
  [owner, pair]
end
puts JSON.generate(active_support: ActiveSupport.version.to_s, observations: { gave: gave })
