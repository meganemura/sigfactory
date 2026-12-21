# frozen_string_literal: true

require_relative "../lean/selector_replay"

events = {
  ".write 0 0 false" => ->(h, _) { h.delete(:key) },
  ".write 0 0 true" => ->(h, _) { h[:key] = nil },
  ".write 0 1 false" => ->(h, _) { h.delete(:other) },
  ".write 1 0 false" => ->(_, other) { other.delete(:key) }
}
lines = ["import KeywordFootprint", "open Sigfactory.KeywordFootprint Sigfactory.KeywordEffects",
         "#guard !safeThroughout 0 0 [.havoc]",
         "#guard must 0 0 true [.write 0 0 true, .write 0 0 false]"]
0.upto(3) do |length|
  events.keys.repeated_permutation(length) do |trace|
    h = { key: nil, other: true }
    other = { key: true }
    observations = trace.map do |event|
      events.fetch(event).call(h, other)
      begin
        h[:key] == h.fetch(:key)
      rescue KeyError
        false
      end
    end
    lines << "#guard safeThroughout 0 0 [#{trace.reverse.join(', ')}] == #{observations.all?}"
  end
end
SelectorReplay.verify(lines)
puts "85 Ruby histories and two Lean controls passed"
