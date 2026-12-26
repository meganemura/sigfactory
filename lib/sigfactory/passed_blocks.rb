# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "filtered_lists"
require_relative "trees"

module Sigfactory
  # The calls that hand on a block which may not be there:
  #
  #     def rows(&block) = File.open(path, &block)
  #
  # The checker looks for a signature that takes a block or nil, and refuses
  # the call where one takes a block and another one none. A call without a
  # block is what Ruby makes of a nil there. `edits` writes both calls out, as
  # `(block ? File.open(path, &block) : File.open(path))`, and the checker
  # says what is left of its refusals, so a method that has to have a block,
  # as `tap` does, stays refused.
  #
  # And a value of the class Proc is a block whatever it takes, while the
  # checker asks for one whose parameters it knows (`procs`):
  #
  #     label = :name.to_proc >> :upcase.to_proc
  #     rows.map(&label)
  #
  # It is pure: a call in, the places of its text and what to write there out
  # (LiteralShapes), and a text with what the checker says of it in. It knows
  # Prism and nothing of Steep or files.
  module PassedBlocks
    CALLED = /&(?:[a-z_]\w*)?\s*\)/ #: Regexp

    # What the checker says of a Proc in the place of a block. It says the
    # same of `&:nmae`, where the name may be a misspelled one.
    PROC = /\ACannot pass a value of type `::Proc` as a block-pass-argument of type / #: Regexp

    # What a block without a name is called in the written text.
    UNNAMED = "_sigfactory_block" #: String

    # The refusals of a Proc, with the text they were said of.
    # @rbs rows: Array[Diagnostic]
    # @rbs &text: () -> String
    #: (Array[Diagnostic]) { () -> String } -> Array[Diagnostic]
    def self.procs(rows, &text)
      rows = rows.select { PROC.match?(_1.message) }
      return rows if rows.empty?

      places = Set.new #: Set[[Integer, Integer]]
      waiting = [Trees.parse(text.call).value] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::BlockArgumentNode) && (value = node.expression) && !value.is_a?(Prism::SymbolNode)

        [node, value].each { places << [_1.location.start_line, _1.location.start_character_column] }
      end
      rows.select { places.include?([_1.line, _1.column]) }
    end

    # The places for a call or a def, each as FilteredLists gives it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[FilteredLists::place]
    def self.edits(node)
      case node
      when Prism::CallNode then both(node)
      when Prism::DefNode then named(node)
      else []
      end
    end

    # The call with the block and the one without it.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[FilteredLists::place]
    def self.both(call)
      block = call.block
      place = call.location
      # A second call without parentheses is no Ruby between `?` and `:`.
      return [] unless block.is_a?(Prism::BlockArgumentNode) && call.closing == ")" && place.start_line == place.end_line

      value = block.expression
      return [] unless value.nil? || value.is_a?(Prism::LocalVariableReadNode)

      last = call.arguments&.location&.end_offset || call.opening_loc&.end_offset or return []
      without = call.slice.byteslice(0, last - place.start_offset)
      [FilteredLists.front(place, "(#{value&.name || UNNAMED} ? "), FilteredLists.behind(place, " : #{without}))")]
    end
    private_class_method :both

    # `def rows(&) = File.open(path, &)`, with a name for the block, which a
    # test needs.
    # @rbs method: Prism::DefNode
    #: (Prism::DefNode) -> Array[FilteredLists::place]
    def self.named(method)
      taken = method.parameters&.block
      return [] unless taken.is_a?(Prism::BlockParameterNode) && taken.name.nil?

      places = [taken.location] #: Array[Prism::Location]
      waiting = [method.body].compact #: Array[Prism::Node]
      while (node = waiting.shift)
        next if node.is_a?(Prism::DefNode)

        waiting.concat(node.compact_child_nodes)
        places << node.location if node.is_a?(Prism::BlockArgumentNode) && node.expression.nil?
      end
      places.map { FilteredLists.behind(_1, UNNAMED) }
    end
    private_class_method :named
  end
end
