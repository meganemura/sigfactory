# frozen_string_literal: true

require_relative "../lean/selector_replay"

lines = ["import KeywordReceiver", "open Sigfactory.KeywordReceiver Sigfactory.KeywordRead"]
[{}, { k: nil }, { k: false }, { k: "x" }].product([false, true], [false, true]) do |h, strict, safe|
  tokens = { nil => 0, false => 1, "x" => 2 }
  entries = h.empty? ? "[]" : "[(1, #{tokens.fetch(h[:k])})]"
  seen = []
  argument = -> { seen << :argument }
  begin
    receiver = strict ? h.fetch(:k) : h[:k]
    if safe
      receiver&.equal?(argument.call)
    else
      receiver.equal?(argument.call)
    end
    result = seen.empty? ? ".skip" : ".proceed #{tokens.fetch(receiver)}"
  rescue KeyError
    raise unless seen.empty?

    result = ".missing"
  end
  lines << "#guard next #{safe} (read #{strict} (some #{entries}) 1) == #{result}"
end
SelectorReplay.verify(lines)
puts "16 receiver and argument checks passed"
