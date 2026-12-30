# frozen_string_literal: true

require_relative "joint_calls"

module Chain
  module ReceiverArms
    # The alternatives are only receiver heads, never a result contract
    # for the elements of a container. A failed arm aborts the entire join.
    def self.expand(node,&leaf)
      case node
      when Prism::StatementsNode then expand(node.body.last,&leaf)
      when Prism::ParenthesesNode then expand(node.body,&leaf)
      when Prism::ElseNode then expand(node.statements,&leaf)
      when Prism::IfNode,Prism::UnlessNode
        other = Prism::IfNode===node ? node.subsequent : node.else_clause
        expand(node.statements,&leaf) | expand(other,&leaf)
      when Prism::OrNode
        # Retain both arms unless literal truthiness is certain.
        case node.left
        when Prism::NilNode,Prism::FalseNode then expand(node.right,&leaf)
        when Prism::ArrayNode,Prism::HashNode,Prism::TrueNode then expand(node.left,&leaf)
        else expand(node.left,&leaf) | expand(node.right,&leaf)
        end
      when Prism::AndNode
        case node.left
        when Prism::NilNode,Prism::FalseNode then expand(node.left,&leaf)
        when Prism::ArrayNode,Prism::HashNode,Prism::TrueNode then expand(node.right,&leaf)
        else leaf.call(nil,"nil") | leaf.call(nil,"false") | expand(node.right,&leaf)
        end
      when nil,Prism::NilNode then leaf.call(nil,"nil")
      when Prism::ArrayNode then leaf.call(nil,"::Array")
      when Prism::HashNode then leaf.call(nil,"::Hash")
      when Prism::RangeNode then leaf.call(nil,"::Range")
      when Prism::RegularExpressionNode,Prism::InterpolatedRegularExpressionNode then leaf.call(nil,"::Regexp")
      else leaf.call(node,nil)
      end
    end

    module Terms
      def receiver_terms(node,ctx)
        terms = ReceiverArms.expand(node) do |expr,head|
          head ? [head] : super(expr,ctx)
        end
        throw :stop,:empty_receiver if terms.empty?
        events[@current] << :receiver_bound
        @needs << :receiver_arms
        terms
      end
    end

    class Returns < JointCalls::Returns
      include Terms
    end

    class Fields < JointCalls::Fields
      include Terms
    end

    class Inputs < JointCalls::Inputs
      def origin_hosts(node,scope,edges)
        ReceiverArms.expand(node) do |expr,head|
          if head
            @trace << :receiver_head
            @evidence << :receiver_arms
            known_hosts(head)
          else
            super(expr,scope,edges)
          end
        end
      end
    end
  end
end
