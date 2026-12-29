# frozen_string_literal: true

require_relative "receiver_origins"

module Chain
  class LocalRoots < ReceiverOrigins
    def self.local_kind(node,value)
      value = value.receiver while value.is_a?(Prism::CallNode)
      return unless value.is_a?(Prism::LocalVariableReadNode)
      return :nested unless value.depth.zero?
      name = value.name
      parts = ResponseRoute.nodes(node)
      writes = parts.select do |part|
        part.type.to_s.match?(/local_variable.*(write|target)_node/) && part.name == name
      end
      formal = node.parameters&.compact_child_nodes&.any? { |param| param.respond_to?(:name) && param.name == name }
      return :formal if formal && writes.empty?
      return :complex if formal || !writes.one? || !writes.first.is_a?(Prism::LocalVariableWriteNode)
      node.body.is_a?(Prism::StatementsNode) && node.body.body.include?(writes.first) &&
        writes.first.location.end_offset <= value.location.start_offset ? :prior : :conditional
    end

    def self.groups(root,project,ids)
      subset = super.select { |_,kind| kind == :local }
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      rows = scan.defs.filter_map do |key,nodes|
        id = scan.method_id(key)
        next unless nodes.one? && ids.include?(id) && key.last != "initialize"
        node = nodes.first
        values = leaves(node.body)
        ResponseRoute.nodes(node).grep(Prism::ReturnNode).each do |ret|
          args = ret.arguments&.arguments || []
          values.concat(leaves(args.first)) if args.one?
        end
        kinds = values.filter_map { local_kind(node,_1) }.uniq
        next if kinds.empty?
        [id,kinds.one? ? kinds.first : :mixed]
      end.to_h
      p subset.keys.map { rows.fetch(_1) }.tally
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::LocalRoots.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::LocalRoots.trials(data,groups), pairs.map(&:last))
end
