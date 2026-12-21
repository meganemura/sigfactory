# frozen_string_literal: true

require_relative "../lean/selector_replay"

module ProbeSend
  refine Object do
    def record_dispatch(events, _value)
      events << 3
    end
  end
end

using ProbeSend

lines = ["import KeywordArguments", "open Sigfactory.KeywordArguments Sigfactory.KeywordReceiver Sigfactory.WriteOrder",
         "def tick (failure i : Nat) : Action := fun f s =>",
         "  ⟨if i == failure then .rhsError else .normal, f, s + i, [i]⟩"]
cases = [{}, { k: nil }, { k: false }, { k: "x" }].product([false, true], [false, true], [0, 1, 2])
cases.each do |h, strict, safe, failure|
  tokens = { nil => 0, false => 1, "x" => 2 }
  entries = h.empty? ? "[]" : "[(1, #{tokens.fetch(h[:k])})]"
  events = []
  arg = lambda do |i|
    events << i
    raise ArgumentError if failure == i

    events
  end
  begin
    receiver = strict ? h.fetch(:k) : h[:k]
    if safe
      receiver&.record_dispatch(arg.call(1), arg.call(2))
    else
      receiver.record_dispatch(arg.call(1), arg.call(2))
    end
    status = ".normal"
  rescue ArgumentError
    raise unless failure.nonzero? && events.last == failure

    status = ".rhsError"
  rescue KeyError
    raise unless events.empty?

    status = ".missing"
  end

  boundary = "(next #{safe} (Sigfactory.KeywordRead.read #{strict} (some #{entries}) 1))"
  lines << "#guard #{boundary} == #{status == '.missing' ? '.missing' : '.skip'}" if events.empty?
  expected = events.empty? ? "none" : "some ⟨#{status}, false, #{events.sum}, #{events.inspect}⟩"
  lines << "#guard run ⟨.normal, false, 0, []⟩ (fun _ => [1,2,3].map (tick #{failure})) #{boundary} == #{expected}"
end
SelectorReplay.verify(lines)
puts "#{cases.size} argument traces passed"
