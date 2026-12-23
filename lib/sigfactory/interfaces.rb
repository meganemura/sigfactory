# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "needs"
require_relative "parameters"
require_relative "results"

module Sigfactory
  # The parameters whose class nothing settles, each with an interface of
  # the methods that every run of the body calls on it (Needs). It is pure:
  # the methods, the needs, and what the checker said of the callers in; the
  # interfaces, and why a parameter has none, out. It knows Prism and
  # nothing of the checker, files, or Rails.
  #
  # An interface is a claim about the callers alone: a value that has not
  # these methods makes the method raise. It says nothing about what the
  # value is, and each of its methods returns untyped, so no value gains a
  # type from one, and none is given while the rounds decide types.
  #
  # The checker then has the last word. A line that it gives with the
  # interfaces and not without them stays only where a caller passes a value
  # that surely has not the methods; any other takes the interface away
  # (refuted). A body that also calls a method on some ways only is such a
  # line, so plain Steep reads what is written as sigfactory does.
  module Interfaces
    # The module that holds the interfaces in RBS alone.
    NAMESPACE = "Sigfactory" #: String
    PREFIX = "_Needs_" #: String

    # What was decided for one parameter of a method ("self.x" for a class
    # method). asks holds the names of the methods it needs, and passes the
    # values the body takes beside them ("nil", "false"). A parameter with
    # no interface has an empty asks and the reason. body says how the body
    # reads it (BODIES). path and line say where the def is.
    Decision = Data.define(
      :owner, #: String
      :method, #: String
      :parameter, #: String
      :asks, #: Array[String]
      :passes, #: Array[String]
      :body, #: String
      :path, #: String
      :line, #: Integer
      :reason #: String?
    )

    # How a body reads its parameter: by the interface; by that and Object,
    # where it also calls what every object answers; or untyped, where it asks
    # for more on some ways. A type cannot say on which way a body asks, so
    # such a method gets an overload that takes anything (OPEN).
    BODIES = %w[interface object untyped].freeze #: Array[String]

    # The block of that overload. The checkers give a body the union of what
    # the overloads take, and a caller the first overload that its arguments
    # fit. No block that returns is of this type, so a caller is held to the
    # interface. The alias of bot says so where the signature is read.
    ALONE = "for_the_body_alone" #: String
    OPEN = "{ (?) -> ::#{NAMESPACE}::#{ALONE} }" #: String

    # A decision with an interface, while the callers are asked. key names
    # its method as the checker names what a call reaches, and last is the
    # line its def ends on. first holds the methods of asks that the body
    # calls before any call on something else, so nothing else ends the run
    # ahead of them. later says that the body does not run at the call.
    Row = Data.define(
      :decision, #: Decision
      :key, #: String
      :last, #: Integer
      :first, #: Array[String]
      :later #: bool
    )

    # What the candidates are read from. open gives, by a method's key, why
    # its text does not settle what answers it. families gives the other
    # methods that may answer where the checker names this one. typed holds
    # the parameters that have a type. everyone, null, and falsy say whether
    # every object, nil, and false answer a name in public. later names the
    # methods that run at another time than their call, and makes the classes
    # whose `new` is Ruby's own, which hands its arguments to initialize.
    Known = Data.define(
      :open, #: Hash[String, String]
      :families, #: Hash[String, Array[String]]
      :typed, #: Set[[String, String, String]]
      :everyone, #: ^(String) -> bool
      :null, #: ^(String) -> bool
      :falsy, #: ^(String) -> bool
      :later, #: Set[String]
      :makes #: Set[String]
    )

    # The words an operator is spelled with in the name of an interface.
    WORDS = { "[]" => "index", "[]=" => "store", "+" => "plus", "-" => "minus", "*" => "times", "/" => "divide", "%" => "modulo", "**" => "power",
              "<<" => "append", ">>" => "shift", "<" => "less", ">" => "more", "<=" => "at_most", ">=" => "at_least", "<=>" => "compare",
              "&" => "and", "|" => "or", "^" => "xor", "~" => "invert", "=~" => "match", "+@" => "positive", "-@" => "negative" }.freeze #: Hash[String, String]

    # How many methods the name of an interface spells.
    SPELLED = 4 #: Integer

    # The types whose few values are known.
    VALUES = %w[nil bool true false].freeze #: Array[String]

    # The checker's words for an argument that a parameter does not take.
    REFUSED = /\ACannot pass a value of type `(.+)` as an argument of type `(.+)`/ #: Regexp

    # Its words for a method that a value has not.
    MISSING = /\AType `.+` does not have method `(.+)`/ #: Regexp

    # The interface that each set of methods gets. Two sets that would be
    # spelled alike are told apart by a number.
    # @rbs decisions: Array[Decision]
    #: (Array[Decision]) -> Hash[Array[String], String]
    def self.names(decisions)
      taken = {} #: Hash[String, Integer]
      decisions.map(&:asks).reject(&:empty?).uniq.sort.to_h do |asks|
        words = asks.first(SPELLED).map { word(_1) }
        words << "#{asks.size - SPELLED}_more" if asks.size > SPELLED
        name = "#{PREFIX}#{words.join("_and_")}"
        count = taken[name] = taken.fetch(name, 0) + 1
        [asks, count == 1 ? name : "#{name}_#{count}"]
      end
    end

    # @rbs name: String
    #: (String) -> String
    def self.word(name)
      WORDS.fetch(name) { name.sub(/\?\z/, "_p").sub(/!\z/, "_bang").sub(/=\z/, "_set") }
    end

    # The type of the parameter in RBS, nil where it has no interface.
    # @rbs decision: Decision
    # @rbs names: Hash[Array[String], String]
    #: (Decision, Hash[Array[String], String]) -> String?
    def self.type(decision, names)
      return nil if decision.asks.empty?

      name = "::#{NAMESPACE}::#{names.fetch(decision.asks)}"
      name = "(#{name} & ::Object)" if decision.body == "object"
      name = "(#{name} | false)" if decision.passes.include?("false")
      decision.passes.include?("nil") ? "#{name}?" : name
    end

    # The RBS file of the interfaces, nil where there is none. `(?)` takes
    # any arguments and any block: what the body passes is not claimed.
    # @rbs names: Hash[Array[String], String]
    # @rbs opened: bool -- whether some method has the overload for its body
    #: (Hash[Array[String], String], opened: bool) -> String?
    def self.declarations(names, opened:)
      return nil if names.empty?

      body = names.sort_by(&:last).map do |asks, name|
        "  interface #{name}\n#{asks.map { "    def #{spell(_1)}: (?) -> untyped\n" }.join}  end\n"
      end
      body.unshift(BODY_ALONE) if opened
      "module #{NAMESPACE}\n#{body.join("\n")}end\n"
    end

    # @rbs name: String
    #: (String) -> String
    def self.spell(name) = name.match?(/\A[A-Za-z_]\w*[?!=]?\z/) && !%w[self self? self!].include?(name) ? name : "`#{name}`"

    # The calls as they are with no interface: one on a value known only by
    # what is asked of it names no method of the app, and a value of such a
    # type is untyped to whoever takes it.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[Parameters::Call]
    def self.unsettled(calls)
      mark = "::#{NAMESPACE}::#{PREFIX}"
      plain = ->(type) { type.include?(mark) ? "untyped" : type } #: ^(String) -> String
      calls.map do |call|
        next call unless [call.receiver_type, *call.reached, *call.arguments.map(&:last), *call.keywords.values].any? { _1.to_s.include?(mark) }

        call = call.with(kind: "untyped", receiver_type: "untyped", reached: []) if call.receiver_type.to_s.include?(mark)
        call.with(receiver_type: call.receiver_type&.then(&plain), arguments: call.arguments.map { |node, type| [node, plain.call(type)] }, keywords: call.keywords.transform_values(&plain))
      end
    end

    # What a call surely reaches, as Needs asks it: every method that the
    # checker names for a call of the name on the line, and those that may
    # answer in its place. Nothing where a call of the line is not resolved,
    # where the checker does not follow the values on it (doubted), or where
    # the text does not settle what one of the methods runs.
    # @rbs calls: Array[Parameters::Call]
    # @rbs doubted: Set[[String, Integer]]
    # @rbs known: Known
    #: (Array[Parameters::Call], Set[[String, Integer]], Known) -> (^(String, Prism::CallNode) -> Array[String])
    def self.targets(calls, doubted, known)
      placed = calls.group_by { [_1.path, _1.line, _1.name] }
      none = [] #: Array[String]
      lambda do |path, call|
        line = call.location.start_line
        name = call.name.to_s
        rows = placed.fetch([path, line, name], nil) || (name == "new" ? placed[[path, line, "initialize"]] : nil)
        next none if rows.nil? || rows.any? { _1.kind != "typed" || _1.reached.empty? } || doubted.include?([path, line])

        reached = rows.flat_map(&:reached).uniq.map { built(_1, known.makes) }
        reached |= reached.flat_map { known.families.fetch(_1, none) }
        reached.any? { known.open.key?(_1) } ? none : reached
      end
    end

    # The methods of Ruby and Rails that run their block once, before they
    # return, each with the owners the checker may name for it. A
    # transaction may take an exception from the block, a Rollback, and goes
    # on after it.
    ONCE = {
      "tap" => /\A::(?:Kernel|Object|(?:\w+::)+_Unsaved)#/, "then" => /\A::(?:Kernel|Object)#/, "yield_self" => /\A::(?:Kernel|Object)#/,
      "synchronize" => /\A::(?:Thread::)?Mutex#|\A::Monitor#/, "transaction" => /\A::ActiveRecord::Transactions(?:::ClassMethods)?#/
    }.freeze #: Hash[String, Regexp]

    # Whether a call surely runs one of them, and no text gives the name a
    # method of its own.
    # @rbs calls: Array[Parameters::Call]
    # @rbs texts: Hash[String, String]
    #: (Array[Parameters::Call], Hash[String, String]) -> (^(String, Prism::CallNode) -> bool)
    def self.once(calls, texts)
      definitions = Redefined.definitions(texts)
      plain = ONCE.reject { |name, _| definitions.any? { ClosedWorld.gives?(_1, name) } || (name == "transaction" && !rolls_back_in_sight?(texts)) }
      placed = calls.select { plain.key?(_1.name) }.group_by { [_1.path, _1.line, _1.name] }
      lambda do |path, call|
        name = call.name.to_s
        rows = placed.fetch([path, call.location.start_line, name], nil) or next false
        rows.all? { |row| row.kind == "typed" && !row.reached.empty? && row.reached.all? { _1.match?(plain.fetch(name)) } }
      end
    end

    # Whether each Rollback that the texts name is raised in the block of a
    # transaction itself, where Needs reads it. Raised by a method that the
    # block calls, or in a lambda or another block there, it would leave the
    # transaction at a call that shows nothing.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.rolls_back_in_sight?(texts)
      texts.each_value.select { _1.include?(Needs::ROLLBACK) }.all? do |text|
        queue = [[Prism.parse(text).value, false, false]] #: Array[[Prism::node, bool, bool]]
        while (entry = queue.pop)
          node, within, raised = entry
          case node
          when Prism::DefNode, Prism::LambdaNode then within = false
          when Prism::CallNode
            raised = within && node.receiver.nil? && node.name == :raise
          when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::StringNode, Prism::SymbolNode
            break false if !raised && node.slice.include?(Needs::ROLLBACK)
          end
          node.compact_child_nodes.each { |child| queue << [child, child.is_a?(Prism::BlockNode) ? node.is_a?(Prism::CallNode) && node.name == :transaction : within, raised] }
        end.nil?
      end
    end

    # A call of new runs initialize with the same arguments, where the
    # class has Ruby's own new.
    # @rbs key: String
    # @rbs makes: Set[String]
    #: (String, Set[String]) -> String
    def self.built(key, makes) = key.end_with?(".new") && makes.include?(key.delete_suffix(".new")) ? "#{key.delete_suffix(".new")}#initialize" : key

    # The parameters that every run of the body asks for something, before
    # the callers are asked, and each other parameter with its reason.
    # @rbs needs: Needs
    # @rbs known: Known
    #: (Needs, Known) -> [Array[Row], Array[Decision]]
    def self.candidates(needs, known)
      rows = [] #: Array[Row]
      refused = [] #: Array[Decision]
      known.families.each do |key, family|
        definition = needs.methods[key]&.last or next
        owner, side, name = key.partition(/[.#]/)
        method = side == "." ? "self.#{name}" : name
        location = definition.node.location
        Needs.places(definition.node).each do |place, parameter|
          next if known.typed.include?([owner, method, parameter.to_s])

          decision = Decision.new(owner:, method:, parameter: parameter.to_s, asks: [], passes: [], body: BODIES.fetch(0), path: definition.path, line: location.start_line, reason: known.open[key])
          next refused << decision if decision.reason

          asked = [key, *family].map { needs.of(_1, place) }
          if asked.any?(&:nil?)
            other = family[asked.drop(1).index(&:nil?).to_i]
            next refused << decision.with(reason: "#{other} may answer in its place, and takes no such parameter that the text shows")
          end

          value = common(asked, :value).reject { |each, _| known.everyone.call(each) }
          next refused << decision.with(reason: "no method is called on it on every way through the body") if value.empty?

          passes = [] #: Array[String]
          passes << "nil" if common(asked, :null).keys.all? { known.null.call(_1) }
          passes << "false" if common(asked, :falsy).keys.all? { known.falsy.call(_1) }
          rows << Row.new(decision: decision.with(asks: value.keys.sort, passes:), key:, last: location.end_line,
                          first: value.select { |_, first| first }.keys, later: known.later.include?(key))
        end
      end
      [rows, refused]
    end

    # What the bodies all ask for in one reading.
    # @rbs asked: Array[Hash[Symbol, Hash[String, bool]]?]
    # @rbs reading: Symbol
    #: (Array[Hash[Symbol, Hash[String, bool]]?], Symbol) -> Hash[String, bool]
    def self.common(asked, reading)
      Needs.common(asked.compact.map { _1.fetch(reading) })
    end

    # Whether an object may answer the name though its class shows no such
    # method: some text gives the name to an owner it does not settle, as
    # `def row.name`, or to the class or one above it after the boot, or
    # gives a name it does not show, or gives the name to a module or a
    # refinement, which may go into any object. A method_missing may answer
    # every name. A prepend and a load of a computed path give no name that
    # no other text holds. The classes are told by the last part of their
    # names, since a text may write less of one.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> (^(String name, Array[String] lineage) -> bool)
    def self.loose(texts)
      given = Redefined.definitions(texts).reject { |each| each.singleton == true || (each.names.nil? && each.label.start_with?("prepend", "load of a computed path")) }
      every = ->(each) { each.names.nil? || ClosedWorld.gives?(each, "method_missing") } #: ^(Redefined::Definition) -> bool
      open = given.select { _1.owners.nil? }
      mixed = mixed_names(texts)
      return ->(_, _) { true } if mixed.include?("method_missing") || open.any?(&every)

      settled = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[Redefined::Definition]]
      given.each { |each| each.owners&.each { |owner| settled[last(owner)] << each } }
      lambda do |name, lineage|
        mixed.include?(name) || open.any? { ClosedWorld.gives?(_1, name) } ||
          lineage.any? { |owner| settled.fetch(last(owner), nil)&.any? { every.call(_1) || ClosedWorld.gives?(_1, name) } }
      end
    end

    # @rbs name: String
    #: (String) -> String
    def self.last(name) = name.split("::").last.to_s

    # The names of the defs in a module, a singleton class, or a refinement.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def self.mixed_names(texts)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        queue = [[Prism.parse(text).value, false]] #: Array[[Prism::node, bool]]
        while (entry = queue.pop)
          node, loose = entry
          case node
          when Prism::DefNode then found << node.name.to_s if loose
          when Prism::ModuleNode, Prism::SingletonClassNode then loose = true
          when Prism::ClassNode then loose = false
          when Prism::CallNode
            loose = true if node.name == :refine
          end
          node.compact_child_nodes.each { queue << [_1, loose] }
        end
      end
      found
    end

    # A line that the checker gives with the interfaces and not without
    # them, or the other way round (gone). plain says that only the checker
    # by itself gives it, and sigfactory's check does not.
    Line = Data.define(
      :path, #: String
      :line, #: Integer
      :column, #: Integer
      :message, #: String
      :gone, #: bool
      :plain #: bool
    )

    BODY_ALONE = <<~RBS.gsub(/^/, "  ") #: String
      # An overload with a block of this type is there for the body of the method,
      # which asks more of the value on some ways than on every way. The type
      # checker reads the body with what all the overloads take, so the body may do
      # that, and holds each caller to the overload it fits. A block that returns
      # never fits this one, so a caller has to pass what the first one asks for.
      type #{ALONE} = bot
    RBS

    # The rows that the lines take away, each with the reason, and the ones
    # whose body reads the parameter in another way, each with that way
    # (BODIES). A line stays, and its rows with it, only where it says that a
    # call passes a value that surely has not a method which the body calls
    # on it first.
    # @rbs rows: Array[Row]
    # @rbs lines: Array[Line]
    # @rbs calls: Array[Parameters::Call]
    # @rbs doubted: Set[[String, Integer]]
    # @rbs texts: Hash[String, String]
    # @rbs makes: Set[String]
    # @rbs everyone: ^(String) -> bool -- whether every object answers the name
    # @rbs may: ^(String arm, String name) -> bool -- whether a value of the arm may answer the name in a way that no signature shows
    # @rbs own: ^(String) -> bool -- whether the app defines the class or module
    #: (Array[Row], Array[Line], calls: Array[Parameters::Call], doubted: Set[[String, Integer]], texts: Hash[String, String], makes: Set[String], everyone: ^(String) -> bool, may: ^(String, String) -> bool, own: ^(String) -> bool) -> [Hash[Row, String], Hash[Row, String]]
    def self.refuted(rows, lines, calls:, doubted:, texts:, makes:, everyone:, may:, own:)
      found = {} #: Hash[Row, String]
      looser = {} #: Hash[Row, String]
      return [found, looser] if lines.empty?

      names = names(rows.map(&:decision))
      asked = ->(row, text) { text.to_s.match?(/::#{names.fetch(row.decision.asks)}(?!\w)/) } #: ^(Row, String?) -> bool
      definitions = Redefined.definitions(texts)
      # An iterator that the app writes too may do anything with its block.
      plain = Parameters::ITERATORS.reject { |name| definitions.any? { ClosedWorld.gives?(_1, name) } }
      by_line = calls.group_by { [_1.path, _1.line] }
      reached = by_line.transform_values { |group| group.flat_map(&:reached).map { built(_1, makes) }.to_set }
      lines.each do |line|
        place = "#{line.path}:#{line.line}"
        # Every method that the checker names for the calls of the name there
        # is one of the wanted, and it names one for each.
        reaches = lambda do |node, wanted|
          called = node.name == :new ? %w[new initialize] : [node.name.to_s]
          group = by_line.fetch([line.path, (node.message_loc || node.location).start_line], []).select { called.include?(_1.name) }
          !group.empty? && group.all? { |call| call.kind == "typed" && !call.reached.empty? && call.reached.all? { wanted.call(_1) } }
        end #: ^(Prism::CallNode, ^(String) -> bool) -> bool
        around = Around.of(texts[line.path], line.line, line.column) { |call| plain.include?(call.name.to_s) && reaches.call(call, ->(key) { key.match?(CORE) }) }
        here = rows.select { |row| around.starts.any? { reached.fetch([line.path, _1], nil)&.include?(row.key) } }
        inside = rows.select { |row| row.decision.path == line.path && line.line.between?(row.decision.line, row.last) && row.decision.body != BODIES.last }
        passed, taken = line.message.match(REFUSED)&.captures
        # The body itself asks more of the value than every run does.
        beyond = inside.select { asked.call(_1, passed || line.message) }
        if !beyond.empty?
          extra = line.message[MISSING, 1]
          beyond.each { |row| looser[row] = !extra.nil? && everyone.call(extra) && looser.fetch(row, "object") == "object" && row.decision.body != "object" ? "object" : "untyped" }
        elsif passed && taken && !line.gone
          named = rows.select { asked.call(_1, taken) }
          next named.each { found[_1] ||= "the checker does not say what the call at #{place} reaches" } if (named & here).empty?

          sure = !line.plain && !around.guarded && !line.path.match?(TESTS) && around.starts.none? { doubted.include?([line.path, _1]) } &&
                 around.settled? { |call| reaches.call(call, ->(key) { key == NEW || own.call(key[/\A::([\w:]+)[#.]/, 1].to_s) }) } &&
                 (named & here).all? { !_1.later && refuses?(_1, passed.to_s, may) }
          (named & here).each { found[_1] ||= "the value passed at #{place} may have what the body asks for, though its type does not show it" } unless sure
        elsif !inside.empty?
          inside.each { looser[_1] = "untyped" }
        else
          near = here.empty? ? rows : here
          near.each { found[_1] ||= "the checker reads #{place} in another way with it" }
        end
      end
      [found, looser]
    end

    # The rows to ask the checker about next, and the decisions on those that
    # it took away.
    # @rbs rows: Array[Row]
    # @rbs gone: Hash[Row, String] -- what refuted gives
    # @rbs looser: Hash[Row, String]
    #: (Array[Row], Hash[Row, String], Hash[Row, String]) -> [Array[Row], Array[Decision]]
    def self.settle(rows, gone, looser)
      left = rows.filter_map do |row|
        next if gone.key?(row)

        looser.key?(row) ? row.with(decision: row.decision.with(body: looser.fetch(row))) : row
      end
      [left, gone.map { |row, why| row.decision.with(asks: [], passes: [], body: BODIES.fetch(0), reason: why) }]
    end

    # Ruby's own new, as the checker names it for a class with no other.
    NEW = "::BasicObject.new" #: String

    # Ruby's own collections, numbers, and every object, and a relation, as
    # the checker names the method that a call reaches. A block that one of
    # their iterators takes hands on what it raises.
    CORE = /\A::(?:Array|Hash|Set|Struct|Range|Enumerable|Enumerator(?:::Lazy)?|Integer|Float|Numeric|Kernel|Object|ActiveRecord::(?:Relation|Batches|Delegation))#|::ActiveRecord_\w+#/ #: Regexp

    # Whether every value of the type, which the checker refuses, surely
    # makes the body raise ahead of anything else. The checker does not say
    # which method is missing. For nil, true, and false it is known what
    # they answer. For one class, the body has to ask for every method of
    # the interface first, so the missing one is among them, and the value
    # may have none of them by another way (may). In a union with a class,
    # the checker may refuse for another arm.
    # @rbs row: Row
    # @rbs type: String -- as the checker prints it
    # @rbs may: ^(String arm, String name) -> bool
    #: (Row, String, ^(String, String) -> bool) -> bool
    def self.refuses?(row, type, may)
      arms = Results.arms(type)
      return arms.all? { |arm| row.first.any? { |name| !may.call(arm, name) } } if arms.all? { VALUES.include?(_1) }

      asks = row.decision.asks
      arms.one? && (asks - row.first).empty? && asks.none? { may.call(arms.first.to_s, _1) }
    end

    # What stands around a place that the checker refuses.
    class Around
      # The values that are what their type says wherever they stand.
      LITERALS = [Prism::FalseNode, Prism::FloatNode, Prism::InstanceVariableReadNode, Prism::IntegerNode, Prism::NilNode, Prism::SelfNode,
                  Prism::StringNode, Prism::SymbolNode, Prism::TrueNode].freeze #: Array[singleton(Prism::Node)]

      # The lines where the calls around the place start.
      attr_reader :starts #: Array[Integer]
      # Whether code around it may take an exception, since a call that
      # raises there may be meant: a rescue, an ensure that may leave, or a
      # block of anything but Ruby's own iterators.
      attr_reader :guarded #: bool

      # @rbs @value: Prism::node?
      # @rbs @scope: Prism::node

      # The checker counts a column in characters. The block says whether a
      # call with a block is one of Ruby's own iterators.
      # @rbs text: String?
      # @rbs line: Integer
      # @rbs column: Integer
      # @rbs &plain: (Prism::CallNode) -> bool
      #: (String?, Integer, Integer) { (Prism::CallNode) -> bool } -> Around
      def self.of(text, line, column, &plain) = new(Prism.parse(text.to_s).value, line, column, &plain)

      # @rbs tree: Prism::node
      # @rbs line: Integer
      # @rbs column: Integer
      # @rbs &plain: (Prism::CallNode) -> bool
      #: (Prism::node, Integer, Integer) { (Prism::CallNode) -> bool } -> void
      def initialize(tree, line, column, &plain)
        @starts = [] #: Array[Integer]
        @guarded = false
        @scope = tree
        @value = nil
        place = [line, column] #: [Integer, Integer]
        queue = [tree] #: Array[Prism::node]
        while (node = queue.pop)
          location = node.location
          next if (place <=> [location.start_line, location.start_character_column]).to_i.negative?
          next if (place <=> [location.end_line, location.end_character_column]).to_i.positive?

          case node
          when Prism::CallNode
            @starts << location.start_line
            block = node.block&.location
            @guarded ||= !block.nil? && line.between?(block.start_line, block.end_line) && !plain.call(node)
          when Prism::LambdaNode then @guarded = true
          when Prism::SuperNode, Prism::ForwardingSuperNode then @starts << location.start_line
          when Prism::BeginNode then @guarded ||= !node.rescue_clause.nil? || Needs.escapes?(node.ensure_clause)
          when Prism::RescueModifierNode then @guarded = true
          when Prism::DefNode then @scope = node
          when Prism::ArgumentsNode then @value ||= argument(node, place)
          end
          queue.concat(node.compact_child_nodes)
        end
        @starts << line if @starts.empty?
        @starts.uniq!
      end

      # Whether the value passed at the place is what the checker says. It
      # keeps the type that an element of a list or a hash was written with,
      # though another may stand there now, so only a literal, a call that
      # reaches the app's own methods (the block says so), and a local that
      # holds nothing else count.
      # @rbs &own: (Prism::CallNode) -> bool
      #: () { (Prism::CallNode) -> bool } -> bool
      def settled?(&own)
        value = @value
        !value.nil? && value?(value, [], &own)
      end

      private

      # @rbs node: Prism::ArgumentsNode
      # @rbs place: [Integer, Integer]
      #: (Prism::ArgumentsNode, [Integer, Integer]) -> Prism::node?
      def argument(node, place)
        node.arguments.each do |each|
          return each if !each.is_a?(Prism::KeywordHashNode) && starts?(each, place)
          next unless each.is_a?(Prism::KeywordHashNode)

          each.elements.each { |pair| return pair.value if pair.is_a?(Prism::AssocNode) && (starts?(pair, place) || starts?(pair.value, place)) }
        end
        nil
      end

      # @rbs node: Prism::node
      # @rbs place: [Integer, Integer]
      #: (Prism::node, [Integer, Integer]) -> bool
      def starts?(node, place) = [node.location.start_line, node.location.start_character_column] == place

      # @rbs node: Prism::node
      # @rbs seen: Array[Symbol] -- the locals on the way
      # @rbs &own: (Prism::CallNode) -> bool
      #: (Prism::node, Array[Symbol]) { (Prism::CallNode) -> bool } -> bool
      def value?(node, seen, &own)
        case node
        when *LITERALS then true
        when Prism::ImplicitNode then value?(node.value, seen, &own)
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.size == 1 && value?(body.body.fetch(0), seen, &own)
        when Prism::CallNode then own.call(node)
        when Prism::LocalVariableReadNode
          return false if seen.include?(node.name)

          writes = writes(node.name)
          writes.none?(&:nil?) && writes.compact.all? { value?(_1, seen + [node.name], &own) }
        else false
        end
      end

      # The values that the def writes to a local, nil for one that the text
      # does not show, as a block's parameter. Its own parameters have the
      # type that its callers give them.
      # @rbs name: Symbol
      #: (Symbol) -> Array[Prism::node?]
      def writes(name)
        found = [] #: Array[Prism::node?]
        scope = @scope
        queue = (scope.is_a?(Prism::DefNode) ? [scope.body].compact : [scope]) #: Array[Prism::node]
        while (node = queue.pop)
          queue.concat(node.compact_child_nodes)
          case node
          when Prism::LocalVariableWriteNode then found << node.value if node.name == name
          when Prism::LocalVariableReadNode then nil
          else found << nil if node.respond_to?(:name) && (_ = node).name == name && node.class.name.to_s.match?(/LocalVariable|Parameter/)
          end
        end
        found
      end
    end

    # The files that call a method to see what it does, where a line that
    # surely raises is there on purpose.
    TESTS = %r{(?:\A|/)(?:test|spec|features)/|_(?:test|spec)\.rb\z} #: Regexp
  end
end
