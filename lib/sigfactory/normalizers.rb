# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # What the block of `normalizes :email, with: -> { it.strip }` gives for a
  # String. Rails casts what is assigned to the column, hands it to the block,
  # and keeps what that gives, of any class: with `-> { it.to_sym }` the column
  # reads as a Symbol until the record is read again. So a column of text keeps
  # its type only where the block is a chain of calls on its parameter that
  # each give a String for a String.
  #
  # Knows Prism and nothing of Rails or files: a text and the line the block
  # starts on in, the answer out. The caller asks whether the methods of the
  # chain are Ruby's and Active Support's own.
  module Normalizers
    # The methods of a String, or of Active Support on it, that give a String
    # whatever they are given.
    TEXT = %i[
      strip lstrip rstrip squish downcase upcase capitalize swapcase titleize titlecase humanize dasherize underscore camelize parameterize truncate
      delete delete_prefix delete_suffix squeeze tr tr_s chomp chop first last remove unicode_normalize scrub reverse ljust rjust center to_s to_str dup itself
    ].freeze #: Array[Symbol]

    # Those that give an Enumerator with a pattern alone.
    REPLACES = %i[gsub sub].freeze #: Array[Symbol]

    # What the block gives: whether nil is among it, and the methods it calls.
    Reading = Data.define(
      :nilable, #: bool
      :calls #: Array[Symbol]
    )

    # What the one block that starts on the line gives, nil where the text does
    # not show a String.
    # @rbs text: String
    # @rbs line: Integer
    # @rbs handed_nil: bool -- the block is run for nil too
    #: (String, Integer, handed_nil: bool) -> Reading?
    def self.read(text, line, handed_nil:)
      result = Trees.parse(text)
      return nil unless result.success?

      found = blocks(result.value, line)
      body = found.first if found.one?
      return nil unless body

      statements = body.body
      return nil unless statements.is_a?(Prism::StatementsNode) && statements.body.one?

      chain(statements.body.fetch(0), parameter(body), handed_nil)
    end

    # The blocks that start on the line, but for the ones in another of them.
    # @rbs tree: Prism::Node
    # @rbs line: Integer
    #: (Prism::Node, Integer) -> Array[Prism::BlockNode | Prism::LambdaNode]
    def self.blocks(tree, line)
      found = [] #: Array[Prism::BlockNode | Prism::LambdaNode]
      pending = [tree] #: Array[Prism::Node]
      while (node = pending.pop)
        if (node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && node.location.start_line == line
          found << node
        else
          pending.concat(node.compact_child_nodes)
        end
      end
      found
    end
    private_class_method :blocks

    # The name of the block's one parameter, `it` or `_1` where it has none.
    # @rbs body: Prism::BlockNode | Prism::LambdaNode
    #: (Prism::BlockNode | Prism::LambdaNode) -> Symbol?
    def self.parameter(body)
      case (parameters = body.parameters)
      when Prism::ItParametersNode then :it
      when Prism::NumberedParametersNode then parameters.maximum == 1 ? :_1 : nil
      when Prism::BlockParametersNode
        inner = parameters.parameters
        return nil unless inner && parameters.locals.empty? && inner.compact_child_nodes.one?

        first = inner.requireds.first
        first.name if first.is_a?(Prism::RequiredParameterNode)
      end
    end
    private_class_method :parameter

    # @rbs node: Prism::Node
    # @rbs name: Symbol?
    # @rbs nilable: bool -- the parameter may be nil
    #: (Prism::Node, Symbol?, bool) -> Reading?
    def self.chain(node, name, nilable)
      return nil unless name
      return Reading.new(nilable:, calls: []) if node.is_a?(Prism::ItLocalVariableReadNode) || (node.is_a?(Prism::LocalVariableReadNode) && node.name == name && node.depth.zero?)
      return nil unless node.is_a?(Prism::CallNode) && (receiver = node.receiver)

      inner = chain(receiver, name, nilable) or return nil
      calls = [*inner.calls, node.name]
      return Reading.new(nilable: true, calls:) if node.name == :presence
      return nil unless TEXT.include?(node.name) || (REPLACES.include?(node.name) && (node.block || node.arguments&.arguments&.size == 2))

      # A call on nil raises, but for to_s, dup, and itself.
      Reading.new(nilable: inner.nilable && (node.safe_navigation? || %i[dup itself].include?(node.name)), calls:)
    end
    private_class_method :chain
  end
end
