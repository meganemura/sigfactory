# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "results"
require_relative "trees"

module Sigfactory
  # Pure: a Ruby text in, the defs that hand their block nothing but what
  # their own `yield`s write, out, with the same text where each such value
  # is written to a local first, so that the checker says its type; and,
  # from those types, what the block of each def takes: `?{ (::Order,
  # ::Integer) -> untyped }` in place of `?{ (?) -> untyped }`.
  #
  # The rule is an allowlist. Every `yield` of the def passes the same
  # number of plain positional values, and no other code gets the block: no
  # block parameter that is read, no `super`, no `...`, no `&` handed on,
  # and no call that may take the frame's block by itself (HOLDERS).
  #
  # Ruby takes a lone value apart for `{ |a, b| }` where it answers
  # `to_ary`, and no signature says so, so a lone value has a type only
  # where its class is known not to (Workspace says which). The block may
  # change a list or a hash it is handed, and so may the def between two
  # yields, so the type of one names no type of its elements.
  #
  # Which callers such a type refuses though they run, as
  # `each { |a, b = 3| a + b }`, is the checker's question (NewLines). It
  # knows Prism and nothing of Steep or files.
  module BlockTypes
    # A def of the rule: the lines it spans, its name, and the locals that
    # hold what each `yield` passes, place by place. bound has the locals
    # whose value may hang on what self is, or on a local, in a block or a
    # lambda, each with the calls that run the blocks around it, by line and
    # name, and nil for a lambda: `other.instance_exec { yield self, 1 }`
    # gives the other object.
    Found = Data.define(
      :target, #: [String, bool]?
      :lines, #: Range[Integer]
      :name, #: String
      :yields, #: Array[Array[String]]
      :bound, #: Hash[String, Array[[Integer, String]?]]
      :forward #: [Integer, String, String]?
    )

    # The calls that may take or run the block of the frame they stand in
    # with no `&` that shows it.
    HOLDERS = %i[binding eval instance_eval class_eval module_eval send public_send __send__].freeze #: Array[Symbol]

    # The classes of Ruby's own that no `{ |a, b| }` takes apart.
    WHOLE = %w[String Symbol Integer Float Rational Complex Hash Range Regexp Proc Time Date DateTime Set].map { "::#{_1}" }.to_set.freeze #: Set[String]

    # What a class of the app may stand on beside the app's own.
    PLAIN_ROOTS = %w[Object BasicObject Kernel Comparable Enumerable Struct Data Exception StandardError RuntimeError ArgumentError].to_set.freeze #: Set[String]

    LOCAL = "sigfactory_yielded" #: String

    # @rbs text: String
    #: (String) -> [Array[Found], String]
    def self.read(text)
      return [[], text] unless text.include?("yield")

      parsed = Trees.parse(text)
      return [[], text] unless parsed.success?

      found = [] #: Array[Found]
      direct = Set.new #: Set[Found]
      edits = [] #: Array[[Integer, String]]
      # Two owners can define the same name on one line. Count even
      # defs without a usable yield, so a neighbor cannot supply theirs.
      targets = {} #: Hash[Integer, [String, bool]]
      parsed.value.statements.body.each do |scope|
        next unless scope.is_a?(Prism::ClassNode) || scope.is_a?(Prism::ModuleNode)
        next unless scope.constant_path.is_a?(Prism::ConstantReadNode)

        body = scope.body
        next unless body.is_a?(Prism::StatementsNode)

        body.body.each do |member|
          next unless member.is_a?(Prism::DefNode)
          next unless member.receiver.nil? || member.receiver.is_a?(Prism::SelfNode)

          targets[member.location.start_offset] = [scope.name.to_s, !member.receiver.nil?]
        end
      end
      counts = Hash.new(0) #: Hash[[Integer, Symbol], Integer]
      queue = [parsed.value] #: Array[Prism::Node]
      queue.each do |node|
        queue.concat(node.compact_child_nodes)
        counts[[node.location.start_line, node.name]] += 1 if node.is_a?(Prism::DefNode)
      end
      queue.each do |node|
        next unless node.is_a?(Prism::DefNode) && (yields = yields_of(node))

        target = nil #: [String, bool]?
        if counts[[node.location.start_line, node.name]] > 1
          target = targets[node.location.start_offset] or next
        end

        around = blocks_around(node)
        bound = {} #: Hash[String, Array[[Integer, String]?]]
        names = yields.each_with_index.map do |each, index|
          (each.arguments&.arguments || []).each_with_index.map do |value, place|
            name = "#{LOCAL}_#{node.location.start_offset}_#{index}_#{place}"
            blocks = around.fetch(each)
            bound[name] = blocks unless blocks.empty? || apart?(value)
            edits << [value.location.start_offset, "(#{name} = ("] << [value.location.end_offset, "))"]
            name
          end
        end
        entry = Found.new(target: target, lines: node.location.start_line..node.location.end_line, name: node.name.to_s, yields: names, bound: bound, forward: forwarded(node, yields))
        found << entry
        body = node.body
        if target && !target.last && body.is_a?(Prism::StatementsNode) && body.body.one? && body.body.first.equal?(yields.first) && yields.one?
          args = yields.first.arguments
          direct << entry if args && args.arguments.one? && args.arguments.first.is_a?(Prism::SelfNode)
        end
      end
      # Only keep a same-line group when each distinct owner gives
      # exactly its own self. Each keeps its own local and to_ary check.
      unique = found.group_by { [_1.lines.first, _1.name] }.values.flat_map do |group|
        next group if group.one?
        first = group.fetch(0)
        next [] unless group.size == counts[[first.lines.first, first.name.to_sym]]
        next [] unless group.map(&:target).uniq.size == group.size
        next [] unless group.all? { direct.include?(_1) }

        group
      end
      [unique.sort_by { _1.lines.first }, written(text, edits)]
    end

    # In Constant.open { yield it }, the argument comes straight from
    # open, even if a surrounding block changes self. Keep its place so
    # the caller can require a single matching class method in the app.
    # @rbs node: Prism::DefNode
    # @rbs yields: Array[Prism::YieldNode]
    #: (Prism::DefNode, Array[Prism::YieldNode]) -> [Integer, String, String]?
    def self.forwarded(node, yields)
      return unless yields.one?
      each = yields.fetch(0)
      args = each.arguments&.arguments
      return unless args && args.one? && args.first.is_a?(Prism::ItLocalVariableReadNode)

      Trees.nodes(node).each do |call|
        next unless call.is_a?(Prism::CallNode)
        block = call.block
        next unless block.is_a?(Prism::BlockNode) && block.parameters.is_a?(Prism::ItParametersNode)
        body = block.body
        next unless body.is_a?(Prism::StatementsNode) && body.body.one? && body.body.first.equal?(each)
        receiver = call.receiver
        next unless receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
        next unless receiver.slice.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)

        return [call.location.start_line, call.name.to_s, "::#{receiver.slice.delete_prefix("::")}"]
      end
      nil
    end

    # The blocks and lambdas around each yield of the def (Found).
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Hash[Prism::Node, Array[[Integer, String]?]]
    def self.blocks_around(node)
      found = {} #: Hash[Prism::Node, Array[[Integer, String]?]]
      found.compare_by_identity
      none = [] #: Array[[Integer, String]?]
      queue = [[node, none]] #: Array[[Prism::Node, Array[[Integer, String]?]]]
      while (each, blocks = queue.shift)
        found[each] = blocks if each.is_a?(Prism::YieldNode)
        each.compact_child_nodes.each do |child|
          call = child.is_a?(Prism::BlockNode) && each.is_a?(Prism::CallNode) ? [each.location.start_line, each.name.to_s] : nil #: [Integer, String]?
          queue << [child, child.is_a?(Prism::BlockNode) || child.is_a?(Prism::LambdaNode) ? [*blocks, call] : blocks]
        end
      end
      found
    end

    # Whether the value is the same on any self: nothing in it reads self,
    # one of its variables, or a local, which may hold what self gave.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.apart?(node)
      case node
      when Prism::SelfNode, Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode, Prism::YieldNode then false
      when Prism::CallNode then !node.receiver.nil? && node.compact_child_nodes.all? { apart?(_1) }
      when Prism::StatementsNode, Prism::ParenthesesNode, Prism::ArgumentsNode, Prism::ArrayNode, Prism::HashNode, Prism::AssocNode, Prism::KeywordHashNode, Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode
        node.compact_child_nodes.all? { apart?(_1) }
      when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::ConstantReadNode, Prism::ConstantPathNode then true
      else false
      end
    end

    # The yields of a def of the rule, nil for any other.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Array[Prism::YieldNode]?
    def self.yields_of(node)
      block = node.parameters&.block
      name = block.is_a?(Prism::BlockParameterNode) ? block.name : nil
      return nil if node.parameters&.keyword_rest.is_a?(Prism::ForwardingParameterNode)

      yields = [] #: Array[Prism::YieldNode]
      queue = [node.parameters, node.body].compact #: Array[Prism::Node]
      receivers = [] #: Array[Prism::Node]
      while (each = queue.shift || (!yields.empty? ? receivers.shift : nil))
        return nil if hands?(each, name)

        yields << each if each.is_a?(Prism::YieldNode)
        # A singleton method's receiver runs here. Its parameters and
        # body belong to the new method and have their own block.
        # Complete an existing yield list only. A receiver alone does
        # not establish that the block takes these values (to_ary).
        if each.is_a?(Prism::DefNode)
          receiver = each.receiver
          receivers << receiver if receiver
        else
          queue.concat(each.compact_child_nodes)
        end
      end
      sizes = yields.map { |each| (each.arguments&.arguments || []).size }.uniq
      return nil unless sizes.one? && yields.all? { |each| each.arguments&.arguments.to_a.all? { plain?(_1) } }

      yields
    end

    # Whether the node may give the block of the def to other code.
    # @rbs node: Prism::Node
    # @rbs name: Symbol?
    #: (Prism::Node, Symbol?) -> bool
    def self.hands?(node, name)
      case node
      when Prism::SuperNode, Prism::ForwardingSuperNode, Prism::ForwardingArgumentsNode then true
      when Prism::BlockArgumentNode then node.expression.nil?
      when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
        !name.nil? && node.name == name
      when Prism::CallNode then HOLDERS.include?(node.name) || (node.block.nil? && %i[proc lambda].include?(node.name)) || (node.name == :new && node.receiver&.slice.to_s.delete_prefix("::") == "Proc")
      else false
      end
    end

    # Whether the value is one positional argument, on code that the local
    # leaves as it is: a heredoc's text stands after the line.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.plain?(node)
      return false if [Prism::SplatNode, Prism::KeywordHashNode, Prism::BlockArgumentNode, Prism::ForwardingArgumentsNode].any? { node.is_a?(_1) }

      queue = [node] #: Array[Prism::Node]
      while (each = queue.shift)
        return false if (each.is_a?(Prism::StringNode) || each.is_a?(Prism::InterpolatedStringNode) || each.is_a?(Prism::XStringNode) || each.is_a?(Prism::InterpolatedXStringNode)) && each.opening&.start_with?("<<")

        queue.concat(each.compact_child_nodes)
      end
      true
    end

    # @rbs text: String
    # @rbs edits: Array[[Integer, String]]
    #: (String, Array[[Integer, String]]) -> String
    def self.written(text, edits)
      bytes = text.b
      # Where one value ends as another begins, the end is written first.
      edits.each_with_index.sort_by { |(at, _), index| [-at, -index] }.each { |(at, words), _| bytes.insert(at, words) }
      bytes.force_encoding(text.encoding)
    end

    # What the block takes, by place, nil where no place has a type. A def that
    # yields nothing takes a block of no parameters. types
    # gives the types the checker gave each local, and lone says whether a
    # class is known to be handed over whole.
    # @rbs found: Found
    # @rbs types: Hash[String, Array[String]]
    # @rbs &lone: (String) -> bool
    #: (Found, Hash[String, Array[String]]) { (String) -> bool } -> Array[String]?
    def self.types(found, types, &lone)
      return [] if found.yields.all?(&:empty?)

      places = found.yields.transpose.map do |names|
        # A local the checker never reached says nothing.
        given = names.map { |name| types.fetch(name, []) }
        next "untyped" if given.any?(&:empty?)

        arms = given.flatten.uniq.flat_map { |type| Results.spelled(type) }.uniq.map { |arm| handed(arm) }
        next "untyped" if arms.any?(&:nil?) || (found.yields.fetch(0).one? && !arms.compact.all? { lone.call(_1) })

        Results.union(arms.compact.uniq) || "untyped"
      end
      places.all?("untyped") ? nil : places
    end

    # One arm of a type as a block may hold it: a class, with nothing said
    # of its elements, nil for any other.
    # @rbs arm: String
    #: (String) -> String?
    def self.handed(arm)
      case arm
      when "nil", "bool", "self", /\A(?:::[A-Z]\w*)+\z/, /\Asingleton\((?:::[A-Z]\w*)+\)\z/ then arm
      when "true", "false" then "bool"
      when /\A((?:::[A-Z]\w*)+)\[(.*)\]\z/m
        name, inside = $1.to_s, $2.to_s
        nil while inside.gsub!(/[\[({][^\[\](){}]*[\])}]/, "")
        "#{name}[#{Array.new(inside.count(",") + 1, "untyped").join(", ")}]"
      end
    end

    # Whether the arm holds only values of Ruby's own that a block with two
    # parameters takes as they are.
    # @rbs arm: String
    #: (String) -> bool
    def self.whole?(arm) = %w[nil bool].include?(arm) || WHOLE.include?(arm.sub(/\[.*\z/m, ""))

    # The block as a signature writes it. A def may be called with none.
    # @rbs types: Array[String]
    #: (Array[String]) -> String
    def self.block(types) = "?{ (#{types.join(", ")}) -> untyped }"
  end
end
