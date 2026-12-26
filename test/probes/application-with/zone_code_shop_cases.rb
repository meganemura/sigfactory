# frozen_string_literal: true

# Time.zone and Time.current read the zone that a string of code replaces.
SHOP = { "write" => { "app/models/holder.rb" => <<~SRC } }.freeze
  class Holder
    def held = Time.zone
    def now = Time.current
    def run = Time.instance_eval("with(zone_default: nil) { [Holder.new.held, Holder.new.now.class] }")
  end
SRC
CASES = [["Time.zone in a string of code", nil, "nil", "Holder#held"], ["Time.current in a string of code", nil, "Time.now", "Holder#now"]].freeze
