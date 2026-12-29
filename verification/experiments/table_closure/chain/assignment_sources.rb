# frozen_string_literal: true

require_relative "assignment_overlap"

module Chain
  class AssignmentSources < AssignmentOverlap
    def plans(graph,ids)
      stores = Hash.new { |h,k| h[k] = [] }
      defs.each do |key,nodes|
        next if key[1]
        nodes.each do |node|
          ResponseRoute.nodes(node).each do |part|
            next unless part.type.to_s.start_with?("instance_variable_") && !part.is_a?(Prism::InstanceVariableReadNode)
            stores[field(key,part.name)] << part
          end
        end
      end
      defs.filter_map do |key,nodes|
        next if key[1] || key.last == "initialize" || !nodes.one?
        node = nodes.first
        next unless node.body.is_a?(Prism::StatementsNode)
        write = node.body.body.last
        next unless write.is_a?(Prism::InstanceVariableWriteNode)
        target = method_id(key)
        source = field(key,write.name)
        next unless ids.include?(target) && ids.include?(source) && stores[source] == [write]
        parts = ResponseRoute.nodes(node)
        next if parts.any? { |n| n != node && %i[return_node def_node class_node module_node singleton_class_node block_node lambda_node].include?(n.type) }
        next if parts.grep(Prism::CallNode).any? { Requirements::REFLECTION.include?(_1.name) }
        result = graph.rows.fetch(target,[])
        field_row = graph.rows.fetch(source,[])
        next unless result.one? && result.first.stop && field_row.one? && field_row.first.stop == result.first.stop
        [target,source]
      end.to_h
    end

    def self.groups(root,row)
      graph,ids,_,_,missing = row
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      scan.plans(graph,(ids - missing).to_set)
    end

    def self.connect(data,groups)
      data.zip(groups).map do |(graph,*rest),plans|
        copy = Graph.new
        copy.rows.merge!(graph.rows)
        plans.each do |target,source|
          copy.rows[target] = []
          copy.add(target,:assigned_value,source: source,
                   requires: %i[body_identity lexical_self field_identity all_stores after_initialization normal_result])
        end
        [copy,*rest]
      end
    end

    def self.trials(data,groups)
      p groups.map(&:size)
      { assignment: PaidLimits.measure(connect(data,groups),nil),
        reverse: PaidLimits.measure(connect(data,groups.map(&:invert)),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::AssignmentSources.groups(pair.first,data[i]) }
  Chain::PaidLimits.report(data, Chain::AssignmentSources.trials(data,groups), pairs.map(&:last))
end
