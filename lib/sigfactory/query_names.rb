# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # The names a query of the app may give a record that its table does not
  # have, as `select("orders.*, 3 AS extra")` gives `extra`. Whoever reports
  # a missing name asks it first, so where the text does not show the whole
  # of what a query selects, the answer is ANY, and nothing is reported.
  #
  # It is pure: Ruby texts and the facts in, names out. It
  # knows Prism and nothing of Rails, Steep, or files.
  class QueryNames
    # Stands for any name, and in a name for any part of it.
    ANY = "*" #: String

    # The calls that take SQL or name what a query gives.
    QUERIES = %i[select reselect from joins left_joins left_outer_joins find_by_sql select_all pluck as].freeze #: Array[Symbol]

    # Those whose arguments alone decide the names, so each argument must be
    # shown. The SQL that `from` takes has a SELECT, which is read wherever
    # it is written.
    NAMING = %i[select reselect find_by_sql as].freeze #: Array[Symbol]

    # The calls that give the names of their receiver again.
    SAME = %i[freeze strip squish chomp to_s to_sym to_a uniq compact flatten dup].freeze #: Array[Symbol]

    # What may be called on a local without changing the names it holds.
    READS = [*SAME, :map, :flat_map, :each, :join, :size, :any?, :empty?, :blank?, :present?].freeze #: Array[Symbol]

    # What adds names to a list.
    ADDS = %i[<< push append].freeze #: Array[Symbol]

    # An item of a select list that gives its column a name beside an
    # expression: `#{sum} AS total`, `#{table}.id`.
    NAMED = /\bas\s+\0?\w[\w\0]*\s*\z|\A\s*[\w\0]+\.\w+\s*\z/i #: Regexp

    # What may hide where an item of SQL ends: a comment, an escape, and
    # PostgreSQL's quotes of dollars.
    HIDES = %r{--|/\*|[#\\$]} #: Regexp

    # A quoted value, a comma or a parenthesis in it included, and a quoted name.
    QUOTED = /'[^'\0]*'|"[^"\0]*"|`[^`\0]*`/ #: Regexp

    # @rbs texts: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Facts) -> Set[String]
    def self.of(texts, facts) = new(texts, facts).names

    # @rbs!
    #   type scope = Prism::ProgramNode | Prism::DefNode | Prism::BlockNode | Prism::LambdaNode

    # @rbs @texts: Array[String]
    # @rbs @columns: Hash[String, Array[String]]
    # @rbs @constants: Hash[Symbol, Array[Prism::Node]]
    # @rbs @pieces: Set[Prism::Node]

    # @rbs texts: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Facts) -> void
    def initialize(texts, facts)
      @texts = texts
      @columns = facts.models.group_by(&:table).transform_values { |models| models.flat_map(&:attributes).map(&:name).uniq }
      @constants = {}
      # A text over several lines (`"a" \` and `"b"`) is one node of several,
      # and a piece alone would end in the middle of an item.
      @pieces = Set.new.compare_by_identity
    end

    #: () -> Set[String]
    def names
      words = Set.new #: Set[String]
      @texts.each do |text|
        next unless text.match?(/select|\bas\b|from|joins|pluck|find_by_sql/i)

        rest = [[Trees.parse(text).value, []]] #: Array[[Prism::Node, Array[scope]]]
        while (node, scopes = rest.shift)
          case node
          when Prism::ProgramNode, Prism::DefNode, Prism::BlockNode, Prism::LambdaNode then scopes = [node, *scopes]
          when Prism::CallNode then words.merge(queried(node, scopes))
          when Prism::StringNode, Prism::InterpolatedStringNode
            @pieces.merge(node.parts) if node.is_a?(Prism::InterpolatedStringNode)
            words.merge(literal(node, list: false)) if marked(node).match?(/\bAS\s|\bSELECT\b.*\bFROM\b/m)
          end
          node.compact_child_nodes.each { rest << [_1, scopes] }
        end
      end
      words
    end

    private

    # @rbs call: Prism::CallNode
    # @rbs scopes: Array[scope]
    #: (Prism::CallNode, Array[scope]) -> Array[String]
    def queried(call, scopes)
      arguments = QUERIES.include?(call.name) ? call.arguments : nil
      return [] unless arguments

      names = [] #: Array[String]
      arguments.breadth_first_search { |inner| names.concat(literal(inner, list: false)) && false }
      arguments.arguments.each { names.concat(given(_1, scopes, call.name != :find_by_sql, [])) } if NAMING.include?(call.name)
      names
    end

    # The names that an argument of NAMING may give: what the text shows,
    # or ANY. list says that a text there is a list of columns, and no SQL.
    # It lists what it can read, so a form it does not know is ANY.
    # @rbs node: Prism::Node?
    # @rbs scopes: Array[scope]
    # @rbs list: bool
    # @rbs seen: Array[Symbol]
    #: (Prism::Node?, Array[scope], bool, Array[Symbol]) -> Array[String]
    def given(node, scopes, list, seen)
      case node
      when nil, Prism::NilNode, Prism::IntegerNode, Prism::TrueNode, Prism::FalseNode then []
      when Prism::StringNode, Prism::SymbolNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then literal(node, list: list)
      # In the list find_by_sql takes, what follows the SQL is a value.
      when Prism::ArrayNode then every(list ? node.elements : node.elements.first(1), scopes, list, seen)
      when Prism::HashNode, Prism::KeywordHashNode then every(node.elements, scopes, list, seen)
      when Prism::AssocNode then every([node.key, node.value], scopes, list, seen)
      when Prism::SplatNode then node.expression ? given(node.expression, scopes, list, seen) : [ANY]
      when Prism::ParenthesesNode then given(node.body, scopes, list, seen)
      when Prism::StatementsNode then given(node.body.last, scopes, list, seen)
      when Prism::ElseNode then given(node.statements, scopes, list, seen)
      when Prism::IfNode then every([node.statements, node.subsequent], scopes, list, seen)
      when Prism::OrNode, Prism::AndNode then every([node.left, node.right], scopes, list, seen)
      when Prism::LocalVariableReadNode then local(node.name, scopes, list, seen)
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        name = node.name
        return [ANY] if name.nil? || seen.include?(name)

        values = constant(name)
        values.empty? ? [ANY] : values.flat_map { |value| given(value, [], list, [*seen, name]) }
      when Prism::CallNode then called(node, scopes, list, seen)
      else [ANY]
      end
    end

    # @rbs nodes: Array[Prism::Node?]
    # @rbs scopes: Array[scope]
    # @rbs list: bool
    # @rbs seen: Array[Symbol]
    #: (Array[Prism::Node?], Array[scope], bool, Array[Symbol]) -> Array[String]
    def every(nodes, scopes, list, seen) = nodes.flat_map { given(_1, scopes, list, seen) }

    # @rbs node: Prism::CallNode
    # @rbs scopes: Array[scope]
    # @rbs list: bool
    # @rbs seen: Array[Symbol]
    #: (Prism::CallNode, Array[scope], bool, Array[Symbol]) -> Array[String]
    def called(node, scopes, list, seen)
      receiver = node.receiver or return [ANY]
      arguments = node.arguments&.arguments || [] #: Array[Prism::Node]
      block = node.block
      if SAME.include?(node.name) && arguments.empty? && block.nil?
        given(receiver, scopes, list, seen)
      elsif node.name == :sql && receiver.slice.delete_prefix("::") == "Arel"
        arguments.flat_map { |each| given(each, scopes, list, seen) }
      elsif node.name == :[] && arguments.size == 1 && arguments.first.is_a?(Prism::SymbolNode) && table?(receiver, scopes)
        given(arguments.first, scopes, list, seen)
      elsif %i[map flat_map].include?(node.name) && block.is_a?(Prism::BlockNode) && !early?(block)
        given(block.body, [block, *scopes], list, seen)
      else
        [ANY]
      end
    end

    # Whether a value is a table of Arel, whose `[]` names a column.
    # @rbs node: Prism::Node
    # @rbs scopes: Array[scope]
    #: (Prism::Node, Array[scope]) -> bool
    def table?(node, scopes)
      case node
      when Prism::CallNode then node.name == :arel_table || (node.name == :alias && !!(receiver = node.receiver) && table?(receiver, scopes))
      when Prism::LocalVariableReadNode
        values = held(node.name, scopes)
        !!values&.all? { |value| !value.is_a?(Prism::LocalVariableReadNode) && table?(value, scopes) }
      else false
      end
    end

    # Whether a block may give another value than its last.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> bool
    def early?(block) = !!block.breadth_first_search { _1.is_a?(Prism::NextNode) || _1.is_a?(Prism::BreakNode) }

    # @rbs name: Symbol
    # @rbs scopes: Array[scope]
    # @rbs list: bool
    # @rbs seen: Array[Symbol]
    #: (Symbol, Array[scope], bool, Array[Symbol]) -> Array[String]
    def local(name, scopes, list, seen)
      key = :"#{name}@#{scope(name, scopes)&.location&.start_offset}"
      return [] if seen.include?(key)

      held(name, scopes)&.flat_map { |value| given(value, scopes, list, [*seen, key]) } || [ANY]
    end

    # The def, the block, or the text that a local of the name lives in.
    # @rbs name: Symbol
    # @rbs scopes: Array[scope]
    #: (Symbol, Array[scope]) -> scope?
    def scope(name, scopes) = scopes.find { _1.locals.include?(name) }

    # Every value a local of the name is given where it lives, or nil
    # where one comes from elsewhere (a parameter) or a call may change it.
    # @rbs name: Symbol
    # @rbs scopes: Array[scope]
    #: (Symbol, Array[scope]) -> Array[Prism::Node]?
    def held(name, scopes)
      scope = scope(name, scopes) or return
      values = [] #: Array[Prism::Node]
      added = [] #: Array[Prism::Node]
      other = scope.breadth_first_search do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
          values << node.value if node.name == name
          false
        when Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode,
             Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
          node.name == name
        when Prism::CallNode
          receiver = node.receiver
          next false unless receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == name

          added.concat(node.arguments&.arguments || []) if ADDS.include?(node.name)
          !ADDS.include?(node.name) && !READS.include?(node.name) && !%i[[] alias].include?(node.name)
        else false
        end
      end
      return if other || values.empty?
      # Two pieces of a text may meet in the middle of a name.
      return if added.any? && !values.all?(Prism::ArrayNode)

      values + added
    end

    # Every value the texts give a constant of the name, on any owner.
    # @rbs name: Symbol
    #: (Symbol) -> Array[Prism::Node]
    def constant(name)
      @constants[name] ||= @texts.select { _1.match?(/\b#{name}\s*=/) }.flat_map do |text|
        values = [] #: Array[Prism::Node]
        Trees.parse(text).value.breadth_first_search do |node|
          values << node.value if node.is_a?(Prism::ConstantWriteNode) && node.name == name
          values << node.value if node.is_a?(Prism::ConstantPathWriteNode) && node.target.name == name
          false
        end
        values
      end
    end

    # The names that a literal may give. list says that it is itself a list
    # of columns; else only what follows a SELECT in it is one.
    # @rbs node: Prism::Node
    # @rbs list: bool
    #: (Prism::Node, list: bool) -> Array[String]
    def literal(node, list:)
      return [] if @pieces.include?(node)

      @pieces.merge(node.parts) if node.is_a?(Prism::InterpolatedStringNode)
      marked = marked(node)
      return [] if marked.empty?

      # A star of the text itself is no mark.
      text = marked.tr("\0", " ")
      names = [text, text.downcase].flat_map { _1.scan(/\w+/).map(&:to_s) }
      names.concat(@columns.values.flatten) if text.strip == "*" || text.match?(/\bselect\s+(?:distinct\s+)?\*/i)
      text.scan(/(\w+)["`]?\.\*/) do |found|
        table = Array(found).first.to_s
        # A table may go by another name in the query.
        table = @columns.keys.find { text.match?(/\b#{Regexp.escape(_1)}["`]?\s+(?:as\s+)?["`]?#{table}\b/i) }.to_s unless @columns.key?(table)
        names.concat(@columns.fetch(table, [ANY]))
      end
      marked.include?("\0") ? names + made_up(marked, list) : names
    end

    # The names that a text makes with an expression: the words that one is a
    # part of, and any name where it may stand for a whole one.
    # @rbs text: String
    # @rbs list: bool
    #: (String, bool) -> Array[String]
    def made_up(text, list)
      text.scan(/[\w\0]*\0[\w\0]*/).map(&:to_s).select { _1.match?(/\w/) }.map { _1.tr("\0", ANY) } + (open?(text, list) || text.match?(/\bas\s+["'`]?\0(?!\w)/i) ? [ANY] : [])
    end

    # Whether an expression may name a column in a list of the text. It
    # counts for a value only where its item gives a name of its own. The
    # places where a name can stand are not listed, since SQL takes a name
    # with no AS, before a comment, and in quotes.
    # @rbs text: String
    # @rbs list: bool
    #: (String, bool) -> bool
    def open?(text, list)
      return false unless list || text.match?(/\bselect\b/i)
      return true if text.match?(HIDES)

      rest = text.gsub(QUOTED) { |quoted| quoted.start_with?("'") ? "0" : "quoted" }.gsub(/(["'`])([\w\0]+)\1/) { Regexp.last_match(2).to_s }
      return true if rest.match?(/["'`]/)
      # A star gives whatever the query under it gives.
      return true if rest.include?("*") && rest.match?(/\b(?:from|join)[\s(]+\0/i)

      # What is in parentheses is a value, but a query there has a list too.
      while (inner = rest[/\([^()]*\)/])
        return true if listed(inner.delete("()")).any? { unnamed?(_1) }

        rest = rest.sub(inner, " 0 ")
      end
      return true if rest.match?(/[()]/)

      lists = listed(rest)
      lists << rest if list
      lists.any? { unnamed?(_1) }
    end

    # The select lists of a text with no parentheses.
    # @rbs text: String
    #: (String) -> Array[String]
    def listed(text) = text.scan(/\bselect\b(.*?)(?:\bfrom\b|\z)/im).map { Array(_1).first.to_s }

    # Whether an item of a select list holds an expression and no name of its own.
    # @rbs list: String
    #: (String) -> bool
    def unnamed?(list) = list.split(",").any? { _1.include?("\0") && !_1.match?(NAMED) }

    # The text a literal holds, with a null character for each expression in
    # it. The slice of a heredoc is only its opening.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String
    def marked(node)
      case node
      when Prism::StringNode, Prism::SymbolNode then node.unescaped.to_s.scrub.delete("\0")
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then node.parts.map { _1.is_a?(Prism::EmbeddedStatementsNode) || _1.is_a?(Prism::EmbeddedVariableNode) ? "\0" : marked(_1) }.join
      else ""
      end
    end
  end
end
