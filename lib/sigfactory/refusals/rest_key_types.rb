# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../parameters"
require_relative "../trees"

module Sigfactory
  # The refusals of a key that is no Symbol, where a method keeps its `**rest`
  # as a table of its own:
  #
  #     map "--version" => :version
  #     map %w[-v --version] => :version
  #
  # Since Ruby 2.7 a `**rest` takes a key of any class. RBS has no word for the
  # class of such a key, so the checker takes each for a Symbol, and refuses
  # the class body of many a command line tool.
  #
  # Most methods hand their rest on to one with named keywords, as
  # `CSV.foreach(path, "headers" => true)` does, and Ruby raises there. So a
  # refusal goes only where the call reaches a method of the list below, whose
  # body was read: it has no named keyword, and it stores or looks up the keys
  # and hands the rest to nothing. Two more things have to hold for Thor:
  #
  # - the key is a String or a list of them, as its type says, since Thor looks
  #   a key up by its first letters and a nil there breaks every command, and
  # - no positional argument stands beside the key, but a hash written out:
  #   Thor merges the rest with it, so `map "-v", "--version" => :version`
  #   raises.
  #
  # The checker names no method for a call it refused. So `written` gives the
  # text with a Symbol in place of each such key, and the calls the checker
  # finds in that text say which method each one reaches.
  #
  # It is pure: a text, the diagnostics, and the calls the checker found in.
  # It knows Prism and nothing of Steep or files.
  class RestKeyTypes
    TEXT = /(?:::String|::Symbol|\((?:::String \| ::Symbol|::Symbol \| ::String)\))/ #: Regexp
    REFUSED = /\ACannot pass a value of type `(?:#{TEXT}|::Array\[#{TEXT}\])` as an argument of type `::Symbol`\z/ #: Regexp

    # Thor 1 keeps each key as another name of a command.
    KEPT = %w[::Thor.map].freeze #: Array[String]
    NAMES = KEPT.map { _1[/\w+\z/].to_s.to_sym }.freeze #: Array[Symbol]

    # A refused key: the diagnostic, the call it is handed to, and the key.
    Key = Data.define(
      :row, #: Diagnostic
      :call, #: Prism::CallNode
      :node #: Prism::Node
    )

    # @rbs @text: String
    # @rbs @keys: Array[Key]

    # Whether the checker refused a text, or a list of them, where it asks for
    # a Symbol.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = diagnostic.id == "Ruby::ArgumentTypeMismatch" && diagnostic.message.match?(REFUSED)

    # The text of a file, and what the checker refused in it.
    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    #: (String, Array[Diagnostic]) -> void
    def initialize(text, refused)
      @text = text
      rows = refused.select { RestKeyTypes.may?(_1) }.to_h { [[_1.line, _1.column], _1] }
      @keys = rows.empty? ? [] : keys(rows)
    end

    # The text the checker is to read, or nil where no call of a listed name
    # has such a key.
    #: () -> String?
    def written
      return if @keys.empty?

      bytes = @text.b
      @keys.map { _1.node.location }.sort_by { -_1.start_offset }.each { |location| bytes[location.start_offset...location.end_offset] = ":key" }
      bytes.force_encoding(@text.encoding)
    end

    # The refusals of a key that the method keeps, by the calls of the
    # written text.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[Diagnostic]
    def gone(calls)
      # A call has no column, so all of a line with the name must agree.
      reached = calls.group_by { [_1.line, _1.name] }.transform_values { |rows| rows.map(&:reached) }
      @keys.filter_map do |key|
        lines = [key.call.location.start_line, (key.call.message_loc || key.call.location).start_line].uniq
        found = lines.flat_map { reached.fetch([_1, key.call.name.to_s], []) }
        key.row if !found.empty? && found.all? { |names| !names.empty? && (names - KEPT).empty? }
      end
    end

    private

    # Each refused key that a call of a listed name has without braces.
    # @rbs rows: Hash[Array[Integer], Diagnostic]
    #: (Hash[Array[Integer], Diagnostic]) -> Array[Key]
    def keys(rows)
      Trees.nodes(Trees.of(@text).value).flat_map do |node|
        next [] unless node.is_a?(Prism::CallNode) && NAMES.include?(node.name)

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        last = given.last
        next [] unless last.is_a?(Prism::KeywordHashNode) && given.all? { _1.equal?(last) || _1.is_a?(Prism::HashNode) }

        last.elements.filter_map do |pair|
          next unless pair.is_a?(Prism::AssocNode)

          at = pair.key.location
          row = rows[[at.start_line, at.start_character_column]]
          Key.new(row: row, call: node, node: pair.key) if row
        end
      end
    end
  end
end
