# frozen_string_literal: true

require_relative "rescue_lexical"
require "tmpdir"

module SiteOuter; end

Dir.mktmpdir do |dir|
  file = File.join(dir, "sides.rb")
  File.write(file, <<~TEXT)
    class SiteOuter::Example
      def sample = 1
      def self.sample = 2
    end
    module SiteOuter::Helpers
      def self.sample = 3
    end
    class SiteAmbiguous
      def sample = 4; def self.sample = 5
    end
  TEXT
  specs = [["SiteOuter::Example", :instance], ["SiteOuter::Example", :singleton],
           ["SiteOuter::Helpers", :singleton], ["SiteAmbiguous", :instance], ["SiteAmbiguous", :singleton]]
  pins = specs.map { |name, side| RescueRuntime::Lexical.new(file, name, :sample, side: side) }
  pins.reverse.reduce(-> { load file }) { |inner, pin| -> { pin.during_load(&inner) } }.call
  specs.zip(pins).each_with_index do |((name, side), pin), index|
    row = pin.origin(Object.const_get(name))
    if index < 3
      raise row.inspect unless row[:status] == :observed && row[:side] == side
    else
      raise unless row[:status] == :unconfirmed
    end
  end
  raise unless MethodOrigin.screen(file).tally == { qualified_class: 1, direct_self: 2, unmatched: 2 }
  raise unless pins[1].capture(SiteOuter::Example)[:reason] == :side
  SiteOuter::Example.define_singleton_method(:sample) { 6 }
  raise unless pins[1].origin(SiteOuter::Example)[:status] == :unconfirmed
  raise unless pins[0].origin(SiteOuter::Example)[:status] == :observed
end
puts "singleton and instance origins isolated"
