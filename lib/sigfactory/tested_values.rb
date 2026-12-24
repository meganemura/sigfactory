# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "conditions"
require_relative "diagnosis"
require_relative "parameters"
require_relative "results"
require_relative "test_nils"

module Sigfactory
  # The refusals of a nil on a value that the code tested right before:
  #
  #     order.line_items.first.sku if order.line_items.any?
  #     order.placed_at.to_date if order.placed_at?
  #     ENV["PORT"].to_i if ENV["PORT"]
  #
  # and, behind `return if counts.empty?`, `top.first` where the line in
  # between is `top = counts.max_by { |_, count| count }`.
  #
  # The checker follows a test of a local and of a reader that signatures
  # call pure. It takes each other call for a new value, so it says that
  # `first` may be nil in the branch where the association has records.
  #
  # Three tests settle the value. The same call, as written, that gave
  # something: only calls that ask and take nothing away count, so
  # `queue.shift.size if queue.shift` stays. A column's own question, `placed_at?`,
  # which is true for no nil. And a question of how many records a
  # relation holds, for `first`, `last`, and the like on it: a relation holds no
  # nil. A list may, so its type has to say that it does not.
  #
  # What runs between the test and the call may change the answer. So the
  # text between may not write what the value is read from, hand it on, or
  # call anything on it that is not a question or a read; where the value is
  # read from self, it may call nothing on self.
  #
  # It is pure: a text, a diagnostic, and the calls the checker found in. It
  # knows Prism and nothing of Steep or files.
  class TestedValues
    MAYBE = /\AType `(?=[^`]*(?:\| nil\b|\(nil \|))\([^`]*\)` does not have method/ #: Regexp

    # The methods of Ruby and Rails that give the same value for the same
    # receiver and arguments, or ask the database again.
    STEADY = %i[
      [] all at chomp compact dig downcase fetch find_by first host index keys last limit match max min not order parent_id path presence reverse rindex second sort squish strip third
      to_a to_date to_i to_s to_sym to_time uniq upcase values where
    ].freeze #: Array[Symbol]

    # What gives a record of a relation, and nil only where it has none.
    PICKS = %i[first last take sample].freeze #: Array[Symbol]

    # What gives an element of a list or a pair of a hash, and nil only where
    # it is empty. Each may take a block.
    ENDS = %i[max max_by min min_by].freeze #: Array[Symbol]
    RELATION = /\A::(?:[\w:]+::ActiveRecord_(?:Relation|AssociationRelation|Associations_CollectionProxy)#|ActiveRecord::)/ #: Regexp

    # The questions that say a relation holds a record, and that it holds
    # none.
    SOME = %i[any? exists? many? one? present?].freeze #: Array[Symbol]
    NONE = %i[blank? empty? none?].freeze #: Array[Symbol]
    COUNTS = %i[count length size].freeze #: Array[Symbol]

    # The tests of a value itself that hold for no nil, and that hold for one.
    THERE = %i[present? is_a? kind_of? instance_of?].freeze #: Array[Symbol]
    GONE = %i[blank? nil?].freeze #: Array[Symbol]

    KEYS = %i[key? has_key? include? member?].freeze #: Array[Symbol]
    PLAIN = [Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::RegularExpressionNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode].freeze #: Array[Class]

    # The nodes whose body may run again after its end.
    AGAIN = [Prism::WhileNode, Prism::UntilNode, Prism::ForNode].freeze #: Array[Class]

    # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
    # @rbs @column: ^(String) -> bool
    # @rbs @reader: ^(String) -> bool
    # @rbs @defines: ^(String, String?) -> bool
    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::Node]

    # column says whether a method, by the name the checker gives it, reads a
    # column or an association of a model; reader whether one gives the same value until its
    # object changes; and defines whether the app may define a method of a
    # name itself, on a class where that is given.
    # @rbs calls: Array[Parameters::Call]
    # @rbs column: ^(String) -> bool
    # @rbs reader: ^(String) -> bool
    # @rbs defines: ^(String, String?) -> bool
    # @rbs &text: (String) -> String?
    #: (Array[Parameters::Call], ^(String) -> bool, ^(String) -> bool, ^(String, String?) -> bool) { (String) -> String? } -> void
    def initialize(calls, column, reader, defines, &text)
      @calls = calls.group_by { [_1.path, _1.line, _1.name] }
      @column = column
      @reader = reader
      @defines = defines
      @text = text
      @trees = {}
    end

    # Whether the diagnostic refuses a call for a nil that a test in front of
    # it rules out.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def given?(diagnostic)
      return false unless MAYBE.match?(diagnostic.message)

      program = @trees[diagnostic.path] ||= Prism.parse(@text.call(diagnostic.path) || "").value
      path = path_to(program, diagnostic) or return false
      path = path.drop(path.rindex { _1.is_a?(Prism::DefNode) } || 0)
      call = path.last
      value = call.receiver if call.is_a?(Prism::CallNode)
      path = written(path, value) or return false if value.is_a?(Prism::LocalVariableReadNode)
      value = path.last if value.is_a?(Prism::LocalVariableReadNode)
      return false unless value.is_a?(Prism::CallNode)

      Conditions.holding(path).any? { |held| !held.outside && settles?(held, value, diagnostic.path) && !between(path, held.test, value).any? { changes?(_1, value) } }
    end

    private

    # @rbs node: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> Array[Prism::Node]?
    def path_to(node, diagnostic)
      return unless diagnostic.line.between?(node.location.start_line, node.location.end_line)

      node.compact_child_nodes.each do |child|
        path = path_to(child, diagnostic)
        return [node, *path] if path
      end
      place = TestNils.place(node) if node.is_a?(Prism::CallNode)
      [node] if place && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
    end

    # The nodes down to the value that a local holds where it is read, nil
    # unless the def writes it once, in a line that runs before the read.
    # What runs in between changes no local that is written once.
    # @rbs path: Array[Prism::Node]
    # @rbs read: Prism::LocalVariableReadNode
    #: (Array[Prism::Node], Prism::LocalVariableReadNode) -> Array[Prism::Node]?
    def written(path, read)
      around = path.first or return
      places = [] #: Array[Prism::Node]
      each(around) { places << _1 if gives?(_1, read.name) }
      write = places.first
      return unless places.one? && write.is_a?(Prism::LocalVariableWriteNode)

      path.each_cons(2).with_index do |(node, inner), at|
        next unless node.is_a?(Prism::StatementsNode)

        before = node.body.take_while { !_1.equal?(inner) }
        return [*path.take(at + 1), write, write.value] if before.any? { _1.equal?(write) }
      end
      nil
    end

    # Whether the node gives a local or a parameter of the name a value.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def gives?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode,
           Prism::BlockParameterNode, Prism::BlockLocalVariableNode
        node.name == name
      else false
      end
    end

    # Whether the test, as it came out, says that the value is there.
    # @rbs held: Conditions::Held
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Conditions::Held, Prism::CallNode, String) -> bool
    def settles?(held, value, path)
      test = held.test
      return held.truth && steady?(value, path) if same?(test, value)
      return false unless test.is_a?(Prism::CallNode) && !test.safe_navigation?

      of = test.receiver
      return steady?(value, path) if same?(of, value) && (held.truth ? THERE : GONE).include?(test.name)
      return held.truth && question?(test, value, path) if test.name.to_s == "#{value.name}?"
      return held.truth && key?(test, value, path) if KEYS.include?(test.name)

      picked?(value, path) && steady?(value.receiver, path) && some?(held, value, path)
    end

    # Whether the value is one that a relation, a list, or a hash holds, and
    # nil only where there is none.
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def picked?(value, path)
      return false unless value.arguments.nil?
      return value.block.nil? && (relation?(value, path) || whole?(value, path, "Array")) if PICKS.include?(value.name)
      return false unless ENDS.include?(value.name)

      # A `break` gives nil on a list that holds something.
      left = false
      value.block&.then { |block| each(block) { left = true if _1.is_a?(Prism::BreakNode) } }
      !left && (whole?(value, path, "Array") || pair?(value, path))
    end

    # Whether the value is picked from a hash, which gives a pair.
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def pair?(value, path)
      rows = calls_of(value, path)
      rows.any? && %w[Hash Enumerable].none? { @defines.call(value.name.to_s, _1) } && rows.all? do |row|
        type = row.receiver_type.to_s
        type.start_with?("::Hash[") && type.end_with?("]") && Results.arms(type).one? && row.reached == ["::Enumerable##{value.name}"]
      end
    end

    # @rbs one: Prism::Node?
    # @rbs other: Prism::Node?
    #: (Prism::Node?, Prism::Node?) -> bool
    def same?(one, other) = !one.nil? && !other.nil? && one.class == other.class && one.slice == other.slice

    # `order.placed_at?` for `order.placed_at`, where both are of a column.
    # @rbs test: Prism::CallNode
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, Prism::CallNode, String) -> bool
    def question?(test, value, path)
      return false unless test.arguments.nil? && value.arguments.nil? && value.block.nil? && test.receiver&.slice == value.receiver&.slice
      return false if @defines.call(test.name.to_s, nil)

      asked = reached(test, path)
      asked.any? && asked.all? { @column.call(_1.delete_suffix("?")) } && (value.receiver.nil? || steady?(value.receiver, path))
    end

    # `ENV.key?("PORT")` for `ENV["PORT"]`, and `prices.key?(id)` for
    # `prices[id]` of a hash whose type holds no nil.
    # @rbs test: Prism::CallNode
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, Prism::CallNode, String) -> bool
    def key?(test, value, path)
      root = test.receiver
      return false unless value.name == :[] && same?(root, value.receiver) && same?(test.arguments, value.arguments)

      root.is_a?(Prism::ConstantReadNode) && root.name == :ENV || (steady?(value, path) && whole?(value, path, "Hash"))
    end

    # Whether the test says that the relation the value is picked from has a
    # record.
    # @rbs held: Conditions::Held
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Conditions::Held, Prism::CallNode, String) -> bool
    def some?(held, value, path)
      test = held.test
      return false unless test.is_a?(Prism::CallNode) && test.block.nil?

      list = test.receiver
      if same?(list, value.receiver)
        return false unless test.arguments.nil?

        return (held.truth ? SOME : NONE).include?(test.name)
      end
      return false unless list.is_a?(Prism::CallNode) && COUNTS.include?(list.name) && list.arguments.nil? && list.block.nil? && same?(list.receiver, value.receiver)

      limit = test.arguments&.arguments&.first
      number = limit.value if limit.is_a?(Prism::IntegerNode)
      case test.name
      when :positive? then held.truth
      when :zero? then !held.truth
      when :> then held.truth && !number.nil? && number >= 0
      when :>= then held.truth && !number.nil? && number >= 1
      when :== then number == 0 ? !held.truth : held.truth && !number.nil? && number.positive?
      else false
      end
    end

    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def relation?(value, path)
      names = reached(value, path)
      names.any? && names.all? { RELATION.match?(_1) }
    end

    # Whether the value is picked from an array, or a hash, whose type holds
    # no nil among its values.
    # @rbs value: Prism::CallNode
    # @rbs path: String
    # @rbs holder: String
    #: (Prism::CallNode, String, String) -> bool
    def whole?(value, path, holder)
      rows = calls_of(value, path)
      rows.any? && [holder, "Enumerable"].none? { @defines.call(value.name.to_s, _1) } && rows.all? do |row|
        type = row.receiver_type.to_s
        inside = Results.arms_of_arguments(type).last if type.start_with?("::#{holder}[") && type.end_with?("]") && Results.arms(type).one?
        [["::#{holder}##{value.name}"], ["::Enumerable##{value.name}"]].include?(row.reached) && !inside.nil? && Results.arms(inside).none? { %w[nil untyped top bool].include?(_1) || _1.end_with?("?") }
      end
    end

    # Whether the node, read again, gives what it gave: a local, a constant,
    # self, or an instance variable, and calls on it that only read.
    # @rbs node: Prism::Node?
    # @rbs path: String
    #: (Prism::Node?, String) -> bool
    def steady?(node, path)
      case node
      when Prism::LocalVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::InstanceVariableReadNode, Prism::SelfNode then true
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        return false unless node.block.nil? && given.all? { plain?(_1) } && (node.receiver.nil? || steady?(node.receiver, path))

        names = reached(node, path)
        return false if names.empty?
        return true if names.all? { @reader.call(_1) || @column.call(_1) }

        !node.receiver.nil? && STEADY.include?(node.name) && names.none? { @defines.call(node.name.to_s, _1[/\A::(.+)[#.]/, 1]) }
      else false
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def plain?(node)
      case node
      when Prism::LocalVariableReadNode then true
      when Prism::RangeNode, Prism::KeywordHashNode, Prism::AssocNode then node.compact_child_nodes.all? { plain?(_1) }
      else PLAIN.include?(node.class)
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> Array[String]
    def reached(node, path)
      rows = calls_of(node, path)
      rows.any? { _1.reached.empty? } ? [] : rows.flat_map(&:reached)
    end

    # What the checker found of the calls of the name where the node stands.
    # A call has no column, so all of a line's have to agree.
    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> Array[Parameters::Call]
    def calls_of(node, path)
      line = node.message_loc&.start_line || node.location.start_line
      @calls.fetch([path, line, node.name.to_s], []) + (line == node.location.start_line ? [] : @calls.fetch([path, node.location.start_line, node.name.to_s], []))
    end

    # The code that may run after the test and before the value is read: what
    # stands between them, and all of a loop that holds the value
    # and not the test.
    # @rbs path: Array[Prism::Node]
    # @rbs test: Prism::Node
    # @rbs value: Prism::Node
    #: (Array[Prism::Node], Prism::Node, Prism::Node) -> Array[Prism::Node]
    def between(path, test, value)
      from = test.location.end_offset
      upto = value.location.start_offset
      # `value if test` runs from its own start.
      from = path.grep(Prism::StatementsNode).last&.location&.start_offset || upto if from > upto
      inside = path.select { AGAIN.include?(_1.class) && !(_1.location.start_offset..._1.location.end_offset).cover?(test.location.start_offset) }
      found = [] #: Array[Prism::Node]
      path.first&.then do |around|
        each(around) { found << _1 if _1.location.start_offset >= from && _1.location.end_offset <= upto }
      end
      inside.first&.then { |again| each(again) { found << _1 } }
      found
    end

    # Whether the node may change what the value is read from.
    # @rbs node: Prism::Node
    # @rbs value: Prism::CallNode
    #: (Prism::Node, Prism::CallNode) -> bool
    def changes?(node, value)
      root = root_of(value)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
        value.slice.match?(/(?<!\w)#{Regexp.escape(node.name.to_s)}(?!\w)/)
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
        !root.is_a?(Prism::LocalVariableReadNode)
      when Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode then true
      when Prism::CallNode then call_changes?(node, value, root)
      when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode then !root.is_a?(Prism::LocalVariableReadNode)
      else false
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs value: Prism::CallNode
    # @rbs root: Prism::Node?
    #: (Prism::CallNode, Prism::CallNode, Prism::Node?) -> bool
    def call_changes?(node, value, root)
      handed = node.arguments
      return true if handed && !root.is_a?(Prism::ConstantReadNode) && hands?(handed, value)

      receiver = node.receiver
      return root.nil? || root.is_a?(Prism::SelfNode) || root.is_a?(Prism::InstanceVariableReadNode) if receiver.nil? || receiver.is_a?(Prism::SelfNode)
      return false unless parts(value).any? { same?(_1, receiver) }
      return node.name.end_with?("!", "=") || %i[delete destroy].include?(node.name) if same?(receiver, value)

      !(node.name.end_with?("?") || STEADY.include?(node.name) || PICKS.include?(node.name) || COUNTS.include?(node.name) || parts(value).any? { _1.is_a?(Prism::CallNode) && _1.name == node.name })
    end

    # The value and each value on the way to it.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def parts(node)
      return [] if node.nil?

      node.is_a?(Prism::CallNode) ? [node, *parts(node.receiver)] : [node]
    end

    # What the chain of calls starts at, nil for self.
    # @rbs value: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def root_of(value)
      last = parts(value).last
      last unless last.is_a?(Prism::CallNode)
    end

    # Whether the arguments hand on the value or one on the way to it. What a
    # call on one of them gave is another value.
    # @rbs node: Prism::Node
    # @rbs value: Prism::CallNode
    #: (Prism::Node, Prism::CallNode) -> bool
    def hands?(node, value)
      return true if parts(value).any? { same?(_1, node) }

      inner = node.compact_child_nodes
      inner = inner.reject { _1.equal?(node.receiver) } if node.is_a?(Prism::CallNode)
      inner.any? { hands?(_1, value) }
    end

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
