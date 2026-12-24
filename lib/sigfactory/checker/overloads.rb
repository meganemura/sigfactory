# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Whether a call that passes an untyped argument gives one type whatever
  # overload the checker picks. The checker takes the first overload an
  # untyped argument fits, so its type holds for that overload alone; the
  # type is still exact when every overload the call's shape can reach
  # returns the same type, as `where(id: x)` gives the relation whichever
  # overload takes the hash, and, where the call has a block or a lambda,
  # hands it the same types: it may keep what it gets in a local of the method. An overload is reachable when it takes as many
  # positional arguments as the call passes, takes its keywords, and takes
  # or leaves out a block as the call does: a parameter at a position takes
  # some value, so the shape alone decides. Return types are compared as
  # text, after the caller expands aliases; never by subtyping.
  #
  # It knows no checker, no RBS, and no Ruby syntax.
  module Overloads
    # One overload: its positional parameters, its keywords, whether it
    # takes any keywords and any positionals beyond the named ones (`?` and
    # `...` take everything), its block, and the type it returns.
    # block: nil when it takes none, "optional", or "required". yields is
    # what it hands the block and the callables it takes, as text.
    Overload = Data.define(
      :required, #: Integer
      :optional, #: Integer
      :rest, #: bool
      :required_keywords, #: Array[String]
      :optional_keywords, #: Array[String]
      :rest_keywords, #: bool
      :block, #: String?
      :returns, #: String
      :any, #: bool
      :yields #: String?
    )

    # What a call passes: positional arguments, with whether one is a
    # splat (so the count is only a floor), the keywords it names, whether
    # it splats a hash into keywords, and whether it passes a block. loose
    # counts the positional arguments at the end that may be nil: `max(nil)`
    # runs as `max` does, so each of them may be no argument at all.
    Call = Data.define(
      :positionals, #: Integer
      :splat, #: bool
      :keywords, #: Array[String]
      :keyword_splat, #: bool
      :block, #: bool
      :loose #: Integer
    )

    # What the return type of an overload with type parameters of its own
    # starts with. A call makes its type of the arguments, and the checker
    # reads a `**hash` as one with symbol keys, which Ruby does not ask for.
    GENERIC = "<generic" #: String

    # The methods of Ruby that take a count or none and raise on a nil, so an
    # argument that may be nil still counts as one: where `[1].first(count)`
    # gives a value, it is a list. `max` and `min` run a nil as no argument.
    COUNTED = %w[Array#first Array#last Array#pop Array#shift Array#sample Enumerable#first Range#first Range#last].map { "::#{_1}" }.freeze #: Array[String]

    # A call as one method takes it.
    # @rbs name: String -- the method as a call names it ("::Array#first")
    # @rbs call: Call
    #: (String, Call) -> Call
    def self.taken(name, call) = COUNTED.include?(name) ? call.with(loose: 0) : call

    # What an overload hands its block and the callables it takes, as text, nil
    # where it takes none. Two names of one type count as two, which only
    # keeps a doubt.
    # @rbs method_type: untyped -- a method type of RBS
    #: (untyped) -> String?
    def self.yields(method_type)
      block = method_type.block
      callables = method_type.type.each_type.map(&:to_s).select { _1.include?("^(") }
      callables << "#{block.self_type} #{block.type.param_to_s}" if block
      callables.join(", ") unless callables.empty?
    end

    # Whether every overload the call can reach returns the same type, and
    # hands the callables of the call the same.
    # @rbs overloads: Array[Overload]
    # @rbs call: Call
    #: (Array[Overload], Call) -> bool
    def self.agree?(overloads, call)
      reached = overloads.select { reachable?(_1, call) }
      return false if call.keyword_splat && reached.any? { _1.returns.start_with?(GENERIC) }

      reached.uniq { [_1.returns, _1.yields] }.size <= 1
    end

    # @rbs overload: Overload
    # @rbs call: Call
    #: (Overload, Call) -> bool
    def self.reachable?(overload, call)
      return true if overload.any
      return false if call.block ? overload.block.nil? : overload.block == "required"

      takes_keywords = overload.rest_keywords || !(overload.required_keywords.empty? && overload.optional_keywords.empty?)
      named = !call.keywords.empty? || call.keyword_splat
      # Keywords to a method that takes none are one more positional, a
      # hash, as Ruby passes them.
      hashed = named && !takes_keywords
      positionals = call.positionals + (hashed ? 1 : 0)
      least = hashed ? positionals : positionals - call.loose
      # An empty `**hash` passes nothing.
      empty = call.keyword_splat && call.keywords.empty? && positionals_fit?(overload, call.positionals, call.splat)
      return false unless empty || (least..positionals).any? { positionals_fit?(overload, _1, call.splat) }
      return overload.required_keywords.empty? unless named
      return true unless takes_keywords
      return true if call.keyword_splat

      known = overload.required_keywords + overload.optional_keywords
      (overload.rest_keywords || call.keywords.all? { known.include?(_1) }) &&
        overload.required_keywords.all? { call.keywords.include?(_1) }
    end

    # @rbs overload: Overload
    # @rbs count: Integer
    # @rbs splat: bool
    #: (Overload, Integer, bool) -> bool
    def self.positionals_fit?(overload, count, splat)
      most = overload.required + overload.optional
      # A splat may pass any number from the count up.
      return overload.rest || most >= count if splat

      count >= overload.required && (overload.rest || count <= most)
    end
  end
end
