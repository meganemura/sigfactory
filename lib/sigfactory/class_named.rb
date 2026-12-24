# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # The writes of an instance variable whose name a method computes from the
  # name of its object's class, as a concern of controllers does:
  #
  #   instance_variable_set "@#{instance_name}", record
  #   def instance_name = self.class.to_s.remove("Controller").underscore
  #
  # The text settles how the name is made, and the booted app which classes
  # there are, so Reflect runs the same calls on the name of each class and
  # the facts keep the variable each one writes (`Facts#class_named`). A
  # name made by any other call may be any name, as before.
  #
  # Pure: texts in, writes out. It knows Prism and nothing of files, Rails,
  # or Steep, and Reflect loads it inside the app.
  module ClassNamed
    # The calls on a string whose result the string and the literals settle.
    # Active Support's read the inflections, which the booted app holds.
    CALLS = %w[to_s to_sym remove delete_prefix delete_suffix demodulize deconstantize singularize pluralize underscore downcase tableize].freeze #: Array[String]

    # What a literal argument may hold: with only these, no call makes a
    # name out of the text of a class with no name (`#<Class:0x...>`).
    ARGUMENT = /\A[\w:]+\z/ #: Regexp

    # The ways to the name of the class of self.
    NAMES = %w[name to_s].freeze #: Array[String]

    # How deep a method may call another for a part of the name.
    DEPTH = 8 #: Integer

    # One write: the class or module of its def, the def and its line, the
    # line and the offset of the call, the parts that make the name, each a
    # literal or the calls on the name of the class, and the defs that the
    # parts go through, each with its line.
    Write = Data.define(
      :owner, #: String
      :method, #: String
      :defined, #: Integer
      :line, #: Integer
      :offset, #: Integer
      :parts, #: Array[String | Array[Array[String]]]
      :through #: Hash[String, Integer]
    )

    class Write
      # The write as a text: its own method, the methods that it goes through,
      # and the calls. A second write of the module with the same calls goes
      # another way to them, and a class may answer that way with a method of
      # its own, so what the app says of one is no answer for the other.
      #: () -> String
      def wording = "#{[method, *through.keys].join(" > ")}: #{made}"

      # The calls that make the name.
      #: () -> String
      def made = parts.map { |part| part.is_a?(String) ? part.inspect : part.map { |name, *arguments| "#{name}(#{arguments.map(&:inspect).join(", ")})" }.join(".") }.join(" + ")

      # The names of the methods the write goes through.
      #: () -> Array[String]
      def calls = parts.flat_map { |part| part.is_a?(String) ? [] : part.map { _1.first.to_s } }.uniq
    end

    # @rbs text: String
    #: (String) -> Array[Write]
    def self.writes(text)
      return [] unless text.include?("instance_variable_set") && text.include?("class")

      result = Prism.parse(text)
      result.success? ? below(result.value, []) : []
    end

    # The variable that a write names on an object of a class, by the name
    # of the class. What the calls raise, they raise in the app too, and
    # then nothing is written.
    # @rbs write: Write
    # @rbs name: String
    #: (Write, String) -> String?
    def self.variable(write, name)
      made = write.parts.map do |part|
        next part if part.is_a?(String)

        part.drop(1).reduce(name) { |value, call| value.public_send(call.first.to_s, *call.drop(1)) }.to_s
      end.join
      made if made.match?(/\A@[[:alpha:]_][[:alnum:]_]*\z/)
    end

    # The calls that read the rules of the inflections.
    INFLECTED = %w[singularize pluralize underscore tableize].freeze #: Array[String]

    # The calls that give the rules, to read or to change.
    RULES = %w[inflections instance_or_fallback].freeze #: Array[String]

    # The calls that copy a class or a module, which then takes the name of
    # the constant it is put in.
    COPIES = %w[dup clone].freeze #: Array[String]

    # Stands for every constant, where a text assigns one by a name that it
    # does not spell.
    ANY = "*" #: String

    # The last names of the constants that a text assigns a value that may be
    # a class or a module, so that the name says nothing of which.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.aliases(text)
      found = Set.new #: Set[String]
      return found unless text.match?(/\b[A-Z]\w*\s*(?:,|\)|(?:\|\||&&)?=(?![=~]))|const_set|stub_const/)

      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode then found << node.name.to_s unless plain?(node.value)
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
          found << node.target.name.to_s unless plain?(node.value)
        when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then found << node.name.to_s
        when Prism::CallNode
          next unless %i[const_set stub_const].include?(node.name) || (node.arguments&.arguments&.first.then { |one| (one.is_a?(Prism::SymbolNode) || one.is_a?(Prism::StringNode)) && %w[const_set stub_const].include?(one.unescaped) })

          named = (node.arguments&.arguments || []).filter_map { _1.unescaped[/\w+\z/] if (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && !%w[const_set stub_const].include?(_1.unescaped) }
          found << (named.first || ANY)
        end
      end
      found
    end

    # Whether a value is a literal, or a class that the text makes with no
    # class of the app above it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.plain?(node)
      case node
      when Prism::CallNode
        on = node.receiver
        return plain?(on) if node.name == :freeze && on

        on.is_a?(Prism::ConstantReadNode) && [%i[Struct new], %i[Data define]].include?([on.name, node.name])
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::RegularExpressionNode,
           Prism::RangeNode, Prism::ArrayNode, Prism::HashNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::LambdaNode then true
      else false
      end
    end
    private_class_method :plain?

    # Whether a text may make a class below one of the hosts, or a copy of one
    # or of the module, or give the module to a class, that the booted app does
    # not hold. hosts and owner are last names, and booted says that the app
    # ran the text as it loaded. aliases names the constants that say nothing
    # of their class (aliases), and values the methods with no receiver that
    # give no class.
    # @rbs text: String
    # @rbs owner: String
    # @rbs hosts: Set[String]
    # @rbs booted: bool
    # @rbs aliases: Set[String]
    # @rbs values: Set[String]
    # @rbs shown: Set[Integer] -- where the copies stand that copy no class (ValueCopies)
    #: (String, String, Set[String], booted: bool, ?aliases: Set[String], ?values: Set[String], ?shown: Set[Integer]) -> bool
    def self.adds?(text, owner, hosts, booted:, aliases: Set.new, values: Set.new, shown: Set.new)
      return false unless [owner, *hosts, *aliases, *COPIES, "Class"].any? { text.include?(_1) } || aliases.include?(ANY)

      # A class that a text opens, or a constant that it names, by what may be
      # one of the hosts.
      host = ->(node) { hosts.include?(node.name.to_s) || aliases.include?(node.name.to_s) || aliases.include?(ANY) } #: ^(untyped) -> bool
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantReadNode, Prism::ConstantPathNode then !booted && node.name.to_s == owner
        when Prism::SymbolNode, Prism::StringNode then COPIES.include?(node.unescaped)
        when Prism::ClassNode
          parent = node.superclass
          next false if parent.nil? || hosts.include?(node.name.to_s)

          parent.is_a?(Prism::ConstantReadNode) || parent.is_a?(Prism::ConstantPathNode) ? host.(parent) : !booted
        when Prism::AliasMethodNode then [node.old_name, node.new_name].any? { COPIES.include?(_1.slice.delete(":")) }
        when Prism::CallNode
          receiver = node.receiver
          next !shown.include?(node.location.start_offset) && copies?(receiver, owner, host, values) if COPIES.include?(node.name.to_s)
          next false unless node.name == :new && (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)) && receiver.name == :Class

          (node.arguments&.arguments || []).any? do |parent|
            parent.is_a?(Prism::ConstantReadNode) || parent.is_a?(Prism::ConstantPathNode) ? host.(parent) : true
          end
        else false
        end
      end
    end

    # Whether a copy may be one of a host or of the module: any receiver but a
    # literal, a constant of another class, and a method that gives no class.
    # @rbs receiver: Prism::Node?
    # @rbs owner: String
    # @rbs host: ^(untyped) -> bool
    # @rbs values: Set[String]
    #: (Prism::Node?, String, ^(untyped) -> bool, Set[String]) -> bool
    def self.copies?(receiver, owner, host, values)
      case receiver
      when Prism::ConstantReadNode, Prism::ConstantPathNode then receiver.name.to_s == owner || host.(receiver)
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::ArrayNode, Prism::HashNode then false
      when Prism::CallNode then !(receiver.receiver.nil? && receiver.arguments.nil? && receiver.block.nil? && values.include?(receiver.name.to_s))
      else true
      end
    end
    private_class_method :copies?

    # Whether a text may change the rules of the inflections after the boot, or
    # under a condition that another process does not meet: it asks for them
    # anywhere but in a statement at the top of a file that the boot ran, with
    # no condition in the block.
    # @rbs text: String
    # @rbs booted: bool
    #: (String, booted: bool) -> bool
    def self.inflects?(text, booted:)
      return false unless RULES.any? { text.include?(_1) }

      tree = Prism.parse(text).value
      return named_rules?([tree]) unless booted && tree.is_a?(Prism::ProgramNode)

      tree.statements.body.any? do |statement|
        next named_rules?([statement]) unless statement.is_a?(Prism::CallNode) && statement.name == :inflections && statement.receiver.is_a?(Prism::ConstantPathNode)

        block = statement.block
        inside = [statement.arguments].compact #: Array[Prism::Node]
        if block.is_a?(Prism::BlockNode)
          body = block.body
          next true unless body.nil? || (body.is_a?(Prism::StatementsNode) && body.body.all? { |rule| rule.is_a?(Prism::CallNode) && rule.block.nil? && rule.receiver.is_a?(Prism::LocalVariableReadNode) && literals?(rule) })
        elsif block then next true
        end
        named_rules?(inside)
      end
    end

    # @rbs rule: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.literals?(rule)
      (rule.arguments&.arguments || []).all? { |one| plain?(one) && one.compact_child_nodes.all? { |part| plain?(part) } }
    end
    private_class_method :literals?

    # Whether a call or a word below the nodes is of the rules.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.named_rules?(nodes)
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::CallNode then RULES.include?(node.name.to_s)
        when Prism::SymbolNode, Prism::StringNode then RULES.any? { node.unescaped.include?(_1) }
        else false
        end
      end
    end
    private_class_method :named_rules?

    # Only a statement at the top, or in another such one, is sure to open
    # what it names, as for Outline.own_variable_sets.
    # @rbs tree: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) -> Array[Write]
    def self.below(tree, nesting)
      body = tree.is_a?(Prism::ProgramNode) ? tree.statements : (tree.body if tree.is_a?(Prism::ClassNode) || tree.is_a?(Prism::ModuleNode))
      return [] unless body

      statements = body.compact_child_nodes.flat_map { |node| wrapped(node) }
      own = statements.filter_map { |node| node if node.is_a?(Prism::DefNode) && node.receiver.nil? } #: Array[Prism::DefNode]
      defs = own.group_by { _1.name.to_s }
      statements.flat_map do |node| #$ Write
        case node
        when Prism::ClassNode, Prism::ModuleNode
          path = node.constant_path
          path.is_a?(Prism::ConstantReadNode) ? below(node, [*nesting, path.name.to_s]) : []
        when Prism::DefNode
          node.receiver.nil? && !nesting.empty? ? in_def(node, nesting.join("::"), defs) : []
        else []
        end
      end
    end
    private_class_method :below

    # A def that a call such as `private` takes is a statement too.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.wrapped(node)
      return [node] unless node.is_a?(Prism::CallNode) && node.receiver.nil? && node.block.nil?

      [node, *(node.arguments&.arguments || []).grep(Prism::DefNode)]
    end
    private_class_method :wrapped

    # @rbs node: Prism::DefNode
    # @rbs owner: String
    # @rbs defs: Hash[String, Array[Prism::DefNode]]
    #: (Prism::DefNode, String, Hash[String, Array[Prism::DefNode]]) -> Array[Write]
    def self.in_def(node, owner, defs)
      found = [] #: Array[Write]
      nodes = [node.body].compact #: Array[Prism::Node]
      nodes.each do |inner|
        # Another self, or another time, may run what these hold.
        next if inner.is_a?(Prism::BlockNode) || inner.is_a?(Prism::LambdaNode) || inner.is_a?(Prism::DefNode) || inner.is_a?(Prism::ClassNode) ||
                inner.is_a?(Prism::ModuleNode) || inner.is_a?(Prism::SingletonClassNode)

        nodes.concat(inner.compact_child_nodes)
        next unless inner.is_a?(Prism::CallNode) && inner.name == :instance_variable_set && on_self?(inner)

        through = {} #: Hash[String, Integer]
        first = inner.arguments&.arguments&.first
        parts = first && parts(first, defs, through, 0)
        next unless parts&.any?(Array)

        location = inner.location
        found << Write.new(owner:, method: node.name.to_s, defined: node.location.start_line, line: location.start_line, offset: location.start_offset, parts:, through:)
      end
      found
    end
    private_class_method :in_def

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.on_self?(node) = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
    private_class_method :on_self?

    # The parts that make a string, or nil where the text does not settle it.
    # @rbs node: Prism::Node
    # @rbs defs: Hash[String, Array[Prism::DefNode]]
    # @rbs through: Hash[String, Integer]
    # @rbs depth: Integer
    #: (Prism::Node, Hash[String, Array[Prism::DefNode]], Hash[String, Integer], Integer) -> Array[String | Array[Array[String]]]?
    def self.parts(node, defs, through, depth)
      case node
      when Prism::StringNode, Prism::SymbolNode then [node.unescaped]
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        found = node.parts.map do |part|
          next parts(part, defs, through, depth) unless part.is_a?(Prism::EmbeddedStatementsNode)

          body = part.statements&.body || []
          only = body.first
          parts(only, defs, through, depth) if only && body.size == 1
        end
        found.include?(nil) ? nil : found.compact.flatten(1)
      when Prism::CallNode
        chain = chain(node, defs, through, depth)
        chain && [chain]
      end
    end
    private_class_method :parts

    # The calls from the name of the class of self to a value, first the
    # one that gives the name.
    # @rbs node: Prism::Node
    # @rbs defs: Hash[String, Array[Prism::DefNode]]
    # @rbs through: Hash[String, Integer]
    # @rbs depth: Integer
    #: (Prism::Node, Hash[String, Array[Prism::DefNode]], Hash[String, Integer], Integer) -> Array[Array[String]]?
    def self.chain(node, defs, through, depth)
      return unless node.is_a?(Prism::CallNode) && node.block.nil? && !node.safe_navigation? && depth <= DEPTH

      name = node.name.to_s
      arguments = (node.arguments&.arguments || []).map { _1.is_a?(Prism::StringNode) && _1.unescaped.match?(ARGUMENT) ? _1.unescaped : (return) }
      receiver = node.receiver
      return through_def(name, defs, through, depth) if on_self?(node) && arguments.empty? && defs.key?(name)
      return if receiver.nil?
      return [[name]] if NAMES.include?(name) && arguments.empty? && own_class?(receiver)
      return unless CALLS.include?(name)

      above = chain(receiver, defs, through, depth)
      above && [*above, [name, *arguments]]
    end
    private_class_method :chain

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.own_class?(node) = node.is_a?(Prism::CallNode) && node.name == :class && node.receiver.is_a?(Prism::SelfNode) && node.arguments.nil?
    private_class_method :own_class?

    # A def of the same body with no parameters and one statement.
    # @rbs name: String
    # @rbs defs: Hash[String, Array[Prism::DefNode]]
    # @rbs through: Hash[String, Integer]
    # @rbs depth: Integer
    #: (String, Hash[String, Array[Prism::DefNode]], Hash[String, Integer], Integer) -> Array[Array[String]]?
    def self.through_def(name, defs, through, depth)
      definition, second = defs.fetch(name)
      return if definition.nil? || second || definition.parameters

      body = definition.body
      return unless body.is_a?(Prism::StatementsNode) && body.body.size == 1

      through[name] = definition.location.start_line
      only = body.body.first
      only && chain(only, defs, through, depth + 1)
    end
    private_class_method :through_def
  end
end
