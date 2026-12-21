# frozen_string_literal: true

require_relative "../lean/selector_replay"

def matcher(id, mode, log, write, error)
  Module.new.tap do |mod|
    mod.define_singleton_method(:===) do |_|
      seen = !log.empty?
      log << id if write
      raise error if mode == :error
      mode == :hit || (mode == :after && seen)
    end
  end
end

def select_pair(a, b, x, y, original)
  raise original
rescue a
  x
rescue b
  y
end

lines = ["import RescueEffects", "open Sigfactory.RescueEffects",
         "def test (i mode : Nat) (write : Bool) : Matcher (List Nat) := fun log =>",
         "  (if write then log ++ [i] else log,",
         "   if mode == 2 then some (.inl i) else if mode == 1 || (mode == 3 && !log.isEmpty)",
         "   then some (.inr i) else none)"]
modes = [:miss, :hit, :error, :after]
counts = Hash.new(0)
modes.product(modes, [false, true], [false, true], [false, true]).each do |ma, mb, wa, wb, prior|
  start = prior ? [0] : []
  rows = [[1, 2], [2, 1]].map do |order|
    log = start.dup
    errors = [ArgumentError.new, IOError.new, IOError.new]
    mods = [nil, matcher(1, ma, log, wa, errors[1]), matcher(2, mb, log, wb, errors[2])]
    result = begin
      "(some (.inr #{select_pair(*mods.values_at(*order), *order, errors.first)}))"
    rescue ArgumentError, IOError => e
      id = errors.index { |x| x.equal?(e) } or raise
      id.zero? ? "none" : "(some (.inl #{id}))"
    end
    terms = [nil, "test 1 #{modes.index(ma)} #{wa}", "test 2 #{modes.index(mb)} #{wb}"]
    lines << "#guard run [#{terms.values_at(*order).join(', ')}] #{start} == (#{log}, #{result})"
    [log, result]
  end
  counts[[rows.first.first != rows.last.first, rows.first.last != rows.last.last]] += 1
end
SelectorReplay.verify(lines)
p counts
