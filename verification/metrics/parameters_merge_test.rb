# frozen_string_literal: true

require "action_controller"
require_relative "../lean/selector_replay"

klass = ActionController::Parameters
puts "Action Pack #{ActionPack::VERSION::STRING} #{klass.instance_method(:merge).source_location.inspect}"
lines = ["import ParametersMerge", "open Sigfactory.ParametersMerge"]
encode = lambda do |h, key|
  h.key?(key) ? "(some #{{ nil => 0, replacement: 1, old: 2 }.fetch(h[key])})" : "none"
end
states = [{}, { x: nil }, { "x" => :old }, { x: :old }]
count = 0
states.product(states, [true, false]).each do |a, b, permit|
  h = klass.new(data: a.merge(b.transform_keys { :y })).require(:data) unless a.empty? && b.empty?
  h ||= klass.new
  h = h.permit(:x, :y) if permit
  raise unless h.instance_of?(klass) && h.permitted? == permit
  before = h.to_unsafe_h.dup
  result = h.merge(x: :replacement)
  raise unless result.instance_of?(klass) && !result.equal?(h) && before == h.to_unsafe_h

  input = "(⟨fun k => if k == 0 then #{encode.call(h, :x)} else #{encode.call(h, :y)}, #{permit}⟩ : Params)"
  output = "(merge #{input} 0 0)"
  lines << "#guard #{output}.permitted == #{result.permitted?}"
  %i[x y].each_with_index do |key, i|
    lines << "#guard read #{output} (.symbol #{i}) == #{encode.call(result, key)}"
    lines << "#guard read #{output} (.text #{i}) == #{encode.call(result, key.to_s)}"
  end
  count += 1
end
raise unless { "x" => :old }.merge(x: :replacement).fetch("x") == :old

SelectorReplay.verify(lines)
puts "#{count} Rails merges and plain Hash control passed"
