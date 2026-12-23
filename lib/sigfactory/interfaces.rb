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
  # value is, each of its methods returns untyped, and the body reads the
  # parameter as untyped, as it did before (opened). So no value gains a
  # type from one, and none is given while the rounds decide types.
  #
  # The callers then have the last word. A line that the checker refuses
  # with the interfaces and not without them stays only where the value
  # surely has not the methods; any other takes the interface away
  # (refuted).
  module Interfaces
    # The module that holds the interfaces in RBS alone.
    NAMESPACE = "Sigfactory" #: String
    PREFIX = "_Needs_" #: String

    # What was decided for one parameter of a method ("self.x" for a class
    # method). asks holds the names of the methods it needs, and passes the
    # values the body takes beside them ("nil", "false"). A parameter with
    # no interface has an empty asks and the reason. path and line say where
    # the def is, and opened that the body reads the parameter as untyped.
    Decision = Data.define(
      :owner, #: String
      :method, #: String
      :parameter, #: String
      :asks, #: Array[String]
      :passes, #: Array[String]
      :path, #: String
      :line, #: Integer
      :opened, #: bool
      :reason #: String?
    )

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
      name = "(#{name} | false)" if decision.passes.include?("false")
      decision.passes.include?("nil") ? "#{name}?" : name
    end

    # The RBS file of the interfaces, nil where there is none. `(?)` takes
    # any arguments and any block: what the body passes is not claimed.
    # @rbs names: Hash[Array[String], String]
    #: (Hash[Array[String], String]) -> String?
    def self.declarations(names)
      return nil if names.empty?

      body = names.sort_by(&:last).map do |asks, name|
        "  interface #{name}\n#{asks.map { "    def #{spell(_1)}: (?) -> untyped\n" }.join}  end\n"
      end
      "module #{NAMESPACE}\n#{body.join("\n")}end\n"
    end

    # @rbs name: String
    #: (String) -> String
    def self.spell(name) = name.match?(/\A[A-Za-z_]\w*[?!=]?\z/) && !%w[self self? self!].include?(name) ? name : "`#{name}`"

    # The parameters to read as untyped, by path and by the line of their
    # def, as Project#opened_at takes them.
    # @rbs decisions: Array[Decision]
    #: (Array[Decision]) -> Hash[String, Hash[Integer, Array[String]]]
    def self.places(decisions)
      found = {} #: Hash[String, Hash[Integer, Array[String]]]
      decisions.each { |each| ((found[each.path] ||= {})[each.line] ||= []) << each.parameter if each.opened && !each.asks.empty? }
      found
    end

    # The text with each named parameter written over itself, untyped, on the
    # line where the def's head ends: `_ = x` is untyped for the checker
    # whatever x is. No line moves, and no column of the code does.
    # @rbs text: String
    # @rbs lines: Hash[Integer, Array[String]] -- the parameters by the line of their def
    #: (String, Hash[Integer, Array[String]]) -> String
    def self.opened(text, lines)
      result = Prism.parse(text)
      return text unless result.success?

      places = [] #: Array[[Integer, String]]
      queue = [result.value] #: Array[Prism::node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        names = lines[node.location.start_line] or next
        rooms(node, text)&.each { |place| places << [place, names.map { "; #{_1} = (_ = #{_1})" }.join] }
      end
      bytes = text.b
      places.sort_by { -_1.first }.each { |place, written| bytes.insert(place, written.b) }
      bytes.force_encoding(text.encoding)
    end

    # Where a statement can follow the head of a def, and of each rescue and
    # ensure of the def itself, and move no code: the end of the head, when
    # nothing but a comment is left on its line. The checker reads a rescue
    # with the types from before the body. nil where one has no such room.
    # @rbs node: Prism::DefNode
    # @rbs text: String
    #: (Prism::DefNode, String) -> Array[Integer]?
    def self.rooms(node, text)
      parameters = node.parameters
      return nil if parameters.nil? || node.end_keyword_loc.nil?

      heads = [node.rparen_loc || parameters.location]
      body = node.body
      if body.is_a?(Prism::BeginNode) && body.begin_keyword_loc.nil?
        clause = body.rescue_clause
        while clause
          return nil if clause.then_keyword_loc

          heads << (clause.reference || clause.exceptions.last)&.location.then { _1 || clause.keyword_loc }
          clause = clause.subsequent
        end
        heads << body.ensure_clause.ensure_keyword_loc if body.ensure_clause
      end
      places = heads.map(&:end_offset)
      bytes = text.b
      places if places.all? { bytes.match?(/\G[ \t]*(?:#[^\n]*)?\r?(?:\n|\z)/n, _1) }
    end

    # The calls as they are with no interface: one on a value known only by
    # what is asked of it names no method of the app, and a value of such a
    # type is untyped to whoever takes it. A body with no room to read its
    # parameter as untyped holds such calls.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[Parameters::Call]
    def self.unsettled(calls)
      mark = "::#{NAMESPACE}::#{PREFIX}"
      plain = ->(type) { type.include?(mark) ? "untyped" : type } #: ^(String) -> String
      calls.map do |call|
        next call unless [call.receiver_type, *call.reached, *call.arguments.map(&:last), *call.keywords.values].any? { _1.to_s.include?(mark) }

        call = call.with(kind: "untyped", receiver_type: "untyped", reached: []) if call.reached.any? { _1.start_with?(mark) }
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

    # A call of new runs initialize with the same arguments, where the
    # class has Ruby's own new.
    # @rbs key: String
    # @rbs makes: Set[String]
    #: (String, Set[String]) -> String
    def self.built(key, makes) = key.end_with?(".new") && makes.include?(key.delete_suffix(".new")) ? "#{key.delete_suffix(".new")}#initialize" : key

    # The parameters that every run of the body asks for something, before
    # the callers are asked, and each other parameter with its reason.
    # @rbs needs: Needs
    # @rbs texts: Hash[String, String]
    # @rbs known: Known
    #: (Needs, Hash[String, String], Known) -> [Array[Row], Array[Decision]]
    def self.candidates(needs, texts, known)
      rows = [] #: Array[Row]
      refused = [] #: Array[Decision]
      known.families.each do |key, family|
        definition = needs.methods[key]&.last or next
        owner, side, name = key.partition(/[.#]/)
        method = side == "." ? "self.#{name}" : name
        location = definition.node.location
        Needs.places(definition.node).each do |place, parameter|
          next if known.typed.include?([owner, method, parameter.to_s])

          decision = Decision.new(owner:, method:, parameter: parameter.to_s, asks: [], passes: [], path: definition.path, line: location.start_line,
                                  opened: !rooms(definition.node, texts.fetch(definition.path)).nil?, reason: known.open[key])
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
    # `def row.name`, or gives a name it does not show, or gives the name to
    # a module or a refinement, which may go into any object. A prepend and
    # a load of a computed path give no name that no other text holds.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> (^(String) -> bool)
    def self.loose(texts)
      open = Redefined.definitions(texts).select { |each| each.owners.nil? && !(each.names.nil? && each.label.start_with?("prepend", "load of a computed path")) }
      return ->(_) { true } if open.any? { _1.names.nil? }

      mixed = mixed_names(texts)
      ->(name) { mixed.include?(name) || open.any? { ClosedWorld.gives?(_1, name) } }
    end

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
    # them, or the other way round (gone).
    Line = Data.define(
      :path, #: String
      :line, #: Integer
      :column, #: Integer
      :message, #: String
      :gone #: bool
    )

    # The rows that the lines take away, each with the reason. A line stays,
    # and its rows with it, only where it says that a call passes a value
    # that surely has not a method which the body calls on it first.
    # @rbs rows: Array[Row]
    # @rbs lines: Array[Line]
    # @rbs calls: Array[Parameters::Call]
    # @rbs doubted: Set[[String, Integer]]
    # @rbs texts: Hash[String, String]
    # @rbs makes: Set[String]
    # @rbs may: ^(String arm, String name) -> bool -- whether a value of the arm may answer the name in a way that no signature shows
    #: (Array[Row], Array[Line], calls: Array[Parameters::Call], doubted: Set[[String, Integer]], texts: Hash[String, String], makes: Set[String], may: ^(String, String) -> bool) -> Hash[Row, String]
    def self.refuted(rows, lines, calls:, doubted:, texts:, makes:, may:)
      return {} if lines.empty?

      names = names(rows.map(&:decision))
      # An iterator that the app writes too may do anything with its block.
      plain = Parameters::ITERATORS.reject { |name| texts.each_value.any? { _1.match?(/\bdef\s+(?:\w+\.)?#{Regexp.escape(name)}(?![\w!?])/) } }
      reached = calls.group_by { [_1.path, _1.line] }.transform_values { |group| group.flat_map(&:reached).map { built(_1, makes) }.to_set }
      found = {} #: Hash[Row, String]
      lines.each do |line|
        place = "#{line.path}:#{line.line}"
        starts, guarded = around(texts[line.path], line.line, line.column, plain)
        here = rows.select { |row| starts.any? { reached.fetch([line.path, _1], nil)&.include?(row.key) } }
        passed, taken = line.message.match(REFUSED)&.captures
        if passed && taken && !line.gone
          named = rows.select { taken.match?(/::#{names.fetch(_1.decision.asks)}(?!\w)/) }
          next named.each { found[_1] ||= "the checker does not say what the call at #{place} reaches" } if (named & here).empty?

          sure = !guarded && !line.path.match?(TESTS) && starts.none? { doubted.include?([line.path, _1]) } && (named & here).all? { !_1.later && refuses?(_1, passed.to_s, may) }
          (named & here).each { found[_1] ||= "the value passed at #{place} may have what the body asks for, though its type does not show it" } unless sure
        else
          inside = rows.select { |row| row.decision.path == line.path && line.line.between?(row.decision.line, row.last) }
          near = here | inside
          near = rows if near.empty?
          near.each { found[_1] ||= "the checker reads #{place} in another way with it" }
        end
      end
      found
    end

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

    # The lines where the calls around a place start, and whether code
    # around it may take an exception, since a call that raises there may be
    # meant: a rescue, an ensure that may leave, or a block of anything but
    # Ruby's own iterators. The checker counts a column in characters.
    # @rbs text: String?
    # @rbs line: Integer
    # @rbs column: Integer
    # @rbs plain: Array[String] -- the iterators
    #: (String?, Integer, Integer, Array[String]) -> [Array[Integer], bool]
    def self.around(text, line, column, plain)
      return [[line], true] unless text

      starts = [] #: Array[Integer]
      guarded = false
      queue = [Prism.parse(text).value] #: Array[Prism::node]
      while (node = queue.pop)
        location = node.location
        next if ([line, column] <=> [location.start_line, location.start_character_column]).to_i.negative?
        next if ([line, column] <=> [location.end_line, location.end_character_column]).to_i.positive?

        case node
        when Prism::CallNode
          starts << location.start_line
          block = node.block&.location
          guarded ||= !block.nil? && line.between?(block.start_line, block.end_line) && !plain.include?(node.name.to_s)
        when Prism::LambdaNode then guarded = true
        when Prism::SuperNode, Prism::ForwardingSuperNode then starts << location.start_line
        when Prism::BeginNode then guarded ||= !node.rescue_clause.nil? || Needs.escapes?(node.ensure_clause)
        when Prism::RescueModifierNode then guarded = true
        end
        queue.concat(node.compact_child_nodes)
      end
      [starts.uniq, guarded]
    end

    # The files that call a method to see what it does, where a line that
    # surely raises is there on purpose.
    TESTS = %r{(?:\A|/)(?:test|spec|features)/|_(?:test|spec)\.rb\z} #: Regexp
  end
end
