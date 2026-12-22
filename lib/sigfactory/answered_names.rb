# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "facts"
require_relative "signatures"

module Sigfactory
  # The names an object answers although no signature can hold them, so that
  # "does not have method" says nothing of them:
  #
  # - Any name, where the app's own class defines `method_missing`, or it is
  #   an `OpenStruct`. What the method answers is not read: one that hands
  #   some names to `super` counts as answering all.
  # - Where the class sends what it lacks to another object, as
  #   `SimpleDelegator` and `delegate_missing_to` do, any name that some
  #   class is known to have. Which object it holds is not followed, but a
  #   name that nothing has is a mistake whatever it holds.
  # - On a record, a name that the query it came from gives it:
  #   `Order.select("orders.*, 3 AS extra")` gives `extra`. Where the text
  #   does not show the query, a name that some query of the model gives.
  #
  # A library's own `method_missing` does not count: Rails, RSpec, and most
  # gems answer a few names there and refuse the rest.
  #
  # It is pure: the facts with the classes of the checked files, the app's
  # texts, and a diagnostic in. It knows Prism and nothing of Steep or files.
  class AnsweredNames
    REFUSED = /\AType `(.+)` does not have method `(.+)`/ #: Regexp
    MISSING = "method_missing" #: String

    # The classes of Ruby's own library that send what they lack to the
    # object they hold, and the one whose instances answer any name.
    HOLDERS = %w[Delegator SimpleDelegator].freeze #: Array[String]
    STRUCT = "OpenStruct" #: String

    # The queries that take SQL. A string in one spells the names it gives.
    QUERIES = %i[select reselect from joins find_by_sql].freeze #: Array[Symbol]

    # A string that is a query wherever it stands, the name it gives a value,
    # and all the columns of a table.
    SELECT = /\bselect\b/i #: Regexp
    ALIAS = /\bas\s+["`]?([a-z_]\w*)/i #: Regexp
    WORD = /[a-z_]\w*/i #: Regexp
    ALL = /\b(\w+)["`]?\.\*/ #: Regexp

    # The calls that give the records of the query they are written on, or
    # the query itself, with the columns it had.
    KEEPS = %i[all where not rewhere order reorder distinct limit offset group having readonly lock includes preload eager_load references left_joins left_outer_joins
               first first! last last! take take! find find_by find_by! to_a load].freeze #: Array[Symbol]

    # The calls whose block takes each record of what they are written on.
    EACH = %i[each map flat_map filter_map select reject find detect each_with_index sort_by min_by max_by sum group_by index_by any? all? none? find_each].freeze #: Array[Symbol]

    # What the checker says of `OpenStruct.new(id: 1)`: the signatures of
    # another library name the class and do not say what `new` takes.
    UNEXPECTED = %w[Ruby::UnexpectedKeywordArgument Ruby::UnexpectedPositionalArgument].freeze #: Array[String]

    # In place of a model, for a query whose model the text does not show.
    ANY = "*" #: String

    # @rbs @facts: ^() -> Facts
    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @declared: ^(String) -> bool
    # @rbs @namespaces: Hash[String, Facts::Namespace]?
    # @rbs @names: Set[String]?
    # @rbs @answers: Hash[[String, bool], Symbol?]
    # @rbs @given: Hash[String, Set[String]]?
    # @rbs @programs: Hash[String, Prism::Node]

    # Each is asked for only where a diagnostic needs it: facts gives the
    # facts with the classes of the checked files merged in, texts every text
    # of the app by its path, and the block whether a signature declares a
    # method of the name on any class.
    # @rbs facts: ^() -> Facts
    # @rbs texts: ^() -> Hash[String, String]
    # @rbs &declared: (String) -> bool
    #: (^() -> Facts, ^() -> Hash[String, String]) { (String) -> bool } -> void
    def initialize(facts, texts, &declared)
      @facts = facts
      @texts = texts
      @declared = declared
      @namespaces = nil
      @names = nil
      @answers = {}
      @given = nil
      @programs = {}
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
        AnsweredNames.split(arm, " & ").any? { |part| answers?(part, name) } || given?(diagnostic, arm, name)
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

    # Whether an object of the type answers the name through a
    # method_missing.
    # @rbs type: String
    # @rbs name: String
    #: (String, String) -> bool
    def answers?(type, name)
      inner = type[/\Asingleton\((.+)\)\z/, 1]
      owner = (inner || type).delete_prefix("::").sub(/\[.*\]\z/m, "")
      return false unless owner.match?(/\A[A-Z]/)

      kind = missing(owner, !inner.nil?, [])
      kind == :any || (kind == :held && known?(name))
    end

    # What the method_missing of a class or module, or of one it takes
    # methods from, answers, for itself or for its instances: any name, or
    # the names of the object it holds.
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs above: Array[String]
    #: (String, bool, Array[String]) -> Symbol?
    def missing(name, singleton, above)
      return (:any if name == STRUCT) || (:held if HOLDERS.include?(name)) unless singleton || !(HOLDERS + [STRUCT]).include?(name)
      return if (namespace = namespaces[name]).nil? || above.include?(name)

      key = [name, singleton] #: [String, bool]
      @answers.fetch(key) do
        above += [name]
        mixed = singleton ? namespace.extends : namespace.includes + namespace.prepends
        from = mixed.map { missing(_1.delete_prefix("::"), false, above) }
        from.unshift(:any) if namespace.defined_methods.any? { _1.name == MISSING && _1.singleton == singleton }
        # What delegate_missing_to writes is a method that Rails made.
        from << :held if namespace.generated_methods.any? { _1.name == MISSING && _1.singleton == singleton }
        superclass = namespace.superclass
        from << missing(superclass.delete_prefix("::"), singleton, above) if superclass
        @answers[key] = from.compact.min
      end
    end

    # The app's classes and modules by name, and the ones of a library with
    # the methods that the app gives them.
    #: () -> Hash[String, Facts::Namespace]
    def namespaces
      @namespaces ||= begin
        facts = @facts.call
        outside = (facts.outside || []).map { |row| row.namespace.with(defined_methods: row.app_methods, generated_methods: []) }
        (outside + facts.namespaces).to_h { [_1.name, _1] }
      end
    end

    # Whether some class is known to have a method of the name: a signature
    # declares it, the booted app holds it, a model has a column or an
    # association that gives it, or a query of the app gives it.
    # @rbs name: String
    #: (String) -> bool
    def known?(name)
      bare = name.sub(/[=?!]\z/, "")
      @declared.call(name) || names.include?(name) || names.include?(bare) || given.key?(bare)
    end

    #: () -> Set[String]
    def names
      @names ||= begin
        facts = @facts.call
        found = Set.new #: Set[String]
        (facts.namespaces + (facts.outside || []).map(&:namespace)).each { |one| (one.defined_methods + one.generated_methods).each { found << _1.name } }
        facts.models.each do |model|
          Signatures.queried(model).each { found << _1.name }
          model.virtual_attributes.each { found << _1.name }
          model.associations.each { found << _1.name }
        end
        found
      end
    end

    # Whether the type is a model's record, and the query it came from gives
    # it the name.
    # @rbs diagnostic: Diagnostic
    # @rbs type: String
    # @rbs name: String
    #: (Diagnostic, String, String) -> bool
    def given?(diagnostic, type, name)
      model = @facts.call.model(type.delete_prefix("::")) or return false
      written = name
      name = name.sub(/[=?]\z/, "")
      models = given[name] or return false
      return false unless models.include?(ANY) || models.any? { related?(_1, model.name) }

      at = [diagnostic.line, diagnostic.column] #: [Integer, Integer]
      found = called(program(diagnostic.path), written.to_sym, at, [])
      found.nil? || source(found.first&.receiver, found.last, name) != :no
    end

    # Whether one of the two classes descends from the other: a query of one
    # can give the records of both.
    # @rbs one: String
    # @rbs other: String
    #: (String, String) -> bool
    def related?(one, other) = above(one).include?(other) || above(other).include?(one)

    # @rbs name: String
    #: (String) -> Array[String]
    def above(name)
      found = [name]
      while (superclass = namespaces[found.last.to_s]&.superclass&.delete_prefix("::")) && !found.include?(superclass)
        found << superclass
      end
      found
    end

    # @rbs path: String
    #: (String) -> Prism::Node
    def program(path) = @programs[path] ||= Prism.parse(@texts.call[path] || "").value

    # The refused call, with the nodes around it from the nearest def or class
    # in. The checker points at the name of a call, and at the start of one
    # with `&.`.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    # @rbs at: [Integer, Integer]
    # @rbs around: Array[Prism::Node]
    #: (Prism::Node, Symbol, [Integer, Integer], Array[Prism::Node]) -> [Prism::CallNode, Array[Prism::Node]]?
    def called(node, name, at, around)
      if node.is_a?(Prism::CallNode) && node.name == name && (place = node.safe_navigation? ? node.location : node.message_loc)
        return [node, around] if [place.start_line, place.start_character_column] == at
      end

      around = around.take(0) if [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode].any? { node.is_a?(_1) }
      node.compact_child_nodes.lazy.filter_map { called(_1, name, at, around + [node]) }.first
    end

    # Whether the query that a value comes from gives its records the name:
    # :yes, :no, or nil where the text does not show the query. around are
    # the nodes that the value stands in.
    # @rbs node: Prism::Node?
    # @rbs around: Array[Prism::Node]
    # @rbs name: String
    # @rbs seen: Array[Symbol]
    #: (Prism::Node?, Array[Prism::Node], String, ?Array[Symbol]) -> Symbol?
    def source(node, around, name, seen = [])
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode then :no if @facts.call.model(node.slice.delete_prefix("::"))
      when Prism::ParenthesesNode
        only = node.body
        source(only.body.first, around, name, seen) if only.is_a?(Prism::StatementsNode) && only.body.size == 1
      when Prism::LocalVariableReadNode
        source_of_local(node.name, around, name, seen + [node.name]) unless seen.include?(node.name)
      when Prism::CallNode
        if QUERIES.include?(node.name) && node.block.nil?
          spelled = Set.new #: Set[String]
          given_in(node.arguments, spelled)
          return :yes if spelled.include?(name)

          source(node.receiver, around, name, seen) if literal?(node.arguments)
        elsif KEEPS.include?(node.name)
          source(node.receiver, around, name, seen)
        end
      end
    end

    # The same of a local: of its one write in the def, or of what a call
    # hands to its block.
    # @rbs local: Symbol
    # @rbs around: Array[Prism::Node]
    # @rbs name: String
    # @rbs seen: Array[Symbol]
    #: (Symbol, Array[Prism::Node], String, Array[Symbol]) -> Symbol?
    def source_of_local(local, around, name, seen)
      around.each_with_index.reverse_each do |block, index|
        next unless block.is_a?(Prism::BlockNode) && block.locals.include?(local)

        call = around[index - 1]
        parameters = block.parameters
        first = parameters.parameters&.requireds&.first if parameters.is_a?(Prism::BlockParametersNode)
        return unless call.is_a?(Prism::CallNode) && EACH.include?(call.name) && first.is_a?(Prism::RequiredParameterNode) && first.name == local && writes(block, local).empty?

        return source(call.receiver, around.first(index - 1), name, seen)
      end
      scope = around.first or return
      written = writes(scope, local)
      only = written.first
      return unless written.size == 1 && only.is_a?(Prism::LocalVariableWriteNode) && !parameter?(scope, local)

      source(only.value, around, name, seen)
    end

    # Each node that writes the local.
    # @rbs node: Prism::Node
    # @rbs local: Symbol
    #: (Prism::Node, Symbol) -> Array[Prism::Node]
    def writes(node, local)
      found = node.compact_child_nodes.flat_map { writes(_1, local) }
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
        found.unshift(node) if node.name == local
      end
      found
    end

    # @rbs scope: Prism::Node
    # @rbs local: Symbol
    #: (Prism::Node, Symbol) -> bool
    def parameter?(scope, local) = scope.is_a?(Prism::DefNode) && scope.parameters&.slice.to_s.match?(/\b#{Regexp.escape(local.to_s)}\b/)

    # Whether the arguments of a query are all in the text, so that it gives
    # no name but the ones they spell.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def literal?(node)
      case node
      when nil, Prism::SymbolNode, Prism::StringNode then true
      when Prism::ArgumentsNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode then node.compact_child_nodes.all? { literal?(_1) }
      else false
      end
    end

    # The names that the queries of the app give, each with the models whose
    # query gives it.
    #: () -> Hash[String, Set[String]]
    def given
      @given ||= begin
        found = {} #: Hash[String, Set[String]]
        @texts.call.each { |path, text| queried(program(path), nil, found) if SELECT.match?(text) || text.include?("find_by_sql") }
        found
      end
    end

    # owner is the class the node stands in, as written.
    # @rbs node: Prism::Node
    # @rbs owner: String?
    # @rbs found: Hash[String, Set[String]]
    #: (Prism::Node, String?, Hash[String, Set[String]]) -> void
    def queried(node, owner, found)
      spelled = Set.new #: Set[String]
      from = ANY
      case node
      when Prism::ClassNode then owner = [owner, node.constant_path.slice.delete_prefix("::")].compact.join("::")
      when Prism::ModuleNode then owner = [owner, node.constant_path.slice.delete_prefix("::")].compact.join("::")
      when Prism::CallNode
        if QUERIES.include?(node.name)
          given_in(node.arguments, spelled)
          from = model_of(node, owner)
        end
      when Prism::StringNode
        said = node.unescaped.scrub
        said.scan(ALIAS) { spelled << $1.to_s } if SELECT.match?(said)
      end
      spelled.each { (found[_1] ||= Set.new) << from }
      node.compact_child_nodes.each { queried(_1, owner, found) }
    end

    # The model that a query starts from: the constant at the start of its
    # calls, or the class it stands in.
    # @rbs node: Prism::CallNode
    # @rbs owner: String?
    #: (Prism::CallNode, String?) -> String
    def model_of(node, owner)
      # A name with no receiver that is no query may give any model's, as
      # `orders` does in Customer.
      start = start_of(node)
      facts = @facts.call
      case start
      when nil, Prism::SelfNode then written = owner
      when Prism::ConstantReadNode, Prism::ConstantPathNode then written = start.slice.delete_prefix("::")
      end
      written && facts.model(written) ? written : ANY
    end

    # What the queries at the start of a call are written on.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def start_of(node)
      return node unless node.is_a?(Prism::CallNode) && (QUERIES.include?(node.name) || KEEPS.include?(node.name))

      start_of(node.receiver)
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
