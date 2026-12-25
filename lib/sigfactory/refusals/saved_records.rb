# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"
require_relative "../trees"

module Sigfactory
  # The records that a line has saved:
  #
  #     Order.create!(note: "a").created_at.to_date
  #     order.save!
  #     order.created_at.to_date
  #     order.created_at.to_date if order.save
  #
  # A column that the database never holds as nil may be nil on a new record.
  # `create!` gives a record that may be new still, since a callback that
  # raises `ActiveRecord::Rollback` ends it without an error, and the checker
  # does not follow `save` at all. `edits` writes `Order.first!` behind such a
  # call, which gives a record of the table, and has the reads that follow
  # read that one. The checker then says what is left of its refusals.
  #
  # Two things are asked of the app first. No text of it may name `Rollback`
  # but in a block of `transaction`, which takes the error for itself, nor
  # call the `suppress` of a model, under which `save!` writes nothing
  # (`undone?`). And no column may have a default that the database computes,
  # since Rails does not read that one back (`computed?`).
  #
  # Only a local is followed, not an instance variable, whose type is that of
  # every write of it.
  #
  # It is pure: a node and what its calls reach in, the places of the text
  # and what to write there out (LiteralShapes). It knows Prism and nothing of
  # Steep or files.
  module SavedRecords
    # What gives a record, once it is saved, or raises.
    GIVES = /\A(?:create!|find_or_create_by!|create_or_find_by!|first_or_create!)\z/ #: Regexp

    # What saves its receiver or raises, and what says whether it did.
    SAVES = %i[save! update!].freeze #: Array[Symbol]
    SAYS = %i[save update].freeze #: Array[Symbol]

    CALLED = /\b(?:save|update|\w*create\w*!)/ #: Regexp

    # The queries of a model, by the name of their class.
    QUERIES = /::ActiveRecord_\w+\z/ #: Regexp

    # How a signature that sigfactory writes gives a record of the table.
    FIRST = /^\s*def self\.first!: \(\) -> (::[\w:]+)$/ #: Regexp

    UNDONE = /\bRollback\b|\bsuppress\b/ #: Regexp

    LEAVES = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].freeze #: Array[singleton(Prism::Node)]

    # Whose block runs before the call ends, and inside what is around it.
    AT_ONCE = %i[each each_with_index map find_each times tap].freeze #: Array[Symbol]

    # In front of the name of a local whose record is saved.
    SAVED = "_s_" #: String

    # Rails sets these two itself.
    TIMES = %w[created_at created_on updated_at updated_on].freeze #: Array[String]

    # Whether a name is one these edits ask about.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def self.name?(name) = SAVES.include?(name) || SAYS.include?(name) || GIVES.match?(name)

    # The places for a node, each as FilteredLists gives it. models are the
    # ones whose `save` is that of Active Record.
    # @rbs node: Prism::Node
    # @rbs models: Set[String]
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::Node, Set[String]) { (Prism::CallNode) -> Array[String] } -> Array[FilteredLists::place]
    def self.edits(node, models, &reached)
      model = lambda do |call|
        owners = reached.call(call).map { _1.split(/[#.](?=[^#.]*\z)/).first.to_s.sub(QUERIES, "") }.uniq
        owners.first if owners.one? && owners.all? { models.include?(_1) }
      end #: ^(Prism::CallNode) -> String?
      case node
      when Prism::CallNode
        return [] unless GIVES.match?(node.name) && !node.safe_navigation? && !node.block.is_a?(Prism::BlockArgumentNode) && (name = model.call(node))

        [FilteredLists.front(node.location, "("), FilteredLists.behind(node.location, ";#{name}.first!)")]
      when Prism::StatementsNode
        found = [] #: Array[FilteredLists::place]
        node.body.each_with_index do |line, index|
          name, record = written(line, SAVES, model) || left(line, model)
          found.concat(read(name, node.body[(index + 1)..] || []) { [FilteredLists.behind(line.location, ";#{SAVED}#{name}=#{record}.first!")] }) if name && record
        end
        found
      when Prism::IfNode
        body = node.statements or return []
        held(node.predicate, model).flat_map do |name, record|
          read(name, body.body) { [FilteredLists.front(body.location, "(#{SAVED}#{name}=#{record}.first!;"), FilteredLists.behind(body.location, ")")] }
        end
      else []
      end
    end

    # Whether a text may end a save without an error and without a row.
    # @rbs text: String
    #: (String) -> bool
    def self.undone?(text)
      return false unless UNDONE.match?(text)

      waiting = [[Trees.parse(text).value, false]] #: Array[[Prism::Node, bool]]
      while (node, taken = waiting.shift)
        case node
        when Prism::ConstantReadNode, Prism::ConstantPathNode then return true if node.name == :Rollback && !taken
        when Prism::StringNode, Prism::SymbolNode then return true if UNDONE.match?(node.unescaped)
        when Prism::DefNode, Prism::LambdaNode then taken = false
        when Prism::CallNode
          # Active Support's own `suppress` takes the errors it is to hide.
          return true if node.name == :suppress && node.arguments.nil?

          block = node.block
          if block.is_a?(Prism::BlockNode)
            waiting << [block, node.name == :transaction || (taken && AT_ONCE.include?(node.name))]
            waiting.concat([node.receiver, node.arguments].compact.map { [_1, taken] })
            next
          end
        end
        waiting.concat(node.compact_child_nodes.map { [_1, taken] })
      end
      false
    end

    # Whether the text of a `db/schema.rb` or a `db/structure.sql` gives a
    # column a default that the database computes. A sequence is one that
    # Rails reads back, and so is the key of a table.
    # @rbs text: String
    #: (String) -> bool
    def self.computed?(text)
      text.each_line.any? do |line|
        if line.match?(/^\s*t\.\w+\s.*default: ->/) then !TIMES.include?(line[/^\s*t\.\w+\s+"(\w+)"/, 1])
        elsif line.match?(/\bDEFAULT\s+(?!nextval\()(?:\(|[a-z_.]+\(|CURRENT_)/i) then !TIMES.include?(line[/^\s*[`"]?(\w+)[`"]?\s/, 1])
        else false
        end
      end
    end

    # The reads of a local under the name of the saved record, with what the
    # block writes where there are some. A later write of the local may give
    # it another record, and a parameter of its name is another variable.
    # @rbs name: Symbol
    # @rbs nodes: Array[Prism::Node]
    # @rbs &block: () -> Array[FilteredLists::place]
    #: (Symbol, Array[Prism::Node]) { () -> Array[FilteredLists::place] } -> Array[FilteredLists::place]
    def self.read(name, nodes, &block)
      found = [] #: Array[FilteredLists::place]
      waiting = nodes.dup
      while (node = waiting.shift)
        case node
        when Prism::LocalVariableReadNode then found << FilteredLists.over(node.location, "#{SAVED}#{name}") if node.name == name
        when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          return [] if node.name == name
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode, Prism::RestParameterNode,
             Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode
          return [] if node.name == name
        # `{ order: }` has no place for another name.
        when Prism::ImplicitNode then next
        end
        waiting.concat(node.compact_child_nodes)
      end
      found.empty? ? [] : yield + found
    end
    private_class_method :read

    # The locals that a condition saves wherever it holds, each with its model.
    # @rbs test: Prism::Node?
    # @rbs model: ^(Prism::CallNode) -> String?
    #: (Prism::Node?, ^(Prism::CallNode) -> String?) -> Array[[Symbol, String]]
    def self.held(test, model)
      case test
      when Prism::AndNode then held(test.left, model) + held(test.right, model)
      when Prism::ParenthesesNode
        inner = test.body
        inner.is_a?(Prism::StatementsNode) && inner.body.one? ? held(inner.body.first, model) : []
      else [written(test, SAYS, model)].compact
      end
    end
    private_class_method :held

    # The local that is saved after `return unless order.save`.
    # @rbs line: Prism::Node
    # @rbs model: ^(Prism::CallNode) -> String?
    #: (Prism::Node, ^(Prism::CallNode) -> String?) -> [Symbol, String]?
    def self.left(line, model)
      case line
      when Prism::UnlessNode then test = line.predicate unless line.else_clause
      when Prism::IfNode
        test = line.predicate unless line.subsequent
        test = test.is_a?(Prism::CallNode) && test.name == :! ? test.receiver : nil
      else return
      end
      last = line.statements&.body&.last
      held(test, model).first if LEAVES.include?(last.class) || (last.is_a?(Prism::CallNode) && last.name == :raise && last.receiver.nil?)
    end
    private_class_method :left

    # The local that a call saves, and its model.
    # @rbs node: Prism::Node?
    # @rbs names: Array[Symbol]
    # @rbs model: ^(Prism::CallNode) -> String?
    #: (Prism::Node?, Array[Symbol], ^(Prism::CallNode) -> String?) -> [Symbol, String]?
    def self.written(node, names, model)
      return unless node.is_a?(Prism::CallNode) && names.include?(node.name) && !node.safe_navigation?

      receiver = node.receiver
      record = model.call(node) if receiver.is_a?(Prism::LocalVariableReadNode)
      [receiver.name, record] if record && receiver.is_a?(Prism::LocalVariableReadNode)
    end
    private_class_method :written
  end
end
