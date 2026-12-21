# frozen_string_literal: true

# Run under Generate revision 3abea36f with bundle exec ruby -Ilib SCRIPT.
require "sigfactory"
require "sigfactory/parameters"
require_relative "../lean/selector_replay"

nodes = [0, 1, 2]
methods = nodes.map do |i|
  param = Sigfactory::Facts::Parameter.new(kind: "req", name: "item")
  Sigfactory::Parameters::Method.new(owner: "::Box", name: "f#{i}", parameters: [param],
                                   callers: ["::Box"], open: nil)
end
lines = ["import RecordClosure", "open Sigfactory.RecordClosure"]
512.times do |mask|
  deps = nodes.map { |i| nodes.select { |j| mask[i * 3 + j] == 1 } }
  answers = [nodes, nodes.reverse].map do |order|
    source = nodes.map { |i| "f#{i}(x: 1)" }
    order.each do |i|
      body = deps[i].map { |j| "f#{j}(item)" } << "item[:x]"
      source << "def f#{i}(item) = (#{body.join('; ')})"
    end
    sites = Sigfactory::Parameters.record_sites({ "box.rb" => source.join("\n") }, methods)
    nodes.select { |i| sites.key?(["box.rb", i + 1, "f#{i}"]) }
  end
  raise mask.to_s unless answers.first == answers.last

  graph = nodes.map { |i| "(#{i},#{deps[i].inspect})" }
  lines << "#guard [0,1,2].filter (solve [#{graph.join(',')}]).contains == #{answers.first.inspect}"
end
lines << "#guard solve [(0,[1]),(1,[3])] == []"
SelectorReplay.verify(lines)
puts "512 three-node graphs in two Ruby orders and one missing target passed"
