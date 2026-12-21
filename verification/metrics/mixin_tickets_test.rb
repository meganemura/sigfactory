# frozen_string_literal: true

require_relative "mixin_capture"
require_relative "../lean/selector_replay"

class TicketProbe
  def apply(ticket, host, mod, copies)
    copies.times { yield ticket, host, mod }
    host.include(mod)
  end
end

probe = TicketProbe.new
lines = ["import MixinTickets", "open Sigfactory.MixinTickets Sigfactory.MixinSamples",
         "def site : Key := ⟨1,2,3⟩"]
masked = 0
[0, 1, 2].repeated_permutation(3) do |copies|
  host = Class.new
  mod = Module.new
  log = MixinCapture.new([1, 2, 3], host, mod)
  witness = []
  collected = []
  tracer = TracePoint.new(:call) do |event|
    next unless event.defined_class == TicketProbe && event.method_id == :apply

    witness << event.binding.local_variable_get(:ticket)
  end
  tracer.enable do
    copies.each_with_index do |n, i|
      probe.apply(10 + i, host, mod, n) do |ticket, owner, arg|
        collected << ticket
        log.record { [owner, arg] }
      end
    end
  end
  raise unless witness == [10, 11, 12] && host.ancestors.include?(mod)

  key, _, target, rows = log.close
  count_only = MixinSamples.status(key, witness.size, target, rows) == :observed
  ok = count_only && collected == witness && witness.uniq == witness
  raise unless ok == (copies == [1, 1, 1])

  masked += 1 if count_only && !ok
  entries = collected.zip(rows).map do |ticket, row|
    "(#{ticket}, ⟨site, #{row[3]}, some (#{row[4]},#{row[5]})⟩)"
  end
  lines << "#guard accepts site #{witness.inspect} (0,1) [#{entries.join(', ')}] == #{ok}"
end
SelectorReplay.verify(lines)
puts "27 ticket traces passed, #{masked} errors hidden by counts"
