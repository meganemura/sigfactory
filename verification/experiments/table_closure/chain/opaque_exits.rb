# frozen_string_literal: true

require_relative "opaque_sites"
require_relative "exits"
require_relative "syntax_exits"

module Chain
  class OpaqueExits < Exits
    def collect(node,tail)
      case node
      when Prism::CaseNode
        node.conditions.each { |arm| collect(arm.statements,tail) }
        collect(node.else_clause,tail)
      when Prism::ParenthesesNode
        collect(node.body,tail)
      when Prism::AndNode, Prism::OrNode
        collect(node.left,tail)
        collect(node.right,tail)
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
        collect(node.value,tail)
      else
        super
      end
    end

    def classify(definitions)
      return :non_unique unless definitions.one?
      definition = definitions.first
      nodes = ResponseRoute.nodes(definition)
      return :nested if nodes.drop(1).any? { |n| %i[def_node class_node module_node singleton_class_node].include?(n.type) }
      return :control if nodes.any? { |n| %i[ensure_node retry_node break_node redo_node].include?(n.type) }
      @visited = Set.new
      @values_out = []
      catch(:skip) do
        collect(definition.body,true)
        return :hidden_return unless @visited == nodes.grep(Prism::ReturnNode).to_set
        kinds = @values_out.map { |expr| expr&.type || :nil_node }.uniq
        return :unsupported if kinds.empty?
        other = kinds - AllocationPool::LITERALS.keys
        return :literal if other.empty?
        if other == [:call_node]
          calls = @values_out.grep(Prism::CallNode)
          yield calls if block_given?
          return :calls
        end
        return :reads if (other - %i[local_variable_read_node instance_variable_read_node]).empty?
        return :mixed if (other - %i[call_node local_variable_read_node instance_variable_read_node]).empty?
        :unsupported
      end
    end

    def self.report(data,roots,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      OpaqueSites.report(data,roots,projects) do |i,scan,labels,paid|
        defs = scan.defs.to_h { |key,list| [scan.method_id(key),list] }
        labels.each do |id,label|
          next unless id.start_with?("m:") && label == :unindexed
          reason = new.classify(defs.fetch(id,[])) do |calls|
            yield i,id,calls,paid if block_given? && calls.all?(&:block)
            shape = calls.map { |c| c.block ? :block : :plain }.uniq
            groups[shape.one? ? shape.first : :both] << [i,id]
          end
          groups[reason] << [i,id]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
