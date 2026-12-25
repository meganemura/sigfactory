# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "registry"
require_relative "trees"

module Sigfactory
  # `story = Story.find(params[:id])` gives one record, or an array of them
  # where the parameter is an array. The signature of find says both, so a key
  # that no one can type leaves the local untyped. But where the def then asks
  # the value for something that no array answers (`story.id`), a run with an
  # array raises there, and one that goes on holds a record.
  #
  # The rounds of body inference read such a call with a string in place of its
  # key, `Story.find"params[:id]"`, as long as what it stands for, and take the
  # overload that gives one record. A check reads the text as it is.
  #
  # The rule is an allowlist, on a local alone: code after a raise can read an
  # instance variable. The write stands among the def's own statements, and
  # from there on each way through the def either raises so, or returns, or
  # never reads the local. A def with a rescue, an ensure, or a binding has
  # none. The caller says which names an array answers.
  #
  # Pure: a text in, the finds in it, or the text with each stand-in, out. It
  # knows Prism and nothing of files, facts, or Steep.
  module OneRecord
    # One such find: the model it starts from, what the def asks the value for
    # and an array must not answer, the names it calls on self while it counts
    # on an instance variable, and the place of its parentheses.
    Found = Data.define(
      :model, #: String
      :names, #: Array[String]
      :readers, #: Array[String]
      :from, #: Integer
      :to #: Integer
    )

    class Found
      # What the caller answers, whichever place of the text it stands at.
      #: () -> [String, Array[String], Array[String]]
      def asked = [model, names, readers]
    end

    # What a text holds that has one, for a look that parses nothing.
    LIKELY = /\.find\([^\n"\\]*\)/ #: Regexp
    QUOTED = /\.find"([^"\n]*)"/ #: Regexp

    # The calls that hand out the def's locals.
    BINDING = %i[binding eval instance_eval class_eval module_eval local_variable_get].freeze #: Array[Symbol]

    # The calls on self that may stand between a test of an instance variable
    # and the code that counts on it, where the app has no such method.
    READERS = %w[params].freeze #: Array[String]

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.of(text)
      return [] if !text.valid_encoding? || !text.match?(LIKELY)

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[Found]
      waiting = [result.value] #: Array[Prism::Node]
      while (node = waiting.pop)
        waiting.concat(node.compact_child_nodes)
        found.concat(in_def(node)) if node.is_a?(Prism::DefNode)
      end
      found
    end

    # The text of the rounds.
    # @rbs text: String
    # @rbs holds: Set[[String, Array[String], Array[String]]]
    #: (String, Set[[String, Array[String], Array[String]]]) -> String
    def self.written(text, holds)
      return text if holds.empty?

      found = of(text).select { holds.include?(_1.asked) }
      return text if found.empty?

      bytes = text.b
      found.each { |one| bytes[one.from] = bytes[one.to] = "\"" }
      bytes.force_encoding(text.encoding)
    end

    # A quote from the text of the rounds, as the app wrote it.
    # @rbs quote: String
    #: (String) -> String
    def self.unwritten(quote) = quote.include?(".find\"") ? quote.gsub(QUOTED) { ".find(#{Regexp.last_match(1)})" } : quote

    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Array[Found]
    def self.in_def(node)
      body = node.body
      return [] unless body.is_a?(Prism::StatementsNode) && node.location.slice.include?(".find(")

      nodes = [body] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      return [] if nodes.any? { |each| guarded?(each) }

      lines = body.body
      (1...lines.size).filter_map { |count| read(lines.fetch(count - 1), lines.first(count), lines.drop(count)) }
    end
    private_class_method :in_def

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.guarded?(node)
      case node
      when Prism::RescueNode, Prism::EnsureNode, Prism::RescueModifierNode then true
      when Prism::CallNode then BINDING.include?(node.name)
      else false
      end
    end
    private_class_method :guarded?

    # @rbs line: Prism::Node
    # @rbs before: Array[Prism::Node]
    # @rbs after: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node], Array[Prism::Node]) -> Found?
    def self.read(line, before, after)
      write, test = line, nil #: [Prism::Node, Prism::Node?]
      if line.is_a?(Prism::IfNode)
        inside = line.statements&.body.to_a
        return unless inside.one? && line.subsequent.nil?

        write, test = inside.fetch(0), line.predicate
      end
      return unless write.is_a?(Prism::LocalVariableWriteNode) || write.is_a?(Prism::LocalVariableOrWriteNode)

      call = write.value
      return unless call.is_a?(Prism::CallNode) && (model = model_of(call)) && (from = call.opening_loc&.start_offset) && (to = call.closing_loc&.start_offset)

      way = Way.new(write.name)
      return if before.any? { way.lent?(_1) } || way.reads?(call) || (test && way.reads?(test))

      way.took(test) if test
      way.pass(call)
      return if way.through(after) == :seen

      Found.new(model:, names: way.names.uniq.sort, readers: way.readers.uniq.sort, from:, to:)
    end
    private_class_method :read

    # The model a find starts from, where it has one key in parentheses and
    # stands on the model itself or on a relation of it.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def self.model_of(call)
      key = call.arguments&.arguments.to_a
      return unless call.name == :find && call.block.nil? && !call.safe_navigation? && key.one? && call.opening == "(" && call.closing == ")"

      inside = key.fetch(0)
      return if inside.is_a?(Prism::SplatNode) || inside.is_a?(Prism::KeywordHashNode) || inside.is_a?(Prism::ForwardingArgumentsNode)
      return unless call.slice.end_with?(".find(#{inside.slice})") && !inside.slice.match?(/["\\\n]|\#[{@$]/)

      root(call.receiver)
    end
    private_class_method :model_of

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.root(node)
      case node
      when Prism::ConstantReadNode, Prism::ConstantPathNode then node.slice
      when Prism::CallNode
        root(node.receiver) if node.block.nil? && !node.safe_navigation? && Registry.find(node.name.to_s, :relation)&.returns == :relation
      end
    end
    private_class_method :root

    # The ways through the statements after the write, taken with an array in
    # the local. Each node says what comes of it: the def ends there (:left),
    # the local gets out or its use is not known (:seen), or neither (:on).
    class Way
      # @rbs @local: Symbol
      # @rbs @held: Set[Symbol]

      attr_reader :names #: Array[String]
      attr_reader :readers #: Array[String]

      # @rbs local: Symbol
      #: (Symbol) -> void
      def initialize(local)
        @local = local
        # The instance variables that hold a value here.
        @held = Set.new #: Set[Symbol]
        @names = [] #: Array[String]
        @readers = [] #: Array[String]
      end

      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> bool
      def reads?(node)
        waiting = [node].compact #: Array[Prism::Node]
        while (one = waiting.pop)
          return true if one.respond_to?(:name) && (_ = one).name == @local && one.class.name.to_s.include?("LocalVariable")

          waiting.concat(one.compact_child_nodes)
        end
        false
      end

      # Whether a block or a lambda of the node holds the local.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def lent?(node)
        waiting = [node] #: Array[Prism::Node]
        while (one = waiting.pop)
          return true if (one.is_a?(Prism::BlockNode) || one.is_a?(Prism::LambdaNode)) && reads?(one)

          waiting.concat(one.compact_child_nodes)
        end
        false
      end

      # The test was true.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> void
      def took(node)
        case node
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.one? ? took(body.body.fetch(0)) : pass(node)
        when Prism::AndNode
          took(node.left)
          took(node.right)
        when Prism::InstanceVariableReadNode then @held << node.name
        when Prism::CallNode
          pass(node)
          under = node.receiver
          @held << under.name if node.safe_navigation? && under.is_a?(Prism::InstanceVariableReadNode) && node.arguments.nil? && node.block.nil?
        else pass(node)
        end
      end

      # The node ran, and does not read the local. Code of the app that it
      # may run on self can write each variable.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> void
      def pass(node)
        waiting = [node] #: Array[Prism::Node]
        while (one = waiting.pop)
          case one
          when Prism::CallNode then ran(one)
          when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode then @held.clear
          when Prism::InstanceVariableTargetNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
            @held.delete(one.name)
          end
          waiting.concat(one.compact_child_nodes)
        end
      end

      # @rbs nodes: Array[Prism::Node?]
      #: (Array[Prism::Node?]) -> Symbol
      def through(nodes)
        nodes.each do |node|
          next if node.nil?

          to = use(node)
          return to unless to == :on
        end
        :on
      end

      private

      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> void
      def ran(call)
        return unless call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)

        name = call.name.to_s
        READERS.include?(name) && call.arguments.nil? && call.block.nil? ? @readers << name : @held.clear
      end

      # @rbs node: Prism::Node
      #: (Prism::Node) -> Symbol
      def use(node)
        case node
        when Prism::StatementsNode then through(node.body)
        when Prism::ParenthesesNode, Prism::ElseNode, Prism::ArgumentsNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::ImplicitNode,
             Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode
          through(node.compact_child_nodes)
        when Prism::ReturnNode
          to = through([node.arguments])
          to == :on ? :left : to
        when Prism::LocalVariableWriteNode then node.name == @local ? :seen : use(node.value)
        when Prism::InstanceVariableWriteNode
          to = use(node.value)
          @held.delete(node.name)
          to
        when Prism::IfNode then fork(node.predicate, node.statements, node.subsequent)
        when Prism::UnlessNode then fork(node.predicate, node.else_clause, node.statements)
        when Prism::AndNode
          to, holds = test(node.left)
          to == :on ? maybe(use_if(node.right, holds != false), holds == true) : to
        when Prism::OrNode
          to = use(node.left)
          to == :on ? maybe(use(node.right), false) : to
        when Prism::CallNode then call(node)
        else
          return :seen if reads?(node)

          pass(node)
          :on
        end
      end

      # What a part comes to that runs only under a condition.
      # @rbs to: Symbol
      # @rbs sure: bool
      #: (Symbol, bool) -> Symbol
      def maybe(to, sure) = to == :left && !sure ? :on : to

      # @rbs node: Prism::Node
      # @rbs runs: bool
      #: (Prism::Node, bool) -> Symbol
      def use_if(node, runs) = runs ? use(node) : :on

      # @rbs predicate: Prism::Node
      # @rbs yes: Prism::Node?
      # @rbs otherwise: Prism::Node?
      #: (Prism::Node, Prism::Node?, Prism::Node?) -> Symbol
      def fork(predicate, yes, otherwise)
        to, holds = test(predicate)
        return to unless to == :on
        return through([yes]) if holds == true
        return through([otherwise]) if holds == false

        ends = [through([yes]), through([otherwise])]
        return :seen if ends.include?(:seen)

        ends.uniq == [:left] ? :left : :on
      end

      # What comes of a node that is only tested, and whether it holds, nil
      # where that is not known. An array holds.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> [Symbol, bool?]
      def test(node)
        case node
        when Prism::LocalVariableReadNode then [:on, node.name == @local ? true : nil]
        when Prism::InstanceVariableReadNode then [:on, @held.include?(node.name) ? true : nil]
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.one? ? test(body.body.fetch(0)) : [use(node), nil]
        when Prism::AndNode, Prism::OrNode then both(node.left, node.right, node.is_a?(Prism::AndNode))
        when Prism::CallNode
          under = node.receiver
          return [use(node), nil] unless node.name == :! && under && node.arguments.nil?

          to, holds = test(under)
          [to, holds.nil? ? nil : !holds]
        else [use(node), nil]
        end
      end

      # @rbs left: Prism::Node
      # @rbs right: Prism::Node
      # @rbs all: bool
      #: (Prism::Node, Prism::Node, bool) -> [Symbol, bool?]
      def both(left, right, all)
        to, holds = test(left)
        return [to, nil] unless to == :on
        return [:on, holds] if holds == !all

        to, then_holds = test(right)
        return [to, then_holds] if holds == all || to == :seen
        # The right part ends the def, so past it the left part decided.
        return [:on, !all] if to == :left

        [:on, then_holds == !all ? !all : nil]
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> Symbol
      def call(node)
        under = node.receiver
        own = under.is_a?(Prism::LocalVariableReadNode) && under.name == @local
        return test(node).fetch(0) if own && node.name == :! && node.arguments.nil?

        to = own || under.nil? ? :on : use(under)
        return to unless to == :on

        block = node.block
        rest = through([node.arguments, (block.expression if block.is_a?(Prism::BlockArgumentNode))])
        return maybe(rest, !node.safe_navigation? || own) unless rest == :on

        if own
          @names << node.name.to_s
          return :left
        end
        return :seen if block.is_a?(Prism::BlockNode) && reads?(block)

        block ? pass(node) : ran(node)
        :on
      end
    end
    private_constant :Way
  end
end
