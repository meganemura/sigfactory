# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../facts"
require_relative "../signatures"
require_relative "../trees"

module Sigfactory
  # The columns of another table that a query names under the table:
  # `Order.joins(:customer).select(customers: [:email])`. The database takes
  # them only where the query joins the table, and a type cannot say which
  # tables a relation joins, so the signatures take a model's own table
  # alone. Here a refusal of such a call goes, where the calls it is written
  # on join the table and every name in it is a column.
  #
  # `order` takes them with a direction, and there the signatures take the
  # Hash by itself and not in a list, which Rails takes as well:
  # `Order.includes(:customer).order([customers: { name: :asc }])`.
  #
  # Where the join is written elsewhere, in a scope or on a local, the
  # refusal stays: what a relation joined there is not read.
  #
  # It is pure: a diagnostic with its call, the text of a file, and the
  # facts in. It knows Prism and nothing of Steep or files.
  class JoinedTables
    # The queries, with what a table's columns stand as under its name:
    # select takes a list or new names for them, and the others one or a list.
    QUERIES = %w[select group pluck pick order reorder].freeze #: Array[String]

    # The queries that give a direction for each column. They name the tables
    # for the ones that `includes` loads, which are joined for that.
    ORDERS = %i[order reorder].freeze #: Array[Symbol]
    DIRECTIONS = %w[asc desc ASC DESC].freeze #: Array[String]

    # What the checker says of an argument that no overload takes.
    REFUSALS = %w[Ruby::UnresolvedOverloading Ruby::ArgumentTypeMismatch Ruby::UnexpectedKeywordArgument].freeze #: Array[String]

    JOINS = %i[joins left_joins left_outer_joins eager_load].freeze #: Array[Symbol]

    # The calls that keep what a query joined before them. `unscope`, `only`,
    # and a scope of the app may not.
    KEEPS = %i[where not rewhere order reorder distinct limit offset group having select reselect readonly lock includes preload references].freeze #: Array[Symbol]

    # The one form of SQL that is read: joins one after the other, each of a
    # table under its own name, on comparisons of columns and numbers. The
    # whole text has the form, or what looks like a join in it may stand in a
    # comment, a value, a quoted name, or a query of its own.
    NAME = /\w+|"\w+"|`\w+`/ #: Regexp
    TERM = /(?:#{NAME})(?:\.(?:#{NAME})){0,2}/ #: Regexp
    COMPARED = /#{TERM}\s*(?:=|<>|!=|<=|>=|<|>)\s*#{TERM}/ #: Regexp
    CONDITION = /#{COMPARED}(?:\s+(?:AND|OR)\s+#{COMPARED})*/i #: Regexp
    JOIN = /(?:(?:INNER|(?:LEFT|RIGHT|FULL)(?:\s+OUTER)?)\s+)?JOIN\s+(?:#{NAME})\s+ON(?:\s+#{CONDITION}|\s*\(\s*#{CONDITION}\s*\))/i #: Regexp
    JOINED = /\A\s*#{JOIN}(?:\s+#{JOIN})*\s*\z/i #: Regexp
    TABLE = /\bJOIN\s+["`]?(\w+)["`]?\s+ON\b/i #: Regexp

    # @rbs @facts: Facts
    # @rbs @text: ^(String) -> String?
    # @rbs @programs: Hash[String, Prism::Node]

    # text gives the text of a file by its path from the root.
    # @rbs facts: Facts
    # @rbs &text: (String) -> String?
    #: (Facts) { (String) -> String? } -> void
    def initialize(facts, &text)
      @facts = facts
      @text = text
      @programs = {}
    end

    # Whether the diagnostic refuses a call only for the columns of a table
    # that the query joins.
    # @rbs diagnostic: Diagnostic
    # @rbs call: (Call | Read)?
    #: (Diagnostic, (Call | Read)?) -> bool
    def taken?(diagnostic, call)
      return false unless call.is_a?(Call) && QUERIES.include?(call.method) && REFUSALS.include?(diagnostic.id)

      model, = Diagnosis.receiver_of(call.receiver, @facts)
      key = call.arguments.find(&:keyword) || call.arguments.lazy.flat_map(&:inside).find(&:keyword)
      return false unless model && key

      program = @programs[diagnostic.path] ||= Trees.parse(@text.call(diagnostic.path) || "").value
      node = call_at(program, call.method, key.at) or return false
      (node.arguments&.arguments || []).all? { argument?(node, _1, model) }
    end

    private

    # The innermost call of the method whose arguments hold the place.
    # @rbs node: Prism::Node
    # @rbs method: String
    # @rbs at: [Integer, Integer]
    #: (Prism::Node, String, [Integer, Integer]) -> Prism::CallNode?
    def call_at(node, method, at)
      inner = node.compact_child_nodes.lazy.filter_map { call_at(_1, method, at) }.first
      return inner if inner

      given = node.arguments&.location if node.is_a?(Prism::CallNode) && node.name.to_s == method
      return unless given

      starts = [given.start_line, given.start_character_column]
      ends = [given.end_line, given.end_character_column]
      _ = node if (starts <=> at).to_i <= 0 && (at <=> ends).to_i.negative?
    end

    # Whether the database takes the argument: a column, SQL, a list of
    # these, or a Hash of them. Any other expression is not read.
    # @rbs query: Prism::CallNode
    # @rbs node: Prism::Node
    # @rbs model: Facts::Model
    #: (Prism::CallNode, Prism::Node, Facts::Model) -> bool
    def argument?(query, node, model)
      case node
      when Prism::SymbolNode then column?(model, node)
      when Prism::StringNode then true
      when Prism::ArrayNode then node.elements.all? { !_1.is_a?(Prism::ArrayNode) && argument?(query, _1, model) }
      when Prism::HashNode, Prism::KeywordHashNode
        node.elements.all? do |pair|
          next false unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

          table = key.unescaped.to_s
          next query.name == :select && name?(pair.value) if model.table != table && !ORDERS.include?(query.name) && column?(model, key)
          next column?(model, key) if ORDERS.include?(query.name) && direction?(pair.value)

          # Two associations can join one table for two models.
          held = table == model.table ? [model] : joined(query.receiver, model, ORDERS.include?(query.name)).filter_map { |name, one| one if name == table }
          held.any? && held.all? { columns?(query, _1, pair.value) }
        end
      else false
      end
    end

    # Whether the value is what the query takes under a table's name.
    # @rbs query: Prism::CallNode
    # @rbs holder: Facts::Model
    # @rbs value: Prism::Node
    #: (Prism::CallNode, Facts::Model, Prism::Node) -> bool
    def columns?(query, holder, value)
      return value.is_a?(Prism::HashNode) && value.elements.any? && value.elements.all? { _1.is_a?(Prism::AssocNode) && column?(holder, _1.key) && direction?(_1.value) } if ORDERS.include?(query.name)
      return value.elements.any? && value.elements.all? { column?(holder, _1) } if value.is_a?(Prism::ArrayNode)
      return column?(holder, value) unless query.name == :select

      value.is_a?(Prism::HashNode) && value.elements.all? { _1.is_a?(Prism::AssocNode) && column?(holder, _1.key) && name?(_1.value) }
    end

    # Whether the node names a column of the model, or an alias it has: a
    # class above or below it on the same table may have others.
    # @rbs model: Facts::Model
    # @rbs node: Prism::Node
    #: (Facts::Model, Prism::Node) -> bool
    def column?(model, node)
      return false unless name?(node)

      name = (_ = node).unescaped.to_s
      Signatures.queried(model).any? { _1.name == name }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def name?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def direction?(node) = name?(node) && DIRECTIONS.include?((_ = node).unescaped.to_s)

    # The tables that the calls a query is written on join, each with the
    # model whose columns it gives. With loaded, `includes` counts as a join.
    # @rbs node: Prism::Node?
    # @rbs model: Facts::Model
    # @rbs loaded: bool
    #: (Prism::Node?, Facts::Model, bool) -> Array[[String, Facts::Model]]
    def joined(node, model, loaded)
      return [] unless node.is_a?(Prism::CallNode)
      return (node.arguments&.arguments || []).flat_map { reached(_1, model) } + joined(node.receiver, model, loaded) if JOINS.include?(node.name) || (loaded && node.name == :includes)

      KEEPS.include?(node.name) ? joined(node.receiver, model, loaded) : []
    end

    # The tables that an argument of a join brings: of an association, of
    # each one in a list, of one and the ones under it, or named after JOIN
    # in SQL with no name of its own given to it. SQL joins a table and no
    # model, so of its table only the columns count, and no alias.
    # @rbs node: Prism::Node
    # @rbs model: Facts::Model
    #: (Prism::Node, Facts::Model) -> Array[[String, Facts::Model]]
    def reached(node, model)
      case node
      when Prism::SymbolNode then [associated(model, node)].compact.map { [_1.table, _1] }
      when Prism::ArrayNode then node.elements.flat_map { reached(_1, model) }
      when Prism::StringNode
        sql = node.unescaped.scrub
        return [] unless sql.match?(JOINED)

        sql.scan(TABLE).flat_map { |table,| @facts.models.select { _1.table == table }.map { [_1.table, _1.with(aliases: {})] } }
      when Prism::HashNode, Prism::KeywordHashNode
        node.elements.flat_map do |pair| #$ [String, Facts::Model]
          next [] unless pair.is_a?(Prism::AssocNode) && (one = associated(model, pair.key))

          [[one.table, one], *reached(pair.value, one)]
        end
      else []
      end
    end

    # @rbs model: Facts::Model
    # @rbs node: Prism::Node
    #: (Facts::Model, Prism::Node) -> Facts::Model?
    def associated(model, node)
      return unless node.is_a?(Prism::SymbolNode)

      model.associations.find { _1.name == node.unescaped }&.model&.then { @facts.model(_1) }
    end
  end
end
