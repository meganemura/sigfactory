# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../next_values"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the defs whose body ends with a memo of an
  # instance variable (`@x ||= value`) out, each with the writes it may end
  # with. It knows Prism and nothing of Steep or files.
  #
  # The checker types such a body from the write alone and leaves the old
  # value out, so Results gives it the type decided for the variable
  # instead. Only a body that is a list of
  # statements counts: a def with rescue or ensure can end with another
  # value, which the checker types on its own.
  #
  # A memo under a condition counts too, as in
  # `@user ||= User.find_by(id: session[:id]) if session[:id]`, where every
  # way the conditions at the end can go gives such a memo, a write of an
  # instance variable, or nil. One way that ends otherwise leaves the def
  # out, since no place says the type of that way alone.
  #
  # Anywhere else that code reads the value of a `||=` or a `&&=` on a
  # variable, as in `(@x ||= "all").downcase`, there is no place to hand the
  # checker the old value's type, so the def holds no evidence (used).
  module MemoEnds
    # The writes whose value the checker takes from the right side alone. A
    # `||=` on an index or an attribute it reads as `a || (a = b)`.
    WRITES = [Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
              Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode,
              Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # The nodes whose own value is the value of their last statement.
    PASSING = [Prism::ParenthesesNode, Prism::BeginNode, Prism::ElseNode, Prism::RescueNode, Prism::EnsureNode].freeze #: Array[singleton(Prism::Node)]

    # A write that a body may end with.
    # @rbs line: Integer -- the line of the write
    # @rbs name: String -- the variable, as `@x`
    # @rbs memo: bool -- whether it is a `||=`, which may give the old value
    End = Data.define(:line, :name, :memo)

    # @rbs line: Integer -- the line of the def
    # @rbs method: String -- the name of the def
    # @rbs ends: Array[End] -- the writes the body may end with
    # @rbs empty: bool -- whether a condition may leave it with nil
    # @rbs returned: bool -- whether a `return` in it gives another value than nil
    Found = Data.define(:line, :method, :ends, :empty, :returned)

    # @rbs self.@alone: bool?

    # Yields while a memo counts only where nothing but it ends the body: no
    # condition, no other way, and no `return`. The decisions of such a run
    # say which types stand on the rule for the others (CLI#beyond_conditions).
    # @rbs [T] () { () -> T } -> T
    def self.alone
      before = @alone
      begin
        @alone = true
        yield
      ensure
        @alone = before
      end
    end

    # Whether a run of memos that stand alone finds other ones in the text.
    # @rbs text: String
    #: (String) -> bool
    def self.conditional?(text) = text.include?("||=") && scan(text) != alone { scan(text) }

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      found = [] #: Array[Found]
      defs = [] #: Array[[Integer, String]]
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        defs << [node.location.start_line, node.name.to_s]
        ends = ends_of(node.body) or next
        writes = ends.compact.map { End.new(line: _1.location.start_line, name: _1.name.to_s, memo: _1.is_a?(Prism::InstanceVariableOrWriteNode)) }
        found << Found.new(line: node.location.start_line, method: node.name.to_s, ends: writes, empty: ends.include?(nil), returned: returned?(node))
      end
      # A result names its def by line and name, so two defs that share both
      # name neither.
      counts = defs.tally
      found.reject { counts[[_1.line, _1.method]] != 1 }
    end

    # Each def that reads the value of such a write anywhere but where scan
    # finds it, by its first line with the reason, and the lines that may
    # hold what is made of the value: the def's, or the write's own file
    # outside every def.
    # @rbs text: String
    #: (String) -> NextValues::Found
    def self.used(text)
      return NextValues::NONE unless text.match?(/\|\|=|&&=/)

      tree = Trees.parse(text).value
      places = [] #: Array[[Prism::Node, Array[Prism::DefNode]]]
      read(tree, false, [], places) { |node| WRITES.any? { node.is_a?(_1) } }
      return NextValues::NONE if places.empty?

      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      places.each do |write, around|
        line = write.location.start_line
        lines.merge(around.empty? ? 1..tree.location.end_line : around.first.location.start_line..around.first.location.end_line)
        around.each { defs[_1.location.start_line] ||= "it reads the value of `#{write.slice[/\A.*?(?:\|\||&&)=/m]}` at line #{line}, and the checker leaves the variable's old value out" }
      end
      NextValues::Found.new(defs:, lines:)
    end

    # Adds each node the block names whose value something reads, with the
    # defs around it.
    # @rbs node: Prism::Node?
    # @rbs used: bool
    # @rbs around: Array[Prism::DefNode]
    # @rbs places: Array[[Prism::Node, Array[Prism::DefNode]]]
    #: (Prism::Node?, bool, Array[Prism::DefNode], Array[[Prism::Node, Array[Prism::DefNode]]]) { (Prism::Node) -> boolish } -> void
    def self.read(node, used, around, places, &wanted)
      return if node.nil?

      places << [node, around] if used && yield(node)
      children = node.compact_child_nodes
      case node
      when Prism::ProgramNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
        children.each { read(_1, false, around, places, &wanted) }
      when Prism::StatementsNode
        children.each { read(_1, used && _1.equal?(children.last), around, places, &wanted) }
      when Prism::DefNode
        children.each { read(_1, true, [*around, node], places, &wanted) }
        ends = memos(node.body)
        places.reject! { |write,| ends.any? { _1.equal?(write) } }
      when Prism::IfNode, Prism::UnlessNode
        children.each { read(_1, used || _1.equal?(node.predicate), around, places, &wanted) }
      when Prism::WhileNode, Prism::UntilNode
        children.each { read(_1, _1.equal?(node.predicate), around, places, &wanted) }
      when Prism::CallNode
        # The result of such a method holds nothing of what its block gives.
        dropped = node.block if node.block.is_a?(Prism::BlockNode) && NextValues::IGNORED.include?(node.name)
        children.each { read(_1, true, around, places, &wanted) unless _1.equal?(dropped) }
        dropped&.compact_child_nodes&.each { read(_1, !_1.is_a?(Prism::StatementsNode), around, places, &wanted) }
      else
        passes = PASSING.any? { node.is_a?(_1) }
        children.each { read(_1, passes ? used : true, around, places, &wanted) }
      end
    end

    # The memos a body may end with, where scan finds it.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::InstanceVariableOrWriteNode]
    def self.memos(body) = (ends_of(body) || []).filter_map { _1 if _1.is_a?(Prism::InstanceVariableOrWriteNode) }

    # The writes of instance variables a body may end with, a memo among
    # them, and nil for a way that gives nil. nil where it ends with no memo
    # or may end with another value.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Array[(Prism::InstanceVariableOrWriteNode | Prism::InstanceVariableWriteNode)?]?
    def self.ends_of(body)
      ends = ways(body)
      return if @alone && ends&.size != 1

      ends if ends&.any?(Prism::InstanceVariableOrWriteNode)
    end

    # What each way through the conditions at the end of a node gives, as
    # ends_of says it, through parentheses that hold one statement.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[(Prism::InstanceVariableOrWriteNode | Prism::InstanceVariableWriteNode)?]?
    def self.ways(node)
      case node
      when nil, Prism::NilNode then [nil]
      when Prism::StatementsNode then ways(node.body.last)
      when Prism::ElseNode then ways(node.statements)
      when Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableWriteNode then [node]
      when Prism::ParenthesesNode
        inner = node.body
        inner.is_a?(Prism::StatementsNode) && inner.body.size == 1 ? ways(inner) : nil
      when Prism::IfNode, Prism::UnlessNode
        held = ways(node.statements) or return
        other = ways(node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause) or return
        held + other
      end
    end

    # Whether a `return` in the def, a block of it included, gives a value
    # that the text does not show to be nil. A run of memos that stand alone
    # takes none.
    # @rbs definition: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.returned?(definition)
      nodes = [definition] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.any? { |node| node.is_a?(Prism::ReturnNode) && (@alone || !(node.arguments&.arguments || []).all?(Prism::NilNode)) }
    end
  end
end
