# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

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
    MAY = /\bbinding\b|\bset_trace_func\b/n #: Regexp

    # @rbs text: String
    # @rbs asserts: bool
    #: (String, ?asserts: bool) -> Integer?
    def self.writer(text, asserts: false)
      return nil unless text.b.match?(MAY)

      result = Prism.parse(text)
      # A template of a generator is no Ruby that ran.
      return nil unless result.success?

      quiet = Set.new.compare_by_identity #: Set[Prism::Node]
      queue = [[result.value, false]] #: Array[[Prism::Node, bool]]
      while (node, in_proc = queue.shift)
        in_proc = proc?(node) if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        case node
        when Prism::IfNode, Prism::UnlessNode then quiet.merge(tested(node.predicate))
        when Prism::CallNode
          receiver = node.receiver
          # A name a Binding does not answer raises on one, so the value is
          # another object that has a binding of its own, as a parser's is.
          if receiver && (READS.include?(node.name) || !Binding.method_defined?(node.name) || (node.name == :eval && reads?(node.arguments&.arguments&.first))) then quiet << receiver
          elsif node.name == :eval && (receiver.nil? || receiver.slice == "Kernel")
            code, frame = node.arguments&.arguments
            quiet << frame if frame && (asserts || reads?(code))
          elsif asserts && node.name == :_expression_to_callable
            quiet.merge(node.arguments&.arguments || [])
          end
          return node.location.start_line if (node.name == :set_trace_func && !drops?(node.arguments&.arguments&.first, result.value)) || (gives?(node, in_proc) && !quiet.include?(node))
        end
        node.compact_child_nodes.each { queue << [_1, in_proc] }
      end
      nil
    end

    # The nodes a condition only tests.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.tested(node)
      node.is_a?(Prism::AndNode) || node.is_a?(Prism::OrNode) ? tested(node.left) + tested(node.right) : [node]
    end

    # Whether the call gives the Binding of a frame that is not the call's
    # own. A bare `binding` is the text's own frame, except in a method of
    # Proc, where it is the Proc's.
    # @rbs node: Prism::CallNode
    # @rbs in_proc: bool
    #: (Prism::CallNode, bool) -> bool
    def self.gives?(node, in_proc)
      return false unless node.name == :binding && node.arguments.nil?

      node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? in_proc : true
    end

    # What gives a trace's Binding, its fifth value, on without its name.
    HANDS_ON = [Prism::ForwardingSuperNode, Prism::NumberedParametersNode, Prism::ItParametersNode].freeze #: Array[singleton(Prism::Node)]

    # Whether set_trace_func gets a handler that never reads the Binding it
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
      return false if HANDS_ON.any? { parameters.is_a?(_1) }
      return true if parameters.nil? || body.nil?
      return false unless parameters.is_a?(Prism::ParametersNode) && parameters.rest.nil? && parameters.optionals.empty? && parameters.posts.empty?

      return true if parameters.requireds.size < 5

      frame = parameters.requireds[4]
      return false unless frame.is_a?(Prism::RequiredParameterNode)

      body.breadth_first_search { |node| (node.is_a?(Prism::LocalVariableReadNode) && node.name == frame.name) || HANDS_ON.any? { node.is_a?(_1) } || (node.is_a?(Prism::CallNode) && %i[binding eval].include?(node.name)) }.nil?
    end

    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    #: (Prism::ClassNode | Prism::ModuleNode) -> bool
    def self.proc?(node) = node.constant_path.slice.delete_prefix("::") == "Proc"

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

      result = Prism.parse(code.unescaped)
      return false unless result.success?

      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.shift)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
             Prism::LocalVariableTargetNode
          return false
        when Prism::CallNode
          return false if %i[binding eval instance_eval local_variable_set send public_send __send__].include?(node.name)
        end
        queue.concat(node.compact_child_nodes)
      end
      true
    end
  end
end
