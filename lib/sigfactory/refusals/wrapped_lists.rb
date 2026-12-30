# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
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
  # It is pure: a text, the calls the checker found in it, and the diagnostics
  # in. It knows Prism and nothing of Steep or files.
  class WrappedLists
    # What the checker says of an element, of a block that takes one, of a
    # value that goes to the list, and of a write into the list (`ids[0] = 1`).
    SPEAKS = /`(?:[^`]*[^`\w:])?bot(?:[^`\w][^`]*)?`|\ACannot find compatible overloading of method `[^`]*` of type `\[\]`/ #: Regexp

    WRAPS = :Array #: Symbol
    REACHED = "::Kernel#Array" #: String

    # @rbs @text: String
    # @rbs @places: Array[Prism::Location]

    # Whether the diagnostic may be one of these, by its words alone.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.speaks?(diagnostic) = SPEAKS.match?(diagnostic.message)

    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> void
    def initialize(text, calls)
      @text = text
      # A call has no column, so every `Array()` of a line must agree. An
      # `Array` that the app defines is none.
      untyped = calls.select { _1.name == WRAPS.to_s && _1.receiver.nil? }.group_by(&:line).select do |_, found|
        found.all? { |call| call.reached == [REACHED] && call.spread.nil? && call.arguments.map(&:last) == ["untyped"] }
      end
      @places = [] #: Array[Prism::Location]
      waiting = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && node.name == WRAPS && node.receiver.nil? && node.closing == ")" && node.block.nil?

        @places << node.location if untyped.key?(node.location.start_line)
      end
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
