# frozen_string_literal: true

require_relative "mixin_capture"
require_relative "../lean/selector_replay"

host = Class.new
mod = Module.new
other = Module.new
key = [7, 3, 2]
lines = ["import MixinCapture", "open Sigfactory.MixinSamples"]
count = 0
0.upto(3) do |n|
  [mod, other, nil].repeated_permutation(n) do |trace|
    log = MixinCapture.new(key, host, mod)
    trace.each do |arg|
      log.record { arg ? [host, arg] : raise(IOError) }
    rescue IOError
      next
    end
    _, size, target, rows = log.close
    raise unless size == n && target == [0, 1]

    0.upto(n) do |length|
      rows.combination(length) do |subset|
        ok = n.positive? && n == length && trace.all? { |obj| mod.equal?(obj) }
        raise unless (MixinSamples.status(key, size, target, subset) == :observed) == ok

        terms = subset.map do |row|
          value = row.size == 4 ? "none" : "some (#{row.last(2).join(',')})"
          "⟨⟨7,3,2⟩,#{row[3]},#{value}⟩"
        end
        lines << "#guard check ⟨7,3,2⟩ #{size} (0,1) [#{terms.join(',')}] == #{ok}"
        count += 1
      end
    end
  end
end
log = MixinCapture.new(key, host, mod)
log.record do
  log.record { [host, other] }
  [host, mod]
end
closed = log.close
raise unless closed.last.map(&:last) == [1, 2] && MixinSamples.status(*closed) == :conflict

SelectorReplay.verify(lines)
puts "#{count} delivery controls and nested conflict passed"
