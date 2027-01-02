# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../outline"
require_relative "../trees"

module Sigfactory
  # Pure: the texts of a project in, each def whose body is one send of a
  # required parameter, with the method names that every caller writes for
  # that parameter, out.
  #
  # The result of `public_send(kind)` is the union of the methods those names
  # call, and only where the texts show every name. A name the texts do not
  # write, a string that code can change, a second definition of a called
  # method, and a `method_missing` each leave the def out: a type that misses
  # one name is narrower than a value the send can give.
  #
  # A string counts only where the text writes it and nothing writes the
  # local that holds it. `kind` from `["net"].each` is that string, and
  # `kind << "x"` would make another name. It knows Prism and nothing of
  # Steep or files.
  module SentEnds
    # A def of the rule: where it is, its name, its owner, whether it is the
    # class's own, the send it ends with, and the names every caller writes.
    Found = Data.define(
      :path, #: String
      :line, #: Integer
      :name, #: String
      :owner, #: String
      :singleton, #: bool
      :send, #: String
      :names #: Array[String]
    )

    SENDS = %w[send public_send __send__].freeze #: Array[String]
    # A call that can put a method on a class the text does not name, or
    # run a name the text does not write.
    OPEN = %w[define_method alias_method class_eval module_eval instance_eval class_exec module_exec instance_exec].freeze #: Array[String]
    ESCAPES = %w[method_missing respond_to_missing?].freeze #: Array[String]
    # The calls that may write a local of the frame they stand in, as ListedNames lists them.
    FRAMES = %i[binding eval instance_eval class_eval module_eval instance_exec class_exec module_exec local_variable_set lambda proc].to_set.freeze #: Set[Symbol]
    OTHERS = [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode,
              Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[Found]
    def self.scan(texts)
      trees = {} #: Hash[String, Prism::Node]
      texts.each do |path, text|
        parsed = Trees.parse(text)
        return [] unless parsed.success?

        trees[path] = parsed.value
      end
      return [] if trees.each_value.any? { |tree| Trees.nodes(tree).any? { _1.is_a?(Prism::DefNode) && _1.name == :each } }
      return [] if trees.each_value.any? { |tree| Trees.nodes(tree).any? { open?(_1) } }

      spaces = texts.values.flat_map { Outline.of(_1) }
      return [] if spaces.any? { |space| space.defined_methods.any? { ESCAPES.include?(_1.name) } }

      listed = trees.transform_values { names_in(_1) }
      defs = trees.flat_map { |path, tree| sends_in(path, tree) }
      defs.filter_map { |found| settle(found, defs, spaces, trees, listed) }
    end

    # The union of the types the named methods give, nil where one of them
    # has none. The caller looks each name up on the owner.
    # @rbs types: Array[String?]
    #: (Array[String?]) -> String?
    def self.union(types)
      known = types.compact
      return if known.empty? || known.size != types.size || known.any? { _1.include?("untyped") }

      known.flat_map { _1.split(" | ") }.uniq.sort.join(" | ")
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.open?(node)
      node.is_a?(Prism::CallNode) && OPEN.include?(node.name.to_s)
    end
    private_class_method :open?

    # Names a local holds from a literal list and `each`, symbols and strings
    # alike, by the offset of each read. A string is left out where the block
    # calls a method on the parameter, since that call can change the name.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Hash[Integer, Array[String]]
    def self.names_in(tree)
      found = {} #: Hash[Integer, Array[String]]
      Trees.nodes(tree).each do |node|
        next unless node.is_a?(Prism::CallNode) && node.name == :each && node.arguments.nil? && !node.safe_navigation?
        next unless (block = node.block).is_a?(Prism::BlockNode)

        names = literals(node.receiver)
        param = block_parameter(block)
        next if names.nil? || param.nil?

        inside = block.compact_child_nodes
        inside.each { |child| inside.concat(child.compact_child_nodes) }
        next if inside.any? { |each| OTHERS.any? { each.is_a?(_1) } || (each.is_a?(Prism::CallNode) && (FRAMES.include?(each.name) || each.block.is_a?(Prism::BlockArgumentNode))) }
        next if names.any? { |name| !name.start_with?(":") } && inside.any? { writes_name?(_1, param) }

        inside.each { |read| found[read.location.start_offset] = names.map { |name| plain(name) } if read.is_a?(Prism::LocalVariableReadNode) && read.name == param && read.depth.zero? }
      end
      found
    end
    private_class_method :names_in

    # The one plain parameter of a block.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Symbol?
    def self.block_parameter(block)
      given = block.parameters
      return unless given.is_a?(Prism::BlockParametersNode) && given.locals.empty? && (inside = given.parameters)

      first = inside.requireds.first
      first.name if inside.compact_child_nodes.size == 1 && first.is_a?(Prism::RequiredParameterNode)
    end
    private_class_method :block_parameter

    # @rbs list: Prism::Node?
    #: (Prism::Node?) -> Array[String]?
    def self.literals(list)
      return unless list.is_a?(Prism::ArrayNode) && !list.elements.empty?

      names = list.elements.filter_map do |each|
        case each
        when Prism::SymbolNode then ":#{each.unescaped}"
        when Prism::StringNode then each.unescaped
        end
      end
      names if names.size == list.elements.size && names.map { |name| plain(name) }.uniq.size == names.size
    end
    private_class_method :literals

    # @rbs name: String
    #: (String) -> String
    def self.plain(name) = name.delete_prefix(":")
    private_class_method :plain

    # Whether a node can change the string a block parameter holds.
    # @rbs node: Prism::Node
    # @rbs param: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.writes_name?(node, param)
      node.is_a?(Prism::CallNode) && node.receiver.is_a?(Prism::LocalVariableReadNode) && node.receiver.name == param
    end
    private_class_method :writes_name?

    # @rbs path: String
    # @rbs tree: Prism::Node
    #: (String, Prism::Node) -> Array[Found]
    def self.sends_in(path, tree)
      found = [] #: Array[Found]
      walk(tree, nil, false) do |node, owner, singleton|
        next unless owner

        send, = form(node)
        next unless send

        found << Found.new(path: path, line: node.location.start_line, name: node.name.to_s, owner: owner, singleton: singleton || !node.receiver.nil?, send: send, names: [])
      end
      found
    end
    private_class_method :sends_in

    # @rbs node: Prism::Node
    # @rbs owner: String?
    # @rbs singleton: bool
    #: (Prism::Node, String?, bool) { (Prism::DefNode, String?, bool) -> void } -> void
    def self.walk(node, owner, singleton, &found)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = written(node.constant_path)
        inner = name && (owner ? "#{owner}::#{name}" : name)
        node.compact_child_nodes.each { walk(_1, inner || owner, false, &found) }
      when Prism::SingletonClassNode
        node.compact_child_nodes.each { walk(_1, owner, true, &found) }
      when Prism::DefNode
        found.call(node, owner, singleton)
      else
        node.compact_child_nodes.each { walk(_1, owner, singleton, &found) }
      end
    end
    private_class_method :walk

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.written(node)
      case node
      when Prism::ConstantReadNode then node.name.to_s
      when Prism::ConstantPathNode then [written(node.parent), node.name&.to_s].compact.join("::")
      end
    end
    private_class_method :written

    # The send and the parameter, where the body is only that send of one
    # required parameter and nothing else.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> [String, String]?
    def self.form(node)
      params = node.parameters
      return unless params && params.requireds.size == 1 && params.optionals.empty? && params.posts.empty? && params.keywords.empty?
      return unless params.rest.nil? && params.keyword_rest.nil? && params.block.nil?
      return unless (param = params.requireds.first).is_a?(Prism::RequiredParameterNode)

      body = node.body
      call = body.is_a?(Prism::StatementsNode) && body.body.size == 1 ? body.body.first : body
      return unless call.is_a?(Prism::CallNode) && SENDS.include?(call.name.to_s) && !call.safe_navigation?
      return unless call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)
      return unless call.block.nil?

      args = call.arguments&.arguments || []
      return unless args.size == 1 && (arg = args.first).is_a?(Prism::LocalVariableReadNode)
      return unless arg.name == param.name && arg.depth.zero?

      [call.name.to_s, param.name.to_s]
    end
    private_class_method :form

    # @rbs found: Found
    # @rbs defs: Array[Found]
    # @rbs spaces: Array[Outline::Namespace]
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs listed: Hash[String, Hash[Integer, Array[String]]]
    #: (Found, Array[Found], Array[Outline::Namespace], Hash[String, Prism::Node], Hash[String, Hash[Integer, Array[String]]]) -> Found?
    def self.settle(found, defs, spaces, trees, listed)
      return if defs.count { _1.name == found.name && _1.singleton == found.singleton } != 1

      names = callers(found, trees, listed)
      return if names.nil? || names.empty?

      space = spaces.find { _1.name == found.owner || _1.name.end_with?("::#{found.owner}") }
      return unless space

      names.each do |name|
        return if spaces.count { |each| each.defined_methods.any? { _1.name == name && _1.singleton == found.singleton } } != 1

        method = space.defined_methods.find { _1.name == name && _1.singleton == found.singleton }
        return unless method
        return if method.parameters.any? { %w[req opt rest keyreq key keyrest].include?(_1.kind) }
        return if found.send == "public_send" && method.visibility != "public"
      end
      found.with(names: names.sort)
    end
    private_class_method :settle

    # Every name a call of the method passes, nil where one call does not
    # show its name or the method's own name is in hand.
    # @rbs found: Found
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs listed: Hash[String, Hash[Integer, Array[String]]]
    #: (Found, Hash[String, Prism::Node], Hash[String, Hash[Integer, Array[String]]]) -> Array[String]?
    def self.callers(found, trees, listed)
      names = [] #: Array[String]
      trees.each do |path, tree|
        known = listed.fetch(path)
        nodes = Trees.nodes(tree)
        held = nodes.select { spells?(_1, found.name) }
        nodes.each do |node|
          next unless node.is_a?(Prism::CallNode)

          if node.name.to_s == found.name
            got = passed(node, known, 0)
            return if got.nil?

            names.concat(got)
          elsif SENDS.include?(node.name.to_s)
            args = node.arguments&.arguments || []
            next unless args.first && spells?(args.first, found.name)

            held.delete(args.first)
            got = passed(node, known, 1)
            return if got.nil?

            names.concat(got)
          end
        end
        return unless held.empty?
      end
      names.uniq
    end
    private_class_method :callers

    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def self.spells?(node, name)
      (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped == name
    end
    private_class_method :spells?

    # The names at one argument of a call, nil where the call does not show
    # exactly that argument or the name is not written.
    # @rbs node: Prism::CallNode
    # @rbs known: Hash[Integer, Array[String]]
    # @rbs index: Integer
    #: (Prism::CallNode, Hash[Integer, Array[String]], Integer) -> Array[String]?
    def self.passed(node, known, index)
      return if node.block

      args = node.arguments&.arguments || []
      return unless args.size == index + 1

      argument = args.fetch(index)
      case argument
      when Prism::SymbolNode, Prism::StringNode then [argument.unescaped]
      when Prism::LocalVariableReadNode then known[argument.location.start_offset]
      end
    end
    private_class_method :passed
  end
end
