# frozen_string_literal: true

require "active_support/all"
require "active_job"
require "prism"
require_relative "../lean/selector_replay"

# Count spelling matches only. No application code is loaded.
ARGV.each_with_index do |root, index|
  files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
  raise "empty manifest" if files.empty?
  nodes = files.map do |file|
    result = Prism.parse_file(file)
    raise "parse failed" unless result.success?
    result.value
  end
  parents = {}
  nodes.each do |n|
    n.compact_child_nodes.each { |child| parents[child] = n; nodes << child }
  end
  origins = []
  calls = nodes.grep(Prism::CallNode)
  sites = []
  nodes.grep(Prism::ClassNode).each do |klass|
    next unless klass.superclass.is_a?(Prism::ConstantReadNode) && klass.superclass.name == :ApplicationJob
    next unless klass.body.is_a?(Prism::StatementsNode)
    klass.body.body.grep(Prism::DefNode).each do |method|
      next unless method.name == :perform && !method.receiver
      rest = method.parameters&.rest
      next unless rest.is_a?(Prism::RestParameterNode) && rest.name && method.parameters.compact_child_nodes.one?
      next unless method.body.is_a?(Prism::StatementsNode) && method.body.body.one?
      loop_call = method.body.body.first
      next unless loop_call.is_a?(Prism::CallNode) && loop_call.name == :each && !loop_call.arguments
      next unless loop_call.block.is_a?(Prism::BlockNode)
      next unless loop_call.receiver.is_a?(Prism::LocalVariableReadNode) && loop_call.receiver.name == rest.name

      matches = calls.select do |c|
        c.name == :perform_later && c.receiver.is_a?(Prism::ConstantReadNode) && c.receiver.name == klass.name
      end
      matches.each do |call|
        args = call.arguments&.arguments
        next unless args&.one? && args.first.is_a?(Prism::InstanceVariableReadNode)
        owner = call
        owner = parents[owner] until !owner || owner.is_a?(Prism::DefNode)
        writes = []
        queue = [owner].compact
        queue.each do |n|
          next if n != owner && (n.is_a?(Prism::DefNode) || n.is_a?(Prism::ClassNode))
          queue.concat(n.compact_child_nodes)
          next unless n.is_a?(Prism::InstanceVariableWriteNode) && n.name == args.first.name
          next unless n.location.end_offset <= call.location.start_offset
          rhs = n.value
          kind = rhs.is_a?(Prism::CallNode) && %i[new create create! find find_by find_by! build].include?(rhs.name) ? rhs.name : rhs.type
          writes << [kind, rhs.is_a?(Prism::CallNode) && rhs.receiver&.type, parents[n].equal?(owner.body)]
        end
        origins << writes
      end
      sites << matches.map { |c| Array(c.arguments&.arguments).map(&:type) }.tally
    end
  end
  puts "Earlier same-method ivar assignment shapes #{origins.tally}"
  puts "Corpus #{index}: #{sites.size} sites, argument shapes #{sites}"
end

class JobString < String
end

values = [nil, 1, "text", JobString.new("text"), :key, {}, [1]]
tags = values.map(&:class)
lines = ["import RestReceiver", "open Sigfactory.RestReceiver",
         "def allowed (n : Nat) := [if n == 3 then 2 else n]"]
values.repeated_permutation(2) do |pair|
  wire = JSON.generate(ActiveJob::Arguments.serialize(pair))
  result = ActiveJob::Arguments.deserialize(JSON.parse(wire))
  sent, received = [pair, result].map { |xs| xs.map { |x| tags.index(x.class) or raise "unknown class" } }
  raise unless received == sent.map { |n| n == 3 ? 2 : n }
  lines << "#guard candidates ⟨0,0,true,0⟩ allowed [#{sent}] == #{received}"
end
SelectorReplay.verify(lines)
puts "Active Job #{ActiveJob::VERSION::STRING}: #{lines.size - 3} pairs"
