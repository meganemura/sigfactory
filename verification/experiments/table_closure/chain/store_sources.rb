# frozen_string_literal: true

require_relative "split_exits"
require_relative "assignment_results"

module Chain
  class StoreSources < SplitExits
    def required_evidence = :store_source

    def exit_terms(leaves,ctx)
      leaves.flat_map { |leaf| value(leaf,ctx) }.uniq
    end

    def operand(expr,ctx)
      events[@current] << :operand
      @needs << :store_source
      snapshot = [@needs.dup,@sources.dup,@used.dup]
      result = catch(:stop) { value(expr,ctx) }
      return result if Array===result && !result.empty? && result.all? { |t| complete?(t) }
      @needs,@sources,@used = snapshot
      residual(expr,ctx)
    end

    def value(node,ctx)
      case node
      when Prism::LocalVariableWriteNode,Prism::InstanceVariableWriteNode
        return operand(node.value,ctx)
      when Prism::InstanceVariableOrWriteNode
        return (stored(node,ctx)-["nil","false"])+operand(node.value,ctx)
      when Prism::CallNode
        if node.attribute_write?
          rhs = node.arguments&.arguments&.last
          throw :stop,:shape unless rhs && !node.block && !(Prism::SplatNode===rhs)
          return operand(rhs,ctx)+(node.safe_navigation? ? ["nil"] : [])
        end
      when Prism::CallAndWriteNode,Prism::IndexAndWriteNode,
           Prism::InstanceVariableAndWriteNode,Prism::LocalVariableAndWriteNode
        return ["false","nil"]+operand(node.value,ctx)
      when Prism::CallOrWriteNode,Prism::IndexOrWriteNode
        index = Prism::IndexOrWriteNode===node
        throw :stop,:index_block if index && node.block
        template = (@template ||= Prism.parse("obj.reader").value.statements.body.first)
        read = template.copy(name:index ? :[] : node.read_name,receiver:node.receiver,
                             arguments:index ? node.arguments : nil)
        old = operand(read,ctx)-["nil","false"]
        old << "nil" if node.safe_navigation?
        return old+operand(node.value,ctx)
      end
      super
    end
  end
end
