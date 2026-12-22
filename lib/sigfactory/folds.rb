# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Which argument of a fold is the name of a method. `[Pic, Loud].reduce(how)`
  # calls the method that how names on Pic with Loud, so it may mix in a
  # module, define a method, or call a macro, and no call of the text shows it.
  # Pure: the arguments and the block of a call in, the nodes that may be the
  # name out. Each reader of names asks here, since Ruby's rule is easy to
  # read too narrowly: with two arguments the second one is the name whatever
  # block stands beside them, and `&nil` is no block.
  module Folds
    NAMES = %i[inject reduce].freeze #: Array[Symbol]

    # Values that Ruby refuses as a name, as the 0 in `reduce(0, &block)`.
    NO_NAMES = [
      Prism::IntegerNode, Prism::FloatNode, Prism::RationalNode, Prism::ImaginaryNode, Prism::RangeNode, Prism::ArrayNode, Prism::HashNode,
      Prism::KeywordHashNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RegularExpressionNode, Prism::LambdaNode
    ].freeze #: Array[singleton(Prism::Node)]

    # The arguments that may be the name of the method the fold runs. A splat
    # among them is one that may hold it.
    # @rbs arguments: Array[Prism::Node]
    # @rbs block: Prism::Node?
    #: (Array[Prism::Node], Prism::Node?) -> Array[Prism::Node]
    def self.names(arguments, block)
      return [] if arguments.size < 2 && block?(block) && arguments.none? { open?(_1) }

      held = arguments.size < 2 || arguments.any? { open?(_1) } ? arguments : arguments.drop(1)
      held.reject { |each| NO_NAMES.any? { each.is_a?(_1) } }
    end

    # Whether the argument stands for any number of them. Keywords that are
    # all splats are no argument where each is empty, as in
    # `reduce("extend", **{})`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.open?(node)
      case node
      when Prism::SplatNode, Prism::ForwardingArgumentsNode then true
      when Prism::KeywordHashNode then node.elements.all?(Prism::AssocSplatNode)
      else false
      end
    end

    # Whether the call is sure to get a block: a value handed on as one may
    # be nil, as a method's own `&block` is where its caller gives none.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.block?(node)
      return node.is_a?(Prism::BlockNode) unless node.is_a?(Prism::BlockArgumentNode)

      node.expression.is_a?(Prism::SymbolNode) || node.expression.is_a?(Prism::LambdaNode)
    end
  end
end
