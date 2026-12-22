# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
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
  # A text writes a constant without an assignment through a name and a
  # method that takes one. Both are looked for by their spelling, wherever
  # they stand, so a form this file does not know takes types away in place
  # of going unseen: a string or symbol that spells the constant's name
  # outside a known form takes that name's type, and one that spells a
  # method of RUNNERS, or a computed name that may give one, every type.
  # `nil` gives no type either: a constant that is always nil is written to
  # be replaced.
  module LiteralConstants
    # Taken as given, as a def body's type takes ClosedWorld::METHOD_PREMISE.
    PREMISE = "from the first read during the boot to the last, reloads included, no library holds, writes, or removes a constant " \
      "of that name but what the booted app showed, the app's code hands no library a name it put together in place of spelling it, of a " \
      "constant, of a method that writes one, or of a class that runs a string, and a computed require loads one of the app's texts or a library's file" #: String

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
    # The methods whose very name, spelled as a string or a symbol or
    # defined again, may write a constant: some call runs it.
    WRITERS = %w[const_set eval class_eval module_eval instance_eval stub_const stub_consts as_stubbed_const const_missing const_added
                 autoload concerning define_method define_singleton_method].freeze #: Array[String]
    # The calls that make a method, or an enumerator, that runs another by
    # its name.
    FORWARDERS = %i[delegate def_delegator def_delegators def_instance_delegator def_instance_delegators instance_delegate to_enum enum_for].freeze #: Array[Symbol]
    # The calls whose value is a block and no name of a method. What they
    # are given is read where they are called.
    BLOCKS = %i[lambda proc method public_method instance_method to_proc curry new].freeze #: Array[Symbol]
    # The calls that only read a constant by the name they are given, or
    # change nothing of its value.
    READERS = %i[const_get const_defined? const_source_location autoload? private_constant public_constant deprecate_constant remove_const].freeze #: Array[Symbol]
    # The calls that put a path of the app's together.
    ROOTED = %i[join expand_path dirname root to_s __dir__].freeze #: Array[Symbol]
    # The constants Ruby itself sets when a script runs.
    RUBYS = %w[DATA].freeze #: Array[String]
    ASSIGNED = /\b([[:upper:]]\w*)\s*(?:\|\||&&|[-+*\/%|&^]|<<|>>|\*\*)?=(?![=~>])/ #: Regexp
    # The calls on a constant that give its value methods of its own.
    REOPENERS = %i[extend singleton_class define_singleton_method instance_eval instance_exec].freeze #: Array[Symbol]
    # The hooks that can answer a name with no write, or write one unasked.
    HOOKS = %w[const_missing const_added].freeze #: Array[String]
    # The calls that define a method by the name in their first argument.
    DEFINERS = %i[define_method define_singleton_method alias_method].freeze #: Array[Symbol]
    # What a template or another text no parser here reads may hold: a name
    # that writes a constant or runs a string, or a call by a computed name
    # with something to hand it.
    UNREAD = /\b(?:const_set|const_missing|const_added|stub_consts?|as_stubbed_const|eval|class_eval|module_eval|instance_eval|InstructionSequence|inline:)(?!\w)
              |(?:\.|::|<%=?\s*)\s*(?:__send__|public_send|send|try!?)\b(?!\s*\(?\s*:\w|\s*\([^,()*&]*\)|\s*[^\s(:\w])
              |(?:\.|::)\s*(?:public_|instance_)?method\s*\((?!\s*:\w)
              |\(&[a-z_]\w*\)/x #: Regexp

    # One write of a constant. path is its full name where the text settles
    # it: a statement of a class or module body, nested by plain names.
    # value is the node written, nil where the text does not show it.
    Write = Data.define(
      :name, #: String
      :path, #: String?
      :value #: Prism::Node?
    )

    # The type of each constant, by its path, that the texts settle.
    # templates are the texts that run without a parser here reading them,
    # and others those that run only where a load names their file.
    # @rbs texts: Hash[String, String]
    # @rbs templates: Array[String]
    # @rbs others: Array[String]
    #: (Hash[String, String], ?Array[String], ?Array[String]) -> Hash[String, String]
    def self.types(texts, templates = [], others = [])
      none = {} #: Hash[String, String]
      return none if templates.any? { _1.match?(UNREAD) }

      parsed = texts.values.map { Prism.parse(_1) }
      return none unless parsed.all?(&:success?)

      reader = Reader.new(texts.keys, parsed.map(&:value))
      parsed.each { reader.read(_1.value) }
      reader.types.reject { |path, _| (templates + others).any? { |text| spelled?(text, path.split("::").last.to_s) } }
    end

    # Whether a text no parser here reads spells the name other than to read
    # the constant: in quotes, as a symbol, or before an assignment.
    #: (String, String) -> bool
    def self.spelled?(text, name)
      text.include?(name) && text.match?(/(?:["']|::)#{name}["']|(?<!:):#{name}\b|\b#{name}\s*(?:\|\||&&|[-+*])?=(?![=~>])/)
    end

    # Collects the writes of every text, and whether one may write a name
    # it does not give.
    class Reader
      # @rbs @defined: Set[String]
      # @rbs @files: Array[String]
      # @rbs @trees: Array[Prism::Node]
      # @rbs @known: Set[Prism::Node]
      # @rbs @spelled: Set[String]
      # @rbs @writes: Array[Write]
      # @rbs @reopened: Set[String]
      # @rbs @unknown: bool
      # @rbs @program: Prism::Node?

      #: (Array[String], Array[Prism::Node]) -> void
      def initialize(files, trees)
        @trees = trees
        @files = files
        @known = Set.new.compare_by_identity
        @spelled = Set.new(RUBYS)
        @defined = Set.new
        @writes = []
        @reopened = Set.new
        @unknown = false
        @program = nil
      end

      #: () -> Hash[String, String]
      def types
        none = {} #: Hash[String, String]
        return none if @unknown

        @writes.group_by(&:name).each_with_object(none) do |(name, writes), found|
          kinds = writes.map { type(_1.value) }.uniq
          type = kinds.first
          next if type.nil? || kinds.size > 1 || @reopened.include?(name) || @spelled.include?(name)

          writes.each { |write| (path = write.path) && found[path] = type }
        end
      end

      # nesting is the names of the classes and modules around the node, nil
      # where a constant written there has no path the text settles.
      # @rbs node: Prism::Node
      # @rbs nesting: Array[String]?
      #: (Prism::Node, ?Array[String]?) -> void
      def read(node, nesting = [])
        case node
        when Prism::ClassNode, Prism::ModuleNode
          path = Outline.written(node.constant_path)
          # `class A::B` opens A as well, a class or a module and no literal.
          path ? path.split("::").each { write(_1) } : write(nil)
          nesting = nested(nesting, path)
        when Prism::SymbolNode, Prism::StringNode then spell(node.unescaped) unless @known.include?(node)
        when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
          @unknown = true if composed?(node)
        when Prism::SingletonClassNode
          reopen(node.expression)
          nesting = nil
        when Prism::BlockNode, Prism::LambdaNode then nesting = nil
        when Prism::DefNode
          reopen(node.receiver)
          define(node.name.to_s)
          nesting = nil
        when Prism::ProgramNode then @program = node
        when Prism::StatementsNode then nil
        when Prism::AssocNode then inline(node)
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
          @unknown = true if named_block?(node.expression)
        when Prism::AliasMethodNode
          @unknown = true if runner?(node.old_name)
          defines(node.new_name)
        when Prism::CallNode
          reopen(node.receiver) if REOPENERS.include?(node.name)
          call(node)
          nesting = nil unless node.receiver.nil? && node.block.nil?
        else nesting = nil
        end
        node.compact_child_nodes.each { read(_1, nesting) }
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
        @unknown = true if HOOKS.include?(name) || (RUNNERS.include?(name) && !ClosedWorld::METHOD_OBJECTS.include?(name.to_sym))
      end

      # A string or a symbol outside the forms this class knows.
      #: (String) -> void
      def spell(text)
        return unless text.valid_encoding?

        @unknown = true if WRITERS.include?(text) || text == "ERB" || Outline::STRING_RUNNERS.include?(text)
        name = text[/(?:\A|::)([[:upper:]]\w*)\z/, 1]
        @spelled << name if name
        text.scan(ASSIGNED) { @spelled << $1.to_s }
      end

      # Whether a string with interpolations may give a name of WRITERS and
      # says part of it: `"const_#{kind}"`. One that says no part of a name
      # counts where a call takes it.
      #: (Prism::InterpolatedStringNode | Prism::InterpolatedSymbolNode) -> bool
      def composed?(node)
        said = node.parts.sum { _1.is_a?(Prism::StringNode) ? _1.unescaped.size : 0 }
        said > 3 && !@known.include?(node) && runner?(node, WRITERS)
      end

      # The nodes hold names a known form reads.
      #: (Array[Prism::Node?]) -> void
      def known(nodes) = @known.merge(nodes.compact)

      # The names a call or an alias defines, of those the types stand on.
      #: (Prism::Node?) -> void
      def defines(name)
        [*HOOKS, *FREEZE, *ARITHMETIC].each { define(_1) if runner?(name, [_1]) }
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

      #: (Prism::CallNode) -> void
      def call(node)
        arguments = node.arguments&.arguments || []
        first = arguments.first
        defines(first) if DEFINERS.include?(node.name)
        known(arguments) if READERS.include?(node.name) || node.receiver&.slice == "ENV"
        if EVALS.include?(node.name) then evaluate(first)
        elsif SENDS.include?(node.name)
          # A runner with nothing to run or to set raises.
          @unknown = true if (arguments.size > 1 || hidden?(arguments)) && (hidden?(arguments.first(1)) || runner?(first))
          @unknown = true if arguments.size > 1 && runner?(first, ["load"]) && !loaded?(arguments[1])
        elsif FOLDS.include?(node.name)
          runner = arguments.last
          @unknown = true if runner && node.block.nil? && runner?(runner)
        elsif ClosedWorld::METHOD_OBJECTS.include?(node.name)
          @unknown = true if first && runner?(first)
        end
        globbed(node)
        case node.name
        when *FORWARDERS then @unknown = true if arguments.any? { !literal(_1) && !_1.is_a?(Prism::KeywordHashNode) && !_1.is_a?(Prism::ConstantReadNode) && !_1.is_a?(Prism::ConstantPathNode) }
        when :to_proc then @unknown = true if named_block?(node.receiver)
        when :const_set then set(literal(first), arguments)
        when :stub_const then stub(node, arguments)
        when :stub_consts
          @unknown = true unless first.is_a?(Prism::KeywordHashNode) && arguments.size == 1 && first.elements.all? { _1.is_a?(Prism::AssocNode) && literal(_1.key) }
        when :as_stubbed_const
          double = node.receiver
          name = double.arguments&.arguments&.first if double.is_a?(Prism::CallNode)
          @unknown = true unless literal(name) || (name.is_a?(Prism::InterpolatedStringNode) && tail(name))
        when :autoload then write(literal(node.receiver.nil? || arguments.size == 2 ? first : nil))
        when :concerning then @unknown = true unless literal(first)
        when :new
          # `Struct.new("Limit")` writes Struct::Limit.
          named = first.nil? || literal(first) || first.is_a?(Prism::KeywordHashNode) || first.is_a?(Prism::SplatNode)
          @unknown = true if %w[Struct ::Struct].include?(node.receiver&.slice) && !named
        when :using
          # A refinement of a library may hold another freeze or +, and no
          # method of the class then shows it.
          [*FREEZE, *ARITHMETIC].each { define(_1) } if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        when :load then @unknown = true unless @known.include?(node) || %w[self Kernel ::Kernel].none?(node.receiver&.slice || "self") || loaded?(first)
        when :alias_method then @unknown = true if arguments.size != 2 || runner?(arguments[1])
        when :const_get
          # The class of a computed name can turn a string into code.
          name = literal(first)
          @unknown = true if name && name.split("::").any? { _1 == "ERB" || Outline::STRING_RUNNERS.include?(_1) }
        when :[]= then @unknown = true if literal(first) == "inline"
        end
      end

      # `render(inline: code)` runs a template that no file holds. The key
      # counts in any hash, which a call may be handed later.
      #: (Prism::AssocNode) -> void
      def inline(node)
        return unless literal(node.key) == "inline"

        code = literal(node.value)
        @unknown = true if code.nil? ? !node.value.is_a?(Prism::TrueNode) && !node.value.is_a?(Prism::FalseNode) : code.match?(UNREAD) || code.match?(ASSIGNED)
      end

      # Whether one of the texts is the file a load names. The path is what
      # its strings give, and what is no string in it is the app's root or
      # the folder of the file. A local counts by what the text gives it.
      #: (Prism::Node?) -> bool
      def loaded?(argument)
        return local_values(argument.name).then { |values| !values.nil? && values.all? { loaded?(_1) } } if argument.is_a?(Prism::LocalVariableReadNode)
        # The binstub of a gem loads a file of that gem.
        return true if argument.is_a?(Prism::CallNode) && argument.name == :bin_path && argument.receiver&.slice&.delete_prefix("::") == "Gem"
        return false if argument.nil? || (argument.is_a?(Prism::StringNode) && argument.unescaped.start_with?("/"))

        strings = [] #: Array[Prism::StringNode]
        nodes = [argument] #: Array[Prism::Node]
        nodes.each do |node|
          case node
          when Prism::StringNode then strings << node
          when Prism::CallNode then return false unless ROOTED.include?(node.name)
          when Prism::ArgumentsNode, Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode, Prism::StatementsNode,
               Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::SourceFileNode then nil
          else return false
          end
          nodes.concat(node.compact_child_nodes)
        end
        path = strings.sort_by { _1.location.start_offset }.map(&:unescaped).join("/").squeeze("/").sub(%r{\A(?:\.{0,2}/)*}, "")
        !path.empty? && @files.any? { _1 == path || _1.end_with?("/#{path}") }
      end

      # The loads of a block that runs over the Ruby files of a folder, as in
      # the Rails guide's `Dir.glob("#{overrides}/**/*_override.rb").each { load _1 }`.
      # Each Ruby file of the app is one of the texts, wherever it is.
      #: (Prism::CallNode) -> void
      def globbed(node)
        block = node.block
        return unless node.name == :each && block.is_a?(Prism::BlockNode)

        list = node.receiver
        list = list.receiver while list.is_a?(Prism::CallNode) && %i[sort to_a uniq].include?(list.name) && list.arguments.nil? && list.block.nil?
        return unless list.is_a?(Prism::CallNode) && %w[Dir ::Dir].include?(list.receiver&.slice) && %i[glob []].include?(list.name)

        patterns = list.arguments&.arguments || []
        return unless patterns.size == 1 && patterns.all? { |pattern| (pattern.is_a?(Prism::InterpolatedStringNode) ? literal(pattern.parts.last) : literal(pattern)).to_s.end_with?(".rb") }

        nodes = [block.body].compact #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        parameters = block.parameters
        requireds = parameters.is_a?(Prism::BlockParametersNode) ? parameters.parameters&.requireds || [] : [] #: Array[Prism::Node]
        only = requireds.first
        name = only.is_a?(Prism::RequiredParameterNode) ? only.name : :_1
        return if nodes.any? { _1.is_a?(Prism::LocalVariableWriteNode) || _1.is_a?(Prism::BlockNode) }

        nodes.each do |call|
          next unless call.is_a?(Prism::CallNode) && call.name == :load

          given = call.arguments&.arguments || []
          path = given.first
          known([call]) if given.size == 1 && (path.is_a?(Prism::ItLocalVariableReadNode) || (path.is_a?(Prism::LocalVariableReadNode) && path.name == name))
        end
      end

      # The values that the text gives a local of the name, in any def, nil
      # where one is not shown: a parameter, a target of several, or a
      # string that a call may change.
      # @rbs name: Symbol
      # @rbs blocks: bool
      #: (Symbol, ?blocks: bool) -> Array[Prism::Node]?
      def local_values(name, blocks: false)
        values = [] #: Array[Prism::Node]
        shown = false
        nodes = [@program].compact #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::LocalVariableWriteNode then values << node.value if node.name == name
          when Prism::CallNode
            return nil if !blocks && node.receiver.is_a?(Prism::LocalVariableReadNode) && node.receiver.name == name
          when Prism::BlockParameterNode
            return nil if node.name == name && !blocks

            shown ||= node.name == name
          # Every other node of a local, a parameter's included, says its
          # name and no value.
          when Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
               Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode,
               Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode, Prism::BlockLocalVariableNode
            return nil if node.name == name
          end
        end
        (values.empty? && !shown) || values.any?(Prism::LocalVariableReadNode) ? nil : values
      end

      # The values that the texts give a constant of the name, on any owner,
      # nil where one is not shown.
      #: (Symbol) -> Array[Prism::Node?]
      def constant_values(name)
        nodes = @trees.dup
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        nodes.filter_map do |node|
          case node
          when Prism::ConstantWriteNode then [node.value] if node.name == name
          when Prism::ConstantPathWriteNode then [node.value] if node.target.name == name
          when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
            [nil] if node.name == name
          when Prism::SymbolNode, Prism::StringNode then [nil] if node.unescaped == name.to_s
          end
        end.flatten(1)
      end

      # The name of a constant that a computed path ends with.
      #: (Prism::InterpolatedStringNode) -> String?
      def tail(node)
        last = node.parts.last
        last.is_a?(Prism::StringNode) ? last.unescaped[/::([[:upper:]]\w*)\z/, 1] : nil
      end

      # A write of the name by a call whose second argument is the value.
      #: (String?, Array[Prism::Node]) -> void
      def set(name, arguments)
        known(arguments.first(1))
        write(name, arguments.size == 2 ? arguments[1] : nil)
      end

      #: (Array[Prism::Node]) -> bool
      def hidden?(arguments) = arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      # `stub_const("Shop::LIMIT", 1)` of RSpec, and the forms that take the
      # module, as an argument or as the receiver.
      #: (Prism::CallNode, Array[Prism::Node]) -> void
      def stub(node, arguments)
        path = arguments.first
        return set(literal(path)&.split("::")&.last, arguments) if literal(path) && node.receiver.nil?

        if path.is_a?(Prism::InterpolatedStringNode) then write(tail(path), arguments[1])
        else
          skipped = node.receiver || arguments.size < 3 ? 0 : 1
          set(literal(arguments[skipped]), arguments.drop(skipped))
        end
      end

      # An eval of a literal is read as the text it is. Any other string is
      # code the texts do not show.
      #: (Prism::Node?) -> void
      def evaluate(argument)
        return if argument.nil? || argument.is_a?(Prism::BlockArgumentNode)

        code = literal(argument)
        parsed = Prism.parse(code) if code
        return @unknown = true unless parsed&.success?

        read(parsed.value, nil)
      end

      # Whether the node may give one of the names: a literal that is one, an
      # interpolated name whose parts fit one, or any other value. Which
      # values a parameter takes is not asked: a library may call the method
      # too, as Ruby calls method_added, and the texts do not show that call.
      # @rbs node: Prism::Node?
      # @rbs names: Array[String]
      #: (Prism::Node?, ?Array[String]) -> bool
      def runner?(node, names = RUNNERS)
        case node
        when Prism::SymbolNode, Prism::StringNode then names.include?(node.unescaped)
        when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
          pattern = node.parts.map { _1.is_a?(Prism::StringNode) ? Literal.pattern(_1.unescaped) : ".*" }.join
          names.any? { _1.match?(/\A#{pattern}\z/m) }
        else true
        end
      end

      # Whether what follows `&` may be the name of a method of RUNNERS: a
      # symbol, or a value that is no block the text shows. A method's own
      # block is what its callers gave, and each of them is read too.
      #: (Prism::Node?) -> bool
      def named_block?(node)
        case node
        when nil, Prism::LambdaNode then false
        when Prism::SymbolNode, Prism::InterpolatedSymbolNode then runner?(node)
        when Prism::CallNode then !BLOCKS.include?(node.name)
        when Prism::LocalVariableReadNode
          values = local_values(node.name, blocks: true)
          values.nil? || values.any? { named_block?(_1) }
        when Prism::OrNode then named_block?(node.left) || named_block?(node.right)
        when Prism::ConstantReadNode
          values = constant_values(node.name)
          values.empty? || values.any? { _1.nil? || named_block?(_1) }
        else true
        end
      end

      #: (Prism::Node?) -> String?
      def literal(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

      # The type of a literal, nil for any other value.
      # What a container holds is untyped: code may add to it, or to a copy
      # of a frozen one (`KINDS.dup << 1`), and the checker would take the
      # copy's elements for the literal's.
      #: (Prism::Node?) -> String?
      def type(node)
        case node
        when Prism::IntegerNode then "::Integer"
        when Prism::FloatNode then "::Float"
        when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
        when Prism::SymbolNode, Prism::InterpolatedSymbolNode then "::Symbol"
        when Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode then "::Regexp"
        when Prism::TrueNode, Prism::FalseNode then "bool"
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.size == 1 ? type(body.body.first) : nil
        when Prism::RangeNode
          ends = [node.left, node.right].map { type(_1) }.uniq
          "::Range[#{ends.first}]" if ends.size == 1 && ends.first
        when Prism::ArrayNode then "::Array[untyped]"
        when Prism::HashNode then "::Hash[untyped, untyped]"
        when Prism::CallNode then called(node)
        end
      end

      #: (Prism::CallNode) -> String?
      def called(node)
        receiver = node.receiver
        return nil if receiver.nil? || node.block || node.safe_navigation?

        arguments = node.arguments&.arguments || []
        if node.name == :freeze && arguments.empty?
          return nil unless rubys?(FREEZE) && !receiver.is_a?(Prism::CallNode)

          type(receiver)
        elsif ARITHMETIC.include?(node.name.to_s) && rubys?(ARITHMETIC) && arguments.size == 1
          "::Integer" if type(receiver) == "::Integer" && type(arguments.first) == "::Integer"
        end
      end
    end
  end
end
