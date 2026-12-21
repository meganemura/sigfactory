# frozen_string_literal: true

require_relative "../lean/selector_replay"

def sample(guarded, value, write, log, suffix)
  events = []
  state = 0
  operand = lambda do
    state = 1 if write
    events << 1 if log
    raise ArgumentError if value == :error
    value
  end
  result = begin
    comparison = guarded ? nil&.==(operand.call) : (nil == operand.call)
    case suffix
    when :test then comparison ? true : false
    when :value then comparison
    when :reset then comparison && (state = 0; nil)
    when :keep then comparison && nil
    when :log then comparison && (events << 2; nil)
    end
  rescue ArgumentError
    :error
  end
  [result, state, events]
end

lines = [<<~LEAN]
  import ComparisonEffect
  open Sigfactory.ComparisonEffect Sigfactory.ComparisonUse Sigfactory.FallbackEffects
LEAN
counts = Hash.new(0)
terms = {nil => ".returns .nil_", false => ".returns .false_", 0 => ".returns (.other 0)", :error => ".raises"}
terms.keys.product([true, false], [true, false], %i[test value reset keep log]).each do |value, write, log, suffix|
  old, fresh = [false, true].map { |guarded| sample(guarded, value, write, log, suffix) }
  rhs = "(ordinary ⟨#{terms.fetch(value)}, #{write ? 1 : 0}, #{log ? [1] : []}⟩)"
  frame = case suffix
          when :reset then "[.left true (fun _ => direct .nil_ 0)]"
          when :keep then "[.left true (fun s => direct .nil_ s)]"
          when :log then "[.left true (fun s => ⟨.returns .nil_, s, [2]⟩)]"
          else "[]"
          end
  view = "observe #{suffix == :test}"
  lines << "#guard decide (#{view} (applyAll #{frame} #{rhs}) = #{view} (applyAll #{frame} (direct .nil_ 0))) == #{old == fresh}"
  counts[old == fresh ? :same : :different] += 1
end
SelectorReplay.verify(lines)
puts counts
