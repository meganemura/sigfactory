# frozen_string_literal: true

require_relative "local_blocks"

module Chain
  class LocalYields < LocalBlocks
    def self.producer(node,read)
      parts = ResponseRoute.nodes(node)
      parents = {}.compare_by_identity
      parts.each { |n| n.compact_child_nodes.each { |child| parents[child] = n } }
      block = parents[read]
      block = parents[block] while block && !%i[block_node lambda_node def_node].include?(block.type)
      return [:scope] unless Prism::BlockNode === block && read.depth.zero?
      params = block.parameters
      return [:form] unless Prism::BlockParametersNode === params && params.parameters
      index = params.parameters.requireds.index { |p| Prism::RequiredParameterNode === p && p.name == read.name }
      return [:form] unless index
      return [:write] if ResponseRoute.nodes(block).any? { |p|
        p.type.to_s.match?(/\Alocal_variable_.*(write|target)_node/) && p.name == read.name
      }
      call = parents[block]
      return [:unknown_call] unless Prism::CallNode === call
      [call.name,call.receiver&.type,index]
    end

    def self.sources(node,read)
      flags = super
      flags << producer(node,read) if flags.include?(:named)
      flags
    end

    def self.measure(pairs,projects = pairs.map(&:last))
      groups = Hash.new { |h,k| h[k] = Set.new }
      report(pairs,projects) do |i,id,inputs|
        flags = inputs.reduce(Set.new,:|)
        next unless flags.include?(:named) && !flags.intersect?(Set[:unknown,:captured_write])
        keys = flags.grep(Array)
        groups[keys.one? ? keys.first : [:mixed]] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end

Chain::LocalYields.measure(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
