# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "../parameters"
require_relative "../trees"

module Sigfactory
  # The refusals of a call on an element of `Array(value)` where value is
  # untyped:
  #
  #     ids = Array(params[:ids])
  #     ids.each { |id| puts id.upcase }
  #
  # The checker takes the first overload that fits, the one that makes `[]` of
  # nil, so the elements have the type `bot`, which no object has, and it
  # refuses every call on them, a right one and a misspelled one alike. The
  # elements are as untyped as the value. `written` puts `[*(value)]` in place
  # of each such call, the same list in Ruby, which the checker takes for one
  # of untyped elements, and it says what is left of its refusals of a `bot`.
  #
  # A misspelled call on the list itself, on an element of an `Array(order)`,
  # or on any other value stays refused. So does every call on what `raise`
  # gives, which is a `bot` too.
  #
  # The rounds of body inference read `[*    value]` in place of the lists that
  # are still of an untyped value once the types have settled (in_place), since
  # no type stands on a list whose elements are `bot`.
  #
  # It is pure: a text, the calls the checker found in it, and the diagnostics
  # in. It knows Prism and nothing of Steep or files.
  class WrappedLists
    # What the checker says of an element, of a block that takes one, and of a
    # value that goes to the list.
    SPEAKS = /`(?:[^`]*[^`\w:])?bot(?:[^`\w][^`]*)?`/ #: Regexp

    WRAPS = :Array #: Symbol
    REACHED = "::Kernel#Array" #: String

    # What in_place writes, up to the bracket that ends it.
    IN_PLACE = /\[\*    ((?:[^\[\]]|(\[(?:[^\[\]]|\g<2>)*\]))*)\]/ #: Regexp

    # @rbs @text: String
    # @rbs @places: Array[Prism::Location]

    # Whether the diagnostic may be one of these, by its words alone.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.speaks?(diagnostic) = SPEAKS.match?(diagnostic.message)

    # The lines of each file on which every `Array()` is Ruby's own and takes
    # one untyped value. A call has no column, so every one of a line must
    # agree. An `Array` that the app defines is none.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Hash[String, Set[Integer]]
    def self.untyped(calls)
      lines = {} #: Hash[String, Set[Integer]]
      calls.select { _1.name == WRAPS.to_s && _1.receiver.nil? }.group_by { [_1.path, _1.line] }.each_value do |each|
        next unless each.all? { |call| call.reached == [REACHED] && call.spread.nil? && call.arguments.map(&:last) == ["untyped"] }

        (lines[each.first&.path.to_s] ||= Set.new) << each.first&.line.to_i
      end
      lines
    end

    # The text with the same list in the place of each `Array()` on the lines,
    # every line and column kept, for the rounds alone.
    # @rbs text: String
    # @rbs lines: Set[Integer]
    #: (String, Set[Integer]) -> String
    def self.in_place(text, lines)
      bytes = text.b
      in_calls(text, lines).each do |node|
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        next unless given.size == 1 && !given.first.is_a?(Prism::KeywordHashNode) && !given.first.is_a?(Prism::SplatNode)

        bytes[node.location.start_offset, WRAPS.size + 1] = "[*    "
        bytes[node.location.end_offset - 1, 1] = "]"
      end
      written = bytes.force_encoding(text.encoding)
      Prism.parse_success?(written) ? written : text
    end

    # A piece of such a text as the app wrote it, for a reason.
    # @rbs source: String
    #: (String) -> String
    def self.unwritten(source)
      source = source.sub(IN_PLACE) { "Array(#{Regexp.last_match(1)})" } while source.match?(IN_PLACE)
      source
    end

    # The calls of `Array()` with parentheses on the lines.
    # @rbs text: String
    # @rbs lines: Set[Integer]
    #: (String, Set[Integer]) -> Array[Prism::CallNode]
    def self.in_calls(text, lines)
      found = [] #: Array[Prism::CallNode]
      waiting = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && node.name == WRAPS && node.receiver.nil? && node.closing == ")" && node.block.nil?

        found << node if lines.include?(node.location.start_line)
      end
      found
    end

    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> void
    def initialize(text, calls)
      @text = text
      # One text, whatever path the calls give for it.
      lines = WrappedLists.untyped(calls).values.reduce(Set.new) { |all, each| all | each } #: Set[Integer]
      @places = WrappedLists.in_calls(text, lines).map(&:location)
    end

    # The text the checker is to read, or nil where it holds no such list.
    #: () -> String?
    def written
      return if @places.empty?

      bytes = @text.b
      edits = @places.flat_map { [[_1.start_offset, WRAPS.size, "[*"], [_1.end_offset, 0, "]"]] } #: Array[[Integer, Integer, String]]
      edits.sort_by { |at, size, _| [-at, size] }.each { |at, size, text| bytes[at, size] = text }
      text = bytes.force_encoding(@text.encoding)
      text if Prism.parse_success?(text)
    end

    # The refusals of a `bot` that the checker takes back once it reads that
    # text: before is what it said of the file, and after of the written text.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def gone(before, after)
      left = after.to_set { [_1.line, _1.column, _1.id] }
      before.select { WrappedLists.speaks?(_1) && !left.include?([_1.line, moved(_1.line, _1.column), _1.id]) }
    end

    private

    # Where a column of the text stands in the written one.
    # @rbs line: Integer
    # @rbs column: Integer
    #: (Integer, Integer) -> Integer
    def moved(line, column)
      opened = @places.count { _1.start_line == line && _1.start_character_column < column }
      closed = @places.count { _1.end_line == line && _1.end_character_column <= column }
      column - (opened * (WRAPS.size - 2)) + closed
    end
  end
end
