# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "match_values"
require_relative "parameters"

module Sigfactory
  # The refusals of a call on what `scan` or `each_cons` gives, where the
  # literal it is called with says more than its signature:
  #
  #     note.scan(/\d+/).map(&:to_i)
  #     note.scan(/(\w+)=(\w+)/).each { |key, value| tags[key.downcase] = value.strip }
  #     totals.each_cons(2).map { |before, after| after - before }
  #
  # A pattern without a group gives strings, and one with groups gives a list
  # with a string for each, none of them nil where every match goes through
  # the group. The signature says "a String or an Array of what may be nil"
  # for both. And each list of `each_cons(2)` has two elements, while the
  # checker takes the second name of a block for one that may be missing.
  #
  # `written` gives the text with another chain of Ruby's own methods in
  # place of each such call, one that the checker gives the exact type:
  # `lines` for a `scan` without a group. No line moves. The checker then says
  # what is left of its refusals, so a misspelled method stays refused.
  #
  # It is pure: a text, the calls the checker found, and the diagnostics in.
  # It knows Prism and nothing of Steep or files.
  class LiteralShapes
    SCANNED = "(::String | ::Array[(::String | nil)])" #: String
    NIL = /\| nil\)|\(nil \||\AType `nil` / #: Regexp

    CALLED = /\b(?:scan|each_cons)\b/ #: Regexp

    # Ruby's own methods, as the checker names them.
    OWN = { scan: ["::String#scan"], each_cons: ["::Enumerable#each_cons"] }.freeze #: Hash[Symbol, Array[String]]

    # What gives the type of a `scan` by how many groups its pattern has, and
    # what gives the pairs of a list.
    LISTS = ["lines", "lines.map{|_s|[_s]}", "then{{\"\"=>\"\"}}.to_a", "lines.map{|_s|_s.partition(\"\")}"].freeze #: Array[String]
    PAIRS = "to_h{|_s|[_s,_s]}.to_a.each" #: String

    # What the checker says of the value of a def as a whole. With a block,
    # `each_cons` gives the list back, and the pairs in its place are another
    # one, which says nothing of the names in the block.
    WHOLE = ["Ruby::MethodBodyTypeMismatch", "Ruby::ReturnTypeMismatch"].freeze #: Array[String]

    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::ProgramNode].freeze #: Array[singleton(Prism::Node)]

    # Text in place of a call: its line, the columns it stood between, the
    # bytes it stood on, and what stands there now.
    Edit = Data.define(
      :line, #: Integer
      :from, #: Integer
      :to, #: Integer
      :bytes, #: Range[Integer]
      :text #: String
    )

    # @rbs @text: String
    # @rbs @program: Prism::Node
    # @rbs @edits: Array[Edit]

    # Whether the diagnostic may stand on such a call.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = diagnostic.message.include?(SCANNED) || diagnostic.message.match?(NIL)

    # The text of a file, and the calls the checker found in it.
    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> void
    def initialize(text, calls)
      @text = text
      @program = Prism.parse(text).value
      # A call has no column, so every one of the name in a line must agree.
      reached = {} #: Hash[[Integer, Symbol], Array[String]]
      calls.each { |call| (reached[[call.line, call.name.to_sym]] ||= []).concat(call.reached) if OWN.key?(call.name.to_sym) }
      @edits = edits(reached)
    end

    # The text the checker is to read, or nil where it holds no such call.
    #: () -> String?
    def written
      return if @edits.empty?

      bytes = @text.b
      @edits.sort_by { -_1.bytes.begin }.each { bytes[_1.bytes] = _1.text.b }
      bytes.force_encoding(@text.encoding)
    end

    # The refusals that are gone once the checker reads that text: before is
    # what it said of the file, and after what it says of the written text. A
    # def where the written text brings a new one keeps all of its own.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def gone(before, after)
      known = before.to_set { [_1.line, moved(_1.line, _1.column), _1.id] }
      left = after.to_set { [_1.line, _1.column, _1.id] }
      came = after.reject { WHOLE.include?(_1.id) || known.include?([_1.line, _1.column, _1.id]) }.map { scope_of(@program, _1.line) }
      before.select do |row|
        next false if left.include?([row.line, moved(row.line, row.column), row.id]) || !LiteralShapes.may?(row)

        scope = scope_of(@program, row.line)
        came.none? { _1.equal?(scope) }
      end
    end

    private

    # @rbs line: Integer
    # @rbs column: Integer
    #: (Integer, Integer) -> Integer
    def moved(line, column) = column + @edits.select { _1.line == line && _1.to <= column }.sum { _1.text.size - (_1.to - _1.from) }

    # The innermost def, class, or module around a line.
    # @rbs node: Prism::Node
    # @rbs line: Integer
    # @rbs found: Prism::Node
    #: (Prism::Node, Integer, ?Prism::Node) -> Prism::Node
    def scope_of(node, line, found = node)
      node.compact_child_nodes.each do |child|
        next unless line.between?(child.location.start_line, child.location.end_line)

        found = scope_of(child, line, SCOPES.include?(child.class) ? child : found)
      end
      found
    end

    # @rbs reached: Hash[[Integer, Symbol], Array[String]]
    #: (Hash[[Integer, Symbol], Array[String]]) -> Array[Edit]
    def edits(reached)
      found = [] #: Array[Edit]
      waiting = [@program] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && node.receiver && OWN.key?(node.name) && (selector = node.message_loc)

        text = shape(node) or next
        last = node.closing_loc || node.arguments&.location or next
        names = [node.location.start_line, selector.start_line].uniq.flat_map { reached.fetch([_1, node.name], []) }
        next unless selector.start_line == last.end_line && !names.empty? && (names - OWN.fetch(node.name)).empty?

        found << Edit.new(line: selector.start_line, from: selector.start_character_column, to: last.end_character_column, bytes: selector.start_offset...last.end_offset, text:)
      end
      found
    end

    # What to write in place of the call.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def shape(call)
      given = call.arguments&.arguments || []
      only = given.first
      return if !given.one? || call.block.is_a?(Prism::BlockArgumentNode)

      return (PAIRS if only.is_a?(Prism::IntegerNode) && only.value == 2) if call.name == :each_cons

      text = case only
             when Prism::StringNode then LISTS.first
             when Prism::RegularExpressionNode then scanned(only)
             end
      return text unless text && call.block

      # `scan` gives the string back where it takes a block, as `each_line`
      # does.
      text == LISTS.first ? "each_line" : "#{text}.each"
    end

    # @rbs pattern: Prism::RegularExpressionNode
    #: (Prism::RegularExpressionNode) -> String?
    def scanned(pattern)
      count = MatchValues.groups(pattern.content) unless pattern.extended?
      LISTS[count] if count && (1..count).all? { MatchValues.always?(pattern.content, _1) }
    end
  end
end
