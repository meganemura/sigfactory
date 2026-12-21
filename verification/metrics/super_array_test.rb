# frozen_string_literal: true

require_relative "super_array"
require_relative "../lean/selector_replay"

class ArrayParent
  def run(packet) = packet
end

class ArrayChild < ArrayParent
  attr_accessor :flag

  def run(x)
    if flag
      super([1, 2, 3, 4, x])
    else
      @saved ||= 1
      super([@saved, 2, x])
    end
  end
end

source = File.read(__FILE__)
raise unless SuperArray.scan(source) == [[[5, 0], [3, 1]]]
["super(*[x])", "super([*more, x])", "super([other])", "super([x], x)"].each do |bad|
  raise bad unless SuperArray.scan("def run(x); if flag; #{bad}; else; super([x]); end; end").empty?
end
lines = ["import SuperArray", "open Sigfactory.SuperArray Sigfactory.ControllerRenders",
         "def packet (g x : Value) := payload g [.other 1,.other 2,.other 3,.other 4] [.other 1,.other 2] x"]
tokens = { nil => ".nil_", false => ".false_", true => "(.other 5)", "" => "(.string 0)" }
(0..4).each { |i| tokens[i] = "(.other #{i})" }
values = [nil, false, true, 0, ""]
obj = ArrayChild.new
samples = values.product(values).map do |flag, x|
  obj.flag = flag
  packet = obj.run(x)
  expected = packet.map { |v| tokens.fetch(v) }.join(",")
  lines << "#guard packet #{tokens.fetch(flag)} #{tokens.fetch(x)} == [#{expected}]"
  packet
end
hidden = samples.combination(2).count { |a, b| a != b && a.last == b.last }
SelectorReplay.verify(lines)
puts "25 packets, 4 refusals, #{hidden} differing pairs with equal last"
