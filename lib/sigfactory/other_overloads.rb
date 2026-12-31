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
  # taken in its place, with the arguments the refused call passes. A value
  # the call reads twice is one value, so both reads take the same overload:
  # no choice makes `pair(found, found)` right for one Order and an Array of
  # them. What this file cannot follow (a splat, an instance variable, a
  # block's parameter) keeps the refusal.
  #
  # The checker also takes one overload for a whole argument, so it refuses
  # `/a/.match?(name)` with a `String | nil`, where one overload takes the
  # String and another the nil. Ruby takes the value the argument holds, so
  # that refusal goes too where some overload takes each value it may hold.
  #
  # It holds the answers for one checked file. It reads Steep's typing and
  # its subtyping, and no file.
  class OtherOverloads
    # A type a value has under one choice of overloads. given is what the
    # choice takes for granted, by the text of the code: the overload of a
    # call (`[:call, text]`, as its method type prints) and the type an
    # untyped value must have (`[:value, text]`), nil where the checker's own
    # reading asks two types of it that this file cannot join. It names only
    # what the refused call reads more than once: one read contradicts
    # nothing, and each name multiplies the readings.
    Reading = Data.define(
      :type, #: untyped
      :given #: Hash[[Symbol, String], untyped]
    )

    # The diagnostics that name a value the callee does not take, or a
    # method the receiver does not answer.
    IDS = %w[Ruby::NoMethod Ruby::ArgumentTypeMismatch Ruby::UnresolvedOverloading Ruby::BlockTypeMismatch Ruby::BlockBodyTypeMismatch Ruby::UnexpectedPositionalArgument].freeze #: Array[String]

    BODY = "Ruby::BlockBodyTypeMismatch" #: String
    UNEXPECTED = "Ruby::UnexpectedPositionalArgument" #: String

    SCOPES = %i[def defs class module sclass].freeze #: Array[Symbol]
    CALLS = %i[send csend].freeze #: Array[Symbol]
    BLOCKS = %i[block numblock itblock].freeze #: Array[Symbol]
    HASHES = %i[hash kwargs].freeze #: Array[Symbol]
    DEFAULTED = %i[optarg kwoptarg].freeze #: Array[Symbol]
    TEXTS = %i[dstr dsym xstr regexp].freeze #: Array[Symbol]

    # The names a block gives its parameters when it writes none.
    IMPLICIT = /\A(?:_[1-9]|it)\z/ #: Regexp

    # Calls that ask what a value is, after which it may answer more.
    TESTS = %i[is_a? kind_of? instance_of? respond_to? === =~].freeze #: Array[Symbol]

    # Code that writes a name, or branches on what it is.
    REBINDS = %i[lvasgn match_var case_match match_pattern match_pattern_p].freeze #: Array[Symbol]

    # Where a `defined?` decides what runs.
    CONDITIONS = %i[if and or].freeze #: Array[Symbol]

    # Code that hands a value to the writers it names, as `a.b, c = 1, 2`
    # does. The writer's node holds no value.
    HANDED = %i[mlhs splat for resbody].freeze #: Array[Symbol]

    # Code that gives a name its value from elsewhere, with where it holds
    # that value.
    BINDERS = { masgn: 1, op_asgn: 2, or_asgn: 1, and_asgn: 1, for: 1, case_match: 0, match_pattern: 0, match_pattern_p: 0 }.freeze #: Hash[Symbol, Integer]

    # Arguments whose number or names the text does not give.
    UNCOUNTED = %i[splat kwsplat forwarded_args forwarded_restarg forwarded_kwrestarg].freeze #: Array[Symbol]

    # A value with several branches is read by each choice of their types.
    # Past this many, the refusal stays.
    MOST_CHOICES = 32 #: Integer

    # @rbs @typing: untyped
    # @rbs @parents: Hash[untyped, untyped]
    # @rbs @subtyping: untyped
    # @rbs @context: ^(untyped) -> untyped
    # @rbs @counts: Hash[untyped, Hash[[Symbol, String], Integer]]
    # @rbs @kept: Hash[Set[[Symbol, String]], Hash[untyped, Array[Reading]]]
    # @rbs @repeated: Set[[Symbol, String]]
    # @rbs @readings: Hash[untyped, Array[Reading]]
    # @rbs @held: Hash[untyped, untyped]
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

    # The block whose parameter a local is, a numbered one or `it` included.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> untyped
    def self.block_of(node, parents)
      name = node.children[0]
      child = node
      scope = parents[node]
      while scope && !SCOPES.include?(scope.type)
        if BLOCKS.include?(scope.type) && !scope.children[0].equal?(child)
          return scope if scope.type == :block ? !named_parameters(scope.children[1], name).empty? : IMPLICIT.match?(name)
        end
        child = scope
        scope = parents[scope]
      end
      nil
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
      @counts = {}
      @counts.compare_by_identity
      @kept = {}
      @repeated = Set.new
      @readings = {}
      @held = {}
      @held.compare_by_identity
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
      when "Ruby::NoMethod"
        reading(node) { unanswered?(node, diagnostic.method) } || in_block?(node)
      when "Ruby::ArgumentTypeMismatch"
        taker = taker_of(node)
        reading(taker || node) { mismatched?(node, diagnostic.expected, taker) }
      when "Ruby::BlockTypeMismatch"
        # The node is the `&value` of the call.
        call = @parents[node]
        reading(call) { block_taken?(call) }
      when BODY
        # `sum + yield(row)` in the block of `inject(0)`.
        value = diagnostic.node.children[2]
        value = value.children.last while value.is_a?(::Parser::AST::Node) && value.type == :begin
        value.is_a?(::Parser::AST::Node) && reading(value) { others(value).any? { subtype?(_1.type, diagnostic.expected) } }
      when "Ruby::UnexpectedPositionalArgument" then list_fits?(node, diagnostic.params)
      else reading(node) { CALLS.include?(node.type) && refused_call?(node) }
      end
    end

    private

    # Answers with the readings that name what the refused code reads more
    # than once.
    # @rbs refused: untyped
    # @rbs &block: () -> bool
    #: (untyped) { () -> bool } -> bool
    def reading(refused, &block)
      @repeated = counts(refused).select { |_, count| count > 1 }.keys.to_set
      fresh = {} #: Hash[untyped, Array[Reading]]
      @readings = (@kept[@repeated] ||= fresh.compare_by_identity)
      block.call
    end

    # What takes the value: the call it is an argument of, or the `super` or
    # `yield` around it.
    # @rbs node: untyped
    #: (untyped) -> untyped
    def taker_of(node)
      around = @parents[node]
      around = @parents[around] while around && [:pair, *HASHES].include?(around.type)
      around
    end

    # The receiver must answer the name and take what the call passes. A
    # name that is not the call's own, such as the writer of `a.b += 1`,
    # is called with something the node does not show.
    # @rbs node: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def unanswered?(node, name)
      return false unless CALLS.include?(node.type) && node.children[0]

      others_of_receiver(node).any? { |other| any?(other.type) || (node.children[1] == name && fitting(other, node).any?) }
    end

    # Whether the arguments fit where a list among them is as long as the
    # method takes. The checker refuses every splat of a list whose length
    # it does not know, as `fetch(url, *rest)`, unless the method takes any
    # number: it says that something is passed too much, and cannot tell. A
    # method that takes nothing where the list stands refuses each element
    # there is, so that refusal stays, as does one of elements of a wrong
    # type.
    # @rbs node: untyped
    # @rbs params: untyped
    #: (untyped, untyped) -> bool
    def list_fits?(node, params)
      call = @parents[node]
      return false unless call && CALLS.include?(call.type) && params

      arguments = call.children.drop(2).reject { %i[block_pass kwargs].include?(_1.type) }
      splat, *others = arguments.select { _1.type == :splat }
      return false if splat.nil? || others.any?

      positional = params.positional_params
      takes = (positional ? positional.each.to_a : []) #: Array[untyped]
      place = arguments.index { _1.equal?(splat) }
      room = takes.size - (arguments.size - 1)
      return false unless room.positive?

      # What stands behind the list takes the last places it can have.
      behind = arguments.drop(place + 1).zip(takes.drop(takes.size - (arguments.size - place - 1)))
      list = type_of(splat.children[0])
      element = list.args.first if list.is_a?(::Steep::AST::Types::Name::Instance) && list.name.to_s == "::Array"
      fits = (any?(list) || element) && (element.nil? || subtype?(element, takes.fetch(place).type))
      fits && behind.all? { |argument, param| subtype?(type_of(argument), param.type) }
    end

    # Whether the call takes its block once its receiver has the type of
    # another overload: `Array(ids).map(&:to_i)` with an untyped `ids` is a
    # call on the empty list that nil gives, where no block has a value to
    # take.
    # @rbs call: untyped
    #: (untyped) -> bool
    def block_taken?(call)
      return false unless call && CALLS.include?(call.type) && call.children[0]

      # The checker takes `Array(value)` for the empty list. What code put
      # in there since it does not say, and no overload does: WrappedLists
      # has it read the list in another form.
      return false if type_of(call.children[0]).to_s.match?(/\bbot\b|\[\]/)

      block = @parents[call]
      holder = block if block && BLOCKS.include?(block.type) && block.children[0].equal?(call)
      others_of_receiver(call).any? { |other| fitting(other, call, holder: holder).any? }
    end

    # Whether the refused call is one on the parameter of a block, and the
    # call around the block takes it, this call included, once its own
    # receiver has the type of another overload.
    # @rbs node: untyped
    #: (untyped) -> bool
    def in_block?(node)
      return false unless CALLS.include?(node.type) && node.children[0]&.type == :lvar

      block = self.class.block_of(node.children[0], @parents)
      # A rest parameter receives an Array under every overload. Only
      # consider a lone call on it: defaults can reassign the parameter
      # and earlier statements can add a method to the array itself.
      if block&.type == :block && block.children[2].equal?(node) && node.children.size == 2
        parameters = block.children[1].children
        if parameters.size == 1 && parameters.first.type == :restarg
          methods = methods_of(::Steep::AST::Builtin::Array.instance_type(::Steep::AST::Builtin.any_type), public_only: false)
          # A refinement can supply a method absent from Array's signatures.
          return false if methods && !methods[node.children[1]] && !node.location.expression.source_buffer.source.match?(/\busing\b/)
        end
      end

      call = block&.children&.[](0)
      reading(call) { block_taken?(call) }
    end

    # @rbs node: untyped
    # @rbs expected: untyped
    # @rbs taker: untyped
    #: (untyped, untyped, untyped) -> bool
    def mismatched?(node, expected, taker)
      right = others(node).select { subtype?(_1.type, expected) }
      return true if right.any? { |other| agrees?(other, node, taker) }
      return false unless taker && CALLS.include?(taker.type) && taker.children[0] && !taker.children[0].equal?(node)

      others_of_receiver(taker).any? { |other| fitting(other, taker).any? }
    end

    # Whether the rest of the call stands with what the reading takes for
    # granted. An argument that no choice makes right has a refusal of its
    # own, so it does not keep this one.
    # @rbs reading: Reading
    # @rbs node: untyped
    # @rbs taker: untyped
    #: (Reading, untyped, untyped) -> bool
    def agrees?(reading, node, taker)
      return true if reading.given.empty?
      return false unless taker && CALLS.include?(taker.type) && !uncounted?(taker)

      receiver = readings_of_receiver(taker).fetch(0)
      given = agreed(reading.given, receiver.given) or return false
      fitting(receiver.with(given: given), taker, refused: [node, reading]).any?
    end

    # The call as the checker typed it must fit no overload here either: if
    # one does, the checker refused it for something this file does not
    # read, such as what its block gives.
    # @rbs node: untyped
    #: (untyped) -> bool
    def refused_call?(node)
      return false if uncounted?(node)

      receivers = readings_of_receiver(node)
      return false if fitting(receivers.fetch(0), node, as_typed: true).any?

      receivers.any? { fitting(_1, node).any? } || each_taken?(receivers.fetch(0), node)
    end

    # Whether each value that the arguments may hold together is taken by
    # some overload. A keyword and a block keep the checker's type.
    # @rbs receiver: Reading
    # @rbs node: untyped
    #: (Reading, untyped) -> bool
    def each_taken?(receiver, node)
      split = node.children.drop(2).reject { [:block_pass, *HASHES].include?(_1.type) }.filter_map do |argument|
        types = members(@subtyping.factory.deep_expand_alias(type_of(argument)))
        types.map { [argument, _1] } if types.size > 1
      end #: Array[Array[[untyped, untyped]]]
      return false if split.empty? || split.map(&:size).inject(1, :*) > MOST_CHOICES

      first, *rest = split
      (first || []).product(*rest).all? do |values|
        values.each { |argument, type| @held[argument] = type }
        fitting(receiver, node, as_typed: true).any?
      end
    ensure
      @held.clear
    end

    # How often the code of a node reads each call with arguments and each
    # untyped value, through the writes of its locals. Two is as good as
    # any more.
    # @rbs node: untyped
    #: (untyped) -> Hash[[Symbol, String], Integer]
    def counts(node)
      return {} unless node.is_a?(::Parser::AST::Node)
      # A local written from itself asks for its own counts again.
      known = @counts[node]
      return known if known

      @counts[node] = {}
      parts = node.children.map { counts(_1) }
      parts.concat(origins(node).map { counts(_1) }) if node.type == :lvar
      parts << { call_key(node) => 1 } if CALLS.include?(node.type) && node.children.size > 2
      parts << { [:value, text_of(node)] => 1 } if any?(type_of(node))
      all = {} #: Hash[[Symbol, String], Integer]
      parts.each { |part| all.merge!(part) { |_, one, two| [one + two, 2].min } }
      @counts[node] = all
    end

    # The code a local's value comes from: what it is written with, the
    # default of a parameter, the right side of a multiple assignment, what
    # a pattern matches, and, for a block's parameter, the call of the block.
    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def origins(node)
      block = self.class.block_of(node, @parents)
      return [block.children[0]] if block

      writes, parameters = self.class.writes_of(node, @parents) || [[], []]
      found = [*writes, *parameters.select { DEFAULTED.include?(_1.type) }].map { _1.children[1] || bound_from(_1) }
      [*found, *patterns_of(node).map { bound_from(_1) }].compact
    end

    # What gives a value to a name that is written with none beside it.
    # @rbs node: untyped
    #: (untyped) -> untyped
    def bound_from(node)
      node = @parents[node] while node && !BINDERS.key?(node.type)
      node && node.children[BINDERS.fetch(node.type)]
    end

    # The names a pattern gives the local's value to.
    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def patterns_of(node)
      scope = node
      scope = @parents[scope] while @parents[scope] && !SCOPES.include?(scope.type)
      found = [] #: Array[untyped]
      stack = [scope] #: Array[untyped]
      until stack.empty?
        inner = stack.pop
        next unless inner.is_a?(::Parser::AST::Node)

        found << inner if inner.type == :match_var && inner.children[0] == node.children[0]
        stack.concat(inner.children) if inner.equal?(scope) || !SCOPES.include?(inner.type)
      end
      found
    end

    # @rbs node: untyped
    #: (untyped) -> [Symbol, String]
    def call_key(node) = [:call, text_of(node)]

    # Two calls with the same text count as the same call. They may give two
    # values, and then a refusal stays that could have gone.
    # @rbs node: untyped
    #: (untyped) -> String
    def text_of(node) = node.location.expression&.source || node.type.to_s

    # The texts of the untyped values a node can hold, through its branches
    # and the writes of its locals.
    # @rbs node: untyped
    # @rbs seen: Set[untyped]
    #: (untyped, ?Set[untyped]) -> Array[String]
    def untyped_texts(node, seen = Set.new.compare_by_identity)
      return [] unless node.is_a?(::Parser::AST::Node) && any?(type_of(node)) && seen.add?(node)

      case node.type
      when :begin, :kwbegin then untyped_texts(node.children.last, seen)
      when :or then node.children.flat_map { untyped_texts(_1, seen) }
      when :if then node.children.drop(1).flat_map { untyped_texts(_1, seen) }
      when :lvar then [text_of(node), *origins(node).flat_map { untyped_texts(_1, seen) }]
      else [text_of(node)]
      end
    end

    # The types a value has, each with what it takes for granted. The first
    # is the checker's, and the others are the ones it would have had, had
    # the checker taken another overload for an untyped argument; there are
    # none where no overload was chosen so, or where this file cannot follow
    # the value. A branch with no code gives nil.
    # @rbs node: untyped
    #: (untyped) -> Array[Reading]
    def readings(node)
      return [Reading.new(type: ::Steep::AST::Builtin.nil_type, given: {})] unless node.is_a?(::Parser::AST::Node)
      # A local written from itself asks for its own types again, and gets
      # the checker's type written here first.
      known = @readings[node]
      return known if known

      @readings[node] = [as_checked(node)]
      @readings[node] = found_readings(node)
    end

    # @rbs node: untyped
    #: (untyped) -> Array[Reading]
    def others(node) = readings(node).drop(1)

    # The checker's reading of a value this file does not follow. Its type
    # may stand on any choice its code reads, so it agrees with no other
    # reading of one: `pair([found].first, found)` keeps its refusal. A text
    # is a String whatever it is made of, and an untyped value claims no type.
    # @rbs node: untyped
    #: (untyped) -> Reading
    def as_checked(node)
      type = type_of(node)
      Reading.new(type: type, given: any?(type) || TEXTS.include?(node.type) ? {} : unfollowed(node))
    end

    # @rbs node: untyped
    #: (untyped) -> Hash[[Symbol, String], untyped]
    def unfollowed(node) = (counts(node).keys & @repeated.to_a).to_h { [_1, nil] }

    # @rbs node: untyped
    #: (untyped) -> Array[Reading]
    def found_readings(node)
      case node.type
      when :begin, :kwbegin then readings(node.children.last)
      when :send, :csend then readings_of_call(node, node)
      when :block, :numblock, :itblock then readings_of_call(node.children[0], node)
      when :lvar then readings_of_local(node)
      when :if then choices(node, [node.children[1], node.children[2]].map { readings(_1) })
      when :case then choices(node, [*node.children.drop(1).compact.select { _1.type == :when }.map { |arm| arm.children.last }, node.children.last].map { readings(_1) })
      when :or
        left, right = node.children
        choices(node, [readings(left).map { _1.with(type: without_nil(_1.type)) }, readings(right)])
      else [as_checked(node)]
      end
    end

    # Every way to take one reading for each part of a value, after the way
    # the checker took.
    # @rbs node: untyped
    # @rbs parts: Array[Array[Reading]]
    #: (untyped, Array[Array[Reading]]) -> Array[Reading]
    def choices(node, parts)
      nothing = {} #: Hash[[Symbol, String], untyped]
      own = Reading.new(type: type_of(node), given: parts.inject(nothing) { |all, part| joined(all, part.fetch(0).given) })
      return [own] if parts.all? { _1.size == 1 }
      return [own] if parts.sum(&:size) > MOST_CHOICES || parts.map(&:size).inject(1, :*) > MOST_CHOICES

      first, *rest = parts
      found = (first || []).product(*rest).filter_map do |ways|
        given = ways.inject(nothing) { |all, way| all && agreed(all, way.given) } #: Hash[[Symbol, String], untyped]?
        given && Reading.new(type: union(ways.map(&:type)), given: given)
      end
      distinct(own, found)
    end

    # A local holds what its writes gave it. The checker keeps the type of
    # the write a read sees, so a write whose type is no part of the read's
    # does not reach it; one whose type is a part of it may, so a write that
    # chose no overload keeps its own type in every choice.
    # @rbs node: untyped
    #: (untyped) -> Array[Reading]
    def readings_of_local(node)
      written = self.class.writes_of(node, @parents) or return [as_checked(node)]
      writes, parameters = written
      # `a, b = pair` and `a += 1` write a value the node does not hold, and
      # a block or a pattern gives one.
      return [as_checked(node)] if writes.any? { _1.children[1].nil? } || self.class.block_of(node, @parents) || !patterns_of(node).empty?

      read = members(type_of(node))
      seen = read.to_set(&:to_s)
      sources = parameters.map { [as_checked(_1)] } + writes.map { readings(_1.children[1]) }
      reaching = sources.select do |source|
        parts = members(without_nil(source.fetch(0).type))
        parts.any? && parts.all? { seen.include?(_1.to_s) }
      end
      held = reaching.flat_map { |source| members(source.fetch(0).type).map(&:to_s) }
      rest = read.reject { held.include?(_1.to_s) }
      choices(node, rest.empty? ? reaching : [*reaching, [Reading.new(type: union(rest), given: unfollowed(node))]])
    end

    # @rbs node: untyped
    # @rbs holder: untyped
    #: (untyped, untyped) -> Array[Reading]
    def readings_of_call(node, holder)
      own = as_checked(holder)
      # The call of a block may be a `super` or a `->`.
      return [own] if !CALLS.include?(node.type) || uncounted?(node) || any?(own.type)

      type = node.type == :csend ? without_nil(own.type) : own.type
      receiver, *receivers = readings_of_receiver(node)
      return [own] unless receiver

      found = receivers.flat_map { |other| fitting(other, node, holder: holder).flat_map { |method_type, givens| givens.map { Reading.new(type: returned(method_type), given: _1) } } }
      chosen = node.children.drop(2).any? { untyped?(_1) || readings(_1).size > 1 }
      if chosen || !own.given.empty?
        reached = fitting(receiver, node, holder: holder)
        # The one the checker took: the one that returns the call's type,
        # else the first whose return the call's own arguments decide.
        taken = reached.map(&:first).find { _1.type_params.empty? && _1.type.return_type.to_s == type.to_s } || reached.map(&:first).find { !_1.type_params.empty? }
        return [own] if chosen && taken.nil?

        # What a method with type parameters of its own returns may come
        # from its arguments or its block, and this file does not follow
        # their values into it, so such a call keeps what as_checked said.
        settled = taken && taken.type_params.empty?
        own = own.with(given: chosen_as_typed(receiver, node, holder, taken)) if settled
        reached.each do |method_type, givens|
          next if !chosen || (method_type.equal?(taken) && !settled)

          returns = method_type.equal?(taken) ? type : returned(method_type)
          found.concat(givens.map { Reading.new(type: returns, given: _1) })
        end
      end
      found = found.map { _1.with(type: union([_1.type, ::Steep::AST::Builtin.nil_type])) } if node.type == :csend
      distinct(own, found)
    end

    # What the checker's own way through a call takes for granted.
    # @rbs receiver: Reading
    # @rbs node: untyped
    # @rbs holder: untyped
    # @rbs taken: untyped
    #: (Reading, untyped, untyped, untyped) -> Hash[[Symbol, String], untyped]
    def chosen_as_typed(receiver, node, holder, taken)
      _, givens = fitting(receiver, node, holder: holder, as_typed: true).find { |method_type, _| method_type.equal?(taken) }
      givens&.first || unfollowed(node)
    end

    # The checker's reading, and each other one once.
    # @rbs own: Reading
    # @rbs found: Array[Reading]
    #: (Reading, Array[Reading]) -> Array[Reading]
    def distinct(own, found) = [own, *found].uniq { |reading| [reading.type.to_s, reading.given.transform_values(&:to_s)] }

    # What both take for granted, or nil where they contradict each other.
    # @rbs one: Hash[[Symbol, String], untyped]
    # @rbs two: Hash[[Symbol, String], untyped]
    #: (Hash[[Symbol, String], untyped], Hash[[Symbol, String], untyped]) -> Hash[[Symbol, String], untyped]?
    def agreed(one, two)
      all = joined(one, two)
      all unless (one.keys & two.keys).any? { all[_1].nil? }
    end

    # What both take for granted, with nil for what they contradict each
    # other on. The checker reads each call by itself, so its own reading
    # may ask two types of one untyped value.
    # @rbs one: Hash[[Symbol, String], untyped]
    # @rbs two: Hash[[Symbol, String], untyped]
    #: (Hash[[Symbol, String], untyped], Hash[[Symbol, String], untyped]) -> Hash[[Symbol, String], untyped]
    def joined(one, two) = one.merge(two) { |_, left, right| narrower(left, right) }

    # One value fits two types where one of them holds the other. Two types
    # that only overlap may leave it no value, so they count as none.
    # @rbs left: untyped
    # @rbs right: untyped
    #: (untyped, untyped) -> untyped
    def narrower(left, right)
      return nil if left.nil? || right.nil?
      return left if left.to_s == right.to_s
      return nil if left.is_a?(String) || right.is_a?(String)

      if subtype?(left, right) then left
      elsif subtype?(right, left) then right
      end
    end

    # The overloads of the method that take what the call passes, each with
    # what that takes for granted: each argument is read as the checker did
    # or, unless as_typed, in another way. refused is an argument with the
    # one reading to take for it; another argument that no reading makes
    # right is then left out.
    # @rbs receiver: Reading
    # @rbs node: untyped
    # @rbs holder: untyped
    # @rbs as_typed: bool
    # @rbs refused: [untyped, Reading]?
    #: (Reading, untyped, ?holder: untyped, ?as_typed: bool, ?refused: [untyped, Reading]?) -> Array[[untyped, Array[Hash[[Symbol, String], untyped]]]]
    def fitting(receiver, node, holder: nil, as_typed: false, refused: nil)
      return [] if uncounted?(node)

      method = methods_of(receiver.type, public_only: !(node.children[0].nil? || node.children[0].type == :self))&.[](node.children[1]) or return []
      above = holder || @parents[node]
      arguments = node.children.drop(2)
      written = above if above && BLOCKS.include?(above.type) && above.children[0].equal?(node)
      block = written || arguments.find { _1.type == :block_pass }
      key = call_key(node)
      method.method_types.filter_map do |method_type|
        given = receiver.given
        given = given.merge(key => method_type.to_s) if @repeated.include?(key)
        givens = taking(method_type, node, arguments, block, given, as_typed, refused)
        [method_type, givens] unless givens.empty?
      end
    end

    # What each way to pass the arguments takes for granted, on top of what
    # is given; empty where the overload does not take them. block is the
    # block the call writes, or the `&value` it passes as one.
    # @rbs method_type: untyped
    # @rbs node: untyped
    # @rbs arguments: Array[untyped]
    # @rbs block: untyped
    # @rbs given: Hash[[Symbol, String], untyped]
    # @rbs as_typed: bool
    # @rbs refused: [untyped, Reading]?
    #: (untyped, untyped, Array[untyped], untyped, Hash[[Symbol, String], untyped], bool, [untyped, Reading]?) -> Array[Hash[[Symbol, String], untyped]]
    def taking(method_type, node, arguments, block, given, as_typed, refused)
      open = instantiated(method_type)
      givens = passing_block(block, method_type, [given], as_typed)
      return givens if givens.empty? || open.type.params.nil?

      _, errors = ::Steep::TypeInference::SendArgs.new(node: node, arguments: arguments, type: open).each do |argument|
        case argument
        when ::Steep::TypeInference::SendArgs::PositionalArgs::NodeParamPair
          givens = passing(argument.node, argument.param.type, givens, as_typed, refused)
        when ::Steep::TypeInference::SendArgs::KeywordArgs::ArgTypePairs
          argument.pairs.each { |value, type| givens = passing(value, type, givens, as_typed, refused) }
        end
      end
      # A keyword the method does not take has a refusal of its own.
      errors.empty? || refused ? givens : []
    end

    # @rbs node: untyped
    # @rbs type: untyped
    # @rbs givens: Array[Hash[[Symbol, String], untyped]]
    # @rbs as_typed: bool
    # @rbs refused: [untyped, Reading]?
    #: (untyped, untyped, Array[Hash[[Symbol, String], untyped]], bool, [untyped, Reading]?) -> Array[Hash[[Symbol, String], untyped]]
    def passing(node, type, givens, as_typed, refused)
      return givens if givens.empty? || any?(type)
      return subtype?(refused.last.type, type) ? givens : [] if refused && refused.first.equal?(node)
      return passing_pairs(node, type, givens, as_typed, refused) if HASHES.include?(node.type)
      return subtype?(@held[node], type) ? givens : [] if @held.key?(node)

      literal = literal_of(node)
      return subtype?(literal, type) || refused ? givens : [] if literal
      return [] unless reached?(node)

      ways = (as_typed ? readings(node).first(1) : readings(node)).select { subtype?(_1.type, type) }.map(&:given)
      asked = {} #: Hash[[Symbol, String], untyped]
      untyped_texts(node).each { |text| asked[[:value, text]] = type if @repeated.include?([:value, text]) }
      ways = ways.filter_map { |way| as_typed ? joined(way, asked) : agreed(way, asked) }
      return givens if refused && ways.empty?

      found = givens.flat_map { |given| ways.filter_map { |way| as_typed ? joined(given, way) : agreed(given, way) } }.uniq
      found.size > MOST_CHOICES ? [] : found
    end

    # Whether the overload takes the call's block. A `&value` is one only
    # where its type is a proc the overload takes: what the `to_proc` of
    # anything else gives, such as that of a Symbol in a local, is not
    # known, so it does not fit.
    # @rbs block: untyped
    # @rbs method_type: untyped
    # @rbs givens: Array[Hash[[Symbol, String], untyped]]
    # @rbs as_typed: bool
    #: (untyped, untyped, Array[Hash[[Symbol, String], untyped]], bool) -> Array[Hash[[Symbol, String], untyped]]
    def passing_block(block, method_type, givens, as_typed)
      taken = instantiated(method_type).block
      return taken.nil? || taken.optional? ? givens : [] unless block
      return taken && body_stands?(block, instantiated(method_type, bounds: false).block) ? givens : [] unless block.type == :block_pass

      # `&` with no name hands on the block of the def around it, and the
      # checker types that on the `&` itself.
      value = block.children[0] || block
      return type_of(value).is_a?(::Steep::AST::Types::Nil) ? givens : [] unless taken
      return calls_named?(value.children[0], taken) ? givens : [] if value.type == :sym
      return calls_method?(value, taken) ? givens : [] if value.type == :send && value.children[1] == :method && type_of(value).to_s == "::Method"

      passing(value, taken.to_proc_type, givens, as_typed, nil)
    end

    # Whether what the block is given answers each call its body makes on a
    # parameter, with the arguments of that call. The checker typed the body
    # with nothing known of the parameters where it refused the call around
    # it, so it says nothing of `Order.find(ids).each { |one| one.nmae }`.
    # Only calls on the parameter itself are read, and none where the body
    # writes the name or asks what it is. A value of several types may have
    # been told apart in a way not read here, so one that answers is enough.
    # @rbs block: untyped
    # @rbs taken: untyped
    #: (untyped, untyped) -> bool
    def body_stands?(block, taken)
      given_to(block, taken).all? do |name, type|
        nodes = nodes_reading(name, block.children[2])
        next true if any?(type) || nodes.any? { rebinds?(_1, name) }

        kinds = members(without_nil(type)).map { Reading.new(type: _1, given: {}) }
        calls = nodes.select { CALLS.include?(_1.type) && names?(_1.children[0], name) && !uncounted?(_1) }
        calls.all? do |call|
          handed = call.children[1].end_with?("=") && HANDED.include?(@parents[call]&.type)
          kinds.any? { |kind| handed ? methods_of(kind.type, public_only: true)&.[](call.children[1]) : fitting(kind, call).any? }
        end
      end
    end

    # The type of each parameter of a written block that takes one value the
    # overload gives as it is. One that takes a value apart is left out.
    # @rbs block: untyped
    # @rbs taken: untyped
    #: (untyped, untyped) -> Hash[Symbol, untyped]
    def given_to(block, taken)
      return {} unless taken.type.params

      types = taken.type.params.flat_unnamed_params.map(&:last)
      _, parameters, = block.children
      names = case block.type
              when :numblock then (1..parameters).map { :"_#{_1}" }
              when :itblock then [:it]
              else parameters.children.map { |one| one.children[0] if %i[arg procarg0].include?(one.type) && one.children.size == 1 }
              end #: Array[untyped]
      # A block with several parameters, or with `|one,|`, takes one array apart.
      alone = names.size == 1 && (block.type != :block || parameters.children[0].type == :procarg0)
      return {} unless alone || types.size > 1

      names.zip(types).select { |name, type| name.is_a?(Symbol) && type }.to_h
    end

    # The nodes of a body where the name is the block's parameter: a method,
    # a class, or an inner block that takes the name again is left out, and
    # so is what `defined?` asks about, which fails nowhere.
    # @rbs name: Symbol
    # @rbs body: untyped
    #: (Symbol, untyped) -> Array[untyped]
    def nodes_reading(name, body)
      return [] unless body.is_a?(::Parser::AST::Node) && !SCOPES.include?(body.type)

      return [body] if body.type == :defined?

      inner = body.children
      inner = inner.take(1) if (body.type == :block && !self.class.named_parameters(body.children[1], name).empty?) || (body.type == :itblock && name == :it)
      [body, *inner.flat_map { nodes_reading(name, _1) }]
    end

    # @rbs node: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def rebinds?(node, name)
      return node.children[0] == name || names?(node.children[0], name) if REBINDS.include?(node.type)
      return names?(node.children[0], name) if node.type == :case
      return CONDITIONS.include?(@parents[node]&.type) && CALLS.include?(node.children[0].type) && names?(node.children[0].children[0], name) if node.type == :defined?

      CALLS.include?(node.type) && TESTS.include?(node.children[1]) && [node.children[0], *node.children.drop(2)].any? { names?(_1, name) }
    end

    # @rbs node: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def names?(node, name) = node.is_a?(::Parser::AST::Node) && node.type == :lvar && node.children[0] == name

    # Whether `&:name` works as the block: what the block is given first
    # answers the name, and takes the rest.
    # @rbs name: Symbol
    # @rbs taken: untyped
    #: (Symbol, untyped) -> bool
    def calls_named?(name, taken)
      return true unless taken.type.params

      first = taken.type.params.first_param
      return false if first.nil? || taken.type.params.rest
      any?(first.type) || answers?(first.type, name, taken, taken.type.with(params: taken.type.params.drop_first), public_only: true)
    end

    # Whether `&method(:name)` works as the block.
    # @rbs node: untyped
    # @rbs taken: untyped
    #: (untyped, untyped) -> bool
    def calls_method?(node, taken)
      receiver, _, name, *others = node.children
      return false unless name && name.type == :sym && others.empty?

      type = receiver ? type_of(receiver) : ::Steep::AST::Types::Self.instance
      !any?(type) && answers?(type, name.children[0], taken, taken.type, public_only: false)
    end

    # Whether an overload of the named method takes and gives what the
    # function does.
    # @rbs type: untyped
    # @rbs name: Symbol
    # @rbs taken: untyped
    # @rbs function: untyped
    # @rbs public_only: bool
    #: (untyped, Symbol, untyped, untyped, public_only: bool) -> bool
    def answers?(type, name, taken, function, public_only:)
      method = methods_of(type, public_only: public_only)&.[](name) or return false
      asked = ::Steep::AST::Types::Proc.new(type: function, block: nil, self_type: taken.self_type)
      method.method_types.any? do |method_type|
        open = instantiated(method_type)
        subtype?(::Steep::AST::Types::Proc.new(type: open.type, block: open.block, self_type: taken.self_type), asked)
      end
    end

    # A hash with its keys written out, against a record or a Hash.
    # @rbs node: untyped
    # @rbs type: untyped
    # @rbs givens: Array[Hash[[Symbol, String], untyped]]
    # @rbs as_typed: bool
    # @rbs refused: [untyped, Reading]?
    #: (untyped, untyped, Array[Hash[[Symbol, String], untyped]], bool, [untyped, Reading]?) -> Array[Hash[[Symbol, String], untyped]]
    def passing_pairs(node, type, givens, as_typed, refused)
      pairs = node.children
      return [] unless pairs.all? { _1.type == :pair && _1.children[0].type == :sym }

      members(@subtyping.factory.deep_expand_alias(type)).flat_map { passing_member(pairs, _1, givens, as_typed, refused) }.uniq
    end

    # @rbs pairs: Array[untyped]
    # @rbs member: untyped
    # @rbs givens: Array[Hash[[Symbol, String], untyped]]
    # @rbs as_typed: bool
    # @rbs refused: [untyped, Reading]?
    #: (Array[untyped], untyped, Array[Hash[[Symbol, String], untyped]], bool, [untyped, Reading]?) -> Array[Hash[[Symbol, String], untyped]]
    def passing_member(pairs, member, givens, as_typed, refused)
      case member
      when ::Steep::AST::Types::Record
        keys = pairs.map { _1.children[0].children[0] }
        return [] unless (member.required_keys.to_a - keys).empty? && keys.all? { member.elements[_1] }

        pairs.inject(givens) { |all, pair| passing(pair.children[1], member.elements[pair.children[0].children[0]], all, as_typed, refused) }
      when ::Steep::AST::Types::Name::Instance
        symbol = ::Steep::AST::Builtin::Symbol.instance_type
        return subtype?(::Steep::AST::Builtin::Hash.instance_type(symbol, ::Steep::AST::Builtin.any_type), member) ? givens : [] unless member.name.to_s == "::Hash"

        key, value = member.args
        return [] unless pairs.empty? || subtype?(symbol, key)

        pairs.inject(givens) { |all, pair| passing(pair.children[1], value, all, as_typed, refused) }
      else any?(member) ? givens : []
      end
    end

    # A method type with its own type parameters untyped, or at their bounds:
    # what the call makes of them is not known for an overload the checker
    # did not take, but no more than the bound fits. A bound that names a
    # parameter has it untyped.
    # @rbs method_type: untyped
    # @rbs bounds: bool
    #: (untyped, ?bounds: bool) -> untyped
    def instantiated(method_type, bounds: true)
      names = method_type.type_params.map(&:name)
      return method_type if names.empty?

      open = ::Steep::Interface::Substitution.build(names, names.map { ::Steep::AST::Builtin.any_type })
      return method_type.instantiate(open) unless bounds

      types = method_type.type_params.map { |parameter| parameter.upper_bound&.subst(open) || ::Steep::AST::Builtin.any_type }
      method_type.instantiate(::Steep::Interface::Substitution.build(names, types))
    end

    # @rbs method_type: untyped
    #: (untyped) -> untyped
    def returned(method_type) = instantiated(method_type).type.return_type

    # @rbs node: untyped
    #: (untyped) -> bool
    def uncounted?(node)
      node.children.drop(2).any? { |argument| UNCOUNTED.include?(argument.type) || (HASHES.include?(argument.type) && argument.children.any? { UNCOUNTED.include?(_1.type) }) }
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def untyped?(node)
      return node.children.any? { _1.type == :pair && untyped?(_1.children[1]) } if HASHES.include?(node.type)

      node.type != :block_pass && any?(type_of(node))
    end

    # The receiver as `&.` calls it: with no nil.
    # @rbs node: untyped
    #: (untyped) -> Array[Reading]
    def readings_of_receiver(node)
      receiver = node.children[0]
      return [Reading.new(type: ::Steep::AST::Types::Self.instance, given: {})] unless receiver

      node.type == :csend ? readings(receiver).map { _1.with(type: without_nil(_1.type)) } : readings(receiver)
    end

    # @rbs node: untyped
    #: (untyped) -> Array[Reading]
    def others_of_receiver(node) = readings_of_receiver(node).drop(1)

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
      # @type return: ::Steep::Interface::Builder::Config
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

    # The type a literal has wherever it stands. The checker types one as
    # what the overload it took asks for, such as Numeric for 2, and gives
    # none to an argument of a call with a block that it refused.
    # @rbs node: untyped
    #: (untyped) -> untyped
    def literal_of(node)
      case node.type
      when :int, :str, :sym then ::Steep::AST::Types::Literal.new(value: node.children[0])
      when :true, :false then ::Steep::AST::Types::Literal.new(value: node.type == :true)
      when :nil then ::Steep::AST::Builtin.nil_type
      end
    end

    # Whether the checker typed the node. An argument it did not type is not
    # an untyped one: nothing says what it is.
    # @rbs node: untyped
    #: (untyped) -> bool
    def reached?(node)
      @typing.type_of(node: node)
      true
    rescue ::Steep::Typing::UnknownNodeError
      false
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
