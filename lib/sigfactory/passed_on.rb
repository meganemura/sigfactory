# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "interfaces"
require_relative "needs"
require_relative "place_types"
require_relative "results"

module Sigfactory
  # A parameter that a body only hands on, as `create!(scope: scope)` does.
  # Where every run hands it to a place whose type is known, a call of the
  # method keeps to that type exactly where the value it passes is one that
  # the place takes (verification/interface_parameters/HandedOn.lean). So
  # the parameter takes what the place takes: the checker refuses at the
  # method's callers what it refuses where the callee is called itself.
  #
  # The type is a demand on the callers and no claim about what the body
  # holds, since a value that nothing types may come from any of them. So it
  # is given only where the body does nothing else with the value: a method
  # called on it would get a type from the claim. The rule stands behind a
  # switch of its own (SIGFACTORY_HANDED_ON=1, beside SIGFACTORY_INTERFACES),
  # since an interface refuses only a call that raises, and this type also
  # refuses a value that the callee converts, as the callee's own does.
  #
  # The type of a place is the checker's own word and no reading of the
  # signatures: it reads the code once with each such parameter typed as a
  # value that no class takes (MARK), and says at each place what it wanted
  # there instead. Of a call that no overload takes it says no type, and the
  # overloads that sigfactory wrote are read for it (PlaceTypes). It is
  # pure: the methods, those lines, and the overloads in, the types out. It
  # knows Prism and the checker's words for a refused argument, and nothing
  # of files or Rails.
  class PassedOn
    # The one method of the interface that such a parameter has for that
    # reading. It answers what every object answers beside it, so a place
    # that takes every object says nothing.
    MARK = "nothing_but_sigfactory_answers_this" #: String

    # The parts of a type that says which values it takes: names, `nil` and
    # `bool`, literals, and what holds them together. A type with another
    # part, as a type variable, `self`, or a proc, gives none. `untyped`
    # says nothing by itself, and leaves open only what a list or a hash
    # holds.
    PART = /::[A-Za-z_]\w*(?:::[A-Za-z_]\w*)*|\b(?:nil|bool|true|false|untyped)\b|"(?:[^"\\]|\\.)*"|:[A-Za-z_]\w*[?!=]?|-?\b\d+\b|[\[\](),|&]|\s+/ #: Regexp

    # @rbs @methods: Hash[String, Array[Needs::Method]]
    # @rbs @targets: ^(String, Prism::CallNode) -> Array[String]
    # @rbs @found: Hash[[String, Integer, Integer], [String, bool]?]
    # @rbs @written: ^() -> Hash[String, Array[RBS::MethodType]]
    # @rbs @overloads: Hash[String, Array[RBS::MethodType]]?
    # @rbs @reads: Hash[[String, Integer, Symbol], Array[[Prism::CallNode, Needs::place]]?]

    # @rbs methods: Hash[String, Array[Needs::Method]]
    # @rbs targets: ^(String, Prism::CallNode) -> Array[String] -- the app's methods that a call reaches
    # @rbs written: ^() -> Hash[String, Array[RBS::MethodType]] -- the overloads that sigfactory wrote, by the method's name as the checker spells it; read only where a place needs them
    #: (Hash[String, Array[Needs::Method]], ^(String, Prism::CallNode) -> Array[String], ^() -> Hash[String, Array[RBS::MethodType]]) -> void
    def initialize(methods, targets, written)
      @methods = methods
      @targets = targets
      @written = written
      @found = {}
      @reads = {}
    end

    # The decisions of the reading that asks: each parameter with no type
    # that its body only hands on.
    # @rbs known: Interfaces::Known
    #: (Interfaces::Known) -> Array[Interfaces::Decision]
    def marked(known)
      known.families.keys.flat_map do |key|
        definition = @methods[key]&.last
        next [] if definition.nil? || known.open.key?(key)

        owner, side, name = key.partition(/[.#]/)
        method = side == "." ? "self.#{name}" : name
        Needs.all_places(definition.node).values.filter_map do |parameter|
          next if known.typed.include?([owner, method, parameter.to_s]) || reads(definition, parameter).nil?

          Interfaces::Decision.new(owner:, method:, parameter: parameter.to_s, asks: [MARK], passes: [], body: "object", given: [], block: false,
                                   path: definition.path, line: definition.node.location.start_line, reason: nil, kept: false)
        end
      end
    end

    # Takes the types from what the checker said in that reading. A place
    # that it spoke of in two ways gives none.
    # @rbs diagnostics: Array[Diagnostic]
    #: (Array[Diagnostic]) -> void
    def hear(diagnostics)
      diagnostics.each do |each|
        passed, wanted = each.message.match(Interfaces::REFUSED)&.captures
        next unless passed.to_s.include?("#{Interfaces::PREFIX}#{MARK}")

        place = [each.path, each.line, each.column] #: [String, Integer, Integer]
        type = PassedOn.type(wanted.to_s)
        @found[place] = @found.key?(place) && @found[place] != type ? nil : type
      end
    end

    # The types that a call takes, by the place, each without nil, and
    # whether the place takes nil too.
    # @rbs path: String
    # @rbs call: Prism::CallNode
    # @rbs places: Array[Needs::place]
    #: (String, Prism::CallNode, Array[Needs::place]) -> Array[[String, bool]]
    def types(path, call, places) = places.filter_map { |place| type(path, call, place) }

    # Whether every read of the parameter hands it on to a place whose type
    # is known, or to a method of the app: a call of any other one may give
    # the value back, with the type the parameter has.
    # @rbs definition: Needs::Method
    # @rbs parameter: Symbol
    #: (Needs::Method, Symbol) -> bool
    def only?(definition, parameter)
      found = reads(definition, parameter)
      !found.nil? && found.all? do |call, place|
        next true unless type(definition.path, call, place).nil?

        reached = @targets.call(definition.path, call)
        !reached.empty? && reached.all? { @methods.key?(_1) }
      end
    end

    # A type as the checker prints it, without nil, and whether nil was in
    # it. nil where it does not say which values it takes.
    # @rbs text: String
    #: (String) -> [String, bool]?
    def self.type(text)
      return nil unless text.gsub(PART, "").empty? && !text.gsub(Results::HELD, "").include?("untyped")

      arms = Results.arms(text)
      left = arms - ["nil"]
      [left.join(" | "), left != arms] unless left.empty?
    end

    private

    # @rbs path: String
    # @rbs call: Prism::CallNode
    # @rbs place: Needs::place
    #: (String, Prism::CallNode, Needs::place) -> [String, bool]?
    def type(path, call, place)
      value = Needs.argument(call, place) or return nil
      @found.fetch([path, value.location.start_line, value.location.start_character_column]) { overloaded(path, call)[place] }
    end

    # The types that the places of a call take, where sigfactory wrote more
    # than one overload for each method that the call reaches.
    # @rbs path: String
    # @rbs call: Prism::CallNode
    #: (String, Prism::CallNode) -> Hash[Needs::place, [String, bool]?]
    def overloaded(path, call)
      none = {} #: Hash[Needs::place, [String, bool]?]
      arguments = call.arguments&.arguments || [] #: Array[Prism::node]
      gathered = arguments.last
      pairs = gathered.is_a?(Prism::KeywordHashNode) ? gathered.elements : [] #: Array[Prism::node]
      names = pairs.map { |pair| pair.key.unescaped if pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) }
      return none if names.any?(&:nil?) || names.uniq.size != names.size || arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      reached = @targets.call(path, call)
      return none if reached.empty? || reached.any? { @methods.key?(_1) }

      tables = reached.map do |key|
        overloads = (@overloads ||= @written.call)[key]
        return none if overloads.nil? || overloads.size < 2

        PlaceTypes.of(overloads, arguments.size - (pairs.empty? ? 0 : 1), names.compact)
      end
      first = tables.fetch(0)
      first.select { |place, type| tables.all? { _1[place] == type } }.transform_values { PassedOn.type(_1) }
    end

    # Each place of a call that a read of the parameter hands it on to, nil
    # where the body reads it anywhere else, or writes the name.
    # @rbs definition: Needs::Method
    # @rbs parameter: Symbol
    #: (Needs::Method, Symbol) -> Array[[Prism::CallNode, Needs::place]]?
    def reads(definition, parameter)
      node = definition.node
      key = [definition.path, node.location.start_offset, parameter] #: [String, Integer, Symbol]
      return @reads[key] if @reads.key?(key)

      place = Rests.places(node).key(parameter)
      @reads[key] = if place then looped(node, Rests.uses(node, place))
                    else Needs.rewritten?(node, parameter) ? nil : handed([node.parameters, node.body], parameter)
                    end
    end

    # The same for a rest, whose values are what the loops over it give: nil
    # where a value goes elsewhere, or is asked for a method.
    # @rbs node: Prism::DefNode
    # @rbs uses: Rests::Uses
    #: (Prism::DefNode, Rests::Uses) -> Array[[Prism::CallNode, Needs::place]]?
    def looped(node, uses)
      return nil if uses.lost || !uses.asks.empty? || !uses.splats.empty? || uses.loops.empty?
      # What the others give holds the values themselves.
      return nil unless uses.loops.keys.all? { Rests::MADE.include?(_1.name) }

      found = uses.loops.map do |call, name|
        body = call.block.is_a?(Prism::BlockNode) ? call.block.body : nil
        return nil if body.nil? || Needs.written(body).include?(name)

        handed([body], name) || (return nil)
      end
      found.flatten(1)
    end

    # @rbs parts: Array[Prism::node?] -- where the name is the parameter's
    # @rbs parameter: Symbol
    #: (Array[Prism::node?], Symbol) -> Array[[Prism::CallNode, Needs::place]]?
    def handed(parts, parameter)
      found = [] #: Array[[Prism::CallNode, Needs::place]]
      holds = ->(value) { named?(value, parameter) } #: ^(Prism::node) -> bool
      count = 0
      queue = parts.compact #: Array[Prism::node]
      while (current = queue.pop)
        case current
        when Prism::DefNode then next
        # It hands on every parameter, with no read that shows it.
        when Prism::ForwardingSuperNode then return nil
        when Prism::LocalVariableReadNode then count += 1 if current.name == parameter
        when Prism::CallNode then found.concat(Needs.handed(current, holds).map { [current, _1] })
        end
        queue.concat(current.compact_child_nodes)
      end
      found if count == found.size && !found.empty?
    end

    # Whether a node is a read of the parameter. In `parameter || other` the
    # test does nothing with the value.
    # @rbs node: Prism::node
    # @rbs parameter: Symbol
    #: (Prism::node, Symbol) -> bool
    def named?(node, parameter)
      case node
      when Prism::OrNode then named?(node.left, parameter)
      when Prism::LocalVariableReadNode then node.name == parameter
      else false
      end
    end
  end
end
