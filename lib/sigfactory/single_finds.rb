# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Pure: a Ruby text in, the same text with a String in place of the key of
  # each `find` whose value is one record wherever the program goes on, every
  # line and column kept, out (`Book.find(params[:id])` as
  # `Book.find("#{params}")`).
  #
  # `find` gives one record for one key and an Array for an Array of keys, and
  # a request may send `?id[]=1`, so the checker cannot tell which one
  # `params[:id]` gives. A call that an Array does not answer raises there, so
  # what runs after it has one record:
  #
  #     book = Book.find(params[:id])
  #     book.publish
  #     book
  #
  # The rule is an allowlist over the ways from the `find` on. Its value is the
  # receiver of such a call, or stands in a local whose every read, until such
  # a call ran, is a test of it or the receiver of such a call. Any other read
  # of the local, in a rescue, in a block, or as the last value of the def,
  # keeps the text as it is.
  #
  # The caller names the calls (`refused`), and gives none where the app has a
  # `find` of its own, whose parameter must not take the String for its type.
  # It knows Prism and nothing of Steep, files, or models.
  class SingleFinds
    LIKELY = /\.find[ (]/ #: Regexp

    # The calls that ask of the value and hand nothing of it on.
    TESTS = %i[present? blank? nil? !].freeze #: Array[Symbol]

    # The calls that may read a local by a name.
    FRAMES = %i[binding eval instance_eval class_eval module_eval local_variables local_variable_get instance_exec].to_set.freeze #: Set[Symbol]

    # The nodes whose children all run, in their order, when the node does.
    ORDERED = [
      Prism::ArgumentsNode, Prism::ArrayNode, Prism::AssocNode, Prism::AssocSplatNode, Prism::EmbeddedStatementsNode, Prism::HashNode, Prism::ImplicitNode,
      Prism::InstanceVariableWriteNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::KeywordHashNode, Prism::ParenthesesNode, Prism::SplatNode
    ].freeze #: Array[singleton(Prism::Node)]

    # The nodes that end the def or the block they stand in, once their values
    # are read.
    ENDS = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].freeze #: Array[singleton(Prism::Node)]

    # What may write a variable of the object, or of the frame, out of sight.
    UNSEEN = [Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::BlockNode, Prism::LambdaNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs text: String
    # @rbs refused: Set[Symbol]
    #: (String, Set[Symbol]) -> String
    def self.written(text, refused)
      return text if refused.empty? || !text.valid_encoding? || !text.match?(LIKELY)

      result = Prism.parse(text)
      result.success? ? new(result.value, refused).written(text) : text
    end

    # The names of the calls that decide a `find` of the text, whatever the
    # receiver answers: the ones that the caller is asked about.
    # @rbs text: String
    #: (String) -> Set[Symbol]
    def self.names(text)
      found = Set.new #: Set[Symbol]
      return found unless text.valid_encoding? && text.match?(LIKELY)

      waiting = [Prism.parse(text).value] #: Array[Prism::Node]
      while (node = waiting.pop)
        waiting.concat(node.compact_child_nodes)
        found << node.name if node.is_a?(Prism::CallNode) && node.receiver
      end
      found
    end

    # @rbs @refused: Set[Symbol]
    # @rbs @parents: Hash[Prism::Node, Prism::Node]
    # @rbs @finds: Array[Prism::CallNode]
    # @rbs @name: Symbol?

    # @rbs root: Prism::Node
    # @rbs refused: Set[Symbol]
    #: (Prism::Node, Set[Symbol]) -> void
    def initialize(root, refused)
      @refused = refused
      parents = {} #: Hash[Prism::Node, Prism::Node]
      @parents = parents.compare_by_identity
      @finds = []
      @name = nil
      waiting = [root] #: Array[Prism::Node]
      while (node = waiting.pop)
        node.compact_child_nodes.each { |child| @parents[child] = node }
        waiting.concat(node.compact_child_nodes)
        @finds << node if node.is_a?(Prism::CallNode) && key(node)
      end
    end

    # @rbs text: String
    #: (String) -> String
    def written(text)
      bytes = text.b
      @finds.each do |find|
        value = key(find) or next
        next unless single?(find)

        at = value.location
        bytes[at.start_offset, at.length] = "\"\#{#{value.receiver&.slice}}\"".b.ljust(at.length)
      end
      bytes.force_encoding(text.encoding)
    end

    private

    # The key of a `find` that has one key, read from what holds it by a name
    # written out, where the String in its place has room: `params[:id]`.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Prism::CallNode?
    def key(call)
      return nil unless call.name == :find && call.receiver && call.block.nil?

      given = call.arguments&.arguments || []
      value = given.first
      return nil unless given.one? && value.is_a?(Prism::CallNode) && value.name == :[] && value.receiver && value.block.nil? && !value.safe_navigation?

      names = value.arguments&.arguments || []
      return nil unless names.one? && (names.first.is_a?(Prism::SymbolNode) || names.first.is_a?(Prism::StringNode))

      held = value.receiver&.slice.to_s
      value if !value.slice.include?("\n") && held.bytesize + 5 <= value.location.length
    end

    # @rbs find: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def single?(find)
      around = @parents[find]
      case around
      when Prism::CallNode then around.receiver.equal?(find) && @refused.include?(around.name)
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode
        around.depth.zero? && kept_single?(around, around.name)
      else false
      end
    end

    # Whether each way on from the write meets a call that an Array does not
    # answer before the local is read for its value.
    # @rbs write: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def kept_single?(write, name)
      @name = name
      return false unless apart?(write)

      true_names = held_by(write)
      node = write
      # Whether the value of the node is still the local's.
      valued = true
      while (around = @parents[node])
        case around
        when Prism::StatementsNode
          rest = around.body.drop((around.body.index { _1.equal?(node) } || 0) + 1)
          if rest.any?
            way = run(rest, true_names)
            return way == :raised unless way == :open

            true_names = without_written(true_names, rest)
            valued = false
          end
        when Prism::IfNode, Prism::UnlessNode
          if around.predicate.equal?(node)
            return false unless valued

            branch = around.is_a?(Prism::IfNode) ? around.statements : around.else_clause
            way = branch ? visit(branch, true_names) : :open
            return way == :raised unless way == :open

            true_names = without_written(true_names, [branch].compact)
            valued = false
          end
        when Prism::ParenthesesNode, Prism::ElseNode, Prism::WhenNode, Prism::CaseNode then nil
        when Prism::BeginNode
          clause = around.else_clause
          return false if around.rescue_clause && clause
        when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode then return !valued
        else return false
        end
        node = around
      end
      false
    end

    # Whether nothing but the way on from the write reads the local: no block
    # made before it, no rescue or ensure around it, and no call that reads
    # the frame by a name. After a rescue the program goes on with the Array,
    # so one may stand only around the whole body.
    # @rbs write: Prism::Node
    #: (Prism::Node) -> bool
    def apart?(write)
      node = write
      until node.nil? || node.is_a?(Prism::DefNode) || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
        if node.is_a?(Prism::BeginNode) && (node.rescue_clause || node.ensure_clause)
          return false unless @parents[node].then { _1.is_a?(Prism::DefNode) || _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) }
          return false if [node.rescue_clause, node.ensure_clause].compact.any? { |clause| under(clause).any? { reads?(_1) || _1.is_a?(Prism::RetryNode) } }
        end
        node = @parents[node]
      end
      return false if node.nil?

      under(node).none? do |inner|
        (inner.is_a?(Prism::CallNode) && FRAMES.include?(inner.name)) ||
          ((inner.is_a?(Prism::BlockNode) || inner.is_a?(Prism::LambdaNode)) && !inner.equal?(node) &&
            inner.location.start_offset < write.location.start_offset && under(inner).any? { reads?(_1) })
      end
    end

    # The names that hold a true value where the write runs, by the test that
    # it alone stands under: `... if @user&.admin?` has a @user.
    # @rbs write: Prism::Node
    #: (Prism::Node) -> Set[Symbol]
    def held_by(write)
      body = @parents[write]
      test = @parents[body] if body.is_a?(Prism::StatementsNode) && body.body.one?
      return Set.new unless test.is_a?(Prism::IfNode) && test.statements.equal?(body)

      true_names = Set.new #: Set[Symbol]
      waiting = [test.predicate] #: Array[Prism::Node?]
      while waiting.any?
        case (node = waiting.pop)
        when Prism::AndNode then waiting.push(node.left, node.right)
        when Prism::CallNode then waiting << node.receiver if node.safe_navigation?
        when Prism::InstanceVariableReadNode, Prism::LocalVariableReadNode then true_names << node.name
        end
      end
      without_written(true_names, [test.predicate, write])
    end

    # The names without the ones that the nodes may write. A variable of the
    # object is written by any call on the object itself, but `params`.
    # @rbs true_names: Set[Symbol]
    # @rbs nodes: Array[Prism::Node]
    #: (Set[Symbol], Array[Prism::Node]) -> Set[Symbol]
    def without_written(true_names, nodes)
      return true_names if true_names.empty?

      inner = nodes.flat_map { under(_1) }
      return Set.new if inner.any? { |node| UNSEEN.any? { node.is_a?(_1) } }

      own = inner.any? { |node| node.is_a?(Prism::CallNode) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && !(node.name == :params && node.arguments.nil?) }
      written = inner.filter_map { written_name(_1) }
      true_names.reject { |name| written.include?(name) || (own && name.start_with?("@")) }.to_set
    end

    # The variable that the node writes.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def written_name(node)
      case node
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode,
           Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
        node.name
      end
    end

    # What the statements do with an Array in the local: :raised where each
    # way through them meets a call that an Array does not answer, or gives
    # the local another value, or ends the def; :read where one reads it for
    # its value; :open else.
    # @rbs statements: Array[Prism::Node]
    # @rbs true_names: Set[Symbol]
    #: (Array[Prism::Node], Set[Symbol]) -> Symbol
    def run(statements, true_names)
      statements.each_with_index do |statement, index|
        # The local holds a value that is no nil, so this writes nothing.
        unwritten = statement.is_a?(Prism::LocalVariableOrWriteNode) && statement.name == @name && index < statements.size - 1
        way = unwritten ? :open : visit(statement, true_names)
        return way unless way == :open

        true_names = without_written(true_names, [statement])
      end
      :open
    end

    # @rbs node: Prism::Node
    # @rbs true_names: Set[Symbol]
    #: (Prism::Node, Set[Symbol]) -> Symbol
    def visit(node, true_names)
      case node
      when Prism::LocalVariableReadNode then node.name == @name ? :read : :open
      when Prism::StatementsNode then run(node.body, true_names)
      when Prism::ElseNode then node.statements.then { _1 ? run(_1.body, true_names) : :open }
      when Prism::LocalVariableWriteNode
        way = visit(node.value, true_names)
        way == :open && node.name == @name ? :raised : way
      when Prism::CallNode then call(node, true_names)
      when Prism::IfNode then branch(node.predicate, node.statements, node.subsequent, true_names)
      when Prism::UnlessNode then branch(node.predicate, node.else_clause, node.statements, true_names)
      when Prism::AndNode
        way, truth = test(node.left, true_names)
        return way unless way == :open
        return :open if truth == false

        way = visit(node.right, true_names)
        way == :raised && truth.nil? ? :open : way
      when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::DefinedNode then :open
      else
        return in_order(node.compact_child_nodes, true_names) if ORDERED.any? { node.is_a?(_1) }

        if ENDS.any? { node.is_a?(_1) }
          way = in_order(node.compact_child_nodes, true_names)
          return way == :open ? :raised : way
        end
        # What of it runs, and how often, is not known here.
        return :read if reads?(node)

        node.compact_child_nodes.any? { visit(_1, Set.new) == :read } ? :read : :open
      end
    end

    # @rbs nodes: Array[Prism::Node]
    # @rbs true_names: Set[Symbol]
    #: (Array[Prism::Node], Set[Symbol]) -> Symbol
    def in_order(nodes, true_names)
      nodes.each do |node|
        way = visit(node, true_names)
        return way unless way == :open

        true_names = without_written(true_names, [node])
      end
      :open
    end

    # @rbs call: Prism::CallNode
    # @rbs true_names: Set[Symbol]
    #: (Prism::CallNode, Set[Symbol]) -> Symbol
    def call(call, true_names)
      receiver = call.receiver
      block = call.block
      given = [call.arguments, (block if block.is_a?(Prism::BlockArgumentNode))].compact #: Array[Prism::Node]
      if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == @name
        return :open if TESTS.include?(call.name) && given.empty? && block.nil?
        return :read unless @refused.include?(call.name)

        way = given.any? { |each| visit(each, true_names) == :read }
        return way ? :read : :raised
      end
      asked = receiver ? visit(receiver, true_names) : :open
      return asked unless asked == :open

      given.each do |each|
        way = visit(each, true_names)
        return way if way == :read || (way == :raised && !call.safe_navigation?)
      end
      return :open unless block.is_a?(Prism::BlockNode) && (body = block.body)

      visit(body, Set.new) == :read ? :read : :open
    end

    # @rbs predicate: Prism::Node
    # @rbs held: Prism::Node?
    # @rbs other: Prism::Node?
    # @rbs true_names: Set[Symbol]
    #: (Prism::Node, Prism::Node?, Prism::Node?, Set[Symbol]) -> Symbol
    def branch(predicate, held, other, true_names)
      way, truth = test(predicate, true_names)
      return way unless way == :open

      true_names = without_written(true_names, [predicate])
      taken = truth.nil? ? [held, other] : [truth ? held : other]
      found = taken.map { _1 ? visit(_1, true_names) : :open }
      return :read if found.include?(:read)

      found.all?(:raised) ? :raised : :open
    end

    # What a test does with the local, and how it comes out with an Array
    # there: nil where that is not known.
    # @rbs node: Prism::Node
    # @rbs true_names: Set[Symbol]
    #: (Prism::Node, Set[Symbol]) -> [Symbol, bool?]
    def test(node, true_names)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode
        [:open, (true if node.name == @name || true_names.include?(node.name))]
      when Prism::ParenthesesNode
        inner = node.body
        inner.is_a?(Prism::StatementsNode) && inner.body.one? ? test(inner.body.first || inner, true_names) : [visit(node, true_names), nil]
      when Prism::AndNode, Prism::OrNode
        decides = node.is_a?(Prism::OrNode)
        way, truth = test(node.left, true_names)
        return [way, nil] unless way == :open
        return [:open, truth] if truth == decides

        way, other = test(node.right, without_written(true_names, [node.left]))
        return [way == :raised ? :open : way, (other if other == decides)] if truth.nil?

        [way, other]
      when Prism::CallNode
        if node.name == :! && node.receiver && node.arguments.nil?
          way, truth = test(node.receiver || node, true_names)
          return [way, truth.nil? ? nil : !truth]
        end
        asked = node.receiver
        return [:open, false] if node.name == :nil? && asked.is_a?(Prism::LocalVariableReadNode) && asked.name == @name && node.arguments.nil?

        [visit(node, true_names), nil]
      else [visit(node, true_names), nil]
      end
    end

    # Whether the node itself hands the local on.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def reads?(node)
      case node
      when Prism::LocalVariableReadNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode then node.name == @name
      when Prism::ForwardingSuperNode then true
      else false
      end
    end

    # @rbs top: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def under(top)
      found = [] #: Array[Prism::Node]
      waiting = [top] #: Array[Prism::Node]
      while (node = waiting.pop)
        found << node
        waiting.concat(node.compact_child_nodes)
      end
      found
    end
  end
end
