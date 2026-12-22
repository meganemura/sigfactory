# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "facts"

module Sigfactory
  # The names an object answers although no signature can hold them, so that
  # "does not have method" says nothing of them:
  #
  # - Any name, where the class defines `method_missing`, as `SimpleDelegator`,
  #   `OpenStruct`, a class with `delegate_missing_to`, and an app's own
  #   proxies do. What it answers is not read: one that hands some names to
  #   `super` counts as answering all.
  # - A name that a query of the app gives a record: the record that
  #   `Order.select("orders.*, 3 AS extra")` gives answers `extra`. Which
  #   record came from which query is not followed, so the name counts on a
  #   record of any model, and any other name is still refused.
  #
  # Rails defines `method_missing` for its own classes, a record's among
  # them, and RSpec for its examples, to answer names that sigfactory knows.
  # There a name that is not among them is a mistake, so these do not count.
  #
  # It is pure: the facts with the classes of the checked files, the app's
  # texts, and a diagnostic in. It knows Prism and nothing of Steep or files.
  class AnsweredNames
    REFUSED = /\AType `(.+)` does not have method `(.+)`/ #: Regexp
    MISSING = "method_missing" #: String

    # The classes of Ruby's own library whose instances answer any name.
    ANSWERING = %w[Delegator SimpleDelegator OpenStruct].freeze #: Array[String]
    STRUCT = "OpenStruct" #: String

    # The libraries whose method_missing answers names that sigfactory knows.
    KNOWN = /\A(?:rails|railties|active\w+|action\w+|rspec(?:-\w+)*)\z/ #: Regexp

    # The queries that take SQL. A string in one spells the names it gives.
    QUERIES = %i[select reselect from joins find_by_sql].freeze #: Array[Symbol]

    # A string that is a query wherever it stands, the name it gives a value,
    # and all the columns of a table.
    SELECT = /\bselect\b/i #: Regexp
    ALIAS = /\bas\s+["`]?([a-z_]\w*)/i #: Regexp
    WORD = /[a-z_]\w*/i #: Regexp
    ALL = /\b(\w+)["`]?\.\*/ #: Regexp

    # What the checker says of `OpenStruct.new(id: 1)`: the signatures of
    # another library name the class and do not say what `new` takes.
    UNEXPECTED = %w[Ruby::UnexpectedKeywordArgument Ruby::UnexpectedPositionalArgument].freeze #: Array[String]

    # @rbs @facts: ^() -> Facts
    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @namespaces: Hash[String, Facts::Namespace]?
    # @rbs @answers: Hash[[String, bool], bool]
    # @rbs @given: Set[String]?

    # Both are asked for only where a diagnostic needs them: facts gives the
    # facts with the classes of the checked files merged in, and texts every
    # text of the app by its path.
    # @rbs facts: ^() -> Facts
    # @rbs texts: ^() -> Hash[String, String]
    #: (^() -> Facts, ^() -> Hash[String, String]) -> void
    def initialize(facts, texts)
      @facts = facts
      @texts = texts
      @namespaces = nil
      @answers = {}
      @given = nil
    end

    # Whether the diagnostic refuses what the object answers.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answered?(diagnostic)
      return struct?(diagnostic) if UNEXPECTED.include?(diagnostic.id)

      refused = REFUSED.match(diagnostic.message) or return false
      name = refused[2].to_s
      # The object of a type that is several at once is one of them, and the
      # checker does not say which of them it refuses.
      AnsweredNames.split(refused[1].to_s, " | ").all? do |arm|
        AnsweredNames.split(arm, " & ").any? { |part| any?(part) } || given?(arm, name)
      end
    end

    # The parts of a type that stand beside each other, without the
    # parentheses around it.
    # @rbs type: String
    # @rbs by: String
    #: (String, String) -> Array[String]
    def self.split(type, by)
      parts = [""] #: Array[String]
      depth = 0
      type.split(/(#{Regexp.escape(by)}|[\[\](){}])/).each do |piece|
        if piece == by && depth.zero?
          parts << ""
          next
        end
        depth += 1 if piece.match?(/\A[\[({]\z/)
        depth -= 1 if piece.match?(/\A[\])}]\z/)
        parts[-1] = "#{parts.last}#{piece}"
      end
      return parts if parts.size > 1 || !type.start_with?("(") || !type.end_with?(")")

      split(type[1...-1].to_s, by)
    end

    private

    # Whether an object of the type answers any name.
    # @rbs type: String
    #: (String) -> bool
    def any?(type)
      inner = type[/\Asingleton\((.+)\)\z/, 1]
      name = (inner || type).delete_prefix("::").sub(/\[.*\]\z/m, "")
      name.match?(/\A[A-Z]/) && missing?(name, !inner.nil?, [])
    end

    # Whether the class or module, or one it takes methods from, defines
    # method_missing, for itself or for its instances.
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs above: Array[String]
    #: (String, bool, Array[String]) -> bool
    def missing?(name, singleton, above)
      return ANSWERING.include?(name) && !singleton if (namespace = namespaces[name]).nil? || ANSWERING.include?(name)
      return false if above.include?(name)

      key = [name, singleton] #: [String, bool]
      @answers.fetch(key) do
        above += [name]
        own = (namespace.defined_methods + namespace.generated_methods).any? { _1.name == MISSING && _1.singleton == singleton }
        mixed = singleton ? namespace.extends : namespace.includes + namespace.prepends
        superclass = namespace.superclass
        @answers[key] = own || mixed.any? { missing?(_1.delete_prefix("::"), false, above) } ||
                        (!superclass.nil? && missing?(superclass.delete_prefix("::"), singleton, above))
      end
    end

    # The classes and modules whose method_missing counts, by name.
    #: () -> Hash[String, Facts::Namespace]
    def namespaces
      @namespaces ||= begin
        facts = @facts.call
        outside = (facts.outside || []).reject { _1.library.to_s.match?(KNOWN) }.map(&:namespace)
        (outside + facts.namespaces).to_h { [_1.name, _1] }
      end
    end

    # Whether the type is a model's record and a query of the app gives the
    # name to one.
    # @rbs type: String
    # @rbs name: String
    #: (String, String) -> bool
    def given?(type, name) = !@facts.call.model(type.delete_prefix("::")).nil? && given.include?(name.sub(/[=?]\z/, ""))

    # The names that the queries of the app give.
    #: () -> Set[String]
    def given
      @given ||= begin
        found = Set.new #: Set[String]
        @texts.call.each_value { |text| queried(Prism.parse(text).value, found) if SELECT.match?(text) || text.include?("find_by_sql") }
        found
      end
    end

    # @rbs node: Prism::Node
    # @rbs found: Set[String]
    #: (Prism::Node, Set[String]) -> void
    def queried(node, found)
      case node
      when Prism::CallNode then given_in(node.arguments, found) if QUERIES.include?(node.name)
      when Prism::StringNode
        said = node.unescaped.scrub
        said.scan(ALIAS) { found << $1.to_s } if SELECT.match?(said)
      end
      node.compact_child_nodes.each { queried(_1, found) }
    end

    # The names in a query's arguments: each word of its SQL, the new name of
    # a column (`total: :sum`, `column.as("sum")`), and each column of a table
    # that it takes whole.
    # @rbs node: Prism::Node?
    # @rbs found: Set[String]
    #: (Prism::Node?, Set[String]) -> void
    def given_in(node, found)
      case node
      when nil then return
      when Prism::StringNode
        said = node.unescaped.scrub
        said.scan(WORD) { found << $~.to_s }
        said.scan(ALL) { |table,| @facts.call.models.each { |model| model.attributes.each { found << _1.name } if model.table == table } }
      when Prism::AssocNode
        found << node.value.unescaped.to_s if node.value.is_a?(Prism::SymbolNode)
      when Prism::CallNode
        first = node.arguments&.arguments&.first
        found << first.unescaped.to_s if node.name == :as && first.is_a?(Prism::SymbolNode)
      end
      node.compact_child_nodes.each { given_in(_1, found) }
    end

    # Whether the diagnostic refuses what an OpenStruct takes: names with
    # their values, as keywords or in one Hash.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def struct?(diagnostic)
      text = @texts.call[diagnostic.path] || ""
      text.include?(STRUCT) && made?(Prism.parse(text).value, [diagnostic.line, diagnostic.column])
    end

    # Whether the place is the only argument of `OpenStruct.new`, and may be
    # a Hash.
    # @rbs node: Prism::Node
    # @rbs at: [Integer, Integer]
    #: (Prism::Node, [Integer, Integer]) -> bool
    def made?(node, at)
      if node.is_a?(Prism::CallNode) && node.name == :new && node.receiver&.slice&.delete_prefix("::") == STRUCT
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        only = given.first
        if only && given.size == 1 && [only.location.start_line, only.location.start_character_column] == at
          return [Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::ArrayNode, Prism::SplatNode].none? { only.is_a?(_1) }
        end
      end
      node.compact_child_nodes.any? { made?(_1, at) }
    end
  end
end
