# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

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

    # An expression that ends an item of a select list, where it may be a
    # name with no AS before it or the whole of some columns.
    ENDS_ITEM = /(?<![\w*])\*+["'`]?\s*(?:,|\z)/ #: Regexp

    # @rbs texts: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Facts) -> Set[String]
    def self.of(texts, facts) = new(texts, facts).names

    # @rbs @texts: Array[String]
    # @rbs @columns: Hash[String, Array[String]]
    # @rbs @constants: Hash[Symbol, Array[Prism::Node]]

    # @rbs texts: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Facts) -> void
    def initialize(texts, facts)
      @texts = texts
      @columns = facts.models.group_by(&:table).transform_values { |models| models.flat_map(&:attributes).map(&:name).uniq }
      @constants = {}
    end

    #: () -> Set[String]
    def names
      words = Set.new #: Set[String]
      @texts.each do |text|
        next unless text.match?(/select|\bas\b|from|joins|pluck|find_by_sql/i)

        tree = Prism.parse(text).value
        tree.breadth_first_search do |node|
          case node
          when Prism::CallNode
            next false unless QUERIES.include?(node.name) && (arguments = node.arguments)

            arguments.breadth_first_search { |inner| words.merge(literal(inner, list: false)) && false }
            words.merge(arguments.arguments.flat_map { |argument| given(argument, tree, node.name != :find_by_sql, []) }) if NAMING.include?(node.name)
          when Prism::StringNode, Prism::InterpolatedStringNode
            words.merge(literal(node, list: false)) if marked(node).match?(/\bAS\s|\bSELECT\b.*\bFROM\b/m)
          end
          false
        end
      end
      words
    end

    private

    # The names that an argument of NAMING may give: what the text shows,
    # or ANY. list says that a text there is a list of columns, and no SQL. It lists what it can read, so a form it does not know is ANY.
    # @rbs node: Prism::Node?
    # @rbs tree: Prism::Node
    # @rbs list: bool
    # @rbs seen: Array[Symbol]
    #: (Prism::Node?, Prism::Node, bool, Array[Symbol]) -> Array[String]
    def given(node, tree, list, seen)
      case node
      when nil, Prism::NilNode, Prism::IntegerNode, Prism::TrueNode, Prism::FalseNode then []
      when Prism::StringNode, Prism::SymbolNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then literal(node, list: list)
      # In the list find_by_sql takes, what follows the SQL is a value.
      when Prism::ArrayNode then every(list ? node.elements : node.elements.first(1), tree, list, seen)
      when Prism::HashNode, Prism::KeywordHashNode then every(node.elements, tree, list, seen)
      when Prism::AssocNode then every([node.key, node.value], tree, list, seen)
      when Prism::SplatNode then node.expression ? given(node.expression, tree, list, seen) : [ANY]
      when Prism::ParenthesesNode then given(node.body, tree, list, seen)
      when Prism::StatementsNode then given(node.body.last, tree, list, seen)
      when Prism::ElseNode then given(node.statements, tree, list, seen)
      when Prism::IfNode then every([node.statements, node.subsequent], tree, list, seen)
      when Prism::OrNode, Prism::AndNode then every([node.left, node.right], tree, list, seen)
      when Prism::LocalVariableReadNode then seen.include?(node.name) ? [] : local(node.name, tree, list, [*seen, node.name])
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        name = node.name
        return [ANY] if name.nil? || seen.include?(name)

        values = constant(name)
        values.empty? ? [ANY] : values.flat_map { |value| given(value, value, list, [*seen, name]) }
      when Prism::CallNode then called(node, tree, list, seen)
      else [ANY]
      end
    end

    # @rbs nodes: Array[Prism::Node?]
    # @rbs tree: Prism::Node
    # @rbs list: bool
    # @rbs seen: Array[Symbol]
    #: (Array[Prism::Node?], Prism::Node, bool, Array[Symbol]) -> Array[String]
    def every(nodes, tree, list, seen) = nodes.flat_map { given(_1, tree, list, seen) }

    # @rbs node: Prism::CallNode
    # @rbs tree: Prism::Node
    # @rbs list: bool
    # @rbs seen: Array[Symbol]
    #: (Prism::CallNode, Prism::Node, bool, Array[Symbol]) -> Array[String]
    def called(node, tree, list, seen)
      receiver = node.receiver or return [ANY]
      arguments = node.arguments&.arguments || [] #: Array[Prism::Node]
      block = node.block
      if SAME.include?(node.name) && arguments.empty? && block.nil?
        given(receiver, tree, list, seen)
      elsif node.name == :sql && receiver.slice.delete_prefix("::") == "Arel"
        arguments.flat_map { |each| given(each, tree, list, seen) }
      elsif node.name == :[] && arguments.size == 1 && arguments.first.is_a?(Prism::SymbolNode) && table?(receiver, tree)
        given(arguments.first, tree, list, seen)
      elsif %i[map flat_map].include?(node.name) && block.is_a?(Prism::BlockNode) && !early?(block)
        given(block.body, tree, list, seen)
      else
        [ANY]
      end
    end

    # Whether a value is a table of Arel, whose `[]` names a column.
    # @rbs node: Prism::Node
    # @rbs tree: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def table?(node, tree)
      case node
      when Prism::CallNode then node.name == :arel_table || (node.name == :alias && !!(receiver = node.receiver) && table?(receiver, tree))
      when Prism::LocalVariableReadNode
        values = held(node.name, tree)
        !!values&.all? { |value| !value.is_a?(Prism::LocalVariableReadNode) && table?(value, tree) }
      else false
      end
    end

    # Whether a block may give another value than its last.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> bool
    def early?(block) = !!block.breadth_first_search { _1.is_a?(Prism::NextNode) || _1.is_a?(Prism::BreakNode) }

    # @rbs name: Symbol
    # @rbs tree: Prism::Node
    # @rbs list: bool
    # @rbs seen: Array[Symbol]
    #: (Symbol, Prism::Node, bool, Array[Symbol]) -> Array[String]
    def local(name, tree, list, seen) = held(name, tree)&.flat_map { |value| given(value, tree, list, seen) } || [ANY]

    # Every value the text gives a local of the name, in any method, or nil
    # where one comes from elsewhere (a parameter) or a call may change it.
    # @rbs name: Symbol
    # @rbs tree: Prism::Node
    #: (Symbol, Prism::Node) -> Array[Prism::Node]?
    def held(name, tree)
      values = [] #: Array[Prism::Node]
      added = [] #: Array[Prism::Node]
      other = tree.breadth_first_search do |node|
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
        Prism.parse(text).value.breadth_first_search do |node|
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
      marked.include?("\0") ? names + made_up(marked.delete(ANY).tr("\0", ANY), list) : names
    end

    # The names that a text makes with an expression: the words that one is a
    # part of, and any name where it stands alone after AS or at the end of
    # an item. What is in parentheses is a value of the item, but for a
    # query in them, which has a list of its own.
    # @rbs text: String
    # @rbs list: bool
    #: (String, bool) -> Array[String]
    def made_up(text, list)
      lists = text.scan(/\bselect\b(.*?)(?:\bfrom\b|\z)/im).map { Array(_1).first.to_s }
      lists << text if list
      open = lists.any? do |items|
        nil while items.gsub!(/\([^()]*\)/, " ")
        items.match?(ENDS_ITEM)
      end
      text.scan(/[\w*]*\*[\w*]*/).map(&:to_s).select { _1.match?(/\w/) } + (open || text.match?(/\bas\s+["'`]?\*(?!\w)/i) ? [ANY] : [])
    end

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
