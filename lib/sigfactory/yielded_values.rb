# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "diagnosis"
require_relative "next_values"
require_relative "parameters"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # Finds the blocks that name one of the two values Ruby hands them, as in
  # `words.each_with_index.map { |word| word.upcase }`. The enumerator yields
  # the word and its index, and a block with one parameter takes the first.
  # The signature can say only that the element is `[String, Integer]`, so the
  # checker takes the parameter for that pair and refuses a right call.
  #
  # `written` gives a text that says the same in a form the checker follows,
  # every line and column kept: `|word,|`, which takes the first of two values
  # in Ruby too, and for a block with `_1` or `it` `each_entry` in place of
  # `each_with_index`, which hands on the words alone. A misspelled call is
  # then refused on the word, and so is `pair.join`, which Ruby calls on the
  # word as well.
  #
  # Only a call written on the call that makes the pairs counts, where the
  # checker found that both are Ruby's own, and a block of one plain
  # parameter. `select`, `find`, `sort_by`, and `group_by` hand the pair on as
  # an Array, as the signature says, and a Lazy differs by the method.
  #
  # It is pure: a text and the calls the checker found in it in. It knows
  # Prism and nothing of Steep or files.
  class YieldedValues
    # The calls that make an enumerator that yields two values.
    PAIRS = %w[each_with_index with_index each_with_object with_object].freeze #: Array[String]
    # The calls that hand the block what the enumerator yields as it is.
    HANDS = %w[all? any? collect collect_concat count each filter_map find_index flat_map map none? one? take_while to_h uniq].freeze #: Array[String]
    # Those that give back what the enumerator yielded: the pairs, where
    # `each_entry` would give the words alone.
    KEEPS = %i[take_while uniq].freeze #: Array[Symbol]
    # Who defines them among Ruby's own classes, each with the names asked.
    OWNERS = %w[Array Enumerable Enumerator Hash Range Set Struct].freeze #: Array[String]
    ASKED = OWNERS.to_h { [_1, PAIRS + HANDS] }.freeze #: Hash[String, Array[String]]

    # What an argument of theirs may hold where nothing is lost with it.
    PLAIN = [Prism::IntegerNode, Prism::NilNode, Prism::StringNode, Prism::SymbolNode, Prism::ArrayNode, Prism::HashNode, Prism::AssocNode, Prism::LocalVariableReadNode].freeze #: Array[singleton(Prism::Node)]

    # A text that may hold such a block.
    MAY = /with_(?:index|object)\b/ #: Regexp
    # The type of an enumerator of pairs, which a Lazy does not have.
    TYPE = /\A::Enumerator\[\[/ #: Regexp

    # The same, or a Lazy of pairs.
    READS = /\A::Enumerator(?:::Lazy)?\[\[/ #: Regexp

    # What a `for` goes through that yields one value at a time.
    LISTS = [Prism::ArrayNode, Prism::HashNode, Prism::RangeNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs @text: String
    # @rbs @calls: Hash[[Integer, String], Array[Parameters::Call]]

    # Whether every place of the texts leaves Ruby's own methods in place. A
    # load of a path the text does not say is no such place: the texts hold
    # every file of the app, and what a file defines is read there.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.own?(texts)
      definitions = Redefined.definitions(texts).reject { _1.label.start_with?("load of a computed path") }
      ClosedWorld.core_answers(texts, ASKED, definitions: definitions).size == ASKED.sum { |_, names| names.size }
    end

    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> void
    def initialize(text, calls)
      @text = text
      # A call has no column, so every call of a name on a line must agree.
      @calls = calls.group_by { [_1.line, _1.name] }
    end

    # The defs that hold a block that may take the pair for one value, each
    # with the reason, and the lines of the calls and the instance variable
    # writes in each: what the checker says of the parameter goes on into
    # the block's value and every local. The rounds of body inference ask
    # this, where a right call is no question and a wrong type is. So a call
    # counts here on any enumerator of pairs, held in a local too, whoever
    # defines its method, but one a Hash gives of its own, which hands on
    # one Array.
    #: () -> [Hash[Integer, String], Set[Integer]]
    def misread
      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      queue = [[Trees.parse(@text).value, nil]] #: Array[[Prism::Node, Prism::Node?]]
      while (pair = queue.shift)
        node, around = pair
        around = node if NextValues::SCOPES.any? { node.is_a?(_1) }
        node.compact_child_nodes.each { queue << [_1, around] }
        # The checker says no type of what a `for` goes through, so one that
        # may be such an enumerator counts.
        if node.is_a?(Prism::ForNode)
          next if node.index.is_a?(Prism::MultiTargetNode) || LISTS.any? { node.collection.is_a?(_1) }

          name = "for"
        elsif node.is_a?(Prism::CallNode) && HANDS.include?(node.name.to_s) && takes_one?(node.block) && gives_pairs?(node)
          name = node.name
        else next
        end

        scope = around || node
        defs[scope.location.start_line] ||= "the block of `#{name}` on line #{node.location.start_line} takes the first of two values, and the checker reads both"
        NextValues.carriers(scope, scope, lines)
      end
      [defs, lines]
    end

    # The text the checker is to read, or nil where it holds no such block.
    #: () -> String?
    def written
      result = Trees.parse(@text)
      return unless result.success?

      edits = blocks(result.value).filter_map { |pairs, block, name| edit_of(pairs, block, name) }
      return if edits.empty?

      bytes = @text.b
      edits.sort_by { |from, _, _| -from }.each { |from, length, words| bytes[from, length] = words }
      bytes.force_encoding(@text.encoding)
    end

    private

    # Whether a block has one parameter, of any form, so that Ruby gives it
    # the first of two values, or takes that one apart.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> bool
    def takes_one?(block)
      # A block made elsewhere may have one, and a symbol calls a method on
      # the first with the second.
      return !block.expression.is_a?(Prism::SymbolNode) if block.is_a?(Prism::BlockArgumentNode)
      return false unless block.is_a?(Prism::BlockNode)

      case (named = block.parameters)
      when Prism::NumberedParametersNode then named.maximum == 1
      when Prism::ItParametersNode then true
      when Prism::BlockParametersNode
        list = named.parameters or return false
        [*list.requireds, *list.optionals, list.rest, *list.posts].compact.size == 1
      else false
      end
    end

    # Whether the checker reads an enumerator of pairs as the receiver of
    # the call, other than one that a Hash gives of its own.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def gives_pairs?(node)
      return false unless (@calls[[node.location.start_line, node.name.to_s]] || []).any? { _1.receiver_type.to_s.match?(READS) }

      made = node.receiver
      return true if !made.is_a?(Prism::CallNode) || PAIRS.include?(made.name.to_s)

      rows = @calls[[made.location.start_line, made.name.to_s]] || []
      rows.empty? || !rows.all? { _1.receiver_type.to_s.start_with?("::Hash[") }
    end

    # The blocks on such an enumerator, each with the call that makes it and
    # the name of the call that takes the block.
    # @rbs program: Prism::Node
    #: (Prism::Node) -> Array[[Prism::CallNode, Prism::BlockNode, Symbol]]
    def blocks(program)
      found = [] #: Array[[Prism::CallNode, Prism::BlockNode, Symbol]]
      queue = [program] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && HANDS.include?(node.name.to_s) && node.arguments.nil?

        block = node.block
        pairs = node.receiver
        next unless block.is_a?(Prism::BlockNode) && pairs.is_a?(Prism::CallNode) && PAIRS.include?(pairs.name.to_s) && pairs.block.nil?

        found << [pairs, block, node.name] if own?(pairs, nil) && own?(node, TYPE)
      end
      found
    end

    # Whether the checker found Ruby's own method there, on a receiver of the
    # type.
    # @rbs node: Prism::CallNode
    # @rbs type: Regexp?
    #: (Prism::CallNode, Regexp?) -> bool
    def own?(node, type)
      rows = @calls[[node.location.start_line, node.name.to_s]] || []
      rows.any? && rows.all? do |row|
        row.reached.any? && row.reached.all? { |name| OWNERS.any? { name == "::#{_1}##{row.name}" } } && (type.nil? || row.receiver_type.to_s.match?(type))
      end
    end

    # What to write: a byte offset, how many bytes go, and the words.
    # @rbs pairs: Prism::CallNode
    # @rbs block: Prism::BlockNode
    # @rbs name: Symbol
    #: (Prism::CallNode, Prism::BlockNode, Symbol) -> [Integer, Integer, String]?
    def edit_of(pairs, block, name)
      named = block.parameters
      case named
      when Prism::BlockParametersNode
        one = named.parameters
        closing = named.closing_loc
        return unless one && closing && named.locals.empty? && one.compact_child_nodes.size == 1 && one.requireds.first.is_a?(Prism::RequiredParameterNode)

        # `|word| ` becomes `|word,|`, and at the end of a line no column is
        # after it.
        case @text.b[closing.end_offset..]
        when /\A / then [closing.start_offset, 2, ",|"]
        when /\A\r?\n/ then [closing.start_offset, 1, ",|"]
        else by_entry(pairs, name)
        end
      when Prism::NumberedParametersNode then by_entry(pairs, name) if named.maximum == 1
      when Prism::ItParametersNode then by_entry(pairs, name)
      end
    end

    # `each_entry` over the call that makes the pairs, up to its end. `each`
    # gives back what the enumerator was made from, which is another value
    # after `with_index` and `each_with_object`, and a call that gives back what
    # it was handed would give other values.
    # @rbs pairs: Prism::CallNode
    # @rbs name: Symbol
    #: (Prism::CallNode, Symbol) -> [Integer, Integer, String]?
    def by_entry(pairs, name)
      from = pairs.message_loc or return
      return if KEEPS.include?(name) || (name == :each && pairs.name != :each_with_index)
      parts = (pairs.arguments&.arguments || []).dup #: Array[Prism::Node]
      parts.each { parts.concat(_1.compact_child_nodes) }
      return unless parts.all? { |each| PLAIN.include?(each.class) }

      over = pairs.location.end_offset - from.start_offset
      return if @text.byteslice(from.start_offset, over).to_s.include?("\n")

      [from.start_offset, over, "each_entry".ljust(over)]
    end
  end
end
