# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "outline"
require_relative "parameters"
require_relative "results"

module Sigfactory
  # The names that raise on nil, whatever runs: a call of one on a value that
  # may be nil gives, where it returns at all, what the value's other class
  # gives. The checkers refuse such a call and leave it untyped, so in the
  # rounds of body inference, and nowhere else, sigfactory declares each
  # name on NilClass as one that never returns (NilCalls.signature), and the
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

    # The classes and modules where Ruby looks for a method of nil.
    ANCESTORS = %w[NilClass Object Kernel BasicObject].freeze #: Array[String]
    # A name that an ordinary call writes. An operator is left out, since
    # the checkers answer some of them themselves.
    PLAIN = /\A[a-z_][A-Za-z0-9_]*[?!=]?\z/ #: Regexp
    MISSING = "method_missing" #: String
    PREPENDED = /\Aprepend of ([A-Z][\w:]*)\z/ #: Regexp

    # The signature that the rounds read, empty for no name.
    # @rbs names: Enumerable[String]
    #: (Enumerable[String]) -> String
    def self.signature(names)
      return "" if names.none?

      "class NilClass\n#{names.sort.map { "  def #{_1}: (*untyped, **untyped) ?{ (*untyped) -> untyped } -> bot\n" }.join}end\n"
    end

    # The calls that the checker refused on a value of which nil is one part.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[String]
    def self.refused(calls)
      calls.filter_map do |call|
        next unless call.kind == "no_method" && call.name.match?(PLAIN)

        arms = Results.arms(call.receiver_type.to_s)
        call.name if arms.size > 1 && arms.include?("nil")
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
      @named = {}
      named.each { |each| (each.names || []).each { |name| (@named[name.to_s] ||= []) << each } }
      @found = {}
    end

    # Whether a call of the name on nil raises.
    # @rbs name: String
    #: (String) -> bool
    def raises?(name)
      return false unless name.match?(PLAIN) && !@answers.include?(name) && !@declared.call(name)

      !given?(name) && !missing?
    end

    # The defs that hold a call of one of the names on a value the checker
    # takes for nil and nothing else, each with the reason, and the lines of
    # those defs. Such a call gives no value, and the def that stands on it
    # none either, so a nil that the checker sees wrongly would hide what
    # the code gives.
    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Set[String]
    #: (Array[Parameters::Call], Set[String]) -> [Hash[[String, Integer], String], Set[[String, Integer]]]
    def alone(calls, names)
      reasons = {} #: Hash[[String, Integer], String]
      lines = Set.new #: Set[[String, Integer]]
      calls.each do |call|
        next unless names.include?(call.name) && Results.arms(call.receiver_type.to_s) == ["nil"]

        lines << [call.path, call.line]
        spans(call.path).each do |from, to|
          next unless call.line.between?(from, to)

          reasons[[call.path, from]] ||= "it calls `#{call.name}` on line #{call.line} on a value that the checker takes for nil"
          (from..to).each { lines << [call.path, _1] }
        end
      end
      [reasons, lines]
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
    def spelled(path, name)
      text = @texts[path]
      text ? Outline.spelled_names(Prism.parse(text).value, [name]).to_set : Set[name]
    end

    # @rbs path: String
    #: (String) -> Array[[Integer, Integer]]
    def spans(path)
      nodes = [Prism.parse(@texts.fetch(path, "")).value] #: Array[Prism::Node]
      found = [] #: Array[[Integer, Integer]]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        found << [node.location.start_line, node.location.end_line] if node.is_a?(Prism::DefNode)
      end
      found
    end
  end
end
