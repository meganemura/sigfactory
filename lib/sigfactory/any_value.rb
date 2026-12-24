# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "needs"
require_relative "stored"

module Sigfactory
  # The parameters that take any value: no read of the parameter asks for a
  # method that some object lacks, keeps the value, or hands it to code that
  # is not read here. Nothing is missing in the signature of such a one, and
  # no class could be written there without refusing a call that runs. It is
  # pure: the methods and what each call surely reaches in, the parameters
  # out. It knows Prism and nothing of the checker, files, or Rails.
  #
  # Needs says what every way through a body asks; this says that no way
  # asks. So each read has to be of a form listed here, and any other form
  # settles nothing. A parameter that another method of the app takes counts
  # when that method takes any value there. Methods that only hand a value to
  # each other ask nothing of it, so a parameter is held to take any value
  # until a read says no.
  class AnyValue
    # Methods whose answer needs nothing of the value but to be an object,
    # and does not hold it, each called with what every object takes there
    # (fits?): `to_s(16)` asks for a number.
    ANSWERS = %i[! nil? is_a? kind_of? instance_of? respond_to? to_s inspect == != equal? eql? === hash object_id frozen? blank? present?].to_set.freeze #: Set[Symbol]

    # More whose answer holds nothing of the object, for `list.map(&:to_json)`.
    SHOWN = %i[to_json class object_id].to_set.freeze #: Set[Symbol]

    # Methods that give the value back, so what is done with their answer is
    # done with the value. `try` asks first whether the value has the method,
    # and what it answers is what a method of the value gives.
    KEEPS = %i[presence itself freeze try].to_set.freeze #: Set[Symbol]

    # Tests of the value's class.
    KINDS = %i[is_a? kind_of? instance_of?].to_set.freeze #: Set[Symbol]

    # Calls that end the run. A body with one may refuse a value for its
    # class, as `raise ArgumentError unless x.is_a?(String)` does, and then a
    # type could be written there. One that ends for another reason, as
    # `raise Denied unless code == secret` does, refuses values and no class.
    ENDS = %i[raise fail throw exit exit! abort].to_set.freeze #: Set[Symbol]

    # What tells a class of values, or nil and false, from the others, where
    # the value is asked.
    TELLS = %i[is_a? kind_of? instance_of? respond_to? in? class ! nil? blank? present? presence try].to_set.freeze #: Set[Symbol]

    # What finds a value among others, whose class it then has: a body that
    # ends for one that is not among them takes that class.
    FINDS = %i[=== [] include? member? in? key? has_key? value? has_value? cover? index find_index fetch values_at dig].to_set.freeze #: Set[Symbol]

    # Comparisons, which take any object on the right where the receiver's
    # are Ruby's or Active Record's.
    COMPARES = %i[== != equal? eql?].to_set.freeze #: Set[Symbol]

    # Classes and modules of Ruby whose `===` asks nothing of any object.
    CLASSES = %w[String Symbol Integer Float Numeric Array Hash Set Range Regexp Proc Class Module NilClass TrueClass FalseClass Time Date DateTime Enumerable Comparable].to_set.freeze #: Set[String]

    # Calls that may read a local by its name.
    FRAMES = %i[binding eval instance_eval class_eval module_eval instance_exec local_variable_get local_variables].to_set.freeze #: Set[Symbol]

    # Nodes that give the value of a part of them, or hold it in a value that
    # goes where they go.
    PARTS = [Prism::StatementsNode, Prism::ParenthesesNode, Prism::ElseNode, Prism::AndNode, Prism::OrNode, Prism::BeginNode, Prism::EnsureNode,
             Prism::ArrayNode, Prism::HashNode, Prism::AssocNode, Prism::ImplicitNode].freeze #: Array[Class]

    LITERALS = [Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RegularExpressionNode].freeze #: Array[Class]

    # While a def is read for one parameter, @names holds the locals that may
    # hold the value, and @handed the parameters of other methods that take
    # it. @alone is the parameter's own name where the def writes nothing
    # else into it.

    # @rbs @methods: Hash[String, Array[Needs::Method]]
    # @rbs @targets: ^(String, Prism::CallNode) -> Array[String]
    # @rbs @everyone: ^(String) -> bool
    # @rbs @equals: ^(String, Prism::CallNode) -> bool
    # @rbs @narrowed: ^(String, Prism::CallNode, Needs::place?) -> bool
    # @rbs @classes: ^(String) -> bool
    # @rbs @kinds: ^(String) -> bool
    # @rbs @looks: ^(PlainHashes::keyed) -> bool
    # @rbs @library: ^(String, Needs::place, Array[String]?) -> LibraryPlaces::Place?
    # @rbs @landed: ^(String, Prism::CallNode, String) -> Array[Needs::place?]
    # @rbs @listed: ^(Symbol) -> bool
    # @rbs @uses: ^(Needs::Method, Needs::place) -> Rests::Uses?
    # @rbs @held: Hash[[String, Needs::place], bool]
    # @rbs @back: Set[[String, Needs::place]]
    # @rbs @names: Set[Symbol]
    # @rbs @flags: Hash[Symbol, bool]
    # @rbs @alone: Symbol?
    # @rbs @handed: Set[[String, Needs::place]]
    # @rbs @path: String
    # @rbs @ending: Set[String]
    # @rbs @closing: Set[String]
    # @rbs @refusing: Set[[String, Needs::place]]
    # @rbs @stored: Stored?
    # @rbs @shown: Set[[String, Needs::place]]
    # @rbs @told: Set[[String, Needs::place]]

    # @rbs methods: Hash[String, Array[Needs::Method]]
    # @rbs targets: ^(String, Prism::CallNode) -> Array[String]
    # @rbs everyone: ^(String) -> bool -- whether every object answers a name in public
    # @rbs equals: ^(String, Prism::CallNode) -> bool -- whether a comparison takes any object on its right
    # @rbs narrowed: ^(String, Prism::CallNode, Needs::place?) -> bool -- whether the checker knows a class for the receiver of a call, or for the argument at a place
    # @rbs classes: ^(String) -> bool -- whether a name is a class of the app with Ruby's own `===`
    # @rbs kinds: ^(String) -> bool -- whether a name is a class or a module of a library
    # @rbs looks: ^(PlainHashes::keyed) -> bool -- whether a call or a write only looks for its first argument in a hash, or keeps it there as a key that nothing gives back (PlainHashes)
    # @rbs library: ^(String, Needs::place, Array[String]?) -> LibraryPlaces::Place? -- what a method of Ruby or a library does with the value at a place of a call that has one of the shapes
    # @rbs landed: ^(String, Prism::CallNode, String) -> Array[Needs::place?] -- the parameters that a splat fills (Needs#landed)
    # @rbs listed: ^(Symbol) -> bool -- whether the app may give a list of Ruby's own another method of the name (Interfaces.replaced_on_lists)
    # @rbs uses: ^(Needs::Method, Needs::place) -> Rests::Uses? -- what a def does with each value of a rest (Needs#uses)
    # @rbs stored: Stored? -- the variables that keep a parameter
    #: (Hash[String, Array[Needs::Method]] methods, ^(String, Prism::CallNode) -> Array[String] targets, everyone: ^(String) -> bool, ?equals: ^(String, Prism::CallNode) -> bool, ?narrowed: ^(String, Prism::CallNode, Needs::place?) -> bool, ?classes: ^(String) -> bool, ?kinds: ^(String) -> bool, ?looks: ^(PlainHashes::keyed) -> bool, ?library: ^(String, Needs::place, Array[String]?) -> LibraryPlaces::Place?, ?landed: ^(String, Prism::CallNode, String) -> Array[Needs::place?], ?listed: ^(Symbol) -> bool, ?uses: ^(Needs::Method, Needs::place) -> Rests::Uses?, ?stored: Stored?) -> void
    def initialize(methods, targets, everyone:, equals: ->(_, _) { false }, narrowed: ->(_, _, _) { false }, classes: ->(_) { false }, kinds: ->(_) { false }, looks: ->(_) { false }, library: ->(_, _, _) {}, landed: ->(_, _, _) { [nil] }, listed: ->(_) { false }, uses: ->(definition, place) { Rests.uses(definition.node, place.to_s) }, stored: nil)
      @uses = uses
      @landed = landed
      @listed = listed
      @methods = methods
      @targets = targets
      @everyone = everyone
      @equals = equals
      @narrowed = narrowed
      @classes = classes
      @kinds = kinds
      @looks = looks
      @library = library
      @stored = stored
      @shown = stored&.shown || Set.new
      @names = Set.new
      @flags = {}
      @alone = nil
      @handed = Set.new
      @path = ""
      @closing = closing
      @ending = ending
      @refusing = Set.new
      @told = Set.new
      # A method may give the value back through another one, which is known
      # once that one is read.
      @back = Set.new
      reads = {} #: Hash[[String, Needs::place], Set[[String, Needs::place]]?]
      loop do
        known = @back.size
        reads = read_all
        break if @back.size == known
      end
      # A variable that keeps a parameter takes any value where every method
      # that may read it does.
      stored&.places&.each do |spot, (defs, name)|
        found = defs.map { read(_1, name, name.to_s) }
        reads[spot] = found.include?(nil) ? nil : found.compact.reduce(Set.new, :|)
        # What a reader of the variable does with it is done with the value.
        [@told, @refusing].each { |marked| marked << spot if defs.any? { marked.include?([_1.key, name.to_s]) } }
      end
      @held = reads.to_h { |spot, handed| [spot, !handed.nil? && reached(spot, reads).none? { |each| @refusing.include?(each) && reached(each, reads).any? { @told.include?(_1) } }] }
      loop do
        # What an object with a public reader is made of goes on to whoever
        # calls the reader, so a method that hands its parameter there may ask
        # for more.
        lost = @held.select { |spot, held| held && !reads.fetch(spot).to_a.all? { @held.fetch(_1, false) && !@shown.include?(_1) } }
        break if lost.empty?

        lost.each_key { @held[_1] = false }
      end
    end

    # Whether every def of the method takes any value at a place.
    #: (String key, Needs::place place) -> bool
    def takes?(key, place) = @held.fetch([key, place], false)

    # Whether they do where another parameter, by its place, is known to be
    # true or false in a test.
    #: (String key, Needs::place place, Needs::place flag, bool truth) -> bool
    def takes_where?(key, place, flag, truth)
      defs = @methods.fetch(key, [])
      !defs.empty? && defs.all? do |each|
        places = Needs.places(each.node)
        name, other = places[place], places[flag]
        next false if name.nil? || other.nil? || Needs.rewritten?(each.node, other)

        @flags = { other => truth }
        handed = read(each, name, place)
        @flags = {}
        !handed.nil? && handed.all? { |spot, there| takes?(spot, there) }
      end
    end

    private

    # What each parameter is handed on to, nil where a read asks something of
    # it.
    #: () -> Hash[[String, Needs::place], Set[[String, Needs::place]]?]
    def read_all
      found = {} #: Hash[[String, Needs::place], Set[[String, Needs::place]]?]
      @methods.each do |key, defs|
        places = defs.map { Needs.all_places(_1.node) }
        (places.first || {}).each_key do |place|
          all = defs.zip(places).map { |each, named| (name = named&.fetch(place, nil)) && read(each, name, place) }
          found[[key, place]] = all.include?(nil) ? nil : all.compact.reduce(:|)
        end
      end
      found
    end

    # The methods that may end the run themselves, by a call of ENDS in them
    # or in a method of the app that they surely call.
    #: () -> Set[String]
    def ending
      callers = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[String, Set[String]]
      waiting = [] #: Array[String]
      @methods.each do |key, defs|
        defs.each do |each|
          calls_in(each.node).each do |call|
            waiting << key if ENDS.include?(call.name)
            @targets.call(each.path, call).each { callers[_1] << key if @methods.key?(_1) }
          end
        end
      end
      found = Set.new #: Set[String]
      while (key = waiting.pop)
        waiting.concat(callers.fetch(key, Set.new).to_a) if found.add?(key)
      end
      found
    end

    # The methods that end every run that gets to their last line: a def with
    # a call of ENDS, or of such a method, among the statements of its body
    # that no condition holds.
    #: () -> Set[String]
    def closing
      found = Set.new #: Set[String]
      loop do
        more = @methods.select do |key, defs|
          !found.include?(key) && defs.any? do |each|
            plain(each.node.body).any? { |call| ENDS.include?(call.name) || @targets.call(each.path, call).any? { found.include?(_1) } }
          end
        end
        return found if more.empty?

        found.merge(more.keys)
      end
    end

    # The calls that stand by themselves in a body, ahead of its rescues.
    #: (Prism::node? node) -> Array[Prism::CallNode]
    def plain(node)
      case node
      when Prism::StatementsNode then node.body.flat_map { plain(_1) }
      when Prism::BeginNode then plain(node.statements) + plain(node.ensure_clause&.statements)
      when Prism::ParenthesesNode, Prism::ReturnNode, Prism::ArgumentsNode then node.compact_child_nodes.flat_map { plain(_1) }
      when Prism::CallNode then [node]
      else []
      end
    end

    #: (Prism::DefNode node) -> Array[Prism::CallNode]
    def calls_in(node)
      found = [] #: Array[Prism::CallNode]
      queue = node.compact_child_nodes #: Array[Prism::node]
      while (current = queue.pop)
        next if current.is_a?(Prism::DefNode)

        found << current if current.is_a?(Prism::CallNode)
        queue.concat(current.compact_child_nodes)
      end
      found
    end

    # The parameters of other methods that a def hands one of its own to, nil
    # where a read asks something of it.
    #: (Needs::Method definition, Symbol name, Needs::place place) -> Set[[String, Needs::place]]?
    def read(definition, name, place)
      node = definition.node
      rest = place.is_a?(String) && Rests::BOTH.include?(place)
      uses = @uses.call(definition, place) if rest
      # A body refuses no value that it does not read.
      return Set.new if uses&.none? && uses.counts.none?(&@listed)
      return nil if frames?(node)

      @path = definition.path
      spread = uses ? values(uses, node, name, place.to_s) : [Set[name], Set.new, []] #: [Set[Symbol], Set[[String, Needs::place]], Array[bool]]?
      return nil if spread.nil?

      @alone = rest || Needs.rewritten?(node, name) ? nil : name
      names, landed, back = spread
      loop do
        @names = names.dup
        @handed = Set.new
        # A method that gives back what the variable holds gives it to another
        # method of the class, as far as is known.
        kept = name.start_with?("@")
        fine = parameters?(node) && body?(node.body) && !(kept && (given?(node.body) || returned?(node.body, names)))
        return nil unless fine

        if (@names - names).empty?
          @told << [definition.key, place] if tells?(node.body, names)
          @refusing << [definition.key, place] if refuses?(definition, names)
          @back << [definition.key, place] if uses&.gives? || back.include?(true) || given?(node.body) || returned?(node.body, names)
          return @handed | landed
        end

        names |= @names
      end
    end

    # The method's own place, and each one that it hands the value on to.
    #: ([String, Needs::place] spot, Hash[[String, Needs::place], Set[[String, Needs::place]]?] reads) -> Set[[String, Needs::place]]
    def reached(spot, reads)
      seen = Set[spot]
      waiting = [spot]
      while (each = waiting.pop)
        reads.fetch(each, nil)&.each { waiting << _1 if seen.add?(_1) }
      end
      seen
    end

    # Whether what a def finds out of the names may end the run: by a call of
    # ENDS in it, by a method that always ends the run, or by one that may and
    # that gets what was found, as `check(name.nil?)` does. A method that may
    # end the run for a reason of its own refuses no value of this def.
    #: (Needs::Method definition, Set[Symbol] names) -> bool
    def refuses?(definition, names)
      calls = calls_in(definition.node)
      return true if calls.any? { ENDS.include?(_1.name) }

      ending = calls.select { |call| @targets.call(definition.path, call).any? { @ending.include?(_1) } }
      return false if ending.empty?
      return true if ending.any? { |call| @targets.call(definition.path, call).any? { @closing.include?(_1) } }

      found, kept = found_out(definition.node, names)
      kept || ending.any? do |call|
        parts = [*(call.receiver unless call.receiver.is_a?(Prism::SelfNode)), *call.arguments&.arguments] #: Array[Prism::node]
        parts.any? { |each| !reads?(each, names) && !handed_plain?(each, names) && shows?(each, found) }
      end
    end

    # A part of a call that only hands the value on, which the method that
    # takes it is read for: a splat or a keyword of it.
    #: (Prism::node node, Set[Symbol] names) -> bool
    def handed_plain?(node, names)
      case node
      when Prism::KeywordHashNode then node.elements.all? { _1.is_a?(Prism::AssocNode) && (reads?(_1.value, names) || !shows?(_1.value, names)) }
      when Prism::ImplicitNode then reads?(node.value, names)
      else false
      end
    end

    # The names, with the locals that hold what was found out of them, and
    # whether a variable that outlives the call holds it.
    #: (Prism::DefNode node, Set[Symbol] names) -> [Set[Symbol], bool]
    def found_out(node, names)
      found = names.dup
      kept = false
      loop do
        known = found.size
        queue = node.compact_child_nodes #: Array[Prism::node]
        while (each = queue.pop)
          case each
          when Prism::DefNode then next
          when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
            found << each.name if shows?(each.value, found)
          when Prism::MultiWriteNode
            found.merge(each.lefts.filter_map { |target| target.name if target.is_a?(Prism::LocalVariableTargetNode) }) if shows?(each.value, found)
            kept ||= shows?(each.value, found)
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
            kept ||= !reads?(each.value, names) && shows?(each.value, found)
          when Prism::CallNode
            kept ||= each.attribute_write? && shows?(each, found)
          when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode then kept ||= shows?(each, found)
          end
          queue.concat(each.compact_child_nodes)
        end
        return [found, kept] if found.size == known
      end
    end

    # Whether a part of the code reads one of the names.
    #: (Prism::node node, Set[Symbol] names) -> bool
    def shows?(node, names)
      return names.include?(node.name) if node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::InstanceVariableReadNode)

      node.compact_child_nodes.any? { shows?(_1, names) }
    end

    # Whether a part of a body tells the class of what the names hold.
    #: (Prism::node? node, Set[Symbol] names) -> bool
    def tells?(node, names)
      return false if node.nil? || node.is_a?(Prism::DefNode)

      asked = [] #: Array[Prism::node?]
      case node
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::node]
        literal = COMPARES.include?(node.name) && [node.receiver, *given].any? { |each| LITERALS.any? { each.is_a?(_1) } }
        asked << node.receiver if literal || TELLS.include?(node.name)
        asked.concat(given) if literal || FINDS.include?(node.name)
      when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::WhileNode, Prism::UntilNode then asked << node.predicate
      when Prism::AndNode, Prism::OrNode then asked << node.left << node.right
      when Prism::MatchPredicateNode, Prism::MatchRequiredNode then asked << node.value
      end
      asked.any? { |each| each && reads?(each, names) } || node.compact_child_nodes.any? { tells?(_1, names) }
    end

    # Whether a node is a read of one of the names, in parentheses or not.
    #: (Prism::node node, Set[Symbol] names) -> bool
    def reads?(node, names)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then names.include?(node.name)
      when Prism::ParenthesesNode then node.compact_child_nodes.any? { reads?(_1, names) }
      when Prism::StatementsNode then !node.body.empty? && reads?(node.body.fetch(-1), names)
      when Prism::LocalVariableWriteNode then reads?(node.value, names)
      else false
      end
    end

    # The locals that hold a value of a rest, each the parameter of a loop,
    # and the parameters of other methods that a splat hands the values to.
    # nil where a value goes elsewhere, or is asked for a method that some
    # object lacks. The last part says of each splat whether the def gives its
    # caller what the method it calls gives back of the values.
    #: (Rests::Uses uses, Prism::DefNode node, Symbol name, String place) -> [Set[Symbol], Set[[String, Needs::place]], Array[bool]]?
    def values(uses, node, name, place)
      return nil if uses.lost || !uses.asks.values.all? { @everyone.call(_1.to_s) }
      return nil if [*uses.counts, *uses.loops.keys.map(&:name), *uses.asks.keys.map(&:name)].any?(&@listed)

      # What the others give holds the values themselves, and _1 is no name
      # that a read below shows.
      return nil unless uses.loops.keys.all? { Rests::MADE.include?(_1.name) } && !uses.loops.value?(:_1)
      return nil unless uses.asks.keys.all? { _1.block.nil? || Rests::MADE.include?(_1.name) }
      # The answer of another method, as `itself` or `dup`, may hold the value.
      return nil unless uses.asks.all? { |call, asked| ANSWERS.include?(asked) || asked == :inspect || SHOWN.include?(asked) || uses.ends[call] == :dropped || Rests::SAME.include?(call.name) }
      return nil if uses.asks.keys.any? { _1.block } && @listed.call(:to_proc)

      landed = Set.new #: Set[[String, Needs::place]]
      back = [] #: Array[bool]
      uses.splats.each_key do |call|
        reached = @targets.call(@path, call)
        return nil if reached.empty?

        reached.each do |key|
          known = @methods.key?(key)
          @landed.call(key, call, place).each do |each|
            return nil if each.nil? || (!known && !@library.call(key, each, Needs.shapes(call))&.any)

            landed << [key, each] if known
            next unless @back.include?([key, each])
            return nil if uses.ends[call].nil?

            back << (uses.ends[call] == :given)
          end
        end
      end
      [uses.loops.values.to_set, landed, back]
    end

    # Whether what a body gives may hold the value: its last statement, on
    # Whether what a body gives may hold the value: its last statement, on
    # each way.
    #: (Prism::node? node) -> bool
    def given?(node)
      case node
      when nil then false
      when Prism::StatementsNode then given?(node.body.last)
      when Prism::IfNode then given?(node.statements) || given?(node.subsequent)
      when Prism::UnlessNode then given?(node.statements) || given?(node.else_clause)
      when Prism::ElseNode then given?(node.statements)
      when Prism::CaseNode then node.conditions.grep(Prism::WhenNode).any? { given?(_1.statements) } || given?(node.else_clause)
      when Prism::BeginNode then [node.statements, node.else_clause, node.rescue_clause].any? { given?(_1) }
      when Prism::RescueNode then given?(node.statements) || given?(node.subsequent)
      when Prism::LocalVariableWriteNode then given?(node.value)
      when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode then @names.include?(node.name) || given?(node.value)
      else holds?(node)
      end
    end

    # Whether a `return` may give the value. The name may hold another value
    # by the end of the body, so all of the names count.
    #: (Prism::node? node, Set[Symbol] names) -> bool
    def returned?(node, names)
      return false if node.nil? || node.is_a?(Prism::DefNode)

      if node.is_a?(Prism::ReturnNode)
        kept = @names
        @names = names
        found = node.arguments&.arguments.to_a.any? { given?(_1) }
        @names = kept
        return true if found
      end
      node.compact_child_nodes.any? { returned?(_1, names) }
    end

    # Whether the answer of a call may hold the value that it is handed: a
    # method of the app may give it back. `new` gives the object, whatever
    # initialize ends with, and an assignment (`self.name = x`, `self[1] = x`)
    # gives what is assigned, whatever the method gives.
    #: (Prism::CallNode node) -> bool
    def back?(node)
      assigned = node.arguments&.arguments&.last if node.attribute_write?
      return holds?(assigned) if assigned
      return false if @back.empty?

      places = Needs.handed(node, ->(each) { named?(each) }).reject { told?(node, _1, Needs.argument(node, _1)) }
      !places.empty? && @targets.call(@path, node).any? { |key| !(node.name == :new && key.end_with?("#initialize")) && places.any? { @back.include?([key, _1]) } }
    end

    # Whether the def may read its locals by their names, or hands all of its
    # parameters on without naming them.
    #: (Prism::node node) -> bool
    def frames?(node)
      node.compact_child_nodes.any? do |each|
        case each
        when Prism::ForwardingSuperNode then true
        when Prism::CallNode then FRAMES.include?(each.name) || frames?(each)
        when Prism::DefNode then false
        else frames?(each)
        end
      end
    end

    # A default may hold a parameter before it.
    #: (Prism::DefNode node) -> bool
    def parameters?(node)
      parameters = node.parameters or return true
      parameters.compact_child_nodes.all? do |each|
        case each
        when Prism::OptionalParameterNode, Prism::OptionalKeywordParameterNode then kept?(each.value, each.name)
        else true
        end
      end
    end

    # A body, statement by statement. After a write at the top of it, the
    # name holds another value.
    #: (Prism::node? node) -> bool
    def body?(node)
      return true if node.nil?
      return fine?(node, true) unless node.is_a?(Prism::StatementsNode)

      node.body.each do |each|
        if each.is_a?(Prism::LocalVariableWriteNode) && @names.include?(each.name) && !holds?(each.value)
          return false unless fine?(each.value, true)

          @names.delete(each.name)
        else
          return false unless fine?(each, true)
        end
        return true if leaves?(each)
      end
      true
    end

    # Whether the run ends with a statement for the known truth of a flag.
    #: (Prism::node? node) -> bool
    def leaves?(node)
      case node
      when Prism::ReturnNode then true
      when Prism::StatementsNode then leaves?(node.body.last)
      when Prism::ElseNode then leaves?(node.statements)
      when Prism::IfNode, Prism::UnlessNode
        known = truth(node.predicate)
        !known.nil? && leaves?(way(node, known))
      else false
      end
    end

    # Whether a test of a flag holds, nil where nothing is known of it.
    #: (Prism::node? node) -> bool?
    def truth(node)
      case node
      when Prism::LocalVariableReadNode then @flags[node.name]
      when Prism::ParenthesesNode
        body = node.body
        truth(body.body.first) if body.is_a?(Prism::StatementsNode) && body.body.one?
      when Prism::CallNode
        known = truth(node.receiver) if node.name == :! && node.arguments.nil? && !node.receiver.nil? && !node.safe_navigation?
        known.nil? ? nil : !known
      end
    end

    # The part of a condition that runs for a truth of its test.
    #: (Prism::IfNode | Prism::UnlessNode node, bool truth) -> Prism::node?
    def way(node, truth)
      rest = node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause
      truth == node.is_a?(Prism::IfNode) ? node.statements : rest
    end

    # Whether the value of a node may be the parameter's: that of any part of
    # it may be, but for a text or a test, which hold nothing of theirs. A
    # write gives the value it writes, as in `y = @x = x`.
    #: (Prism::node node) -> bool
    def holds?(node)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then @names.include?(node.name)
      when Prism::CallNode then reader?(node) || (KEEPS.include?(node.name) && !node.receiver.nil? && holds?(node.receiver)) || back?(node)
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode then holds?(node.value)
      when Prism::DefNode, Prism::DefinedNode, Prism::EmbeddedStatementsNode then false
      else node.compact_child_nodes.any? { holds?(_1) }
      end
    end

    # A value that a local takes: the local may hold the parameter from then.
    #: (Prism::node value, Symbol name) -> bool
    def kept?(value, name)
      return fine?(value, true) unless holds?(value)

      @names << name
      fine?(value, true)
    end

    # Whether no read in a node asks something of the value. free says that
    # nothing is done with the node's own value but to test it, drop it, or
    # give it back to the caller.
    #: (Prism::node? node, bool free) -> bool
    def fine?(node, free)
      case node
      when nil, Prism::DefNode then true
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then free || !@names.include?(node.name)
      when Prism::CallNode then reader?(node) ? free : call?(node, free)
      when Prism::InstanceVariableWriteNode, Prism::MultiWriteNode then (free || !holds?(node.value)) && stored?(node)
      when Prism::IfNode, Prism::UnlessNode
        known = truth(node.predicate)
        fine?(node.predicate, true) && (known == false || fine?(way(node, true), free)) && (known == true || fine?(way(node, false), free))
      when Prism::AndNode then fine?(node.left, free) && (truth(node.left) == false || fine?(node.right, free))
      when Prism::OrNode then fine?(node.left, free) && (truth(node.left) == true || fine?(node.right, free))
      when Prism::CaseNode then case?(node, free)
      when Prism::WhileNode, Prism::UntilNode then fine?(node.predicate, true) && fine?(node.statements, true)
      when Prism::LocalVariableWriteNode then kept?(node.value, node.name) && fine?(node.value, free)
      when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode then (free || !@names.include?(node.name)) && kept?(node.value, node.name) && fine?(node.value, free)
      when Prism::LocalVariableOperatorWriteNode then !@names.include?(node.name) && fine?(node.value, false)
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode then element?(node)
      when Prism::ReturnNode then node.arguments.nil? || node.arguments.arguments.all? { fine?(_1, true) }
      when Prism::RescueNode then node.exceptions.all? { fine?(_1, false) } && fine?(node.statements, free) && fine?(node.subsequent, free)
      when Prism::BlockNode, Prism::LambdaNode then block?(node)
      when Prism::EmbeddedStatementsNode, Prism::DefinedNode then node.compact_child_nodes.all? { fine?(_1, true) }
      else
        part = PARTS.any? { node.is_a?(_1) }
        node.compact_child_nodes.all? { fine?(_1, part && free) }
      end
    end

    # A write of an element, as `@users[id] ||= find(id)` is, whose key may
    # be the value.
    #: (Prism::IndexOrWriteNode | Prism::IndexAndWriteNode | Prism::IndexOperatorWriteNode node) -> bool
    def element?(node)
      keys = node.arguments&.arguments || [] #: Array[Prism::node]
      fine?(node.receiver, false) && fine?(node.block, false) && fine?(node.value, false) && keys.all? { |key| fine?(key, named?(key) && @looks.call(node)) }
    end

    # A call on self that gives back a variable which holds the value.
    #: (Prism::CallNode node) -> bool
    def reader?(node)
      stored = @stored
      !stored.nil? && @names.any? { |name| name.start_with?("@") && stored.reads?(node, name) }
    end

    # A write of instance variables: one that keeps the value hands it to
    # whoever reads the variable.
    #: (Prism::InstanceVariableWriteNode | Prism::MultiWriteNode node) -> bool
    def stored?(node)
      pairs = Stored.pairs(node)
      return node.compact_child_nodes.all? { fine?(_1, false) } if pairs.empty?

      values = node.is_a?(Prism::MultiWriteNode) ? node.value.compact_child_nodes : [node.value]
      kept, others = values.partition { |value| pairs.any? { |_, each| each.equal?(value) } && named?(value) }
      others.all? { fine?(_1, false) } && kept.all? do |value|
        target = pairs.find { |_, each| each.equal?(value) }&.first
        place = target && @stored&.place(target)
        place ? (@handed << place) && true : false
      end
    end

    # The value of a block goes to whoever yields to it.
    #: (Prism::BlockNode | Prism::LambdaNode node) -> bool
    def block?(node)
      return false unless fine?(node.parameters, false)

      body = node.body
      return fine?(body, false) unless body.is_a?(Prism::StatementsNode)

      body.body.each_with_index.all? { |each, index| fine?(each, index < body.body.size - 1) }
    end

    # A literal, or a class with Ruby's own `===`, compares itself to any
    # object. A value that the code computes may ask it for more.
    #: (Prism::CaseNode node, bool free) -> bool
    def case?(node, free)
      conditions = node.conditions.grep(Prism::WhenNode).flat_map(&:conditions)
      fine?(node.predicate, conditions.all? { |each| LITERALS.any? { each.is_a?(_1) } || class?(each) }) && conditions.all? { fine?(_1, false) } &&
        node.conditions.grep(Prism::WhenNode).all? { fine?(_1.statements, free) } && fine?(node.else_clause, free)
    end

    #: (Prism::node node) -> bool
    def class?(node)
      return false unless node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

      name = node.slice.delete_prefix("::")
      CLASSES.include?(name) || @classes.call(name)
    end

    # A parameter that no call settles is untyped to the checker, so where it
    # knows a class for one, a test before the call, such as `is_a?`, has
    # told the class, and the body asks nothing of any other value there. A
    # write may give the name a class with no test, as `x ||= []` does.
    #: (Prism::CallNode node, Needs::place? place, Prism::node? read) -> bool
    def told?(node, place, read)
      read = read.value if read.is_a?(Prism::ImplicitNode)
      read.is_a?(Prism::LocalVariableReadNode) && read.name == @alone && @narrowed.call(@path, node, place)
    end

    #: (Prism::CallNode node, bool free) -> bool
    def call?(node, free)
      receiver = node.receiver
      answered = KEEPS.include?(node.name) ? free : ANSWERS.include?(node.name)
      arguments = node.arguments&.arguments || [] #: Array[Prism::node]
      return false unless told?(node, nil, receiver) || fine?(receiver, answered && node.block.nil? && @everyone.call(node.name.to_s) && fits?(node.name, arguments))

      arguments?(node, arguments) && (free || !back?(node)) && fine?(node.block, false)
    end

    # Whether every object takes the arguments of a method of ANSWERS or
    # KEEPS.
    #: (Symbol name, Array[Prism::node] arguments) -> bool
    def fits?(name, arguments)
      first = arguments.first
      return arguments.empty? unless name == :=== || name == :respond_to? || name == :try || COMPARES.include?(name) || KINDS.include?(name)
      return false if first.nil? || arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      spelled = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
      return spelled && arguments.size < 3 if name == :respond_to?

      arguments.one? && (name == :try ? spelled : !KINDS.include?(name) || class?(first) || @kinds.call(first.slice.delete_prefix("::")))
    end

    # Whether a node is a read of the value, or one of two of which the
    # other asks nothing: in `x || other` the left one is only tested.
    #: (Prism::node node) -> bool
    def named?(node)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then @names.include?(node.name)
      when Prism::CallNode then reader?(node)
      when Prism::OrNode, Prism::AndNode
        left, right = named?(node.left), named?(node.right)
        (left || right) && (left || fine?(node.left, true)) && (right || fine?(node.right, false))
      else false
      end
    end

    # The arguments of a call: one that holds the value itself goes to a
    # comparison that takes any object, or to a parameter of the app's.
    #: (Prism::CallNode node, Array[Prism::node] arguments) -> bool
    def arguments?(node, arguments)
      return true if arguments.empty? || arguments.all? { fine?(_1, false) }

      return arguments.all? { fine?(_1, true) } if COMPARES.include?(node.name) && @equals.call(@path, node)

      first, *rest = arguments
      return fine?(first, true) && rest.all? { fine?(_1, false) } if first && named?(first) && @looks.call(node)

      reached = @targets.call(@path, node)
      places = Needs.handed(node, ->(each) { named?(each) })
      given = arguments.flat_map { |each| each.is_a?(Prism::KeywordHashNode) ? each.elements : [each] } #: Array[Prism::node]
      # The value as a key is no argument that a place names.
      return false unless given.all? { !_1.is_a?(Prism::AssocNode) || fine?(_1.key, false) }

      given = given.map { _1.is_a?(Prism::AssocNode) ? _1.value : _1 }.map { _1.is_a?(Prism::ImplicitNode) ? _1.value : _1 }
      whole, others = given.partition { named?(_1) }
      return false if whole.size != places.size || !others.all? { fine?(_1, false) }

      places = places.reject { told?(node, _1, Needs.argument(node, _1)) }
      return places.empty? if reached.empty?

      reached.each { |key| places.each { |place| @handed << [key, place] unless library_takes?(key, place, node) } }
      true
    end

    # Whether a method of Ruby or a library takes every object there: it
    # asks for nothing, or for methods that every object answers.
    #: (String key, Needs::place place, Prism::CallNode node) -> bool
    def library_takes?(key, place, node)
      row = @library.call(key, place, Needs.shapes(node)) or return false
      row.any || row.asks.all? { @everyone.call(_1) }
    end
  end
end
