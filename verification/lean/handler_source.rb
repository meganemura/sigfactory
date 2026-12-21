# frozen_string_literal: true

require "prism"

# A projection of one ordinary definition. Unknown syntax never means terminal.
module HandlerSource
  def self.extract(source)
    result = Prism.parse(source)
    return unless result.success?
    case result.value.statements.body
    in [Prism::DefNode(name: :method_missing, receiver: nil, parameters: Prism::ParametersNode,
        body: Prism::StatementsNode) => method]
      case method.parameters.compact_child_nodes
      in [Prism::RequiredParameterNode(name: selector), Prism::RestParameterNode(name: Symbol => rest)]
        return if selector == rest
      else return
      end
    else return
    end
    case method.body.body
    in [Prism::IfNode(subsequent: nil, statements: Prism::StatementsNode(body: [Prism::ReturnNode(arguments: Prism::ArgumentsNode(arguments: [Prism::SymbolNode]))]),
        predicate: Prism::AndNode(left: Prism::CallNode(name: :==, block: nil,
          receiver: Prism::LocalVariableReadNode(name: ^selector),
          arguments: Prism::ArgumentsNode(arguments: [Prism::SymbolNode(unescaped: name)])),
          right: check)), Prism::ForwardingSuperNode(block: nil)]
      return unless name.ascii_only? && name.match?(/\A[a-zA-Z_]\w*[!?]?\z/)
    else return
    end
    case check
    in Prism::CallNode(name: :empty?, receiver: Prism::LocalVariableReadNode(name: ^rest),
        arguments: nil, block: nil)
      [name, ".empty"]
    in Prism::CallNode(name: :==, block: nil, receiver: Prism::CallNode(name: :size | :length,
        receiver: Prism::LocalVariableReadNode(name: ^rest), arguments: nil, block: nil),
        arguments: Prism::ArgumentsNode(arguments: [Prism::IntegerNode(value: count)]))
      [name, "(.count #{count})"] if count >= 0
    else nil
    end
  end
end
