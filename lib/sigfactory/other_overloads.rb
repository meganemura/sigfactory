# frozen_string_literal: true
# rbs_inline: enabled

# Reads Steep's own objects, as project.rb does, which loads it.

module Sigfactory
  # Whether the checker refused a call only because of the overload it took
  # for an untyped argument. It takes the first overload that fits, so
  # `Order.find(ids)` with an untyped `ids` is one Order, and it then
  # refuses `[order] - Order.find(ids)`, which is right code where `ids` is
  # an array. Such a refusal says nothing about the code.
  #
  # The untyped argument alone does not drop a refusal: `Order.find(id)` is
  # one Order or an Array of them, and neither answers `nmae`. So a refusal
  # goes only where the type of another overload the same call reaches is
  # taken in its place. What this file cannot follow (a splat, an instance
  # variable, a block's parameter) keeps the refusal.
  #
  # It holds the answers for one checked file. It reads Steep's typing and
  # its subtyping, and no file.
  class OtherOverloads
    # The diagnostics that name a value the callee does not take, or a
    # method the receiver does not answer.
    IDS = %w[Ruby::NoMethod Ruby::ArgumentTypeMismatch Ruby::UnresolvedOverloading].freeze #: Array[String]

    SCOPES = %i[def defs class module sclass].freeze #: Array[Symbol]
    CALLS = %i[send csend].freeze #: Array[Symbol]
    BLOCKS = %i[block numblock itblock].freeze #: Array[Symbol]

    # Arguments whose number or names the text does not give.
    UNCOUNTED = %i[splat kwsplat forwarded_args forwarded_restarg forwarded_kwrestarg].freeze #: Array[Symbol]

    # A value with several branches is read by each choice of their types.
    # Past this many, the refusal stays.
    MOST_CHOICES = 32 #: Integer

    # @rbs @typing: untyped
    # @rbs @parents: Hash[untyped, untyped]
    # @rbs @subtyping: untyped
    # @rbs @context: ^(untyped) -> untyped
    # @rbs @others: Hash[untyped, Array[untyped]]
    # @rbs @at: untyped

    # The writes of the local a node reads, in the def, class, or file around
    # it, and the parameters of the def by its name. nil where a parameter
    # of a block hides the name.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> [Array[untyped], Array[untyped]]?
    def self.writes_of(node, parents)
      name = node.children[0]
      child = node
      scope = parents[node]
      while scope && !SCOPES.include?(scope.type)
        return nil if scope.type == :block && !scope.children[0].equal?(child) && !named_parameters(scope.children[1], name).empty?

        child = scope
        scope = parents[scope]
      end
      scope ||= child
      parameters = %i[def defs].include?(scope.type) ? named_parameters(scope.children[scope.type == :def ? 1 : 2], name) : [] #: Array[untyped]
      [writes_in(scope, name), parameters]
    end

    # @rbs scope: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> Array[untyped]
    def self.writes_in(scope, name)
      found = [] #: Array[untyped]
      stack = [scope] #: Array[untyped]
      until stack.empty?
        node = stack.pop
        next unless node.is_a?(::Parser::AST::Node)

        found << node if node.type == :lvasgn && node.children[0] == name
        next if !node.equal?(scope) && SCOPES.include?(node.type)

        stack.concat(node.children)
      end
      found
    end

    # @rbs arguments: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> Array[untyped]
    def self.named_parameters(arguments, name)
      return [] unless arguments.is_a?(::Parser::AST::Node)

      arguments.children.flat_map do |child|
        next [] unless child.is_a?(::Parser::AST::Node)

        child.children[0] == name ? [child] : named_parameters(child, name)
      end
    end

    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs subtyping: untyped
    # @rbs context: ^(untyped) -> untyped
    #: (untyped, Hash[untyped, untyped], untyped, ^(untyped) -> untyped) -> void
    def initialize(typing, parents, subtyping, context)
      @typing = typing
      @parents = parents
      @subtyping = subtyping
      @context = context
      @others = {}
      @others.compare_by_identity
      @at = nil
    end

    # Whether the refusal goes once a call takes another overload that its
    # untyped argument reaches.
    # @rbs diagnostic: untyped
    #: (untyped) -> bool
    def explains?(diagnostic)
      return false unless IDS.include?(diagnostic.diagnostic_code)

      @at = diagnostic.node
      node = BLOCKS.include?(diagnostic.node.type) ? diagnostic.node.children[0] : diagnostic.node
      case diagnostic.diagnostic_code
      when "Ruby::NoMethod" then unanswered?(node, diagnostic.method)
      when "Ruby::ArgumentTypeMismatch" then mismatched?(node, diagnostic.expected)
      else CALLS.include?(node.type) && refused_call?(node)
      end
    end

    private

    # @rbs node: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def unanswered?(node, name)
      return false unless CALLS.include?(node.type) && node.children[0]

      others(node.children[0]).any? do |type|
        type = without_nil(type) if node.type == :csend
        any?(type) || methods_of(type, public_only: node.children[0].type != :self)&.key?(name)
      end
    end

    # @rbs node: untyped
    # @rbs expected: untyped
    #: (untyped, untyped) -> bool
    def mismatched?(node, expected)
      return true if others(node).any? { subtype?(_1, expected) }

      call = @parents[node]
      call = @parents[call] while call && %i[pair kwargs hash].include?(call.type)
      return false unless call && CALLS.include?(call.type) && call.children[0] && !call.children[0].equal?(node)

      others(call.children[0]).any? { |type| fitting(type, call).any? }
    end

    # The call as the checker typed it must fit no overload here either: if
    # one does, the checker refused it for something this file does not
    # read, such as what its block gives.
    # @rbs node: untyped
    #: (untyped) -> bool
    def refused_call?(node)
      return false if uncounted?(node)

      receiver = receiver_type(node)
      return false if fitting(receiver, node, as_typed: true).any?

      [receiver, *receiver_others(node)].any? { fitting(_1, node).any? }
    end

    # The types a value would have had, had the checker taken another
    # overload for an untyped argument; empty where no overload was chosen
    # so, or where this file cannot follow the value.
    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def others(node)
      return [] unless node.is_a?(::Parser::AST::Node)
      # A local written from itself asks for its own types again, and gets
      # the empty list written here first.
      known = @others[node]
      return known if known

      @others[node] = []
      @others[node] = found_others(node)
    end

    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def found_others(node)
      case node.type
      when :begin, :kwbegin then others(node.children.last)
      when :send, :csend then others_of_call(node, node)
      when :block, :numblock, :itblock then others_of_call(node.children[0], node)
      when :lvar then others_of_local(node)
      when :if then choices(node, [node.children[1], node.children[2]].map { [branch_type(_1), others(_1)] })
      when :case then choices(node, [*node.children.drop(1).compact.select { _1.type == :when }.map { |arm| arm.children.last }, node.children.last].map { [branch_type(_1), others(_1)] })
      when :or
        left, right = node.children
        choices(node, [[without_nil(type_of(left)), others(left).map { without_nil(_1) }], [type_of(right), others(right)]])
      else [] #: Array[untyped]
      end
    end

    # @rbs node: untyped
    #: (untyped) -> untyped
    def branch_type(node) = node ? type_of(node) : ::Steep::AST::Builtin.nil_type

    # Every way to take one type for each part of a value, but the way the
    # checker took.
    # @rbs node: untyped
    # @rbs parts: Array[[untyped, Array[untyped]]]
    #: (untyped, Array[[untyped, Array[untyped]]]) -> Array[untyped]
    def choices(node, parts)
      return [] if parts.all? { |_, others| others.empty? }

      options = parts.map { |type, others| [type, *others] }
      return [] if options.sum(&:size) > MOST_CHOICES || options.map(&:size).inject(1, :*) > MOST_CHOICES

      first, *rest = options
      differing((first || []).product(*rest).map { union(_1) }, type_of(node))
    end

    # A local holds what its writes gave it. The checker keeps the type of
    # the write a read sees, so a write whose type is no part of the read's
    # does not reach it; one whose type is a part of it may, so a write that
    # chose no overload keeps its own type in every choice.
    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def others_of_local(node)
      written = self.class.writes_of(node, @parents) or return []
      writes, parameters = written
      # `a, b = pair` and `a += 1` write a value the node does not hold.
      return [] if writes.any? { _1.children[1].nil? }

      read = members(type_of(node))
      seen = read.to_set(&:to_s)
      sources = [] #: Array[[untyped, Array[untyped]]]
      parameters.each { sources << [type_of(_1), []] }
      writes.each { |write| sources << [type_of(write.children[1]), others(write.children[1])] }
      reaching = sources.select do |type, _|
        parts = members(without_nil(type))
        parts.any? && parts.all? { seen.include?(_1.to_s) }
      end
      held = reaching.flat_map { |type, _| members(type).map(&:to_s) }
      rest = read.reject { held.include?(_1.to_s) }
      choices(node, rest.empty? ? reaching : [*reaching, [union(rest), []]])
    end

    # @rbs node: untyped
    # @rbs holder: untyped
    #: (untyped, untyped) -> Array[untyped]
    def others_of_call(node, holder)
      # The call of a block may be a `super` or a `->`.
      return [] if !CALLS.include?(node.type) || uncounted?(node)

      type = type_of(holder)
      return [] if any?(type)

      type = without_nil(type) if node.type == :csend
      arguments = node.children.drop(2)
      found = receiver_others(node).flat_map { |receiver| fitting(receiver, node, holder: holder).map { returned(_1) } }
      if arguments.any? { untyped?(_1) || others(_1).any? }
        reached = fitting(receiver_type(node), node, holder: holder)
        # The one the checker took: the one that returns the call's type,
        # else the first whose return the call's own arguments decide.
        taken = reached.find { _1.type_params.empty? && _1.type.return_type.to_s == type.to_s } || reached.find { !_1.type_params.empty? }
        return [] unless taken

        found.concat(reached.reject { _1.equal?(taken) }.map { returned(_1) })
      end
      found = found.map { union([_1, ::Steep::AST::Builtin.nil_type]) } if node.type == :csend
      differing(found, type_of(holder))
    end

    # @rbs types: Array[untyped]
    # @rbs type: untyped
    #: (Array[untyped], untyped) -> Array[untyped]
    def differing(types, type) = types.uniq(&:to_s).reject { _1.to_s == type.to_s }

    # The overloads of the method that take what the call passes, each
    # argument by the checker's type or, unless as_typed, by another it
    # could have had.
    # @rbs receiver: untyped
    # @rbs node: untyped
    # @rbs holder: untyped
    # @rbs as_typed: bool
    #: (untyped, untyped, ?holder: untyped, ?as_typed: bool) -> Array[untyped]
    def fitting(receiver, node, holder: nil, as_typed: false)
      return [] if uncounted?(node)

      method = methods_of(receiver, public_only: !(node.children[0].nil? || node.children[0].type == :self))&.[](node.children[1]) or return []
      above = holder || @parents[node]
      arguments = node.children.drop(2)
      block = (above && BLOCKS.include?(above.type) && above.children[0].equal?(node)) || arguments.any? { _1.type == :block_pass }
      method.method_types.select { |type| takes?(type, node, arguments, block, as_typed) }
    end

    # @rbs method_type: untyped
    # @rbs node: untyped
    # @rbs arguments: Array[untyped]
    # @rbs block: bool
    # @rbs as_typed: bool
    #: (untyped, untyped, Array[untyped], bool, bool) -> bool
    def takes?(method_type, node, arguments, block, as_typed)
      return false if block ? method_type.block.nil? : method_type.block && !method_type.block.optional?
      return true unless method_type.type.params

      open = instantiated(method_type)
      fits = true
      _, errors = ::Steep::TypeInference::SendArgs.new(node: node, arguments: arguments, type: open).each do |argument|
        case argument
        when ::Steep::TypeInference::SendArgs::PositionalArgs::NodeParamPair
          fits &&= passes?(argument.node, argument.param.type, as_typed)
        when ::Steep::TypeInference::SendArgs::KeywordArgs::ArgTypePairs
          fits &&= argument.pairs.all? { |value, type| passes?(value, type, as_typed) }
        end
      end
      fits && errors.empty?
    end

    # @rbs node: untyped
    # @rbs type: untyped
    # @rbs as_typed: bool
    #: (untyped, untyped, bool) -> bool
    def passes?(node, type, as_typed)
      return true if any?(type)
      return pairs_pass?(node, type, as_typed) if %i[hash kwargs].include?(node.type)

      subtype?(type_of(node), type) || (!as_typed && others(node).any? { subtype?(_1, type) })
    end

    # A hash with its keys written out, against a record or a Hash.
    # @rbs node: untyped
    # @rbs type: untyped
    # @rbs as_typed: bool
    #: (untyped, untyped, bool) -> bool
    def pairs_pass?(node, type, as_typed)
      pairs = node.children
      return false unless pairs.all? { _1.type == :pair && _1.children[0].type == :sym }

      members(@subtyping.factory.deep_expand_alias(type)).any? do |member|
        case member
        when ::Steep::AST::Types::Record
          keys = pairs.map { _1.children[0].children[0] }
          (member.required_keys.to_a - keys).empty? &&
            pairs.all? { |pair| (element = member.elements[pair.children[0].children[0]]) && passes?(pair.children[1], element, as_typed) }
        when ::Steep::AST::Types::Name::Instance
          key, value = member.args
          if member.name.to_s == "::Hash"
            pairs.all? { |pair| subtype?(::Steep::AST::Builtin::Symbol.instance_type, key) && passes?(pair.children[1], value, as_typed) }
          else
            subtype?(::Steep::AST::Builtin::Hash.instance_type(::Steep::AST::Builtin::Symbol.instance_type, ::Steep::AST::Builtin.any_type), member)
          end
        else any?(member)
        end
      end
    end

    # A method type with its own type parameters untyped: what the call
    # makes of them is not known for an overload the checker did not take.
    # @rbs method_type: untyped
    #: (untyped) -> untyped
    def instantiated(method_type)
      names = method_type.type_params.map(&:name)
      return method_type if names.empty?

      method_type.instantiate(::Steep::Interface::Substitution.build(names, names.map { ::Steep::AST::Builtin.any_type }))
    end

    # @rbs method_type: untyped
    #: (untyped) -> untyped
    def returned(method_type) = instantiated(method_type).type.return_type

    # @rbs node: untyped
    #: (untyped) -> bool
    def uncounted?(node)
      node.children.drop(2).any? { |argument| UNCOUNTED.include?(argument.type) || (%i[hash kwargs].include?(argument.type) && argument.children.any? { UNCOUNTED.include?(_1.type) }) }
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def untyped?(node)
      return node.children.any? { _1.type == :pair && untyped?(_1.children[1]) } if %i[hash kwargs].include?(node.type)

      node.type != :block_pass && any?(type_of(node))
    end

    # @rbs node: untyped
    #: (untyped) -> untyped
    def receiver_type(node)
      receiver = node.children[0]
      return ::Steep::AST::Types::Self.instance unless receiver

      node.type == :csend ? without_nil(type_of(receiver)) : type_of(receiver)
    end

    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def receiver_others(node)
      found = others(node.children[0])
      node.type == :csend ? found.map { without_nil(_1) } : found
    end

    # @rbs type: untyped
    # @rbs public_only: bool
    #: (untyped, public_only: bool) -> untyped
    def methods_of(type, public_only:)
      shape = @subtyping.builder.shape(type, config(type)) or return nil
      (public_only ? shape.public_shape : shape).methods
    end

    # The class around the refused call, which only a type that names self,
    # instance, or class needs: finding it reads the file once more.
    # @rbs types: Array[untyped]
    #: (*untyped) -> untyped
    def around(*types)
      own = types.any? { |type| type.free_variables.any? { !_1.is_a?(Symbol) } }
      own ? @context.call(@at) : nil
    end

    # @rbs type: untyped
    #: (untyped) -> untyped
    def config(type)
      context = around(type) or return ::Steep::Interface::Builder::Config.new(self_type: type, variable_bounds: {})
      ::Steep::Interface::Builder::Config.new(
        self_type: context.self_type, class_type: context.module_context&.module_type, instance_type: context.module_context&.instance_type,
        variable_bounds: context.variable_context.upper_bounds
      )
    end

    # @rbs type: untyped
    # @rbs expected: untyped
    #: (untyped, untyped) -> bool
    def subtype?(type, expected)
      context = around(type, expected)
      @subtyping.check(
        ::Steep::Subtyping::Relation.new(sub_type: type, super_type: expected), constraints: ::Steep::Subtyping::Constraints.empty,
        self_type: context&.self_type, instance_type: context&.module_context&.instance_type, class_type: context&.module_context&.module_type
      ).success?
    end

    # A node the checker gave no type is one it did not reach.
    # @rbs node: untyped
    #: (untyped) -> untyped
    def type_of(node)
      @typing.type_of(node: node)
    rescue ::Steep::Typing::UnknownNodeError
      ::Steep::AST::Builtin.any_type
    end

    # @rbs type: untyped
    #: (untyped) -> bool
    def any?(type) = type.is_a?(::Steep::AST::Types::Any)

    # @rbs type: untyped
    #: (untyped) -> Array[untyped]
    def members(type) = type.is_a?(::Steep::AST::Types::Union) ? type.types : [type]

    # @rbs types: Array[untyped]
    #: (Array[untyped]) -> untyped
    def union(types) = ::Steep::AST::Types::Union.build(types: types)

    # @rbs type: untyped
    #: (untyped) -> untyped
    def without_nil(type)
      return type if type.is_a?(::Steep::AST::Types::Nil)

      union(members(type).reject { _1.is_a?(::Steep::AST::Types::Nil) })
    end
  end
end
