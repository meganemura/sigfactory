# frozen_string_literal: true

require_relative "slot_rank"

class CallerScreen
  def initialize(graph)
    @graph = graph
    @inputs = Hash.new { |h, id| h[id] = [] }
    graph.bind { |call, owner, id, arg| @inputs[id] << [call, owner, arg] }
    @calls = graph.calls.group_by { |call, _| call.name }
  end

  def receiver(call, owner, id)
    recv = call.receiver
    if !recv || recv.is_a?(Prism::SelfNode)
      return owner == id[1] ? :local : :unknown
    end
    return :unknown unless recv.is_a?(Prism::ConstantReadNode) || recv.is_a?(Prism::ConstantPathNode)
    return :unknown unless id[2].start_with?("self.")
    recv.slice.delete_prefix("::") == id[1] ? :constant : :other_constant
  end

  def audit(id, pair)
    name = id[2].delete_prefix("self.").to_sym
    inputs = @inputs[id]
    matches = inputs.select do |_, _, arg|
      arg.is_a?(Prism::CallNode) && arg.receiver.is_a?(Prism::CallNode) &&
        [arg.receiver.name, arg.name] == pair && !arg.safe_navigation? && !arg.receiver.safe_navigation?
    end
    kinds = matches.map { |call, owner, _| receiver(call, owner, id) }.uniq.sort
    reason = if matches.empty?
      :indirect
    elsif @graph.defs[name].size != 1
      :multiple_definitions
    elsif (@calls.fetch(name).map(&:first) - matches.map(&:first)).any? || matches.size != inputs.size
      :additional_inputs_or_calls
    elsif (kinds - %i[local constant]).any?
      :unresolved_receiver
    else
      :syntactic_only
    end
    [reason, kinds]
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  rank_slots(ARGV) do |graph, pool, unknown|
    screen = CallerScreen.new(graph)
    pair = %i[params []]
    (graph.edges[pair] & pool).each do |id|
      next unless id.first == :p
      totals[[unknown ? :matched : :uncompared, *screen.audit(id, pair)]] += 1
    end
  end
  p totals
end
