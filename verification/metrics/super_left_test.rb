# frozen_string_literal: true

require_relative "super_forms"
require_relative "../lean/selector_replay"

{ "super || work" => :or_left, "work || super" => :or_right,
  "super && work" => :and_left, "work && super" => :and_right,
  "super if work" => :arm, "work unless super" => :predicate }.each do |expr, tag|
  raise expr unless SuperForms.counts("def run; #{expr}; end") == { tag => 1 }
end

parent = Class.new do
  def run
    @events << :parent
    @left
  end
end
child = Class.new(parent) do
  def observe(left, right)
    @left, @right, @events = left, right, []
    [run, @events]
  end

  def work
    @events << :right
    @right
  end

  def run = super || work
end
obj = child.new
values = { nil => ".nil_", false => ".false_", true => "(.other 0)", 0 => "(.other 1)",
           "" => "(.string 0)", "ok" => "(.string 1)" }
lines = ["import SuperLeft", "open Sigfactory.SuperLeft"]
observations = values.keys.product(values.keys).map do |a, b|
  result, events = obj.observe(a, b)
  raise unless [[:parent], [:parent, :right]].include?(events)
  lines << "#guard finish #{values[a]} (some #{values[b]}) == some (#{values.fetch(result)}, #{events.size == 2})"
  lines << "#guard (finish #{values[a]} none).isSome == #{events.size == 1}"
  [result, events]
end
hidden = observations.combination(2).count { |(a, xs), (b, ys)| a == b && xs != ys }
SelectorReplay.verify(lines)
puts "36 ordered runs, 36 unknown controls, 6 syntax controls, #{hidden} equal-value pairs with different events"
