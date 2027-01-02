# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../ends/format_arms"
require_relative "../next_values"
require_relative "captured_self"
require_relative "../specs"
require_relative "../trees"

module Sigfactory
  # Pure: the texts and the calls the checker found in them in, the defs and
  # lines whose types stand on a block that may run on another object, out.
  #
  # In `builder.on { total = price }`, the checkers read `price` on the
  # object around the block. A method that hands its block to instance_exec
  # runs it on another object, whose `price` may give anything, and no
  # signature says so unless someone wrote `[self: T]`. So a call on self, or
  # an instance variable, in a block is the object's own only where the
  # method that gets the block is known to run it as it is:
  #
  # - a method of the texts that only yields to its block, calls it, or hands
  #   it to such a method;
  # - a method whose signature a person wrote or a contract gives (typed);
  # - a method by one of the names of Parameters::ITERATORS that no text
  #   defines, on any receiver, as for the names a block calls;
  # - a helper of a test by one of the names of Parameters::YIELDERS, called
  #   on self, that no text defines, or a method of STUBS: each yields to the
  #   block or calls it;
  # - a call that opens an example group of RSpec with a class of its own
  #   (Specs): the block runs on that class, and a note in the text says so to
  #   the checkers;
  # - a call that names a format on what `respond_to` hands its block:
  #   Action Controller keeps that block and calls it. The caller says which
  #   names of a format still reach Action Pack's own methods (arms).
  #
  # The value may leave the block by `return` or `break`, by a local from
  # outside it, by an instance variable, or as an argument of a call.
  #
  # It knows Prism and nothing of Steep, files, or Rails.
  class BlockSelves
    # @rbs @changes: Set[Symbol]
    # @rbs @blocks: Array[Block]
    # @rbs @groups: Set[String]
    # @rbs @kept: Hash[String, bool]
    # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
    # @rbs @defs: Hash[String, Array[[String, String, Prism::DefNode]]]
    # @rbs @typed: ^(String) -> bool

    # One block with a value of self that leaves it: the call that gets it,
    # by its line and its name, the line of the def around it, nil where the
    # value stays on lines of its own, those lines, and whether the block is
    # the body of an example group. arm is the line of the `respond_to` whose
    # format the call names, nil for any other call.
    Block = Data.define(
      :path, #: String
      :line, #: Integer
      :name, #: String
      :scope, #: Integer?
      :lines, #: Set[Integer]
      :grouped, #: bool
      :arm #: Integer?
    )

    # The calls on a block parameter that run the block as it is, or ask
    # something of it.
    ASKS = %i[call yield () [] nil? arity parameters lambda? !].to_set.freeze #: Set[Symbol]

    # The methods that a gem for stand-ins gives every object: `Time.stub(:now,
    # noon) { ... }` calls the block as it was written.
    STUBS = %w[::Object#stub].freeze #: Array[String]

    # The names of an arm whose own bodies no contract reads.
    BOTH = %i[any all].freeze #: Array[Symbol]

    # texts are the texts whose calls the checker answers, others the rest
    # of the code that may run. typed says of a method as the checker names
    # it (`::Shop#each`) whether a signature that a person wrote, or a
    # contract, declares its block.
    # @rbs texts: Hash[String, String]
    # @rbs others: Hash[String, String]
    # @rbs typed: ^(String) -> bool
    # @rbs changes: Set[Symbol] -- the methods whose signature gives their block another self
    # @rbs groups: Set[String] -- the example groups that a note names, by their class
    #: (Hash[String, String], Hash[String, String], ^(String) -> bool, ?Set[Symbol], ?groups: Set[String]) -> void
    def initialize(texts, others, typed, changes = CapturedSelf::CHANGES, groups: Set.new)
      @typed = typed
      @changes = changes
      @groups = groups
      @blocks = [] #: Array[Block]
      @defs = {} #: Hash[String, Array[[String, String, Prism::DefNode]]]
      @kept = {} #: Hash[String, bool]
      @calls = {} #: Hash[[String, Integer, String], Array[Parameters::Call]]
      texts.each do |path, text|
        tree = Trees.parse(text).value
        defs(tree, path)
        scopes(tree) { |scope| scan(scope, path) }
      end
      others.each { |path, text| defs(Trees.parse(text).value, path) }
    end

    # The defs whose result may stand on such a block, each with the reason,
    # and the lines of the calls and the instance variable writes whose
    # value may. displaced says whether the app may answer a format's name in
    # place of Action Pack, and is nil where no `respond_to` is known to run
    # its arms on the self around them.
    # @rbs calls: Array[Parameters::Call]
    # @rbs displaced: (^(Symbol) -> bool)?
    #: (Array[Parameters::Call], ?displaced: (^(Symbol) -> bool)?) -> [Hash[[String, Integer], String], Set[[String, Integer]]]
    def affected(calls, displaced: nil)
      defs = {} #: Hash[[String, Integer], String]
      lines = Set.new #: Set[[String, Integer]]
      return [defs, lines] if @blocks.empty?

      @calls = calls.group_by { [_1.path, _1.line, _1.name] }
      @kept = {}
      @blocks.each do |block|
        next if keeps?(block.path, block.line, block.name, grouped: block.grouped)
        next if displaced && arm?(block, displaced)

        defs[[block.path, block.scope]] ||= "`#{block.name}` on line #{block.line} may run its block on another object, and a value of the block that stands on self leaves it" if block.scope
        block.lines.each { lines << [block.path, _1] }
      end
      [defs, lines]
    end

    private

    # Whether a call names a format on what Action Controller's `respond_to`
    # handed its block. No signature of the collector says how it runs the
    # block, so only the names that Action Pack defines count, and only
    # where no text defines one of them.
    # @rbs block: Block
    # @rbs displaced: ^(Symbol) -> bool
    #: (Block, ^(Symbol) -> bool) -> bool
    def arm?(block, displaced)
      arm = block.arm or return false
      name = block.name.to_sym
      return false if !FormatArms::FORMATS.include?(name) || BOTH.include?(name) || @defs.key?(block.name) || displaced.(name)

      responding = @calls.fetch([block.path, arm, "respond_to"], []) #: Array[Parameters::Call]
      named = @calls.fetch([block.path, block.line, block.name], []) #: Array[Parameters::Call]
      !responding.empty? && responding.all? { _1.reached == [FormatArms::MIME_RESPONDS] } &&
        !named.empty? && named.all? { _1.reached == ["::AbstractController::Collector##{block.name}"] }
    end

    # The calls that name a format on the one parameter of the block that a
    # `respond_to` on self gets, by the node, each with the line of the
    # `respond_to`.
    # @rbs scope: Prism::Node
    #: (Prism::Node) -> Hash[Prism::Node, Integer]
    def arms(scope)
      empty = {} #: Hash[Prism::Node, Integer]
      found = empty.compare_by_identity
      each_in(scope, scope) do |node, _|
        next unless node.is_a?(Prism::CallNode) && node.name == :respond_to && node.receiver.nil?

        block = node.block
        next unless block.is_a?(Prism::BlockNode)

        taken = block.parameters
        parameters = taken.parameters if taken.is_a?(Prism::BlockParametersNode)
        format = parameters.requireds.first if parameters && parameters.compact_child_nodes.size == 1
        next unless format.is_a?(Prism::RequiredParameterNode)

        inner = [] #: Array[[Prism::Node, Integer]]
        each_in(block, block) { |each, depth| inner << [each, depth] }
        next if inner.any? { |each, _| written?(each, format.name) }

        inner.each do |each, depth|
          receiver = each.receiver if each.is_a?(Prism::CallNode)
          found[each] = node.location.start_line if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == format.name && receiver.depth == depth
        end
      end
      found
    end

    # Whether a node gives a local of the name another value.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def written?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
        node.name == name
      else false
      end
    end

    # Whether every method that a call at the place reaches runs the block
    # it gets on the self around it.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs name: String
    # @rbs passed: bool -- whether the call gets a block that was made elsewhere
    # @rbs grouped: bool
    #: (String, Integer, String, ?passed: bool, ?grouped: bool) -> bool
    def keeps?(path, line, name, passed: false, grouped: false)
      # A block made a value may go anywhere.
      return false if %w[proc lambda].include?(name) || passed && @changes.include?(name.to_sym)

      found = @calls.fetch([path, line, name], []) #: Array[Parameters::Call]
      # A class made by the call is the self of its block, and a Proc is a
      # value too.
      return false if %w[new define].include?(name) && found.any? { [*CapturedSelf::MAKERS, "Proc"].include?(_1.receiver_type.to_s[/\Asingleton\(::(\w+)\)\z/, 1]) }

      reached = found.flat_map { _1.kind == "typed" ? _1.reached.map { |method| method.sub(/\.new\z/, "#initialize") } : [nil] }
      name = "initialize" if name == "new"
      reached = [nil] if reached.empty?
      written = @defs.key?(name)
      return false if written && !kept?(name)

      return true if grouped || Parameters::ITERATORS.include?(name) || (Parameters::YIELDERS.include?(name) && !found.empty? && found.all? { _1.receiver.nil? || _1.receiver == "self" })

      reached.all? { |method| method && (@typed.(method) || STUBS.include?(method) || written && texts_own?(method, name)) }
    end

    # Whether the texts define the method that the checker named. A def
    # stands for its class here by its name alone, since every def of the
    # name was asked.
    # @rbs method: String
    # @rbs name: String
    #: (String, String) -> bool
    def texts_own?(method, name) = @defs.fetch(name, []).any? { |owner, _, _| method.delete_prefix("::").split(/[#.]/).first == owner }

    # Whether every def of the name in the texts runs the block it gets on
    # the self around it.
    # @rbs name: String
    #: (String) -> bool
    def kept?(name)
      # A def that hands its block to itself keeps it where all else does.
      @kept.fetch(name) do
        @kept[name] = true
        @kept[name] = @defs.fetch(name, []).all? { |_, path, node| keeps_block?(node, path) }
      end
    end

    # Whether a def only yields to its block, calls it, asks something of
    # it, or hands it to a method that does so.
    # @rbs node: Prism::DefNode
    # @rbs path: String
    #: (Prism::DefNode, String) -> bool
    def keeps_block?(node, path)
      parameters = node.parameters
      # `...` and a super with no parentheses hand the block on unseen.
      return false if parameters&.keyword_rest.is_a?(Prism::ForwardingParameterNode)

      block = parameters&.block
      name = block.name if block.is_a?(Prism::BlockParameterNode)
      queue = [node.body].compact #: Array[Prism::Node]
      while (each = queue.shift)
        case each
        when Prism::ForwardingSuperNode, Prism::SuperNode
          return false unless each.block
        when Prism::LocalVariableReadNode
          return false if name && each.name == name
        when Prism::CallNode
          receiver = each.receiver
          if name && receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == name && ASKS.include?(each.name)
            queue.concat([each.arguments, each.block].compact)
            next
          end
          passed = each.block
          if passed.is_a?(Prism::BlockArgumentNode) && handed?(passed, name)
            return false unless keeps?(path, each.location.start_line, each.name.to_s, passed: true)

            queue.concat([receiver, each.arguments].compact)
            next
          end
        when Prism::BlockArgumentNode
          return false if handed?(each, name)
        when Prism::IfNode, Prism::UnlessNode
          test = each.predicate
          if test.is_a?(Prism::LocalVariableReadNode) && test.name == name
            queue.concat(each.compact_child_nodes.reject { _1.equal?(test) })
            next
          end
        when Prism::DefNode
          next
        end
        queue.concat(each.compact_child_nodes)
      end
      true
    end

    # Whether `&name` or a bare `&` hands on the block of the def.
    # @rbs argument: Prism::BlockArgumentNode
    # @rbs name: Symbol?
    #: (Prism::BlockArgumentNode, Symbol?) -> bool
    def handed?(argument, name)
      value = argument.expression
      value.nil? || value.is_a?(Prism::LocalVariableReadNode) && value.name == name
    end

    # @rbs tree: Prism::Node
    # @rbs path: String
    # @rbs nesting: Array[String]
    #: (Prism::Node, String, ?Array[String]) -> void
    def defs(tree, path, nesting = [])
      if tree.is_a?(Prism::DefNode)
        (@defs[tree.name.to_s] ||= []) << [nesting.join("::"), path, tree]
      elsif tree.is_a?(Prism::ClassNode) || tree.is_a?(Prism::ModuleNode)
        nesting += [tree.constant_path.slice.delete_prefix("::")]
      end
      tree.compact_child_nodes.each { defs(_1, path, nesting) }
    end

    # Yields each body with locals of its own.
    # @rbs node: Prism::Node
    # @rbs &found: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def scopes(node, &found)
      found.call(node) if node.is_a?(Prism::ProgramNode) || NextValues::SCOPES.any? { node.is_a?(_1) }
      node.compact_child_nodes.each { scopes(_1, &found) }
    end

    # Records each block of a scope that a value of self leaves.
    # @rbs scope: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> void
    def scan(scope, path)
      named = arms(scope)
      each_in(scope, scope) do |node, _|
        body, line, name =
          case node
          when Prism::CallNode, Prism::SuperNode, Prism::ForwardingSuperNode
            block = node.block
            next unless block.is_a?(Prism::BlockNode)

            [block, node.location.start_line, node.is_a?(Prism::CallNode) ? node.name.to_s : "super"]
          when Prism::LambdaNode then [node, node.location.start_line, "->"]
          else next
          end
        left, lines = exits(scope, body)
        next unless left || !lines.empty?

        @blocks << Block.new(path: path, line: line, name: name, scope: (scope.location.start_line if left), lines: lines, grouped: grouped?(node, path), arm: named[node])
      end
    end

    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> bool
    def grouped?(node, path)
      line = @groups.empty? ? nil : Specs.opening(node)
      !line.nil? && @groups.include?(Specs.name(path, line))
    end

    # Whether a value of self leaves the block of a scope by `return`,
    # `break`, or a local from outside it, and the lines of the calls and
    # the instance variable writes that carry one.
    # @rbs scope: Prism::Node
    # @rbs block: Prism::BlockNode | Prism::LambdaNode
    #: (Prism::Node, Prism::BlockNode | Prism::LambdaNode) -> [bool, Set[Integer]]
    def exits(scope, block)
      inner = [] #: Array[[Prism::Node, Integer]]
      each_in(block, block) { |node, depth| inner << [node, depth] }
      lines = Set.new #: Set[Integer]
      return [false, lines] unless inner.any? { |node, _| own?(node) }

      names = Set.new #: Set[Symbol]
      outside = Set.new #: Set[Symbol]
      loop do
        before = names.size
        inner.each do |node, depth|
          written(node).each do |name, value, at|
            next if names.include?(name) || !stands?(value, names)

            names << name
            outside << name if at > depth
          end
        end
        break if names.size == before
      end
      left = inner.any? { |node, _| (node.is_a?(Prism::ReturnNode) || node.is_a?(Prism::BreakNode)) && node.arguments && stands?(node.arguments, names) }
      inner.each { |node, _| lines << node.location.start_line if carries?(node, names, true) }
      unless outside.empty?
        left = true
        each_in(scope, scope) { |node, _| lines << node.location.start_line if carries?(node, outside, false) }
      end
      [left, lines]
    end

    # The locals a node writes, each with the value and how many blocks up it
    # stands.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[[Symbol, Prism::Node, Integer]]
    def written(node)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
        [[node.name, node.value, node.depth]]
      when Prism::MultiWriteNode
        targets = [*node.lefts, node.rest, *node.rights].compact #: Array[Prism::Node]
        found = [] #: Array[[Symbol, Prism::Node, Integer]]
        while (each = targets.shift)
          found << [each.name, node.value, each.depth] if each.is_a?(Prism::LocalVariableTargetNode)
          targets.concat(each.compact_child_nodes)
        end
        found
      else []
      end
    end

    # Whether a call passes, or a write of an instance variable stores, a
    # value that stands on self.
    # @rbs node: Prism::Node
    # @rbs names: Set[Symbol]
    # @rbs inside: bool -- whether self is the block's
    #: (Prism::Node, Set[Symbol], bool) -> bool
    def carries?(node, names, inside)
      value =
        case node
        when Prism::CallNode, Prism::SuperNode then node.arguments
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode then node.value
        when Prism::MultiWriteNode then node.value
        end
      !value.nil? && stands?(value, names, inside)
    end

    # Whether the type of a value may stand on self: a call on it, an
    # instance variable, or one of the names.
    # @rbs node: Prism::Node
    # @rbs names: Set[Symbol]
    # @rbs inside: bool
    #: (Prism::Node, Set[Symbol], ?bool) -> bool
    def stands?(node, names, inside = true)
      return true if inside && own?(node)

      case node
      when Prism::LocalVariableReadNode then names.include?(node.name)
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::DefinedNode, Prism::YieldNode, Prism::DefNode then false
      when Prism::StatementsNode then stands?(node.body.fetch(-1), names, inside)
      when Prism::IfNode, Prism::UnlessNode then node.compact_child_nodes.drop(1).any? { stands?(_1, names, inside) }
      else node.compact_child_nodes.any? { stands?(_1, names, inside) }
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def own?(node)
      case node
      when Prism::SelfNode, Prism::InstanceVariableReadNode, Prism::SuperNode, Prism::ForwardingSuperNode then true
      when Prism::CallNode then node.receiver.nil?
      else false
      end
    end

    # Every node of a scope but the scopes in it, with how many blocks of
    # the scope stand around it.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node
    # @rbs depth: Integer
    # @rbs &found: (Prism::Node, Integer) -> void
    #: (Prism::Node, Prism::Node, ?Integer) { (Prism::Node, Integer) -> void } -> void
    def each_in(node, scope, depth = 0, &found)
      found.call(node, depth) unless node.equal?(scope)
      node.compact_child_nodes.each do |child|
        next if NextValues::SCOPES.any? { child.is_a?(_1) }

        each_in(child, scope, child.is_a?(Prism::BlockNode) || child.is_a?(Prism::LambdaNode) ? depth + 1 : depth, &found)
      end
    end
  end
end
