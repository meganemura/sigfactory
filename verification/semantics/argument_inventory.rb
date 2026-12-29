# frozen_string_literal: true

require_relative "../../lib/sigfactory/core/plan_builder"
require_relative "../../lib/sigfactory/core/plan_reader"

# A deliberately coarse overapproximation. Include every direct send of
# the same name regardless of receiver. Coverage of indirect and outside
# callers remains a named premise even when every file parses.
module ArgumentInventory
  extend self
  LITERALS = [Prism::IntegerNode, Prism::FloatNode, Prism::StringNode, Prism::SymbolNode,
              Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RegularExpressionNode].freeze

  def scan(texts, name)
    defs = []
    sites = []
    expressions = []
    texts.each do |path, source|
      parsed = Sigfactory::Trees.parse(source)
      return { refused: "parse error" } unless parsed.success?

      pending = [[parsed.value, nil]]
      until pending.empty?
        node, enclosing = pending.pop
        enclosing = node.name if node.is_a?(Prism::DefNode)
        node.compact_child_nodes.reverse_each { |child| pending << [child, enclosing] }
        case node
        when Prism::DefNode
          defs << [path, node] if node.name == name
        when Prism::AliasMethodNode
          names = [node.new_name, node.old_name]
          unless names.all? { _1.is_a?(Prism::SymbolNode) && _1.unescaped != name.to_s }
            return { refused: "indirect dispatch" }
          end
        when Prism::SuperNode, Prism::ForwardingSuperNode
          return { refused: "indirect dispatch" } unless enclosing && enclosing != name
        when Prism::BlockArgumentNode
          symbol = node.expression
          if symbol.is_a?(Prism::SymbolNode) && symbol.unescaped == name.to_s
            return { refused: "indirect dispatch" }
          end
        when Prism::CallNode
          if %i[send __send__ public_send method public_method alias_method define_method].include?(node.name)
            return { refused: "indirect dispatch" }
          end
          next unless node.name == name

          args = node.arguments&.arguments
          return { refused: "call with block" } if node.block
          return { refused: "wrong arity" } unless args&.size == 1
          return { refused: "unsupported #{args.first.type}" } unless LITERALS.include?(args.first.class)

          program = Sigfactory::Semantics::Translator.new.translate(args.first.slice)
          return { refused: "opaque expression" } unless program.havocs.empty?

          expressions << Sigfactory::Semantics::PlanBuilder.new.expr_to_json(program.top_level.fetch(0))
          sites << [path, node.location.start_line, node.location.start_column]
        end
      end
    end
    return { refused: "ambiguous definition" } unless defs.one? && !defs.first.last.receiver

    path, definition = defs.first
    params = definition.parameters
    return { refused: "unsupported parameters" } unless params && params.requireds.size == 1 &&
      params.requireds.first.is_a?(Prism::RequiredParameterNode) && params.compact_child_nodes.size == 1

    inventory = { expressions:, sites:, premise: "H_all_callers_covered:#{name}" }
    # A single assignment cannot run earlier statements that rebind the
    # argument. Never treat the local read in the ordinary plan as typed.
    body = definition.body
    if body.is_a?(Prism::StatementsNode) && body.body.one?
      write = body.body.first
      if write.is_a?(Prism::InstanceVariableWriteNode) &&
          write.value.is_a?(Prism::LocalVariableReadNode) &&
          write.value.depth.zero? && write.value.name == params.requireds.first.name
        inventory[:direct_write] = [path, write.location.start_line, write.name.to_s]
      end
    end
    inventory
  end

  def compare(texts, name, hypotheses: [])
    inventory = scan(texts, name)
    return inventory if inventory.key?(:refused)
    return { refused: "no direct calls" } if inventory.fetch(:expressions).empty?
    return { refused: "caller coverage unconfirmed" } unless hypotheses.include?(inventory.fetch(:premise))

    args = inventory.fetch(:expressions).map { Sigfactory::PlanReader.expr(_1) }
    value = SigfactoryDerivedCore.chain_write_argument(args)
    return { refused: "no common literal type" } unless value.is_a?(SigfactoryDerivedCore::Some)

    inventory.except(:expressions).merge(conditional: value.value)
  end
end
