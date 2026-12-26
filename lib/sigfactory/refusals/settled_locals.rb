# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "test_nils"
require_relative "../trees"

module Sigfactory
  # The refusals that take a value for nil where the lines above say it is
  # none. Three of the checker's readings give one:
  #
  #     tags = nil
  #     names.each do |name|
  #       tags ||= Tag.none
  #       tags.or!(Tag.where(name: name))
  #     end
  #
  # The checker keeps a local at the type of its first write when a block
  # writes it again, so it says that `tags` is nil in the block. Nor does
  # it follow a writer to its reader:
  #
  #     note.body = "Your order was changed:\n"
  #     note.body << changes
  #
  # A block that runs once, as that of `transaction` does, and a loop that
  # goes on until the local holds a value settle it too.
  #
  # Such a refusal is no finding where the read comes after a line that
  # settles the value, on every way to it. The lines are read outward from the
  # read: the statements in front of it, then the ones in front of the block
  # or condition it is in, up to the def. The first line that may write the
  # local in another way, in a branch or in a block, ends the search, and the
  # finding stays. So does it where a second line writes nil, since that one
  # may run in between.
  #
  # What the later write gives is not known here, and nothing is said of it:
  # the refusal named nil, and that is what the value no longer is.
  #
  # It is pure: a text and a diagnostic in. It knows Prism and nothing of
  # Steep or files.
  class SettledLocals
    NIL = /\A(?:Type `nil` does not have method|Cannot pass a value of type `nil` as an argument)/ #: Regexp

    # Steep can retain NilClass after a truth test on a local narrowed
    # with NilClass === value. Only String is left for this argument.
    STRING_ARGUMENT = /\ACannot pass a value of type `\((?:::NilClass \| ::String|::String \| ::NilClass)\)` as an argument of type `::[Ss]tring`\z/ #: Regexp

    READER = /\AType `\((?:::String \| nil|nil \| ::String)\)` does not have method/ #: Regexp

    # The statements that hold only where their argument is not nil.
    ASSERTS = %i[refute_nil assert_not_nil assert].freeze #: Array[Symbol]

    # The statements that nothing comes after.
    LEAVES = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].freeze #: Array[Class]

    # The methods of Ruby and Rails that run their block once, before they
    # come back, or raise.
    ONCE = %i[tap then yield_self transaction with_lock synchronize silence travel_to freeze_time timeout perform_enqueued_jobs with_connection uncached].freeze #: Array[Symbol]

    # @rbs @text: ^(String) -> String?
    # @rbs @exposed: ^() -> bool
    # @rbs @defines: ^(String, String?) -> bool
    # @rbs @trees: Hash[String, Prism::ProgramNode]

    # defines says whether the app may define a method of that name itself, on
    # an object of the class where the text names it.
    # @rbs defines: ^(String, String?) -> bool
    # @rbs &text: (String) -> String?
    # @rbs exposed: ^() -> bool
    #: (^(String, String?) -> bool, ?exposed: ^() -> bool) { (String) -> String? } -> void
    def initialize(defines, exposed: -> { true }, &text)
      @exposed = exposed
      @defines = defines
      @text = text
      @trees = {}
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def settled?(diagnostic)
      return false unless [NIL, READER, STRING_ARGUMENT].any? { _1.match?(diagnostic.message) }

      text = @text.call(diagnostic.path) or return false
      program = @trees[diagnostic.path] ||= Trees.parse(text).value
      way = way(program, diagnostic) or return false

      read = way.last
      case read
      when Prism::LocalVariableReadNode
        return tested_string?(way, read) && !@exposed.call if STRING_ARGUMENT.match?(diagnostic.message)

        NIL.match?(diagnostic.message) && once?(way, read.name) && above?(way) { said(_1, read.name) }
      when Prism::CallNode
        local = read.receiver
        return false unless READER.match?(diagnostic.message) && local.is_a?(Prism::LocalVariableReadNode) && read.arguments.nil? && read.block.nil?

        owner = made(way, local.name)
        others = attributes(way, local.name, owner)
        others.include?(read.name) && above?(way) { given(_1, local.name, read.name, others) }
      else false
      end
    end

    private

    # Require the first argument of a direct call as the first statement
    # under the test. A block, an earlier argument or a computed receiver
    # could change the local before the read.
    # @rbs way: Array[Prism::Node]
    # @rbs read: Prism::LocalVariableReadNode
    #: (Array[Prism::Node], Prism::LocalVariableReadNode) -> bool
    def tested_string?(way, read)
      args = way[-2]
      call = way[-3]
      return false unless args.is_a?(Prism::ArgumentsNode) && args.arguments.first.equal?(read) && call.is_a?(Prism::CallNode)
      return false unless call.receiver.nil? || call.receiver.is_a?(Prism::ConstantReadNode) || call.receiver.is_a?(Prism::SelfNode)

      body = way[-4]
      guard = way[-5]
      return false unless body.is_a?(Prism::StatementsNode) && body.body.first.equal?(call)
      return false unless guard.is_a?(Prism::IfNode) && guard.statements.equal?(body)

      test = guard.predicate
      return false unless test.is_a?(Prism::LocalVariableReadNode) && test.name == read.name

      # Constant lookup may invoke const_missing. Even a closure that
      # never mentions the local can expose its binding to that callback.
      # Allow only the argument list and the class check before the test.
      body_of_method = way[-6]
      scope = way[-7]
      return false unless scope.is_a?(Prism::DefNode) && scope.body.equal?(body_of_method) && body_of_method.is_a?(Prism::StatementsNode)
      return false unless (params = scope.parameters) && params.compact_child_nodes.all? { _1.is_a?(Prism::RequiredParameterNode) }
      return false unless params.requireds.any? { _1.is_a?(Prism::RequiredParameterNode) && _1.name == read.name }

      first, second = body_of_method.body
      first.equal?(guard) || (second.equal?(guard) && checked_argument?(first, read.name))
    end

    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def checked_argument?(node, name)
      return false unless node.is_a?(Prism::UnlessNode) && node.else_clause.nil?
      check = node.predicate
      return false unless check.is_a?(Prism::OrNode)

      tests = [check.left, check.right].map do |arm|
        next unless arm.is_a?(Prism::CallNode) && arm.name == :=== && !arm.block
        next unless arm.receiver.is_a?(Prism::ConstantReadNode) && of?(arm.arguments&.arguments&.first, name) && arm.arguments&.arguments&.one?

        arm.receiver.slice
      end
      return false unless tests.include?("NilClass") && tests.include?("String")

      statements = node.statements&.body || []
      stop = statements.first
      statements.one? && stop.is_a?(Prism::CallNode) && stop.name == :raise && !stop.receiver && !stop.block &&
        (stop.arguments&.arguments || []).all? { _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::StringNode) }
    end

    # The nodes from the file down to the value that the diagnostic refuses:
    # the receiver of the call whose name it points at, or the argument.
    # @rbs node: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> Array[Prism::Node]?
    def way(node, diagnostic)
      if node.is_a?(Prism::CallNode) && (receiver = node.receiver) && at?(TestNils.place(node), diagnostic)
        return [node, receiver]
      elsif node.is_a?(Prism::LocalVariableReadNode) && at?(node.location, diagnostic)
        return [node]
      end
      node.compact_child_nodes.each do |child|
        found = way(child, diagnostic)
        return [node, *found] if found
      end
      nil
    end

    # @rbs place: Prism::Location?
    # @rbs diagnostic: Diagnostic
    #: (Prism::Location?, Diagnostic) -> bool
    def at?(place, diagnostic)
      !place.nil? && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
    end

    # Whether the def, or the file outside every def, writes nil to the local
    # in one place alone.
    # @rbs way: Array[Prism::Node]
    # @rbs name: Symbol
    #: (Array[Prism::Node], Symbol) -> bool
    def once?(way, name)
      around = way.reverse.find { _1.is_a?(Prism::DefNode) } || way.first or return false
      nils = 0
      each(around) { nils += 1 if (_1.is_a?(Prism::LocalVariableWriteNode) || _1.is_a?(Prism::LocalVariableAndWriteNode)) && _1.name == name && _1.value.is_a?(Prism::NilNode) }
      nils == 1
    end

    # Whether a line above the read settles the value: the nearest one that
    # says anything of it. The block says of a node true where the value is
    # not nil after it, false where that is not known, and nil where the node
    # does not touch it.
    # @rbs way: Array[Prism::Node]
    # @rbs &block: (Prism::Node) -> bool?
    #: (Array[Prism::Node]) { (Prism::Node) -> bool? } -> bool
    def above?(way, &block)
      way.each_cons(2).reverse_each do |around, child|
        return false if around.nil? || child.nil? || around.is_a?(Prism::DefNode) || around.is_a?(Prism::RescueNode) || around.is_a?(Prism::EnsureNode)
        return true if guarded?(around, child, way.last)

        before = around.compact_child_nodes.take_while { !_1.equal?(child) }
        before.reverse_each do |node|
          word = around.is_a?(Prism::StatementsNode) ? word(node, &block) : (false if touched?(node, &block))
          return word unless word.nil?
        end
      end
      false
    end

    # What the block says of a statement. An `if` with an `else` settles the
    # value where each branch does or leaves.
    # @rbs node: Prism::Node?
    # @rbs &block: (Prism::Node) -> bool?
    #: (Prism::Node?) { (Prism::Node) -> bool? } -> bool?
    def word(node, &block)
      return if node.nil?

      branches = branches(node)
      return true if branches&.all? { |body| LEAVES.include?(body.last.class) || body.reverse.lazy.map { word(_1, &block) }.find { !_1.nil? } }

      yield node
    end

    # The statements of each branch of an `if` that has an `else`.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Array[Prism::Node]]?
    def branches(node)
      case node
      when Prism::IfNode
        rest = branches(node.subsequent) or return
        [node.statements&.body || [], *rest]
      when Prism::ElseNode then [node.statements&.body || []]
      end
    end

    # Whether the child runs only where a local holds a value: `tags` alone,
    # or among what `&&` joins, as the condition or in front of it.
    # @rbs around: Prism::Node
    # @rbs child: Prism::Node
    # @rbs read: Prism::Node?
    #: (Prism::Node, Prism::Node, Prism::Node?) -> bool
    def guarded?(around, child, read)
      return false unless read.is_a?(Prism::LocalVariableReadNode)

      case around
      when Prism::IfNode then child.equal?(around.statements) && holds?(around.predicate, read.name)
      when Prism::AndNode then child.equal?(around.right) && holds?(around.left, read.name)
      else false
      end
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def holds?(node, name)
      case node
      when Prism::LocalVariableReadNode then node.name == name
      when Prism::AndNode then holds?(node.left, name) || holds?(node.right, name)
      else false
      end
    end

    # What the block says of a node that is no statement above the read: a
    # part of the same statement, which may run or not.
    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> bool?
    #: (Prism::Node) { (Prism::Node) -> bool? } -> bool
    def touched?(node, &block)
      each(node) { |one| return true unless yield(one).nil? }
      false
    end

    # What a statement says of a local.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool?
    def said(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode
        return !node.value.is_a?(Prism::NilNode) if node.name == name
      when Prism::CallNode
        given = node.arguments&.arguments&.first
        return true if ASSERTS.include?(node.name) && node.receiver.nil? && given.is_a?(Prism::LocalVariableReadNode) && given.name == name
        return true if ran_once?(node, name)
      when Prism::WhileNode, Prism::UntilNode
        return true if ends?(node, name)
      when Prism::BeginNode
        return true if comes_through?(node, name)
      end
      written = false
      each(node) { written = true if writes?(_1, name) }
      false if written
    end

    # Whether the call runs its block once and the block settles the local:
    #
    #     Order.transaction { order = Order.create! }
    #
    # An `ActiveRecord::Rollback` ends a transaction without an error, and a
    # `next` or a `break` ends the block ahead of the write.
    # @rbs node: Prism::CallNode
    # @rbs name: Symbol
    #: (Prism::CallNode, Symbol) -> bool
    def ran_once?(node, name)
      block = node.block
      return false unless ONCE.include?(node.name) && block.is_a?(Prism::BlockNode) && !node.safe_navigation? && !@defines.call(node.name.to_s, nil)

      body = block.body
      return false unless body.is_a?(Prism::StatementsNode)

      left = false
      each(body) { left = true if _1.is_a?(Prism::NextNode) || _1.is_a?(Prism::BreakNode) || (_1.is_a?(Prism::ConstantPathNode) && _1.name == :Rollback) }
      !left && body.body.reverse.lazy.map { |line| word(line) { said(_1, name) } }.find { !_1.nil? } == true
    end

    # Whether the body settles the local and every `rescue` does or leaves:
    #
    #     begin
    #       Timeout.timeout(5) { answer = ask }
    #     rescue Timeout::Error
    #       return
    #     end
    #
    # @rbs node: Prism::BeginNode
    # @rbs name: Symbol
    #: (Prism::BeginNode, Symbol) -> bool
    def comes_through?(node, name)
      return false if node.else_clause || node.ensure_clause

      bodies = [node.statements] #: Array[Prism::StatementsNode?]
      # @type var clause: Prism::RescueNode?
      clause = node.rescue_clause
      while clause
        bodies << clause.statements
        clause = clause.subsequent
      end
      bodies.each_with_index.all? do |body, index|
        lines = body&.body || [] #: Array[Prism::Node]
        next true if index.positive? && leaves?(lines.last)

        lines.reverse.lazy.map { |line| word(line) { said(_1, name) } }.find { !_1.nil? } == true
      end
    end

    # @rbs line: Prism::Node?
    #: (Prism::Node?) -> bool
    def leaves?(line) = LEAVES.include?(line.class) || (line.is_a?(Prism::CallNode) && line.name == :raise && line.receiver.nil?)

    # Whether the loop goes on for as long as the local is nil:
    #
    #     code = draw until code
    #
    # @rbs node: Prism::WhileNode | Prism::UntilNode
    # @rbs name: Symbol
    #: (Prism::WhileNode | Prism::UntilNode, Symbol) -> bool
    def ends?(node, name)
      return false unless empty?(node.predicate, name) == node.is_a?(Prism::WhileNode)

      each(node) { return false if _1.is_a?(Prism::BreakNode) }
      true
    end

    # Whether a test holds just where the local is nil, or false where it
    # holds just where the local is not; nil for any other test.
    # @rbs test: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool?
    def empty?(test, name)
      return false if of?(test, name)
      return unless test.is_a?(Prism::CallNode) && (inner = test.receiver)
      return true if test.name == :nil? && !test.safe_navigation? && of?(inner, name)
      return unless test.name == :! && !test.safe_navigation?

      asked = empty?(inner, name)
      asked.nil? ? nil : !asked
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def writes?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
        node.name == name
      else false
      end
    end

    # What a statement says of an attribute of the object a local holds: true
    # where it writes a string to it, nil where it reads the attribute, reads
    # or writes another that the app does not define, or leaves the local
    # alone, and false for all else, since what the object is handed to may
    # write it.
    # @rbs node: Prism::Node
    # @rbs local: Symbol
    # @rbs name: Symbol
    # @rbs others: Set[Symbol]
    #: (Prism::Node, Symbol, Symbol, Set[Symbol]) -> bool?
    def given(node, local, name, others)
      if node.is_a?(Prism::CallNode) && node.name == :"#{name}=" && of?(node.receiver, local)
        value = node.arguments&.arguments&.first
        return text?(value)
      end
      false if hands_on?(node, local, name, others)
    end

    # The class of the object that a local holds, where its one write is
    # `Note.new`.
    # @rbs way: Array[Prism::Node]
    # @rbs local: Symbol
    #: (Array[Prism::Node], Symbol) -> String?
    def made(way, local)
      around = way.reverse.find { _1.is_a?(Prism::DefNode) } || way.first or return
      writes = [] #: Array[Prism::Node]
      each(around) { writes << _1 if writes?(_1, local) }
      write = writes.first
      value = write.value if writes.one? && write.is_a?(Prism::LocalVariableWriteNode)
      value.receiver&.slice&.delete_prefix("::") if value.is_a?(Prism::CallNode) && value.name == :new && value.block.nil?
    end

    # The attributes that the def, or the file, writes on the object a local
    # holds, and that the app defines no method for.
    # @rbs way: Array[Prism::Node]
    # @rbs local: Symbol
    # @rbs owner: String?
    #: (Array[Prism::Node], Symbol, String?) -> Set[Symbol]
    def attributes(way, local, owner)
      around = way.reverse.find { _1.is_a?(Prism::DefNode) } || way.first or return Set.new
      found = Set.new #: Set[Symbol]
      each(around) { |node| found << node.name.to_s.delete_suffix("=").to_sym if node.is_a?(Prism::CallNode) && node.attribute_write? && node.name != :[]= && of?(node.receiver, local) }
      found.reject { |name| @defines.call(name.to_s, owner) || @defines.call("#{name}=", owner) }.to_set
    end

    # Whether the value is a string that the text writes out, or one that
    # more is put behind.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def text?(node)
      return true if node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode)

      node.is_a?(Prism::CallNode) && %i[<< +].include?(node.name) && text?(node.receiver)
    end

    # @rbs node: Prism::Node
    # @rbs local: Symbol
    # @rbs name: Symbol
    # @rbs others: Set[Symbol]
    #: (Prism::Node, Symbol, Symbol, Set[Symbol]) -> bool
    def hands_on?(node, local, name, others)
      return true if of?(node, local) || writes?(node, local)

      parts = node.compact_child_nodes
      if node.is_a?(Prism::CallNode) && of?(node.receiver, local)
        return true if node.name == :"#{name}=" || !(node.name == name || others.include?(node.name.to_s.delete_suffix("=").to_sym))

        parts = parts.drop(1)
      end
      parts.any? { hands_on?(_1, local, name, others) }
    end

    # @rbs node: Prism::Node?
    # @rbs local: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def of?(node, local) = node.is_a?(Prism::LocalVariableReadNode) && node.name == local

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
