# frozen_string_literal: true

# Time.zone and Time.current read the zone that `with` replaces.
SHOP = { "write" => { "app/models/holder.rb" => <<~SRC } }.freeze
  class Holder
    def held = Time.zone
    def now = Time.current
    def run = :with.to_proc.call(Time, zone_default: nil) { [held, now.class] }
  end
SRC
CASES = [["Time.zone in a symbol's to_proc", nil, "nil", "Holder#held"], ["Time.current in a symbol's to_proc", nil, "Time.now", "Holder#now"]].freeze
