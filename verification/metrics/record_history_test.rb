# frozen_string_literal: true

require_relative "record_history"
require_relative "../lean/selector_replay"

lines = ["import RecordHistory", "open Sigfactory.RecordHistory Sigfactory.RecordWidth"]
count = 0
["{}", "{ x: nil }", "{ x: 2 }"].each do |seed|
  0.upto(3) do |n|
    ["a[:x] = 1", "h[:x] = nil", "a.delete(:x)", "h[:y] = 3"].repeated_permutation(n) do |ops|
      source = ["h = #{seed}", "a = h", *ops, "a"].join("; ")
      term = RecordHistory.extract(source, "x") or raise source
      # Fixed generated snippets only.
      patch = eval(source)
      token = { NilClass => 0, String => 1, Integer => 2 }.fetch({ x: "old" }.merge(patch)[:x].class)
      lines << "#guard absent #{term} == #{!patch.key?(:x)}"
      lines << "#guard bound [some 1] (summary #{term}) == some [some #{token}]"
      count += 1
    end
  end
end
["escape(h)", "h[:x] = f", "h = {}", "h.delete(k)", "h.clear if flag"].each do |op|
  raise op if RecordHistory.extract("h = {}; #{op}; h", "x")
end
lines << "#guard !absent none [.unknown, .replace none]"
lines << "#guard absent none [.replace none, .unknown]"
SelectorReplay.verify(lines)
puts "#{count} history pairs, five refusals and two unknown controls passed"
