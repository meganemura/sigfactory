# frozen_string_literal: true

require_relative "../lean/selector_replay"

class Cleanup
  attr_reader :calls

  def initialize(fail)
    @fail = fail
    @calls = 0
  end

  def close
    @calls += 1
    raise IOError if @fail
    false
  end
end

def example(receiver, safe, fail)
  raise ArgumentError if fail
  7
ensure
  if safe
    receiver&.close
  else
    receiver.close
  end
end

lines = ["import EnsureSend", "open Sigfactory.EnsureSend Sigfactory.ControllerRenders",
         "def sendClose (r : Value) (n : Nat) : Nat × Sum Nat Value := match r with",
         "| .other 0 => (n+1, .inr .false_)",
         "| .other 1 => (n+1, .inl 2)",
         "| _ => (n, .inl 3)"]
changes = 0
[".nil_", ".false_", "(.other 0)", "(.other 1)"].each_with_index do |term, i|
  [true, false].each do |fail|
    pending = fail ? ".inl 1" : ".inr 7"
    rows = [true, false].map do |safe|
      receiver = [nil, false, Cleanup.new(false), Cleanup.new(true)][i]
      outcome = begin
        ".inr #{example(receiver, safe, fail)}"
      rescue ArgumentError, IOError, NoMethodError => e
        ".inl #{{ ArgumentError => 1, IOError => 2, NoMethodError => 3 }.fetch(e.class)}"
      end
      calls = receiver ? receiver.calls : 0
      lines << "#guard run #{safe} #{term} 0 (#{pending} : Sum Nat Nat) sendClose == (#{calls}, #{outcome})"
      [calls, outcome]
    end
    changes += 1 if rows.uniq.length > 1
  end
end
SelectorReplay.verify(lines)
puts "16 outcomes, #{changes}/8 edits observable"
