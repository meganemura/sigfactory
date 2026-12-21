# frozen_string_literal: true

require_relative "decision_slots"
require_relative "../lean/selector_replay"

lines = ["import DecisionSlots", "open Sigfactory.DecisionSlots"]
conv = 'Integer("bad", exception: false)'
count = 0
[nil, :value].each do |slot|
  [1, 2, 3].each do |last|
    names = %w[a b c d].take(last + 1)
    names.each_index do |source|
      values = names.each_index.map { |i| i == source ? conv : i.to_s }
      names.each_with_index do |name, index|
        arg = slot ? "value: #{name}" : name
        program = "#{names.join(',')} = #{values.join(',')}; keep(#{arg})"
        row = DecisionSlots.extract(program, :keep, slot: slot).fetch(0)
        offset = program.index("= ") + 2 + values.take(index).sum { |v| v.bytesize + 1 }
        raise unless row == [program.index("keep"), slot, offset, index == source]
        # Execute only the fixed synthetic expression grammar above.
        receiver = Object.new
        if slot
          def receiver.keep(value:) = value
        else
          def receiver.keep(value) = value
        end
        result = receiver.instance_eval(program)
        raise unless result == (index == source ? nil : index)
        lines << "#guard bind #{names.each_index.to_a} #{values.map { |v| v == conv }} #{index} == some #{result.nil?}"
        count += 1
      end
    end
  end
end
["a,a=1,2", "a,*b=1,2", "a,b=1,*rest", "a,b=[1,2]", "a,b=1,2; a=3",
 "(a,b),c=[1,2],3", "a,b,c=1,2"].each do |prefix|
  raise prefix if DecisionSlots.extract("#{prefix};keep(a)", :keep)
end
raise if DecisionSlots.extract("keep(other: 2)", :keep, slot: :value)
raise unless DecisionSlots.extract("keep(value: #{conv})", :keep, slot: :value).first.last
lines << "def accept (s : Slot) (src : Nat) := audit [⟨some 7, 4, 9, true⟩] " \
         "[stamp s 4 src false, stamp s 4 src true] (fun n => [n]) [(8, []), (9, [])]"
lines << "#guard accept (some 7) 9"
lines << "#guard !accept (some 6) 9"
lines << "#guard !accept none 9"
lines << "#guard !accept (some 7) 8"
SelectorReplay.verify(lines)
puts "#{count} Ruby/Lean bindings, eight refusals and direct keyword passed"
