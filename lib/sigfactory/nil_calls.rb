# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "outline"
require_relative "parameters"
require_relative "results"
require_relative "trees"

module Sigfactory
  # The names that raise on nil, whatever runs: a call of one on a value that
  # may be nil gives, where it returns at all, what the value's other class
  # gives. The checkers refuse such a call and leave it untyped, so in the
  # rounds of body inference, and in the calls that a rename tool reads,
  # sigfactory declares each name on NilClass as one that never returns
  # (NilCalls.signature), and the
  # checker joins the rest itself. `sigfactory check` reads no such
  # declaration, so it reports the nil as before.
  #
  # Pure: what the booted app says of nil, the definitions of the app's
  # texts, and the checker's calls in, names out. It knows Prism and nothing
  # of Steep, Rails, or files.
  #
  # It takes one thing for granted: no library puts a method on nil after
  # the app has booted.
  class NilCalls
    # @rbs @answers: Set[String]
    # @rbs @above: Set[String]
    # @rbs @declared: ^(String) -> bool
    # @rbs @named: Hash[String, Array[Redefined::Definition]]
    # @rbs @open: Array[Redefined::Definition]
    # @rbs @texts: Hash[String, String]
    # @rbs @kinds: Hash[String, String]
    # @rbs @kind: ^(String) -> String?
    # @rbs @mixed: Set[String]?
    # @rbs @modules: Set[String]
    # @rbs @written: Set[String]
    # @rbs @found: Hash[String, bool]
    # @rbs @refining: Set[String]?
    # @rbs @passed: Hash[[String, String], Array[String]]?

    # The classes and modules where Ruby looks for a method of nil.
    ANCESTORS = %w[NilClass Object Kernel BasicObject].freeze #: Array[String]
    # How the checkers write nil's type.
    NIL = %w[nil ::NilClass].freeze #: Array[String]
    # A type that holds nil alone somewhere, as `::Array[nil]` does, where
    # `::Array[::Item | nil]` does not.
    ALONE = /(?<!\| )(?<![\w:])(?:nil|::NilClass)\b(?! \|)/ #: Regexp
    # A name that an ordinary call writes, and the operators that compare,
    # count, add to a list, and read an element. The other operators are
    # left out, since nil has them or the checkers answer them themselves
    # (`!`, `==`, `===`, `=~`, `&`, `|`, `^`), or they store (`[]=`).
    PLAIN = %r{\A(?:[a-z_][A-Za-z0-9_]*[?!=]?|[<>]=?|<<|[-+*/%]|\*\*|\[\])\z} #: Regexp
    # The interfaces of Ruby's own signatures that ask for one operator, or
    # for `<` and `>`, and where nil in place of such an object changes no
    # result: no parameter of a core method has the type of an RBS::Ops one
    # with an operator of PLAIN, Rational takes a Numeric beside
    # _RationalDiv, the block of max, min, and sort gives a _CompareToZero
    # and raises for nil, encode gives a String with any fallback, a
    # Data class is no nil, and the last is only a result.
    OPERATOR_INTERFACES = [
      *%w[Add Subtract Times Divide Modulo Power LessThan GreaterThan LessThanOrEqual GreaterThanOrEqual LeftShift].map { "RBS::Ops::_#{_1}" },
      "Comparable::_CompareToZero", "Kernel::_RationalDiv", "String::_EncodeFallbackAref", "Data::_DataClass", "Time::_TimeoutNSecs"
    ].freeze #: Array[String]
    # Those interfaces by the name in their own namespace.
    OPERATOR_NAMES = /(?<![A-Za-z0-9_])(?:#{OPERATOR_INTERFACES.map { _1.split("::").last }.join("|")})(?![A-Za-z0-9_])/ #: Regexp
    MISSING = "method_missing" #: String
    TESTS = %r{\A(?:.*/)?(?:test|spec)/} #: Regexp
    ON_ONE = /\Adef\s+(?!self\b|nil\b)@?[a-z_]\w*\./ #: Regexp
    PREPENDED = /\Aprepend of ([A-Z][\w:]*)\z/ #: Regexp

    # The interfaces of the list that no signature outside Ruby's own names,
    # by the last part of the name: one that does, as
    # `(RBS::Ops::_Add[untyped, untyped]) -> Integer | (nil) -> nil`, would
    # take nil for such an object and never reach its overload for nil.
    # @rbs signatures: Array[String]
    #: (Array[String]) -> Array[String]
    def self.unasked(signatures)
      asked = signatures.flat_map { _1.scan(OPERATOR_NAMES) }.to_set
      OPERATOR_INTERFACES.reject { asked.include?(_1.split("::").last.to_s) }
    end

    # The signature that the rounds read, empty for no name. The checkers
    # join each overload of the other class with these, so the parameters are
    # `top` and there is one overload with a block and one without: an
    # untyped or an optional one lets the other class's first overload take
    # every call, and `items.slice(1..2)` would then give an element.
    # @rbs names: Enumerable[String]
    #: (Enumerable[String]) -> String
    def self.signature(names)
      return "" if names.none?

      "class NilClass\n#{names.sort.map { "  def #{_1}: (*top, **top) -> bot | (*top, **top) { (*bot) -> top } -> bot\n" }.join}end\n"
    end

    # The calls that the checker refused on a value of which nil is one part.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[String]
    def self.refused(calls)
      calls.filter_map do |call|
        next unless call.kind == "no_method" && call.name.match?(PLAIN)

        arms = Results.arms(call.receiver_type.to_s)
        call.name if arms.intersect?(NIL) && !(arms - NIL).empty?
      end.uniq
    end

    # The calls with nil's part of each left out of what it reached, where
    # the part is a line of the signature above.
    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Set[String]
    #: (Array[Parameters::Call], Set[String]) -> Array[Parameters::Call]
    def self.told(calls, names)
      calls.map do |call|
        names.include?(call.name) && call.reached.size > 1 ? call.with(reached: call.reached - ["::NilClass##{call.name}"]) : call
      end
    end

    # answers are the methods that nil has in the booted app, above the
    # names of its classes and modules there, and declared says whether a
    # signature gives nil the name, or an interface asks for it: a checker
    # would take nil for an object of that interface, and `String.try_convert`
    # would then never give nil. definitions are the ones of
    # the app's texts that the boot did not run for sure, and texts those
    # texts. kinds holds each name that the texts or the booted app make,
    # as a "class" or a "module", and kind says the same of any other, nil
    # for a name that nothing makes. mixed is the last names of
    # the modules that code mixes in later, nil for any.
    # @rbs answers: Array[String]
    # @rbs above: Array[String]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs texts: Hash[String, String]
    # @rbs mixed: Set[String]?
    # @rbs kinds: Hash[String, String]
    # @rbs declared: ^(String) -> bool
    # @rbs &kind: (String) -> String?
    #: (Array[String], Array[String], Array[Redefined::Definition], Hash[String, String], Set[String]?, kinds: Hash[String, String], declared: ^(String) -> bool) { (String) -> String? } -> void
    def initialize(answers, above, definitions, texts, mixed, kinds:, declared:, &kind)
      @declared = declared
      @answers = answers.to_set
      @above = (ANCESTORS + above).to_set { last(_1) }
      @texts = texts
      @kinds = kinds
      @kind = kind
      @mixed = mixed
      @modules = kinds.filter_map { |name, kind_of| last(name) if kind_of == "module" }.to_set
      @written = texts.each_value.flat_map { Outline.constant_writes(_1) }.compact.to_set
      @open, named = definitions.partition { |each| each.names.nil? || (each.names || []).any?(Regexp) }
      @named = {} #: Hash[String, Array[Redefined::Definition]]
      named.each { |each| (each.names || []).each { |name| (@named[name.to_s] ||= []) << each } }
      @found = {} #: Hash[String, bool]
    end

    # Whether a call of the name on nil raises.
    # @rbs name: String
    #: (String) -> bool
    def raises?(name)
      return false unless name.match?(PLAIN) && !@answers.include?(name) && !@declared.call(name)

      !given?(name) && !missing?
    end

    # Whether a call of the name on nil raises, or else runs a def that a
    # test writes on one object, as `def user.items = []`. That def
    # answers on nil only where the test's own variable held nil, and it
    # stands in for the method of whatever else the variable holds as well.
    # @rbs name: String
    #: (String) -> bool
    def raises_or_stands_in?(name)
      return true if raises?(name)
      return false if !name.match?(PLAIN) || @answers.include?(name) || @declared.call(name) || missing?

      (@named.fetch(name, []) + @open).none? do |each|
        reaches?(each) && !on_one?(each) && ClosedWorld.gives_in_sight?(each, name) { spelled(each.path, name) }
      end
    end

    # The names that a call of the round takes away: one called on a value
    # that the checker takes for nil and nothing else, itself or by a block
    # pass (`list.map(&:label)`). What the checker takes for nil may hold
    # something else, since a block or a loop wrote it, and it drops the
    # branch of a call that never returns with every value the branch gives.
    # A file that uses refinements of a module from outside the app may give
    # nil any name, so each name called there is out too.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Set[String]
    def taken(calls)
      found = Set.new #: Set[String]
      calls.each do |call|
        type = call.receiver_type.to_s
        found << call.name if refining.include?(call.path) || (!type.empty? && (Results.arms(type) - NIL).empty?)
        found.merge(passed.fetch([call.path, call.name], [])) if [type, *call.arguments.map(&:last)].any? { _1.match?(ALONE) }
      end
      found
    end

    private

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # Whether nil may answer any call: the booted app says so of what the
    # boot ran, and the texts of the rest.
    #: () -> bool
    def missing? = @answers.include?(MISSING) || given?(MISSING)

    # @rbs name: String
    #: (String) -> bool
    def given?(name)
      @found.fetch(name) do
        @found[name] = @named.fetch(name, []).any? { reaches?(_1) } ||
                       @open.any? { |each| reaches?(each) && ClosedWorld.gives_in_sight?(each, name) { spelled(each.path, name) } }
      end
    end

    # Whether the definition is a def of a test on what a variable holds.
    # Elsewhere, `def none.label = 1` may be how the app gives nil the name.
    # @rbs definition: Redefined::Definition
    #: (Redefined::Definition) -> bool
    def on_one?(definition)
      definition.def && definition.owners.nil? && definition.path.match?(TESTS) && @texts.fetch(definition.path).byteslice(definition.offset, 200).to_s.scrub.match?(ON_ONE)
    end

    # Whether a definition may be one that nil answers. A prepend of a module
    # that one of them makes, found by its last name as mixed gives it, brings
    # no name by itself: the defs of the module are definitions of their
    # own, and mixed says whether code hands it to some object.
    # @rbs definition: Redefined::Definition
    #: (Redefined::Definition) -> bool
    def reaches?(definition)
      prepended = definition.label[PREPENDED, 1]
      return false if prepended && @modules.include?(last(prepended))

      owners = definition.owners or return true
      owners.empty? || owners.any? { |owner| on_nil?(owner.delete_prefix("::"), definition.singleton) }
    end

    # A class whose name nothing writes as a constant is itself, and a
    # module reaches nil only where code mixes it in: the boot's mixins are
    # in what the booted app says.
    # @rbs owner: String
    # @rbs singleton: bool?
    #: (String, bool?) -> bool
    def on_nil?(owner, singleton)
      return true if @above.include?(last(owner)) && singleton != true
      return true if @written.include?(last(owner))

      case @kinds.fetch(owner) { @kind.(owner) }
      when "class" then false
      when "module" then singleton != true && ((mixed = @mixed).nil? || mixed.include?(last(owner)))
      else true
      end
    end

    # @rbs path: String
    # @rbs name: String
    #: (String, String) -> Set[String]
    def spelled(path, name) = Outline.spelled_in(@texts.fetch(path), [name]).to_set

    # The paths of the texts that use a module no text makes.
    #: () -> Set[String]
    def refining
      @refining ||= @texts.filter_map { |path, text| path if text.match?(/\busing\b/) && ClosedWorld.refined_classes({ path => text, "" => own_modules }).nil? }.to_set
    end

    # The symbols that a call hands on as its block, by the file and the
    # name of the call.
    #: () -> Hash[[String, String], Array[String]]
    def passed
      held = @passed
      return held if held

      found = {} #: Hash[[String, String], Array[String]]
      @texts.each do |path, text|
        next unless text.match?(/&\s*:/)

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode) && (block = node.block).is_a?(Prism::BlockArgumentNode)

          symbol = block.expression
          (found[[path, node.name.to_s]] ||= []) << symbol.unescaped if symbol.is_a?(Prism::SymbolNode)
        end
      end
      @passed = found
    end

    # The modules that the texts make, as a text.
    #: () -> String
    def own_modules = @modules.map { "module #{_1}\nend\n" }.join
  end
end
