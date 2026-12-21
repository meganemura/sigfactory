# frozen_string_literal: true

require "active_support/all"

Time.zone = "UTC"
inputs = [nil, 0, -1, 2**50, Time.utc(2026), Time.zone.at(0)]
inputs.each do |value|
  raise "blank mismatch" unless value.blank? == value.nil?
  raise "present mismatch" unless value.present? == !value.nil?
end
[false, "", " "].each do |value|
  raise "expected counterexample" if value.blank? == value.nil?
end
puts "#{2 * inputs.size} comparisons agree. False and blank strings break the rule."
