# frozen_string_literal: true

require_relative "../lean/selector_replay"

lines = ["import RecordRead", "open Sigfactory.RecordRead Sigfactory.RecordMerge"]
cases = {
  ".omit" => ->(h) { h.merge({}) },
  ".literal 0" => ->(h) { h.merge(x: nil) },
  ".lookup 0" => ->(h) { h.merge(x: h[:x]) },
  ".lookup 1" => ->(h) { h.merge(x: h[:y]) },
  ".fetch 0 (.lookup 1)" => ->(h) { h.merge(x: h.fetch(:x) { h[:y] }) }
}
encode = ->(h, k) { h.key?(k) ? "(some #{h[k] || 0})" : "none" }
[{}, { x: nil }, { x: 1 }, { x: 2 }].repeated_permutation(2) do |a, b|
  h = a.merge(b.transform_keys { :y })
  env = "(fun i => if i == 0 then #{encode.call(h, :x)} else #{encode.call(h, :y)})"
  cases.each do |source, run|
    observed = encode.call(run.call(h), :x)
    lines << "#guard choose #{encode.call(h, :x)} (patch #{env} (#{source})) == #{observed}"
  end
end
custom = Hash.new(2)
raise unless cases.fetch(".lookup 0").call(custom).fetch(:x) == 2
raise unless cases.fetch(".fetch 0 (.lookup 1)").call({ x: nil, y: 1 }).fetch(:x).nil?

SelectorReplay.verify(lines)
puts "80 output cells and two default/presence controls passed"
