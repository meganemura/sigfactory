# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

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
  # stays, because the checker follows no test of one. It knows Prism and
  # nothing of Steep or files.
  module OrRaise
    # Ruby's own methods that never return, called with no receiver.
    NAMES = %i[raise fail abort exit exit! throw].freeze #: Array[Symbol]

    # A text that may hold such a write.
    MAY = /\|\|=\s*(?:begin\b|\(|(?:#{Regexp.union(NAMES.map(&:to_s))})(?![\w=:]))/ #: Regexp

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

    # @rbs text: String
    # @rbs own: Array[Symbol]
    #: (String, Array[Symbol]) -> String
    def self.rewrite(text, own)
      result = Prism.parse(text)
      return text unless result.success?

      places = writes(result.value, NAMES - own)
      return text if places.empty?

      # A place counts only where Ruby reads the new text as meant.
      meant = tests(Prism.parse(written(text, places)).value)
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
    # @rbs names: Array[Symbol]
    #: (Prism::Node, Array[Symbol]) -> Array[Integer]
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
    # @rbs names: Array[Symbol]
    #: (Prism::Node?, Array[Symbol]) -> bool
    def self.never?(node, names)
      case node
      when Prism::CallNode then node.receiver.nil? && names.include?(node.name)
      when Prism::ParenthesesNode then never?(node.body, names)
      when Prism::StatementsNode then never?(node.body.last, names)
      when Prism::BeginNode then node.rescue_clause.nil? && node.ensure_clause.nil? && never?(node.statements, names)
      else false
      end
    end
  end
end
