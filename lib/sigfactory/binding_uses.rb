# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # Pure: a library's Ruby text in, the first line where it takes the
  # Binding of someone else's frame, such as `block.binding`, and may write
  # a local through it, out. Reflect asks it of the files the booted app has
  # loaded, and FrameWrites counts the answer as it counts such a place in
  # the app's own text. It knows Prism and nothing of files or gems.
  #
  # A place is quiet only where the text shows that nothing but a read
  # follows: a Binding kept, returned, or passed on may be written through
  # by code far from it. A template engine that runs a template in a Binding
  # its caller hands it takes none itself; the caller's text shows that one.
  module BindingUses
    # What a Binding answers and no local changes by.
    READS = %i[local_variable_get local_variable_defined? local_variables receiver source_location].freeze #: Array[Symbol]

    # The gems whose purpose is to let a person at a prompt run code in a
    # frame. They hold Bindings everywhere, and write a local only when that
    # person types the write.
    PROMPTS = %w[irb debug pry byebug web-console bindex better_errors binding_of_caller].freeze #: Array[String]

    # Active Support's assertions that run a string their caller hands them
    # in the frame of the caller's block, and the file that defines them. The
    # string stands in the app's own text, so FrameWrites reads it there and
    # the file is quiet: every other Binding it takes would count.
    ASSERTIONS = %i[assert_difference assert_no_difference assert_changes assert_no_changes].freeze #: Array[Symbol]
    ASSERTIONS_FILE = "activesupport lib/active_support/testing/assertions.rb" #: String

    # A text with none of these takes no Binding, so it is not parsed.
    MAY = /\bbinding\b|_trace_func\b/n #: Regexp

    # The calls whose handler gets the Binding of each line that runs.
    TRACES = %i[set_trace_func add_trace_func].freeze #: Array[Symbol]

    # The calls that run a string in the frame they stand in.
    EVALS = %i[eval instance_eval class_eval module_eval].freeze #: Array[Symbol]

    # The calls that run their block with the receiver as self. Only the
    # block that a method takes is known to be a Proc: Rack and Sprockets
    # take a binding so of an object of their own.
    ON_SELF = %i[instance_eval instance_exec].freeze #: Array[Symbol]

    # The calls that run a method object on the object they are given.
    BINDS = %i[bind bind_call].freeze #: Array[Symbol]

    # What a string of code may call to write a local with no write of its
    # own, by a call or by a name.
    RUNS = (EVALS + TRACES + %i[binding local_variable_set]).freeze #: Array[Symbol]

    # The calls that take the name of the method to call.
    BY_NAME = %i[send public_send __send__ try try! method public_method instance_method public_instance_method singleton_method].freeze #: Array[Symbol]

    # A bare `binding` in a method that a Proc answers may be the frame of a
    # caller's block too. A text shows that only of a method it puts on one
    # object, as `def block.frame`; of the others Reflect asks the methods
    # themselves (own?), since a class may be opened under any name.
    # @rbs text: String
    # @rbs asserts: bool
    #: (String, ?asserts: bool) -> Integer?
    def self.writer(text, asserts: false) = places(text, asserts:).compact.first

    # The first line that may write a local of any frame, and the first one
    # that reaches a frame only through a block of it, as `block.binding`
    # does: a def that holds no block keeps its locals from that one. The
    # receiver may be a TracePoint, which has the Binding of any frame, so
    # who asks has to see that nothing hands the text one (traces?).
    # @rbs text: String
    # @rbs asserts: bool
    #: (String, ?asserts: bool) -> [Integer?, Integer?]
    def self.places(text, asserts: false)
      by_block = nil #: Integer?
      return [nil, nil] unless text.b.match?(MAY)

      result = Trees.parse(text)
      # A template of a generator is no Ruby that ran.
      return [nil, nil] unless result.success?

      quiet = Set.new.compare_by_identity #: Set[Prism::Node]
      # A Binding answers what a refinement or a method_missing gives it.
      closed = Binding.instance_method(:method_missing).owner == BasicObject && !result.value.breadth_first_search { |node| node.is_a?(Prism::CallNode) && node.name == :refine && constant(node.arguments&.arguments&.first) == "Binding" }
      queue = [[result.value, false, Set.new]] #: Array[[Prism::Node, bool, Set[Symbol]]]
      while (node, in_proc, given = queue.shift)
        given = given(node) if node.is_a?(Prism::DefNode)
        if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          in_proc = false
        elsif (node.is_a?(Prism::SingletonClassNode) && other?(node.expression)) || (node.is_a?(Prism::DefNode) && other?(node.receiver))
          in_proc = true
        end
        case node
        when Prism::IfNode, Prism::UnlessNode then quiet.merge(tested(node.predicate))
        when Prism::BlockArgumentNode then return [node.location.start_line, by_block] if named?(node.expression)
        when Prism::AliasMethodNode then return [node.location.start_line, by_block] if named?(node.old_name)
        when Prism::CallNode
          receiver = node.receiver
          block = node.block
          first = node.arguments&.arguments&.first
          to_given = receiver.is_a?(Prism::LocalVariableReadNode) && given.include?(receiver.name)
          return [node.location.start_line, by_block] if handed(node).any? { named?(_1) } || (to_given && (node.name == :extend || (node.name == :instance_eval && first && !reads?(first))))
          # A method of a module that no Proc includes, bound to the block.
          return [node.location.start_line, by_block] if BINDS.include?(node.name) && first.is_a?(Prism::LocalVariableReadNode) && given.include?(first.name)

          if block.is_a?(Prism::BlockNode) && ((node.name == :define_singleton_method && other?(receiver)) || (to_given && ON_SELF.include?(node.name)))
            queue << [block, true, given]
            quiet << block
          end
          # A name a Binding does not answer raises on one, so the value is
          # another object that has a binding of its own, as a parser's is.
          if receiver && (READS.include?(node.name) || (closed && !Binding.method_defined?(node.name)) || (node.name == :eval && reads?(node.arguments&.arguments&.first))) then quiet << receiver
          elsif node.name == :eval && (receiver.nil? || receiver.slice == "Kernel")
            code, frame = node.arguments&.arguments
            quiet << frame if frame && (asserts || reads?(code))
          elsif asserts && node.name == :_expression_to_callable
            quiet.merge(node.arguments&.arguments || [])
          end
          return [node.location.start_line, by_block] if TRACES.include?(node.name) && !drops?(node.arguments&.arguments&.first, result.value)

          by_block ||= node.location.start_line if gives?(node, in_proc) && !quiet.include?(node)
        end
        node.compact_child_nodes.each { queue << [_1, in_proc, given] unless _1.is_a?(Prism::BlockNode) && quiet.include?(_1) }
      end
      [nil, by_block]
    end

    # What gives the Binding of any frame: a trace, and the inspector of
    # frames that the gem debug_inspector writes in C, as binding_of_caller uses.
    ANY_FRAME = /TracePoint|DebugInspector|debug_inspector|binding_of_caller|\bof_caller\b/n #: Regexp

    # Whether a text names what gives the Binding of a frame that holds no
    # block. A comment counts too: the words are rare.
    # @rbs text: String
    #: (String) -> bool
    def self.traces?(text) = text.b.match?(ANY_FRAME)

    # The locals of a method that hold the block it takes: its parameter,
    # and each one that another of them is written to.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Set[Symbol]
    def self.given(node)
      block = node.parameters&.block
      names = Set.new #: Set[Symbol]
      names << block.name if block.is_a?(Prism::BlockParameterNode) && block.name
      return names if names.empty?

      writes = node.breadth_first_search_all { _1.is_a?(Prism::LocalVariableWriteNode) }
      loop do
        size = names.size
        writes.each { |each| names << each.name if each.is_a?(Prism::LocalVariableWriteNode) && (from = each.value).is_a?(Prism::LocalVariableReadNode) && names.include?(from.name) }
        return names if names.size == size
      end
    end

    # The nodes a condition only tests.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.tested(node)
      node.is_a?(Prism::AndNode) || node.is_a?(Prism::OrNode) ? tested(node.left) + tested(node.right) : [node]
    end

    # Whether the method that a text writes on the line may take the Binding
    # of the object that answers it, which is the frame of the block where
    # that object is a Proc. A line with no def or block on it is of a
    # method made from a string, so any `binding` in the text counts.
    # @rbs text: String
    # @rbs line: Integer
    #: (String, Integer) -> bool
    def self.own?(text, line)
      return false unless text.b.match?(MAY)

      made = [Prism::DefNode, Prism::BlockNode, Prism::LambdaNode]
      # A line may hold several, and the place of a method is its line alone.
      found = Trees.parse(text).value.breadth_first_search_all { |node| node.location.start_line == line && made.any? { node.is_a?(_1) } }
      found.empty? || found.any? { |each| each.breadth_first_search { |node| node.is_a?(Prism::CallNode) && gives?(node, true) } }
    end

    # Whether the call gives the Binding of a frame that is not the call's
    # own. A bare `binding` is the text's own frame, except in a method of
    # a Proc, where it is the Proc's.
    # @rbs node: Prism::CallNode
    # @rbs in_proc: bool
    #: (Prism::CallNode, bool) -> bool
    def self.gives?(node, in_proc)
      return false unless node.name == :binding && node.arguments.nil?

      node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? in_proc : true
    end

    # What gives a trace's Binding, its fifth value, on without its name.
    HANDS_ON = [Prism::ForwardingSuperNode, Prism::NumberedParametersNode, Prism::ItParametersNode].freeze #: Array[singleton(Prism::Node)]

    # Whether a trace gets a handler that never reads the Binding it
    # is called with: nil, which ends a trace, a lambda, or a method that the
    # text defines, as in `set_trace_func method(:trace).to_proc`.
    # @rbs handler: Prism::Node?
    # @rbs tree: Prism::Node
    #: (Prism::Node?, Prism::Node) -> bool
    def self.drops?(handler, tree)
      return true if handler.is_a?(Prism::NilNode)
      return ignores?(handler.parameters, handler.body) if handler.is_a?(Prism::LambdaNode)
      return false unless handler.is_a?(Prism::CallNode)

      block = handler.block
      return ignores?(block.parameters, block.body) if handler.name == :proc && handler.receiver.nil? && block.is_a?(Prism::BlockNode)

      from = handler.name == :to_proc ? handler.receiver : handler
      name = from.arguments&.arguments&.first if from.is_a?(Prism::CallNode) && from.name == :method && from.receiver.nil?
      return false unless name.is_a?(Prism::SymbolNode)

      defs = tree.breadth_first_search_all { _1.is_a?(Prism::DefNode) && _1.name.to_s == name.unescaped }
      defs.any? && defs.all? { |each| each.is_a?(Prism::DefNode) && ignores?(each.parameters, each.body) }
    end

    # @rbs parameters: Prism::Node?
    # @rbs body: Prism::Node?
    #: (Prism::Node?, Prism::Node?) -> bool
    def self.ignores?(parameters, body)
      parameters = parameters.parameters if parameters.is_a?(Prism::BlockParametersNode)
      return false if HANDS_ON.any? { parameters.is_a?(_1) } || (parameters.is_a?(Prism::ParametersNode) && parameters.keyword_rest.is_a?(Prism::ForwardingParameterNode))
      return true if parameters.nil? || body.nil?
      return false unless parameters.is_a?(Prism::ParametersNode) && parameters.rest.nil? && parameters.optionals.empty? && parameters.posts.empty?

      return true if parameters.requireds.size < 5

      frame = parameters.requireds[4]
      return false unless frame.is_a?(Prism::RequiredParameterNode)

      body.breadth_first_search { |node| (node.is_a?(Prism::LocalVariableReadNode) && node.name == frame.name) || HANDS_ON.any? { node.is_a?(_1) } || (node.is_a?(Prism::CallNode) && %i[binding eval].include?(node.name)) }.nil?
    end

    # Whether a symbol or a string is the name `binding`.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.named?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.b == "binding"

    # The arguments of a call that name a method it calls, or makes another
    # method call. Any other use of the word, as in a lexer's list of
    # Ruby's own methods or the name of an option, is data.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.handed(node)
      arguments = node.arguments&.arguments || []
      if BY_NAME.include?(node.name)
        # `send(:public_send, :binding)` names the call it makes, and that one's.
        by_name = arguments.take_while { |each| each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode) ? BY_NAME.any? { _1.name == each.unescaped } : false }
        return arguments.first(by_name.size + 1)
      end

      case node.name
      when :to_proc then [node.receiver].compact
      when :alias_method then arguments.drop(1)
      when :delegate, :instance_delegate, :single_delegate then arguments.flat_map { delegated(_1) }
      # The first name is what the calls go to.
      when :def_delegator, :def_delegators, :def_instance_delegator, :def_instance_delegators, :def_single_delegator, :def_single_delegators then arguments.drop(1).first(node.name.end_with?("s") ? arguments.size : 1)
      else [] #: Array[Prism::Node]
      end
    end

    # The names in an argument of a delegation: Active Support takes them one
    # by one, and Forwardable as the key of the object they go to, alone or
    # in a list.
    # @rbs argument: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.delegated(argument)
      return [argument] unless argument.is_a?(Prism::KeywordHashNode) || argument.is_a?(Prism::HashNode)

      argument.elements.flat_map do |pair|
        key = pair.key if pair.is_a?(Prism::AssocNode)
        key.is_a?(Prism::ArrayNode) ? key.elements : [key].compact
      end
    end

    # Whether an object that code runs on may be a Proc the caller made: it
    # is no constant and not the text's own self.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.other?(node) = !(node.nil? || node.is_a?(Prism::SelfNode) || constant(node))

    # The path of a constant as written, with no `::` in front.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.constant(node)
      node.slice.delete_prefix("::") if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
    end

    # Whether an argument of one of ASSERTIONS may hand it a string that
    # writes a local: a list or a hash holds several, and a lambda runs in
    # its own text.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.writes?(node)
      case node
      when Prism::LambdaNode, Prism::NilNode then false
      when Prism::ArrayNode then node.elements.any? { writes?(_1) }
      when Prism::HashNode, Prism::KeywordHashNode then node.elements.any? { !_1.is_a?(Prism::AssocNode) || writes?(_1.key) }
      when Prism::StringNode then !reads?(node)
      else true
      end
    end

    # Whether a string of code, written out, writes no local of the frame it
    # runs in and hands that frame on to nothing.
    # @rbs code: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.reads?(code)
      return false unless code.is_a?(Prism::StringNode)

      result = Trees.parse(code.unescaped)
      return false unless result.success?

      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.shift)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
             Prism::LocalVariableTargetNode
          return false
        when Prism::SymbolNode, Prism::StringNode
          return false if RUNS.any? { _1.name == node.unescaped.b }
        when Prism::CallNode
          name = node.arguments&.arguments&.first
          return false if RUNS.include?(node.name) || (BY_NAME.include?(node.name) && !name.is_a?(Prism::SymbolNode) && !name.is_a?(Prism::StringNode))
        end
        queue.concat(node.compact_child_nodes)
      end
      true
    end
  end
end
