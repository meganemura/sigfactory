# frozen_string_literal: true

# Class-local mutation, with a simple send as the entire map block.
class ClockProbe
  SEEN = []

  def self.at(i)
    original = method(:at)
    SEEN << original
    if i == 1
      name = :at
      singleton_class.define_method(name) do |j|
        SEEN << method(:at)
        singleton_class.define_method(name, original)
        j.to_s
      end
    end
    Time.at(i)
  end
end

original = ClockProbe.method(:at)
values = (1..3).map { |i| ClockProbe.at(i) }
raise unless original == ClockProbe.method(:at)
raise unless ClockProbe::SEEN.map { |m| m == original } == [true, false, true]
raise unless values.map(&:class) == [Time, String, Time]
puts "equal endpoints, unequal middle invocation"
