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
  # An instance variable is followed too, as `if @order.save` in an action.
  # Another method may write it, so nothing is said of it once a method
  # that may is called on what may be self (`rewriting`), or a block that the text does not
  # show runs.
  #
  # A method that ends with such a call hands the record on, as a helper of a
  # test does, and its own type says no more of the columns than `create!` does:
  #
  #     def sent(note)
  #       Order.create!(note: note)
  #     end
  #
  # So `sent("a").created_at` on self is read the same way (`handed`), where
  # the project has one method of the name.
  #
  # It is pure: a node and what its calls reach in, the places of the text
  # and what to write there out (LiteralShapes). It knows Prism and nothing of
  # Steep or files.
  module SavedRecords
    # What gives a record, once it is saved, or raises.
    GIVES = /\A(?:create!|find_or_create_by!|create_or_find_by!|first_or_create!)\z/ #: Regexp

    # The writes of a local and of an instance variable.
    WRITES = [
      Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
      Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
    ].freeze #: Array[singleton(Prism::Node)]

    # No instance variable is followed where nobody says who writes it.
    ANY = ->(_) {} #: ^(Symbol) -> Set[Symbol]?

    # The calls that may run any method of self.
    SENDS = %i[send __send__ public_send instance_eval instance_exec instance_variable_set method].freeze #: Array[Symbol]

    # The calls of a record that write a column by a name, besides its writers.
    NAMED_WRITES = %i[write_attribute _write_attribute assign_attributes _assign_attributes].freeze #: Array[Symbol]

    # The macros that make a writer of an instance variable.
    WRITERS = %i[attr_writer attr_accessor].freeze #: Array[Symbol]

    # `self.order, other = ...`, `self.order ||= ...` and the like, each a call
    # of the writer.
    CALLED_WRITES = [Prism::CallTargetNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode].freeze #: Array[singleton(Prism::Node)]
    INDEX_WRITES = [Prism::IndexTargetNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode].freeze #: Array[singleton(Prism::Node)]

    # What stands for a name that the text does not give, and for a method
    # whose name it does not.
    UNSAID = :"" #: Symbol
    NAMELESS = :" " #: Symbol

    # What saves its receiver or raises, and what says whether it did.
    SAVES = %i[save! update!].freeze #: Array[Symbol]
    SAYS = %i[save update].freeze #: Array[Symbol]
    # The calls of Active Record that an action of a controller has the name of.
    ACTIONS = %i[new create update destroy].freeze #: Array[Symbol]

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
    # @rbs rewriting: ^(Symbol) -> Set[Symbol]? -- the methods that may write an instance variable, nil where any may
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::Node, Set[String], ?^(Symbol) -> Set[Symbol]?) { (Prism::CallNode) -> Array[String] } -> Array[FilteredLists::place]
    def self.edits(node, models, rewriting = ANY, &reached)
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
          found.concat(read(name, node.body[(index + 1)..] || [], rewriting, models) { [FilteredLists.behind(line.location, ";#{local(name)}=#{record}.first!")] }) if name && record
        end
        found
      when Prism::IfNode
        body = node.statements or return []
        held(node.predicate, model).flat_map do |name, record|
          read(name, body.body, rewriting, models) { [FilteredLists.front(body.location, "(#{local(name)}=#{record}.first!;"), FilteredLists.behind(body.location, ")")] }
        end
      else []
      end
    end

    # The calls on self of a method of the same class whose every way out is a
    # record that it just saved. once says whether the project defines the
    # name in one place alone, and reached whether the call runs that one: on
    # the class, or in a scope, a method of Rails or of Ruby may have the name.
    # @rbs program: Prism::Node
    # @rbs models: Set[String]
    # @rbs once: ^(String) -> bool
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::Node, Set[String], ^(String) -> bool) { (Prism::CallNode) -> Array[String] } -> Array[FilteredLists::place]
    def self.handed(program, models, once, &reached)
      return [] if models.empty?

      defs = {} #: Hash[String, String]
      calls = [] #: Array[Prism::CallNode]
      waiting = [[program, ""]] #: Array[[Prism::Node, String?]]
      while (node, around = waiting.shift)
        case node
        when Prism::ClassNode, Prism::ModuleNode then around = around && "#{around}::#{node.constant_path.slice.delete_prefix("::")}"
        when Prism::SingletonClassNode then around = nil
        # `{ order: }` has no place for another value.
        when Prism::ImplicitNode then next
        when Prism::DefNode
          record = if around && node.receiver.nil? && once.call(node.name.to_s)
                     saver(node, models, &reached)
                   end
          defs["#{around}##{node.name}"] = record if record
        when Prism::CallNode then calls << node if node.receiver.nil? && node.block.nil?
        end
        node.compact_child_nodes.each { waiting << [_1, around] }
      end
      found = [] #: Array[FilteredLists::place]
      calls.each do |call|
        names = reached.call(call).uniq
        next unless names.one?

        record = defs[names.first.to_s]
        found << FilteredLists.front(call.location, "(") << FilteredLists.behind(call.location, ";#{record}.first!)") if record
      end
      found
    end

    # The model of the record that a def saves last, where nothing else can end
    # it with a value. The arguments have to be of one record: `create!(rows)`
    # of a list gives a list, and the checker does not know which one it is.
    # @rbs node: Prism::DefNode
    # @rbs models: Set[String]
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::DefNode, Set[String]) { (Prism::CallNode) -> Array[String] } -> String?
    def self.saver(node, models, &reached)
      body = node.body
      last = body.body.last if body.is_a?(Prism::StatementsNode)
      return unless last.is_a?(Prism::CallNode) && !last.block && !returns?(node)
      return unless (last.arguments&.arguments || []).all? { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::HashNode) }

      closing = edits(last, models, &reached).last or return
      FilteredLists.replacement(closing)[/\A;(::[\w:]+)\.first!\)\z/, 1]
    end
    private_class_method :saver

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.returns?(node) = node.is_a?(Prism::ReturnNode) || node.compact_child_nodes.any? { returns?(_1) }
    private_class_method :returns?

    # The name of the local that stands for the saved record.
    # @rbs name: Symbol
    #: (Symbol) -> String
    def self.local(name) = "#{SAVED}#{name.start_with?("@") ? "at_#{name.to_s.delete_prefix("@")}" : name}"

    # The names of the methods that may write an instance variable: the defs of
    # the app that write one of the name, on any class, and the ones that call
    # such a def by its name. nil where any method may, since a text spells the
    # variable for a call to write, or gives a method that writes it no name.
    # @rbs texts: Array[String]
    #: (Array[String]) -> ^(Symbol) -> Set[Symbol]?
    def self.rewriting(texts)
      known = {} #: Hash[Symbol, Set[Symbol]?]
      bodies = nil #: Hash[Symbol, Set[Symbol]]?
      lambda do |name|
        known.fetch(name) do
          asked = (bodies ||= bodies(texts))
          found = Set[name, UNSAID] #: Set[Symbol]
          loop do
            more = asked.filter_map { |key, names| key if !found.include?(key) && names.intersect?(found) }
            break if more.empty?

            found.merge(more)
          end
          known[name] = found.include?(NAMELESS) ? nil : found
        end
      end
    end

    # What the body of each method of the texts writes and calls, by name. A
    # call by a name that the text does not give counts as UNSAID, and what a
    # method with no given name does, or a string spells, as NAMELESS.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Hash[Symbol, Set[Symbol]]
    def self.bodies(texts)
      found = Hash.new { |all, name| all[name] = Set.new } #: Hash[Symbol, Set[Symbol]]
      texts.each do |text|
        waiting = [[Trees.parse(text).value, nil]] #: Array[[Prism::Node, Symbol?]]
        while (node, method = waiting.shift)
          case node
          when Prism::DefNode then method = node.name
          when Prism::AliasMethodNode then found[named(node.new_name)] << named(node.old_name)
          when Prism::SymbolNode, Prism::StringNode then node.unescaped.scrub.scan(/@\w+/) { found[NAMELESS] << Regexp.last_match(0).to_s.to_sym }
          when Prism::CallNode
            first, second = node.arguments&.arguments
            method = named(first, NAMELESS) if %i[define_method define_singleton_method].include?(node.name)
            found[named(first)] << named(second) if node.name == :alias_method
            node.arguments&.arguments&.each { |given| found[:"#{named(given)}="] << :"@#{named(given)}" } if WRITERS.include?(node.name)
            found[method] << node.name << (SENDS.include?(node.name) ? named(first) : node.name) if method
          else
            found[method] << (_ = node).name if method && WRITES.include?(node.class)
            found[method] << writer(node) if method && CALLED_WRITES.include?(node.class)
          end
          node.compact_child_nodes.each { waiting << [_1, method] }
        end
      end
      found
    end
    private_class_method :bodies

    # The name that a literal gives.
    # @rbs node: Prism::Node?
    # @rbs other: Symbol -- where it gives none
    #: (Prism::Node?, ?Symbol) -> Symbol
    def self.named(node, other = UNSAID)
      node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped.to_sym : other
    end
    private_class_method :named

    # Whether a node may run code that writes the instance variable: a call of
    # a method that may, on any receiver that may be self, a call of a name that
    # the text does not give, `super`, `yield`, and a block that is handed on.
    # @rbs node: Prism::Node
    # @rbs methods: Set[Symbol]
    # @rbs name: Symbol
    # @rbs models: Set[String]
    #: (Prism::Node, Set[Symbol], Symbol, Set[String]) -> bool
    def self.rewrites?(node, methods, name, models)
      case node
      when Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode then true
      # `tap(&:anew)` calls by the name, and `&block` runs code from elsewhere.
      when Prism::BlockArgumentNode then !(given = node.expression).is_a?(Prism::SymbolNode) || methods.include?(named(given))
      when Prism::CallNode then SENDS.include?(node.name) || (methods.include?(node.name) && !elsewhere?(node, name, models))
      else CALLED_WRITES.include?(node.class) && methods.include?(writer(node))
      end
    end
    private_class_method :rewrites?

    # Whether the call is one of Active Record's own that an action has the
    # name of, on a model or on the saved record, and is not handed self:
    # `Receipt.create(order: @order)` in an action `create` does not run the
    # action again. Any other class may be self, or lead back to it.
    # @rbs call: Prism::CallNode
    # @rbs name: Symbol
    # @rbs models: Set[String]
    #: (Prism::CallNode, Symbol, Set[String]) -> bool
    def self.elsewhere?(call, name, models)
      on = call.receiver
      return false unless ACTIONS.include?(call.name) && (model?(on, models) || (on.is_a?(Prism::InstanceVariableReadNode) && on.name == name))

      call.block.nil? && !holds_self?(call.arguments)
    end
    private_class_method :elsewhere?

    # @rbs node: Prism::Node?
    # @rbs models: Set[String]
    #: (Prism::Node?, Set[String]) -> bool
    def self.model?(node, models) = (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && models.any? { _1.end_with?("::#{node.slice.delete_prefix("::")}") }
    private_class_method :model?

    # Whether self may be in what is handed over, or in code that is.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.holds_self?(node) = [Prism::SelfNode, Prism::LambdaNode, Prism::BlockNode].include?(node.class) || (node.is_a?(Prism::CallNode) && node.name == :itself) || !!node&.compact_child_nodes&.any? { holds_self?(_1) }
    private_class_method :holds_self?

    # The writer that one of CALLED_WRITES calls.
    # @rbs node: untyped
    #: (untyped) -> Symbol
    def self.writer(node) = node.is_a?(Prism::CallTargetNode) ? node.name : node.write_name
    private_class_method :writer

    # Whether a node writes a column of the variable's record, which may leave
    # it nil: `order.note = nil`, `order[:note] = nil`, `order.attributes = row`.
    # @rbs node: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def self.writes_column?(node, name)
      called = node.is_a?(Prism::CallNode) && (node.attribute_write? || NAMED_WRITES.include?(node.name))
      return false unless called || CALLED_WRITES.include?(node.class) || INDEX_WRITES.include?(node.class)

      on = node.receiver
      (on.is_a?(Prism::LocalVariableReadNode) || on.is_a?(Prism::InstanceVariableReadNode)) && on.name == name
    end
    private_class_method :writes_column?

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

    # The reads of a local, or of an instance variable, under the name of the saved record, with what the
    # block writes where there are some. A later write of the local may give
    # it another record, and a parameter of its name is another variable.
    # @rbs name: Symbol
    # @rbs nodes: Array[Prism::Node]
    # @rbs rewriting: ^(Symbol) -> Set[Symbol]?
    # @rbs models: Set[String]
    # @rbs &block: () -> Array[FilteredLists::place]
    #: (Symbol, Array[Prism::Node], ^(Symbol) -> Set[Symbol]?, Set[String]) { () -> Array[FilteredLists::place] } -> Array[FilteredLists::place]
    def self.read(name, nodes, rewriting, models, &block)
      found = [] #: Array[FilteredLists::place]
      if name.start_with?("@")
        methods = rewriting.call(name) or return []
      end
      waiting = nodes.dup
      while (node = waiting.shift)
        return [] if methods && rewrites?(node, methods, name, models)

        return [] if WRITES.include?(node.class) && (_ = node).name == name
        return [] if writes_column?(node, name)

        case node
        when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then found << FilteredLists.over(node.location, local(name)) if node.name == name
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

    # The variables that a condition saves wherever it holds, each with its model.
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

    # The variable that is saved after `return unless order.save`.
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

    # The variable that a call saves, and its model.
    # @rbs node: Prism::Node?
    # @rbs names: Array[Symbol]
    # @rbs model: ^(Prism::CallNode) -> String?
    #: (Prism::Node?, Array[Symbol], ^(Prism::CallNode) -> String?) -> [Symbol, String]?
    def self.written(node, names, model)
      return unless node.is_a?(Prism::CallNode) && names.include?(node.name) && !node.safe_navigation?

      receiver = node.receiver
      return unless receiver.is_a?(Prism::LocalVariableReadNode) || receiver.is_a?(Prism::InstanceVariableReadNode)

      record = model.call(node) and [receiver.name, record]
    end
    private_class_method :written
  end
end
