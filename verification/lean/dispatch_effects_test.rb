# frozen_string_literal: true

require_relative "../../lib/sigfactory"
require_relative "selector_replay"

# Exercise both consumers of the same source node, with no engine changes.
def effects(selector)
  source = <<~RUBY
    module Extra
      def other; end
    end
    class Box
      prepend Extra
      def value; end
    end
    obj.public_send(#{selector}, arg)
  RUBY
  definitions = Sigfactory::Redefined.definitions("example.rb" => source)
  mix = definitions.find { _1.label == "prepend of Extra" }
  [definitions.any? { !_1.def && _1.line == 8 }, mix.names.nil?]
end

raise unless effects("name") == [true, true]
raise unless effects(":first") == [false, false]
raise unless effects(":define_method") == [true, false]
raise unless effects(":prepend") == [true, true]

# Abstract effect summaries, deliberately independent of spelling.
lines = ["import DispatchEffects", "open Sigfactory.DispatchEffects"]
def check(lines, rows, safe, expected, entry: 'some ["first"]', guard: "none", winner: "some (.body 1)")
  path = "⟨#{entry}, #{guard}, [#{winner}]⟩"
  lines << "#guard clear 1 [#{path}] [#{rows.join(',')}] #{safe.inspect} == #{expected}"
end
cycle = ['⟨"first",false,["next"]⟩', '⟨"next",false,["first"]⟩']
names = %w[first next]
check(lines, cycle, names, true)
check(lines, cycle, names, false, entry: "none")
check(lines, cycle, names, true, entry: "none", guard: 'some ["first"]')
check(lines, cycle, names, true, entry: 'some ["first","other"]', guard: 'some ["first"]')
check(lines, cycle, names, false, winner: "none")
check(lines, cycle.take(1), names, false)
check(lines, cycle, ["first"], false)
check(lines, cycle + ['⟨"next",true,[]⟩'], names, false)
check(lines, cycle + ['⟨"next",false,["callback"]⟩'], names, false)
check(lines, cycle + ['⟨"next",false,["callback"]⟩', '⟨"callback",true,[]⟩'], names + ["callback"], false)
lines << "#guard !clear 1 [] [] []"
SelectorReplay.verify(lines)
puts "4 engine comparisons and #{lines.size - 2} effect checks passed"
