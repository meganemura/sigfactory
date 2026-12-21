# frozen_string_literal: true

require_relative "../lean/selector_replay"
require "timeout"

abort "scheduler unsupported" if Fiber.current_scheduler

def sample(items, seconds, replace)
  Timeout.timeout(seconds, Timeout::Error) do
    result = items.each do |x|
      raise ArgumentError if x == :fail || x.is_a?(Float)
      return x
    rescue ArgumentError
      raise if x == items.last
    end
    replace ? :done : result
  end
end

lines = ["import EachWrapper", "open Sigfactory.EachWrapper Sigfactory.RaiseBoundary Sigfactory.ControllerRenders",
         "def eqKey (a b : Nat) := a != 4 && a == b",
         "def attempt : Nat → Option Value",
         "| 0 => some .nil_ | 1 => some .false_ | 2 => some (.other 2) | _ => none"]
values = [nil, false, 2, :fail, Float::NAN]
outcomes = { nil => ".returned .nil_", false => ".returned .false_",
             2 => ".returned (.other 2)", done: ".returned (.other 9)" }
changed = Hash.new(0)
(0..3).each do |size|
  (0...values.size).to_a.repeated_permutation(size) do |ids|
    items = values.values_at(*ids).freeze
    [0, 10].each do |seconds|
      pair = [false, true].map do |replace|
        expected = begin
          result = sample(items, seconds, replace)
          result.equal?(items) ? ".exhausted" : outcomes.fetch(result)
        rescue ArgumentError
          ".raised"
        end
        done = replace ? "(.returned (.other 9))" : ".exhausted"
        lines << "#guard wrap #{done} (loop (trace eqKey attempt #{ids.inspect})) == #{expected}"
        expected
      end
      changed[ids.empty? ? :empty : :nonempty] += 1 if pair.uniq.size == 2
    end
  end
end
SelectorReplay.verify(lines)
p [RUBY_VERSION, Timeout::VERSION, lines.count { |l| l.start_with?("#guard") }, changed]
