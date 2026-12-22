# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "given_names"
require_relative "literal"
require_relative "outline"

module Sigfactory
  # The type of each constant the app writes with a literal, as in
  # `MAX_EDIT_MINS = 90`. It is pure: the Ruby texts of the app and the text
  # of its other code in, the type of each constant by its path out. It
  # knows Prism and nothing of Steep, Rails, or files.
  #
  # A read of a constant names its last part, and which class Ruby finds it
  # in depends on when the read runs: before the assignment a class above
  # or around may answer. So the rule asks about the last part alone: every
  # write of the name, on any owner, gives one type. Which owner answers,
  # and when, then does not matter. What a library holds under the name
  # only the booted app can say (Facts#held_constants).
  #
  # A text that may write a constant it does not name gives no constant a
  # type, and `nil` gives none either: a constant that is always nil is
  # written to be replaced.
  module LiteralConstants
    # Taken as given, as a def body's type takes ClosedWorld::METHOD_PREMISE.
    PREMISE = "from the first read during the boot to the last, reloads included, no library holds, writes, or removes a constant " \
      "of that name but what the booted app showed, and what a computed require loads is one of the app's texts or a library's file" #: String

    # The methods the types of a compound literal stand on: a text that may
    # define one, on any owner or in a refinement, takes those types away.
    FREEZE = %w[freeze].freeze #: Array[String]
    ARITHMETIC = %w[+ - *].freeze #: Array[String]

    EVALS = %i[eval class_eval module_eval instance_eval].freeze #: Array[Symbol]
    # The calls that run a method by the name in their first argument.
    SENDS = %i[send public_send __send__ try try!].freeze #: Array[Symbol]
    # The calls that run a method by a name on what a collection holds.
    FOLDS = %i[inject reduce].freeze #: Array[Symbol]
    # The names that write a constant, run a string, or reach one that does.
    RUNNERS = [:const_set, *EVALS, *SENDS, *ClosedWorld::METHOD_OBJECTS].map(&:to_s).freeze #: Array[String]
    # The calls on a constant that give its value methods of its own.
    REOPENERS = %i[extend singleton_class define_singleton_method instance_eval instance_exec].freeze #: Array[Symbol]
    # The hooks that can answer a name with no write, or write one unasked.
    HOOKS = %w[const_missing const_added].freeze #: Array[String]
    # The calls that define a method by the name in their first argument.
    DEFINERS = %i[define_method define_singleton_method alias_method].freeze #: Array[Symbol]
    # What a template or another text no parser here reads may hold: a name
    # that writes a constant or runs a string, or a call by a computed name
    # with something to hand it.
    UNREAD = /\b(?:const_set|const_missing|stub_const|eval|class_eval|module_eval|instance_eval|InstructionSequence)\b|\.\s*(?:__send__|public_send|send)\b(?!\s*\(?\s*:\w|\s*\([^,()*&]*\))|\.\s*(?:public_|instance_)?method\s*\((?!\s*:\w)/ #: Regexp
    # The files that hold Ruby whose text is read here.
    RUBY_FILES = ["", ".rb", ".rake", ".ru"].freeze #: Array[String]

    # One write of a constant. path is its full name where the text settles
    # it: a statement of a class or module body, nested by plain names.
    # value is the node written, nil where the text does not show it.
    Write = Data.define(
      :name, #: String
      :path, #: String?
      :value #: Prism::Node?
    )

    # The type of each constant, by its path, that the texts settle.
    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String]
    #: (Hash[String, String], ?Array[String]) -> Hash[String, String]
    def self.types(texts, unread = [])
      none = {} #: Hash[String, String]
      return none if unread.any? { _1.match?(UNREAD) }

      parsed = texts.values.map { Prism.parse(_1) }
      return none unless parsed.all?(&:success?)

      reader = Reader.new(Selectors.new(parsed.map(&:value)))
      parsed.each { reader.read(_1.value) }
      reader.types
    end

    # The names a computed call can run: literals, or what the callers of
    # the method around it spell for one of its parameters.
    #
    # A method whose callers are asked about must not be run by a name
    # itself, since such a call would not show among its callers. The names
    # some call runs are literals (@run) or were given by callers (@passed);
    # a computed name that is neither makes the reader withhold every type,
    # so the two sets are complete wherever a type is written.
    class Selectors
      # @rbs @calls: Hash[Symbol, Array[Prism::CallNode]]
      # @rbs @defs: Hash[Symbol, Integer]
      # @rbs @run: Set[String]
      # @rbs @passed: Set[String]
      # @rbs @asked: Set[String]
      # @rbs @evaluated: Set[String]

      #: (Array[Prism::Node]) -> void
      def initialize(trees)
        @calls = {}
        @defs = Hash.new(0)
        @run = Set.new
        @passed = Set.new
        @asked = Set.new
        @evaluated = Set.new
        nodes = trees.dup
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::DefNode then @defs[node.name] += 1
          when Prism::BlockArgumentNode then run(node.expression)
          when Prism::AliasMethodNode then run(node.old_name)
          when Prism::CallNode
            (@calls[node.name] ||= []) << node
            run(node.receiver) if node.name == :to_proc
            arguments = node.arguments&.arguments || []
            run(arguments[1]) if node.name == :alias_method
            run(arguments.last) if FOLDS.include?(node.name)
            run(arguments.first) if SENDS.include?(node.name) || ClosedWorld::METHOD_OBJECTS.include?(node.name)
          end
        end
      end

      # Whether a method whose callers gave a name may have callers the
      # inventory does not hold: a call runs it by its name, or a string
      # an eval runs calls it.
      #: () -> bool
      def hidden_callers? = @asked.any? { @run.include?(_1) || @passed.include?(_1) || @evaluated.include?(_1) }

      # Notes what the code of an eval names.
      #: (Prism::Node) -> void
      def evaluated(tree)
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::CallNode, Prism::DefNode then @evaluated << node.name.to_s
          when Prism::SymbolNode, Prism::StringNode then @evaluated << node.unescaped
          end
        end
      end

      # Whether the node may give one of the names, those of RUNNERS unless
      # the caller asks about others.
      # @rbs node: Prism::Node?
      # @rbs around: Prism::DefNode?
      # @rbs names: Array[String]
      #: (Prism::Node?, Prism::DefNode?, ?Array[String]) -> bool
      def runner?(node, around, names = RUNNERS)
        case node
        when Prism::SymbolNode, Prism::StringNode then names.include?(node.unescaped)
        when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
          pattern = node.parts.map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : ".*" }.join
          names.any? { _1.match?(/\A#{pattern}\z/m) }
        when Prism::LocalVariableReadNode
          given = around && given(around, node.name)
          given.nil? || given.any? { names.include?(_1) }
        else true
        end
      end

      # The names the callers write for a required parameter, nil where a
      # call the texts do not show may give another: another def has the
      # method's name, a call hides its arguments, or a string may be
      # changed in place on the way.
      # @rbs method: Prism::DefNode
      # @rbs name: Symbol
      #: (Prism::DefNode, Symbol) -> Array[String]?
      def given(method, name)
        return nil if @defs[method.name] != 1 || GivenNames.bindings(method, name) != 1

        index = (method.parameters&.requireds || []).index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == name } or return nil
        found = @calls.fetch(method.name, []).filter_map do |call|
          arguments = (call.arguments&.arguments || []).first(index + 1)
          return nil if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

          arguments[index]
        end
        return nil if found.empty? || (!found.all?(Prism::SymbolNode) && handed?(method, name))

        names = found.map { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) ? _1.unescaped : (return nil) }
        @asked << method.name.to_s
        @passed.merge(names)
        names.uniq
      end

      private

      #: (Prism::Node?) -> void
      def run(node)
        @run << node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
      end

      # Whether the def does more with the parameter than run a method by
      # its name or write it into another string.
      #: (Prism::DefNode, Symbol) -> bool
      def handed?(method, name)
        nodes = [method] #: Array[Prism::Node]
        kept = Set.new #: Set[Prism::Node]
        nodes.any? do |node|
          nodes.concat(node.compact_child_nodes)
          if node.is_a?(Prism::CallNode) && SENDS.include?(node.name)
            first = node.arguments&.arguments&.first
            kept << first if first
          elsif node.is_a?(Prism::EmbeddedStatementsNode)
            only = node.statements&.body || []
            kept.merge(only) if only.size == 1
          end
          node.is_a?(Prism::LocalVariableReadNode) && node.name == name && !kept.include?(node)
        end
      end
    end

    # Collects the writes of every text, and whether one may write a name
    # it does not give.
    class Reader
      # @rbs @defined: Set[String]
      # @rbs @selectors: Selectors
      # @rbs @writes: Array[Write]
      # @rbs @reopened: Set[String]
      # @rbs @unknown: bool

      #: (Selectors) -> void
      def initialize(selectors)
        @defined = Set.new
        @selectors = selectors
        @writes = []
        @reopened = Set.new
        @unknown = false
      end

      #: () -> Hash[String, String]
      def types
        none = {} #: Hash[String, String]
        return none if @unknown || @selectors.hidden_callers?

        @writes.group_by(&:name).each_with_object(none) do |(name, writes), found|
          kinds = writes.map { type(_1.value) }.uniq
          type = kinds.first
          next if type.nil? || kinds.size > 1 || @reopened.include?(name)

          writes.each { |write| (path = write.path) && found[path] = type }
        end
      end

      # nesting is the names of the classes and modules around the node, nil
      # where a constant written there has no path the text settles.
      # @rbs node: Prism::Node
      # @rbs nesting: Array[String]?
      # @rbs around: Prism::DefNode?
      #: (Prism::Node, ?Array[String]?, ?Prism::DefNode?) -> void
      def read(node, nesting = [], around = nil)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          path = Outline.written(node.constant_path)
          write(path ? path.split("::").last.to_s : nil)
          nesting = nested(nesting, path)
        when Prism::SingletonClassNode
          reopen(node.expression)
          nesting = nil
        when Prism::BlockNode, Prism::LambdaNode then nesting = nil
        when Prism::DefNode
          reopen(node.receiver)
          define(node.name.to_s)
          nesting = nil
          around = node
        when Prism::StatementsNode, Prism::ProgramNode then nil
        when Prism::ConstantWriteNode
          write(node.name.to_s, node.value, nesting && !nesting.empty? ? [*nesting, node.name].join("::") : nil)
        when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode
          write(node.name.to_s)
        when Prism::ConstantPathWriteNode then write(node.target.name&.to_s, node.value)
        when Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then write(node.target.name&.to_s)
        when Prism::ConstantPathTargetNode then write(node.name&.to_s)
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          @unknown = true if compiler?(node)
          # ERB::Util only escapes text, and RubyVM::YJIT only sets the compiler.
          return if %w[ERB::Util RubyVM::YJIT].include?(node.slice.delete_prefix("::"))
        when Prism::BlockArgumentNode
          expression = node.expression
          @unknown = true if (expression.is_a?(Prism::SymbolNode) || expression.is_a?(Prism::InterpolatedSymbolNode)) && @selectors.runner?(expression, nil)
        when Prism::AliasMethodNode
          @unknown = true if @selectors.runner?(node.old_name, nil)
          defines(node.new_name, nil)
        when Prism::CallNode
          reopen(node.receiver) if REOPENERS.include?(node.name)
          call(node, around)
          nesting = nil unless node.receiver.nil? && node.block.nil?
        else nesting = nil
        end
        node.compact_child_nodes.each { read(_1, nesting, around) }
      end

      private

      # @rbs name: String?
      # @rbs value: Prism::Node?
      # @rbs path: String?
      #: (String?, ?Prism::Node?, ?String?) -> void
      def write(name, value = nil, path = nil)
        name ? @writes << Write.new(name:, path:, value:) : @unknown = true
      end

      #: (String) -> void
      def define(name)
        @defined << name
        @unknown = true if HOOKS.include?(name)
      end

      # The names a call or an alias defines, of those the types stand on.
      #: (Prism::Node?, Prism::DefNode?) -> void
      def defines(name, around)
        [*HOOKS, *FREEZE, *ARITHMETIC].each { define(_1) if @selectors.runner?(name, around, [_1]) }
      end

      #: (Array[String]) -> bool
      def rubys?(names) = names.none? { @defined.include?(_1) }

      #: (Array[String]?, String?) -> Array[String]?
      def nested(nesting, path)
        return nil if nesting.nil? || path.nil?
        # `module A; class B::C` opens a B that Ruby looks up from A.
        return nesting.empty? ? [path.delete_prefix("::")] : nil if path.include?("::")

        [*nesting, path]
      end

      # A value the text gives methods of its own answers them ahead of its class.
      #: (Prism::Node?) -> void
      def reopen(node)
        if node.is_a?(Prism::ParenthesesNode)
          body = node.body
          return reopen(body.is_a?(Prism::StatementsNode) ? body.body.last : body)
        end
        @reopened << node.name.to_s if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
      end

      # A class that turns a string into code that runs.
      #: (Prism::ConstantReadNode | Prism::ConstantPathNode) -> bool
      def compiler?(node)
        name = node.name.to_s
        name == "ERB" || Outline::STRING_RUNNERS.include?(name)
      end

      #: (Prism::CallNode, Prism::DefNode?) -> void
      def call(node, around)
        arguments = node.arguments&.arguments || []
        first = arguments.first
        defines(first, around) if DEFINERS.include?(node.name)
        if EVALS.include?(node.name) then evaluate(first, around)
        elsif SENDS.include?(node.name)
          # A runner with nothing to run or to set raises.
          @unknown = true if (arguments.size > 1 || hidden?(arguments)) && (hidden?(arguments.first(1)) || @selectors.runner?(first, around))
        elsif FOLDS.include?(node.name)
          runner = arguments.last
          @unknown = true if runner && node.block.nil? && @selectors.runner?(runner, around)
        elsif ClosedWorld::METHOD_OBJECTS.include?(node.name)
          @unknown = true if first && @selectors.runner?(first, around)
        end
        # `Struct.new("Limit")` writes Struct::Limit, whatever name Struct goes by.
        named = node.name == :new && first.is_a?(Prism::StringNode) ? first.unescaped : nil
        write(named) if named&.match?(/\A[[:upper:]]\w*\z/)
        case node.name
        when :const_set then write(literal(first), arguments.size == 2 ? arguments[1] : nil)
        when :stub_const then stub(node, arguments)
        when :autoload then write(literal(node.receiver.nil? || arguments.size == 2 ? first : nil))
        when :using
          # A refinement of a library may hold another freeze or +, and no
          # method of the class then shows it.
          [*FREEZE, *ARITHMETIC].each { define(_1) } if node.receiver.nil?
        when :load
          # A text of another kind is Ruby that none of the texts here holds.
          loads = node.receiver.nil? || %w[self Kernel ::Kernel].include?(node.receiver&.slice)
          strings = (loads ? [first].compact : []) #: Array[Prism::Node]
          strings.each { strings.concat(_1.compact_child_nodes) }
          last = strings.grep(Prism::StringNode).max_by { _1.location.start_offset } #: Prism::StringNode?
          @unknown = true if last && !RUBY_FILES.include?(File.extname(last.unescaped))
        when :render
          arguments.each do |argument|
            next unless argument.is_a?(Prism::KeywordHashNode)

            # An inline template is a template no file holds.
            argument.elements.each do |pair|
              @unknown = true if pair.is_a?(Prism::AssocNode) && literal(pair.key) == "inline" && literal(pair.value)&.match?(UNREAD) != false
            end
          end
        when :alias_method then @unknown = true if arguments.size != 2 || @selectors.runner?(arguments[1], around)
        when :const_get
          # The class of a computed name can turn a string into code.
          name = literal(first)
          @unknown = true if name && name.split("::").any? { Outline::STRING_RUNNERS.include?(_1) }
        end
      end

      #: (Array[Prism::Node]) -> bool
      def hidden?(arguments) = arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      # `stub_const("Shop::LIMIT", 1)` of RSpec, and the forms that take the
      # module, as an argument or as the receiver.
      #: (Prism::CallNode, Array[Prism::Node]) -> void
      def stub(node, arguments)
        named = node.receiver.nil? && !literal(arguments.first) ? arguments.drop(1) : arguments
        write(literal(named[0])&.split("::")&.last, named[1])
      end

      # An eval of a literal is read as the text it is, and so is a string
      # whose every interpolation is a parameter that the callers of the
      # method spell. Any other string is code the texts do not show.
      # @rbs argument: Prism::Node?
      # @rbs around: Prism::DefNode?
      #: (Prism::Node?, Prism::DefNode?) -> void
      def evaluate(argument, around)
        return if argument.nil?

        codes = argument.is_a?(Prism::InterpolatedStringNode) ? filled(argument, around) : [literal(argument)].compact
        parsed = codes.map { Prism.parse(_1) }
        return @unknown = true if parsed.empty? || !parsed.all?(&:success?)

        parsed.each do |result|
          @selectors.evaluated(result.value)
          read(result.value, nil)
        end
      end

      # The string with each name its one parameter is given, empty where the
      # text does not settle it.
      #: (Prism::InterpolatedStringNode, Prism::DefNode?) -> Array[String]
      def filled(node, around)
        none = [] #: Array[String]
        slots = node.parts.reject { _1.is_a?(Prism::StringNode) }.map do |part|
          body = (part.is_a?(Prism::EmbeddedStatementsNode) && part.statements&.body) || []
          only = body.first if body.size == 1
          only.is_a?(Prism::LocalVariableReadNode) ? only.name : (return none)
        end
        name = slots.first
        return none if around.nil? || name.nil? || slots.uniq.size > 1

        (@selectors.given(around, name) || none).map { |value| node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : value }.join }
      end

      #: (Prism::Node?) -> String?
      def literal(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

      # The type of a literal, nil for any other value.
      # @rbs node: Prism::Node?
      # @rbs frozen: bool
      #: (Prism::Node?, ?bool) -> String?
      def type(node, frozen = false)
        case node
        when Prism::IntegerNode then "::Integer"
        when Prism::FloatNode then "::Float"
        when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
        when Prism::SymbolNode, Prism::InterpolatedSymbolNode then "::Symbol"
        when Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode then "::Regexp"
        when Prism::TrueNode, Prism::FalseNode then "bool"
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.size == 1 ? type(body.body.first, frozen) : nil
        when Prism::RangeNode
          ends = [node.left, node.right].map { type(_1) }.uniq
          "::Range[#{ends.first}]" if ends.size == 1 && ends.first
        when Prism::ArrayNode then "::Array[#{held(node.elements, frozen)}]"
        when Prism::HashNode
          keys = [] #: Array[Prism::Node]
          values = [] #: Array[Prism::Node]
          node.elements.each do |pair|
            if pair.is_a?(Prism::AssocNode)
              keys << pair.key
              values << pair.value
            else
              frozen = false
            end
          end
          "::Hash[#{held(keys, frozen)}, #{held(values, frozen)}]"
        when Prism::CallNode then called(node)
        end
      end

      # What a container holds stays as written only where it is frozen as
      # it is made: before a freeze on another line, any code may add to it.
      #: (Array[Prism::Node], bool) -> String
      def held(nodes, frozen)
        return "untyped" unless frozen

        types = nodes.map { type(_1) }.uniq
        types.empty? || types.include?(nil) ? "untyped" : types.compact.sort.join(" | ")
      end

      #: (Prism::CallNode) -> String?
      def called(node)
        receiver = node.receiver
        return nil if receiver.nil? || node.block || node.safe_navigation?

        arguments = node.arguments&.arguments || []
        if node.name == :freeze && arguments.empty?
          return nil unless rubys?(FREEZE) && !receiver.is_a?(Prism::CallNode)

          type(receiver, true)
        elsif ARITHMETIC.include?(node.name.to_s) && rubys?(ARITHMETIC) && arguments.size == 1
          "::Integer" if type(receiver) == "::Integer" && type(arguments.first) == "::Integer"
        end
      end
    end
  end
end
