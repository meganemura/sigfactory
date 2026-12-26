# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "../parameters"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the same text with `or ` in place of the `||=` of
  # each write of a local that never writes, `note ||= raise("no note")`,
  # out, every line and column kept.
  #
  # The checker gives a local the type of the value that `||=` writes, and
  # leaves the old value out. A `raise` gives no value, so it takes the
  # local for `bot` after such a line and refuses every call on it, right or
  # misspelled. `note or  raise("no note")` does the same in Ruby, and the
  # checker reads on with the old type less nil, so a misspelled name stays
  # refused.
  #
  # Only a write that is a statement of its own changes: `or` binds less
  # than `=` and than an argument's comma. A local with no write before it
  # stays too, since a bare name would then be a call. An instance variable
  # stays, because the checker follows no test of one. And the checker must
  # have found that the call reaches Ruby's own method: a library's class may
  # have a `fail` that returns. It knows Prism and nothing of Steep or files.
  module OrRaise
    # Ruby's own methods that never return, called with no receiver.
    NAMES = %i[raise fail abort exit exit! throw].freeze #: Array[Symbol]

    # The same, as the checker names them.
    KERNEL = NAMES.flat_map { ["::Kernel##{_1}", "::Kernel.#{_1}"] }.freeze #: Array[String]

    # A text that may hold such a write.
    MAY = /\|\|=\s*(?:begin\b|\(|(?:#{Regexp.union(NAMES.map(&:to_s))})(?![\w=:]))/ #: Regexp

    # Whether the checker may have refused the code for such a write.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.refused?(diagnostic) = diagnostic.message.match?(/\bbot\b/)

    # @rbs text: String
    #: (String) -> bool
    def self.may?(text) = text.valid_encoding? && text.match?(MAY)

    # A line that may give a method its name another way than `def`.
    DEFINERS = /\b(?:define_method|define_singleton_method|alias|alias_method|alias_attribute|attr\w*|delegate|def_delegator|def_delegators)\b.*/ #: Regexp

    # The names among NAMES that the text defines, by a def or on the line
    # of a definer: a method of the app's own may return.
    # @rbs text: String
    #: (String) -> Array[Symbol]
    def self.defined_in(text)
      return [] unless text.valid_encoding?

      NAMES.select { |name| text.match?(/(?:\bdef\s+(?:self\s*\.\s*)?|#{DEFINERS}[\s:"'])#{Regexp.escape(name.to_s)}(?![\w=:])/) }
    end

    # The text the checker is to read: calls are what it found in the text,
    # and own the names that a text of the app defines.
    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    # @rbs own: Array[Symbol]
    #: (String, Array[Parameters::Call], Array[Symbol]) -> String
    def self.rewrite(text, calls, own)
      result = Trees.parse(text)
      return text unless result.success?

      # A call has no column, so every call of the name on a line must agree.
      kernel = (NAMES - own).to_h do |name|
        lines = calls.select { _1.name == name.to_s }.group_by(&:line).reject { |_, rows| rows.any? { |row| row.reached.empty? || (row.reached - KERNEL).any? } }.keys
        [name, lines]
      end #: Hash[Symbol, Array[Integer]]
      places = writes(result.value, kernel)
      return text if places.empty?

      # A place counts only where Ruby reads the new text as meant.
      meant = tests(Trees.parse(written(text, places)).value)
      written(text, places.select { meant.include?(_1) })
    end

    # @rbs text: String
    # @rbs places: Array[Integer]
    #: (String, Array[Integer]) -> String
    def self.written(text, places)
      bytes = text.b
      places.each { bytes[_1, 3] = "or " }
      bytes.force_encoding(text.encoding)
    end

    # Where the operator of each such write is, as a byte offset.
    # @rbs root: Prism::Node
    # @rbs names: Hash[Symbol, Array[Integer]]
    #: (Prism::Node, Hash[Symbol, Array[Integer]]) -> Array[Integer]
    def self.writes(root, names)
      found = [] #: Array[Integer]
      queue = [root] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::StatementsNode)

        node.body.each do |statement|
          found << statement.operator_loc.start_offset if statement.is_a?(Prism::LocalVariableOrWriteNode) && never?(statement.value, names)
        end
      end
      found
    end

    # Where the operator of each `or` with a local before it is.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Set[Integer]
    def self.tests(root)
      found = Set.new #: Set[Integer]
      queue = [root] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        found << node.operator_loc.start_offset if node.is_a?(Prism::OrNode) && node.left.is_a?(Prism::LocalVariableReadNode)
      end
      found
    end

    # Whether the value never comes.
    # @rbs node: Prism::Node?
    # @rbs names: Hash[Symbol, Array[Integer]]
    #: (Prism::Node?, Hash[Symbol, Array[Integer]]) -> bool
    def self.never?(node, names)
      case node
      when Prism::CallNode then node.receiver.nil? && (names[node.name] || []).include?((node.message_loc || node.location).start_line)
      when Prism::ParenthesesNode then never?(node.body, names)
      when Prism::StatementsNode then never?(node.body.last, names)
      when Prism::BeginNode then node.rescue_clause.nil? && node.ensure_clause.nil? && never?(node.statements, names)
      else false
      end
    end
  end
end
