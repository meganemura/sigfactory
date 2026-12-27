# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "any_value"
require_relative "closed_world"
require_relative "interface_flags"
require_relative "needs"
require_relative "parameters"
require_relative "results"
require_relative "trees"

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
  #
  # A library may raise for a value that is no object of a class, as Active
  # Record does for the target of a belongs_to (AssociationWrites). What
  # such a body asks for is the class, by its name ("::User") among the
  # methods of an interface. That is a claim about the callers too, and it
  # holds of every value that a call comes back from.
  module Interfaces
    # The module that holds the interfaces in RBS alone.
    NAMESPACE = "Sigfactory" #: String
    PREFIX = "_Needs_" #: String

    # What a body asks of a parameter where another one, the flag, is known to
    # be true ("true") or to be false or nil ("false"), as in `person.title if
    # detail`. omitted says that a call without the flag is such a one. An
    # empty asks says nothing of the value.
    Given = Data.define(
      :flag, #: String
      :truth, #: String
      :omitted, #: bool
      :asks, #: Array[String]
      :passes #: Array[String]
    )

    # What was decided for one parameter of a method ("self.x" for a class
    # method). asks holds the names of the methods it needs, and of the
    # class that a library raises without (taken), and passes the
    # values the body takes beside them ("nil", "false"). A parameter with
    # no interface has an empty asks and the reason. body says how the body
    # reads it (BODIES). given is empty, or says what the body asks where a
    # flag is true and where it is not; asks then holds both, for a flag
    # that a call does not settle. block says that the method takes a block.
    # path and line say where the def is. kept says that no run of the method
    # asks: an initialize keeps the value, and a public method of the object
    # asks for it on every run (Stored). The call itself takes a value without
    # the methods, so no caller is ever refused for such a one.
    Decision = Data.define(
      :owner, #: String
      :method, #: String
      :parameter, #: String
      :asks, #: Array[String]
      :passes, #: Array[String]
      :body, #: String
      :given, #: Array[Given]
      :block, #: bool
      :path, #: String
      :line, #: Integer
      :reason, #: String?
      :kept #: bool
    )

    # A parameter that is counted with an interface alone, as `sigfactory
    # untyped` lists it: the type it has, and why no class is known.
    Alone = Data.define(
      :owner, #: String
      :subject, #: String
      :interface, #: String
      :reason #: String
    )

    # The reason of a parameter that no type is missing for (AnyValue), and
    # what stands for its type, `top`, among what a body asks. Beside it are
    # the methods that some way through the body calls and every object
    # answers, as `to_s`: a BasicObject lacks them, and a checker lets nothing
    # be called on `top`, so such a parameter has their interface.
    ANY = "it takes any value: the body asks nothing of it that some object lacks" #: String
    TOP = "=top" #: String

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
    # place is the parameter's, as Needs has it. flag is the place of the
    # flag of its given, cases what is first by the flag's truth, and always
    # the row without a flag, nil where not every way asks for something.
    Row = Data.define(
      :decision, #: Decision
      :key, #: String
      :last, #: Integer
      :first, #: Array[String]
      :later, #: bool
      :place, #: Needs::place
      :flag, #: Needs::place?
      :cases, #: Hash[String, Array[String]]
      :always #: Row?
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
              "&" => "and", "|" => "or", "^" => "xor", "~" => "invert", "=~" => "match", "+@" => "positive", "-@" => "negative",
              "==" => "equal", "!=" => "differ", "===" => "cover", "!" => "not", "!~" => "miss" }.freeze #: Hash[String, String]

    # How many methods the name of an interface spells.
    SPELLED = 4 #: Integer

    # The types whose few values are known.
    VALUES = %w[nil bool true false].freeze #: Array[String]

    # The checker's words for an argument that a parameter does not take.
    REFUSED = /\ACannot pass a value of type `(.+)` as an argument of type `(.+)`/ #: Regexp

    # Its words for a method that a value has not.
    MISSING = /\AType `.+` does not have method `(.+)`/ #: Regexp

    # Its words for a call that no overload takes, which name no argument.
    UNFIT = /\ACannot find compatible overloading of method `(.+?)` of type / #: Regexp

    # The interface that each set of methods gets. Two sets that would be
    # spelled alike are told apart by a number.
    #
    # held are the interfaces that a signature of the app's own names, which
    # someone copied from a line that sigfactory showed or wrote. Each keeps
    # its name and its methods, also where no parameter asks for them any
    # more, since the copied line would mean another thing or nothing.
    # @rbs decisions: Array[Decision]
    # @rbs held: Hash[Array[String], String]
    #: (Array[Decision], ?Hash[Array[String], String]) -> Hash[Array[String], String]
    def self.names(decisions, held = {})
      taken = {} #: Hash[String, Integer]
      ways = decisions.flat_map { |each| [each.asks, *each.given.map(&:asks)] }
      # A library that takes a class or what answers one method has no name
      # for the second, so its row uses the one that is given here.
      single = ways.flatten.flat_map { |ask| ask.scan(/::#{NAMESPACE}::#{PREFIX}([a-z]\w*)/).map { |found| [found.fetch(0).to_s] } }
      asked = (ways.map { _1 - taken(_1) } + single).reject(&:empty?).uniq
      made = (asked - held.keys).sort.to_h do |asks|
        words = asks.first(SPELLED).map { word(_1) }
        words << "#{asks.size - SPELLED}_more" if asks.size > SPELLED
        spelled = "#{PREFIX}#{words.join("_and_")}"
        name = "" #: String
        while name.empty? || held.value?(name)
          count = taken[spelled] = taken.fetch(spelled, 0) + 1
          name = count == 1 ? spelled : "#{spelled}_#{count}"
        end
        [asks, name]
      end
      held.merge(made)
    end

    # The types among what a parameter is asked for: the classes that a
    # library raises without, and the types of the places it is handed on to
    # (wanted?). Every other name is one of a method.
    # @rbs asks: Array[String]
    #: (Array[String]) -> Array[String]
    def self.taken(asks) = asks.select { _1.start_with?("::") || wanted?(_1) }

    # Whether an ask is the type of a place that the body hands the value on
    # to (PassedOn). `==` and its like are names of methods.
    # @rbs ask: String
    #: (String) -> bool
    def self.wanted?(ask) = Needs.wanted?(ask)

    # What the bodies ask, as a signature may say it to the callers: a list,
    # a hash, or a string of a caller's may be filled or changed before the
    # value reaches the place, and it stays what it is. So the type of a
    # place says what such a value holds only where nothing runs ahead of
    # the place.
    # @rbs value: Hash[String, bool]
    #: (Hash[String, bool]) -> Hash[String, bool]
    def self.standing(value)
      value.to_h { |name, first| wanted?(name) ? [first ? name : "#{Needs::WANTED}#{opened(name.delete_prefix(Needs::WANTED))}", false] : [name, first] }
    end

    # A type with nothing said of what a value of it holds. A range never
    # changes.
    # @rbs type: String
    #: (String) -> String
    def self.opened(type)
      arms = Results.arms(type).map do |arm|
        case arm
        when /\A"/ then "::String"
        when /\A\[/ then "::Array[untyped]"
        when /\A::Range\[/ then arm
        else arm.gsub(Results::HELD) { |held| "[#{Results.arms_of_arguments(held).map { "untyped" }.join(", ")}]" }
        end
      end
      arms.uniq.join(" | ")
    end

    # Such an ask as RBS writes it.
    # @rbs ask: String
    #: (String) -> String
    def self.written(ask)
      type = wanted?(ask) ? ask.delete_prefix(Needs::WANTED) : ask
      type.match?(/ [|&] /) ? "(#{type})" : type
    end

    # Whether a library says the class of the parameter at every call. Such
    # a parameter is counted with a class, one that has the type of the
    # places it is handed on to on its own (handed_on?), and any other one
    # that has asks with an interface alone. So is one that a library takes
    # by an interface of its own, as `::String | ::_ToStr` does.
    # @rbs decision: Decision
    #: (Decision) -> bool
    def self.taken?(decision) = at_every_call?(decision) && ways(decision).all? { |asks| taken(asks).any? { !wanted?(_1) && classes?(_1) } }

    # @rbs decision: Decision
    #: (Decision) -> bool
    def self.handed_on?(decision) = at_every_call?(decision) && !taken?(decision) && ways(decision).all? { |asks| taken(asks).any? { wanted?(_1) || classes?(_1) } }

    # Every parameter that is counted with an interface alone. One that takes
    # a type with a flag and another without has both. The reason says why no
    # class is known, without the end that calls the parameter untyped.
    # @rbs decisions: Results::Decisions
    # @rbs held: Hash[Array[String], String] -- see names
    #: (Results::Decisions, Hash[Array[String], String]) -> Array[Alone]
    def self.alone(decisions, held)
      names = names(decisions.interfaces, held)
      reasons = decisions.parameters.to_h { [[_1.owner, _1.method, _1.parameter], _1.reason] } #: Hash[[String, String, String], String?]
      decisions.interfaces.filter_map do |decision|
        next if !at_every_call?(decision) || taken?(decision) || handed_on?(decision)

        reason = reasons.fetch([decision.owner, decision.method, decision.parameter], nil) or next
        types = ways(decision).filter_map { spelled(_1, decision.passes, decision.body, names) }.uniq
        Alone.new(owner: decision.owner.delete_prefix("::"), subject: "parameter #{decision.parameter} of method #{decision.method}", interface: types.join(" or "), reason: reason.sub(/, so sigfactory leaves (?:it|its parameters) untyped\z/, ""))
      end.sort_by { [_1.owner, _1.subject] }
    end

    # Whether a type names classes and no interface.
    # @rbs type: String
    #: (String) -> bool
    def self.classes?(type) = !type.match?(/::_[A-Z]/)

    # @rbs decision: Decision
    #: (Decision) -> Array[Array[String]]
    def self.ways(decision) = decision.given.empty? ? [decision.asks] : decision.given.map(&:asks)

    # What stands in the checker's words for the type of a parameter: the
    # name of its interface, or of its class where it has no interface.
    # @rbs asks: Array[String]
    # @rbs names: Hash[Array[String], String]
    #: (Array[String], Hash[Array[String], String]) -> Regexp
    def self.mark(asks, names)
      name = names.fetch(asks - taken(asks)) { taken(asks).fetch(0).delete_prefix(Needs::WANTED) }
      name = "::#{name}" if name.start_with?(PREFIX)
      /#{"(?<!\\w)" unless name.start_with?("::")}#{Regexp.escape(name)}(?!\w|::\w)/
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
    def self.type(decision, names) = spelled(decision.asks, decision.passes, decision.body, names)

    # Whether a checker holds every call to an interface. A parameter that
    # is asked for something only where a flag is true takes any value at the
    # other calls. And the overload for the body takes any value beside a
    # block that gives an untyped value, which means something where the
    # method takes a block. Such a parameter has its interface, and is
    # counted with those that have no type.
    # @rbs decision: Decision
    #: (Decision) -> bool
    def self.at_every_call?(decision) = decision.asks.any? && !top?(decision) && decision.given.none? { _1.asks.empty? } && !(decision.block && decision.body == BODIES.last)

    # Whether the text of a def takes a block, or hands its own on.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.takes_block?(node)
      queue = [node.parameters, node.body].compact #: Array[Prism::node]
      while (current = queue.pop)
        case current
        when Prism::BlockParameterNode, Prism::ForwardingParameterNode, Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode then return true
        when Prism::CallNode then return true if current.name == :block_given? && current.receiver.nil?
        when Prism::DefNode then next
        end
        queue.concat(current.compact_child_nodes)
      end
      false
    end

    # Whether a parameter takes any value. It is counted on its own, neither
    # with the ones that have a type nor with the ones that nothing is known
    # of.
    # @rbs decision: Decision
    #: (Decision) -> bool
    def self.any?(decision) = decision.reason == ANY || top?(decision)

    # Whether a type is written for it: `top`, or the interface of the
    # methods that every object answers. It stays untyped where the checker
    # reads a caller in another way with it.
    # @rbs decision: Decision
    #: (Decision) -> bool
    def self.top?(decision) = decision.asks.include?(TOP)

    # @rbs asks: Array[String]
    # @rbs passes: Array[String]
    # @rbs body: String
    # @rbs names: Hash[Array[String], String]
    #: (Array[String], Array[String], String, Hash[Array[String], String]) -> String?
    def self.spelled(asks, passes, body, names)
      return nil if asks.empty?

      asks -= [TOP] if asks.size > 1
      classes = taken(asks)
      parts = classes.map { written(_1) } + (asks == classes ? [] : ["::#{NAMESPACE}::#{names.fetch(asks - classes)}"])
      parts << "::Object" if body == "object" && classes.empty?
      name = parts.one? ? parts.fetch(0) : "(#{parts.join(" & ")})"
      name = "(#{name} | false)" if passes.include?("false")
      passes.include?("nil") ? "#{name}?" : name
    end

    # One overload of a method: the types of its parameters by name, those of
    # no interface left out, the flag that a call has to pass for it, if any,
    # and whether it is there for the body alone.
    Overload = Data.define(
      :types, #: Hash[String, String]
      :passed, #: String?
      :alone #: bool
    )

    # The types a flag has in the overloads that say what it asks. A value of
    # any other class is true in a test, and the overload for any flag takes
    # it.
    FLAGS = { "false" => "(false | nil)", "true" => "true" }.freeze #: Hash[String, String]

    # The overloads of a method whose decisions need more than one, in the
    # order a checker tries them; none where one signature says it all.
    # @rbs decisions: Array[Decision] -- those of one method
    # @rbs names: Hash[Array[String], String]
    #: (Array[Decision], Hash[Array[String], String]) -> Array[Overload]
    def self.overloads(decisions, names)
      full = decisions.filter_map { |each| (type = type(each, names)) && [each.parameter, type] }.to_h #: Hash[String, String]
      told = FLAGS.filter_map do |truth, written|
        given = decisions.to_h { |each| [each.parameter, each.given.find { _1.truth == truth }] }
        types = decisions.filter_map do |each|
          known = given[each.parameter]
          type = known ? spelled(known.asks, known.passes, each.body, names) : full[each.parameter]
          [each.parameter, type] if type
        end.to_h #: Hash[String, String]
        flag = given.each_value.find { !_1.nil? }
        Overload.new(types: types.merge(flag.flag => written), passed: (flag.flag unless flag.omitted), alone: false) if flag && types != full
      end
      all = told + [Overload.new(types: full, passed: nil, alone: false)]
      opened = decisions.select { _1.body == BODIES.last }.map(&:parameter).select { |name| all.all? { _1.types.key?(name) } }
      return all.size == 1 ? [] : all if opened.empty?

      # The checkers take the first of top and untyped for the two together,
      # so the overload for the body stands ahead of one that says top.
      alone = Overload.new(types: full.except(*opened), passed: nil, alone: true)
      decisions.any? { |each| [each.asks, *each.given.map(&:asks)].include?([TOP]) } ? [alone, *all] : [*all, alone]
    end

    # The RBS file of the interfaces, nil where there is none. `(?)` takes
    # any arguments and any block: what the body passes is not claimed.
    # @rbs names: Hash[Array[String], String]
    # @rbs opened: bool -- whether some method has the overload for its body
    #: (Hash[Array[String], String], opened: bool) -> String?
    def self.declarations(names, opened:)
      return nil if names.empty? && !opened

      body = names.sort_by(&:last).map do |asks, name|
        "  interface #{name}\n#{asks.map { "    def #{spell(_1)}: (?) -> untyped\n" }.join}  end\n"
      end
      body.unshift(BODY_ALONE) if opened
      "module #{NAMESPACE}\n#{body.join("\n")}end\n"
    end

    # @rbs name: String
    #: (String) -> String
    def self.spell(name) = name.match?(/\A[A-Za-z_]\w*[?!=]?\z/) && !%w[self self? self!].include?(name) ? name : "`#{name}`"

    # The class of a literal, by the name that the checkers give its node.
    LITERALS = { "int" => "::Integer", "float" => "::Float", "str" => "::String", "dstr" => "::String", "sym" => "::Symbol", "dsym" => "::Symbol" }.freeze #: Hash[String, String]

    # The calls as they are with no interface: one on a value known only by
    # what is asked of it names no method of the app, and a value of such a
    # type is untyped to whoever takes it. A literal keeps its own class: the
    # checker gives it the type of the parameter that it stands for.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[Parameters::Call]
    def self.unsettled(calls)
      mark = "::#{NAMESPACE}::#{PREFIX}"
      plain = ->(type) { type.include?(mark) ? "untyped" : type } #: ^(String) -> String
      calls.map do |call|
        if call.arguments.any? { |node, type| LITERALS.key?(node) && (type == "top" || type.include?(mark)) }
          call = call.with(arguments: call.arguments.map { |node, type| [node, type == "top" || type.include?(mark) ? LITERALS.fetch(node, type) : type] })
        end
        next call unless [call.receiver_type, *call.reached, *call.arguments.map(&:last), *call.keywords.values].any? { _1.to_s.include?(mark) }

        call = call.with(kind: "untyped", receiver_type: "untyped", reached: []) if call.receiver_type.to_s.include?(mark)
        call.with(receiver_type: call.receiver_type&.then(&plain), arguments: call.arguments.map { |node, type| [node, plain.call(type)] }, keywords: call.keywords.transform_values(&plain))
      end
    end

    # What a call surely reaches, as Needs asks it: every method that the
    # checker names for a call of the name on the line, and those that may
    # answer in its place. Nothing where a call of the line is not resolved,
    # where the checker does not follow the values on it (doubted), or where
    # the text does not settle what one of the methods runs. A call that no
    # value of the def decides (apart?) is as sure on a doubted line as on
    # any other, unless the doubt is about the call itself (moved).
    # @rbs calls: Array[Parameters::Call]
    # @rbs doubted: Set[[String, Integer]]
    # @rbs moved: Set[[String, Integer]] -- those of doubted where a call may reach another method, or its receiver be nil
    # @rbs known: Known
    #: (Array[Parameters::Call], Set[[String, Integer]], Set[[String, Integer]], Known) -> (^(String, Prism::CallNode) -> Array[String])
    def self.targets(calls, doubted, moved, known)
      placed = calls.group_by { [_1.path, _1.line, _1.name] }
      none = [] #: Array[String]
      lambda do |path, call|
        line = call.location.start_line
        name = call.name.to_s
        rows = placed.fetch([path, line, name], nil) || (name == "new" ? placed[[path, line, "initialize"]] : nil)
        next none if rows.nil? || rows.any? { _1.kind != "typed" || _1.reached.empty? }
        next none if doubted.include?([path, line]) && (moved.include?([path, line]) || !apart?(call.receiver))

        reached = rows.flat_map(&:reached).uniq.map { built(_1, known.makes) }
        reached |= reached.flat_map { known.families.fetch(_1, none) }
        reached.any? { known.open.key?(_1) } ? none : reached
      end
    end

    # Action View's `tag` with no name gives its builder, which answers any
    # name with an element, so no signature says what `tag.price_list` calls.
    TAG = "::ActionView::Helpers::TagHelper#tag" #: String
    TAG_BUILDER = "::ActionView::Helpers::TagHelper::TagBuilder" #: String

    # The public methods of the builder that are no element.
    BUILDERS_OWN = %w[attributes boolean_tag_option content_tag_string self_closing_tag_string tag_option tag_options tag_string].freeze #: Array[String]

    # What runs between such a call and the text of the element. Another one
    # of the app's may ask an attribute for more. The checker says which `tag`
    # it is.
    BUILDING = %i[tag_builder build_tag_values define_element define_void_element define_self_closing_element method_missing tag_string self_closing_tag_string content_tag_string tag_options
                  tag_option prefix_tag_option append_tag_option append_prefix_tag_option safe_join unwrapped_html_escape].freeze #: Array[Symbol]

    # The same as targets, with the element that a call on `tag` makes, where
    # the checker says that this `tag` is Action View's. A name that every
    # object answers is no element, and neither is any where a text of the app
    # names the builder or its class, since it may put another in its place.
    # Turbo has a builder of that name too, for its streams.
    # @rbs targets: ^(String, Prism::CallNode) -> Array[String]
    # @rbs texts: Hash[String, String] -- all of the app's code
    # @rbs everyone: ^(String) -> bool
    # @rbs definitions: Array[Redefined::Definition] -- those of all of the app's code
    # @rbs namespaces: Array[Facts::Namespace] -- the classes and modules of the booted app
    #: (^(String, Prism::CallNode) -> Array[String], Hash[String, String], ^(String) -> bool, Array[Redefined::Definition], Array[Facts::Namespace]) -> (^(String, Prism::CallNode) -> Array[String])
    def self.elements(targets, texts, everyone, definitions, namespaces)
      return targets if texts.each_value.any? { _1.match?(/(?<!Streams::)TagBuilder|tag_builder/) }

      builder = [TAG_BUILDER.delete_prefix("::"), "Object", "BasicObject"]
      replaced = replaced_on(builder, definitions, texts, namespaces)
      return targets if BUILDING.any?(&replaced)

      # A name such as "button" stands in many texts of an app that give no
      # object a method, so for an element only a definition counts.
      given = replaced_on(builder, definitions, {}, namespaces)
      objects = texts.each_value.flat_map { AssociationWrites.on_objects(_1) }.to_set #: Set[String?]

      lambda do |path, call|
        found = targets.call(path, call)
        tag = call.receiver
        next found unless found.empty? && tag.is_a?(Prism::CallNode) && tag.name == :tag && tag.receiver.nil? && tag.arguments.nil? && tag.block.nil?
        next found if BUILDERS_OWN.include?(call.name.to_s) || everyone.call(call.name.to_s) || targets.call(path, tag) != [TAG] || given.call(call.name) || objects.intersect?(Set[nil, call.name.to_s])

        ["#{TAG_BUILDER}##{call.name}"]
      end
    end

    # Whether no value that a def holds decides what a call on the receiver
    # reaches: it is self, a constant, or what a call on such a one gives
    # with no argument and no block, which has the type the signatures say.
    # @rbs receiver: Prism::node?
    #: (Prism::node?) -> bool
    def self.apart?(receiver)
      case receiver
      when nil, Prism::SelfNode, Prism::ConstantReadNode then true
      when Prism::ConstantPathNode then apart?(receiver.parent)
      when Prism::CallNode then receiver.arguments.nil? && receiver.block.nil? && apart?(receiver.receiver)
      else false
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

    # Whether the app may give a name of Ruby's or Rails' a method of its
    # own on any class: Needs reads what a `raise`, a `nil?`, or a `!` does
    # only where nothing does. That is a definition of the texts, a method
    # that the booted app holds on a class of its own, and a text that spells
    # the name where a call may take it, since a macro of any library may
    # make a method of it, as `config_accessor :raise` does.
    # @rbs definitions: Array[Redefined::Definition] -- those of all of the app's code
    # @rbs texts: Hash[String, String] -- all of the app's code
    # @rbs held: Set[String] -- the names of the methods on the classes of the booted app
    #: (Array[Redefined::Definition], Hash[String, String], Set[String]) -> (^(Symbol) -> bool)
    def self.replaced(definitions, texts, held)
      open = definitions.any? { _1.names.nil? && !_1.label.start_with?("prepend", "load of a computed path") }
      found = {} #: Hash[Symbol, bool]
      spelled = nil #: Set[String]?
      lambda do |name|
        found.fetch(name) do
          found[name] = open || held.include?(name.to_s) || definitions.any? { |each| ClosedWorld.gives?(each, name.to_s) } ||
                        (spelled ||= texts.each_value.flat_map { handed_on(_1) }.to_set).include?(name.to_s)
        end
      end
    end

    # The classes that an Array or a Hash is an object of, whatever the app
    # defines, and Symbol, whose to_proc a `&:name` over a list calls.
    LISTS = %w[Array Hash Symbol Object BasicObject].freeze #: Array[String]

    # The same as replaced, for a call on an Array or a Hash that Ruby made,
    # as a rest is. A method of any other class is none of its methods. One
    # of a module may be, since the app may mix the module in.
    # @rbs definitions: Array[Redefined::Definition] -- those of all of the app's code
    # @rbs texts: Hash[String, String] -- all of the app's code
    # @rbs namespaces: Array[Facts::Namespace] -- the classes and modules of the booted app
    #: (Array[Redefined::Definition], Hash[String, String], Array[Facts::Namespace]) -> (^(Symbol) -> bool)
    def self.replaced_on_lists(definitions, texts, namespaces) = replaced_on(LISTS, definitions, texts, namespaces)

    # What a hash, a list, their classes, and those above them are called.
    BUILT_IN = [*LISTS, "Class", "Module", "Kernel", "Enumerable"].to_set.freeze #: Set[String]

    # The methods whose block runs on an object that its text does not show.
    ELSEWHERE = %i[new class_eval module_eval instance_eval class_exec module_exec instance_exec].to_set.freeze #: Set[Symbol]

    # What a class of BUILT_IN is asked for an object by, or for a class by
    # its name, and the calls that only compare the one they are handed.
    MAKES = %i[new [] === == const_get const_defined?].to_set.freeze #: Set[Symbol]
    COMPARES_CLASS = %i[is_a? kind_of? instance_of? == assert_kind_of assert_instance_of assert_equal].to_set.freeze #: Set[Symbol]

    # The same as replaced, for a call on a hash that Ruby made or on its
    # class. A macro gives its method to the class whose body it stands in,
    # or to the constant it is called on, so a name counts only where that
    # may be a class that a hash is an object of: `Data.define(:name, :fetch)`
    # and `expect(io).to receive(:fetch)` say nothing of a hash.
    # @rbs definitions: Array[Redefined::Definition] -- those of all of the app's code
    # @rbs texts: Hash[String, String] -- all of the app's code
    # @rbs namespaces: Array[Facts::Namespace] -- the classes and modules of the booted app
    #: (Array[Redefined::Definition], Hash[String, String], Array[Facts::Namespace]) -> (^(Symbol) -> bool)
    def self.replaced_on_hashes(definitions, texts, namespaces)
      # What a module answers itself is no method of what mixes it in.
      own = namespaces.map { |each| BUILT_IN.include?(each.name) ? each : each.with(defined_methods: each.defined_methods.reject(&:singleton), generated_methods: each.generated_methods.reject(&:singleton)) }
      return replaced_on(BUILT_IN.to_a, definitions, texts, own) if texts.each_value.any? { hands_built_in?(_1) }

      given = nil #: Set[String]?
      others = replaced_on(BUILT_IN.to_a, definitions, {}, own)
      ->(name) { others.call(name) || (given ||= texts.each_value.flat_map { given_elsewhere(_1) }.to_set).include?(name.to_s) }
    end

    # Whether a text does more with a class of BUILT_IN than ask it for an
    # object or compare it. One that opens the class does.
    # @rbs text: String
    #: (String) -> bool
    def self.hands_built_in?(text)
      return false unless text.b.match?(/\b(?:#{BUILT_IN.to_a.join("|")})\b/n)

      queue = [[Trees.of(text).value, nil, nil]] #: Array[[Prism::node, Prism::node?, Prism::node?]]
      while (entry = queue.pop)
        node, parent, above = entry
        named = (node.is_a?(Prism::ConstantReadNode) || (node.is_a?(Prism::ConstantPathNode) && node.parent.nil?)) && BUILT_IN.include?(node.name.to_s)
        return true if named && !asked_of?(node, parent, above)

        node.compact_child_nodes.each { queue << [_1, node, parent] }
      end
      false
    end

    # @rbs node: Prism::node
    # @rbs parent: Prism::node?
    # @rbs above: Prism::node?
    #: (Prism::node, Prism::node?, Prism::node?) -> bool
    def self.asked_of?(node, parent, above)
      case parent
      when Prism::ClassNode then node.equal?(parent.superclass)
      when Prism::WhenNode, Prism::InNode, Prism::AlternationPatternNode then true
      when Prism::CallNode then node.equal?(parent.receiver) && MAKES.include?(parent.name)
      when Prism::ArgumentsNode then above.is_a?(Prism::CallNode) && (COMPARES_CLASS.include?(above.name) || (above.receiver.nil? && %i[include extend].include?(above.name)))
      else false
      end
    end

    # What RSpec gives a method to is the one object that `allow` or `expect`
    # is handed, so a hash that a text hands there is one it hands on.
    # @rbs receiver: Prism::node?
    #: (Prism::node?) -> bool
    def self.stubs?(receiver) = receiver.is_a?(Prism::CallNode) && receiver.receiver.nil? && %i[allow expect].include?(receiver.name)

    # The names that a text hands to a call on an object that it does not
    # show to be none of BUILT_IN.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.given_elsewhere(text)
      found = [] #: Array[String]
      queue = [[Trees.of(text).value, false]] #: Array[[Prism::node, bool]]
      while (entry = queue.pop)
        node, unseen = entry
        inside = unseen
        case node
        when Prism::CallNode
          receiver = node.receiver
          shown = receiver.nil? || receiver.is_a?(Prism::SelfNode) ? !unseen : receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode) || stubs?(receiver)
          arguments = node.arguments
          found.concat(names_handed(arguments)) unless shown || arguments.nil? || RUNS.include?(node.name) || node.attribute_write?
          inside ||= ELSEWHERE.include?(node.name) && node.block.is_a?(Prism::BlockNode)
        when Prism::ClassNode then inside = false
        when Prism::ModuleNode then inside = true
        when Prism::DefNode then inside = !(node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        when Prism::SingletonClassNode then inside ||= !node.expression.is_a?(Prism::SelfNode)
        end
        node.compact_child_nodes.each { queue << [_1, inside] }
      end
      found
    end

    # The same for an object of any of the classes.
    # @rbs classes: Array[String]
    # @rbs definitions: Array[Redefined::Definition] -- those of all of the app's code
    # @rbs texts: Hash[String, String] -- all of the app's code
    # @rbs namespaces: Array[Facts::Namespace] -- the classes and modules of the booted app
    #: (Array[String], Array[Redefined::Definition], Hash[String, String], Array[Facts::Namespace]) -> (^(Symbol) -> bool)
    def self.replaced_on(classes, definitions, texts, namespaces)
      apart = namespaces.select { _1.kind == "class" && !classes.include?(_1.name) }
      names = apart.to_set(&:name)
      held = (namespaces - apart).flat_map { [*_1.defined_methods, *_1.generated_methods] }.to_set(&:name)
      replaced(definitions.reject { |each| each.owners&.all? { |owner| names.include?(owner.delete_prefix("::")) } }, texts, held)
    end

    # The classes of Ruby whose `==` takes any object and asks it nothing.
    COMPARED = %w[::String ::Symbol ::Integer ::Float ::NilClass ::TrueClass ::FalseClass].freeze #: Array[String]

    # Whether a comparison is one of Ruby's or Active Record's, which give
    # false for an object of another class. A class of the app with a `==` of
    # its own may ask the other value for more, so with one nothing is said.
    # @rbs calls: Array[Parameters::Call]
    # @rbs models: Array[String] -- the app's models, as the checker names them
    # @rbs replaced: ^(Symbol) -> bool
    #: (Array[Parameters::Call], Array[String], ^(Symbol) -> bool) -> (^(String, Prism::CallNode) -> bool)
    def self.equals(calls, models, replaced)
      known = [*VALUES, *COMPARED, *models].to_set
      own = AnyValue::COMPARES.any?(&replaced)
      placed = calls.select { AnyValue::COMPARES.include?(_1.name.to_sym) }.group_by { [_1.path, _1.line, _1.name] }
      lambda do |path, call|
        rows = placed.fetch([path, call.location.start_line, call.name.to_s], nil)
        next false if own || rows.nil?

        rows.all? { |row| row.kind == "typed" && Results.arms(row.receiver_type.to_s).all? { |arm| known.include?(arm) || Results::LITERAL_CLASSES.any? { |form, _| arm.match?(form) } } }
      end
    end

    # Whether the checker knows a class for the receiver of a call, or for
    # its argument at a place. Two calls of one name on a line are not told
    # apart, so each of them has to have one.
    # @rbs calls: Array[Parameters::Call]
    # @rbs doubted: Set[[String, Integer]]
    #: (Array[Parameters::Call], Set[[String, Integer]]) -> (^(String, Prism::CallNode, Needs::place?) -> bool)
    def self.narrowed(calls, doubted)
      placed = calls.group_by { [_1.path, _1.line, _1.name] }
      lambda do |path, call, place|
        line = call.location.start_line
        rows = placed.fetch([path, line, call.name.to_s], nil)
        next false if rows.nil? || doubted.include?([path, line])

        rows.all? do |row|
          type = case place
                 when nil then row.receiver_type
                 when Integer then row.arguments[place]&.last
                 else row.keywords[place]
                 end
          row.kind == "typed" && !row.reached.empty? && !type.nil? && !type.match?(/\b(?:untyped|top)\b/)
        end
      end
    end

    # Whether a constant of the code is a class or a module of the app with
    # Ruby's own `===`. A text may write less of the name.
    # @rbs names: Array[String]
    # @rbs replaced: ^(Symbol) -> bool
    #: (Array[String], ^(Symbol) -> bool) -> (^(String) -> bool)
    def self.classes(names, replaced)
      own = replaced.call(:===) ? Set.new : names.flat_map { |name| name.delete_prefix("::").split("::").then { |parts| parts.each_index.map { parts.drop(_1).join("::") } } }.to_set #: Set[String]
      ->(name) { own.include?(name) }
    end

    # The calls that a symbol or a string names a method for, which run it
    # and make none.
    RUNS = %i[send public_send __send__ try try! respond_to? assert_predicate refute_predicate assert_not_predicate].freeze #: Array[Symbol]

    # The hooks of RSpec, which take the name of a scope: `before(:each)`.
    HOOKS = %i[before after around prepend_before append_before prepend_after append_after].freeze #: Array[Symbol]

    # The names that a text spells, as a symbol or a string, where a macro
    # may take one for a method to make. `&:name`, an argument of RUNS, the
    # value of a setting (`config.on_error = :raise`), the key of an
    # option that is true or false (`skip_before_action :a, raise: false`),
    # and what a hook of RSpec takes make none. A `before` of the app's own
    # that makes methods is a definition that Redefined sees.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.handed_on(text) = names_handed(Trees.of(text).value)

    # @rbs tree: Prism::node
    #: (Prism::node) -> Array[String]
    def self.names_handed(tree)
      found = [] #: Array[String]
      queue = [[tree, true]] #: Array[[Prism::node, bool]]
      while (entry = queue.pop)
        node, takes = entry
        spelled = Outline.spelled(node)
        if spelled
          found << spelled if takes
        else
          within = case node
                   when Prism::BlockArgumentNode, Prism::InterpolatedStringNode then false
                   when Prism::AssocNode then !node.value.is_a?(Prism::TrueNode) && !node.value.is_a?(Prism::FalseNode)
                   when Prism::CallNode then !RUNS.include?(node.name) && !node.attribute_write? && !(node.receiver.nil? && HOOKS.include?(node.name))
                   when Prism::ArgumentsNode then takes
                   else true
                   end
          node.compact_child_nodes.each { queue << [_1, within] }
        end
      end
      found
    end

    # Whether each Rollback that the texts name is raised in the block of a
    # transaction itself, where Needs reads it. Raised by a method that the
    # block calls, or in a lambda or another block there, it would leave the
    # transaction at a call that shows nothing.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.rolls_back_in_sight?(texts)
      texts.each_value.select { _1.include?(Needs::ROLLBACK) }.all? { rollbacks_in_sight?(_1) }
    end

    # @rbs text: String
    #: (String) -> bool
    def self.rollbacks_in_sight?(text)
      queue = [[Trees.of(text).value, false, false]] #: Array[[Prism::node, bool, bool]]
      while (entry = queue.pop)
        node, within, raised = entry
        case node
        when Prism::DefNode, Prism::LambdaNode then within = false
        when Prism::CallNode
          raised = within && node.receiver.nil? && node.name == :raise
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::StringNode, Prism::SymbolNode
          return false if !raised && node.slice.include?(Needs::ROLLBACK)
        end
        node.compact_child_nodes.each { |child| queue << [child, child.is_a?(Prism::BlockNode) ? node.is_a?(Prism::CallNode) && node.name == :transaction : within, raised] }
      end
      true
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
    # @rbs any: AnyValue? -- the parameters that take any value
    # @rbs answers: ^(String, String) -> bool -- whether the signature of a class shows a method
    # @rbs only: ^(String, Needs::place) -> bool -- whether the bodies of a method only hand the parameter on (PassedOn)
    #: (Needs, Known, ?AnyValue?, ?answers: ^(String, String) -> bool, ?only: ^(String, Needs::place) -> bool) -> [Array[Row], Array[Decision]]
    def self.candidates(needs, known, any = nil, answers: ->(_, _) { false }, only: ->(_, _) { false })
      rows = [] #: Array[Row]
      refused = [] #: Array[Decision]
      known.families.each do |key, family|
        definition = needs.methods[key]&.last or next
        owner, side, name = key.partition(/[.#]/)
        method = side == "." ? "self.#{name}" : name
        location = definition.node.location
        here = [] #: Array[Row]
        silent = [] #: Array[Row]
        # A default is a value that no caller passes and no checker reads,
        # so one that the place does not take, or that the text does not
        # show, keeps the place's type away.
        read = lambda do |asked, place|
          value, passes = asks(agreed(asked) { [key, *family].all? { only.call(_1, place) } }, known)
          wanted = value.keys.find { wanted?(_1) }
          next [standing(value), passes] if wanted.nil? || [key, *family].all? { |each| needs.methods.fetch(each, []).all? { fits?(Needs.default(_1.node, place), wanted, passes) } }

          asks(agreed(asked) { false }, known)
        end #: ^(Array[Hash[Symbol, Hash[String, bool]]?], Needs::place) -> [Hash[String, bool], Array[String]]
        Needs.all_places(definition.node).each do |place, parameter|
          next if known.typed.include?([owner, method, parameter.to_s])

          decision = Decision.new(owner:, method:, parameter: parameter.to_s, asks: [], passes: [], body: BODIES.fetch(0), given: [], block: takes_block?(definition.node), path: definition.path, line: location.start_line, reason: known.open[key], kept: false)
          next refused << decision if decision.reason

          asked = [key, *family].map { needs.of(_1, place) }
          if asked.any?(&:nil?)
            other = family[asked.drop(1).index(&:nil?).to_i]
            next refused << decision.with(reason: "#{other} may answer in its place, and takes no such parameter that the text shows")
          end

          value, passes = read.call(asked, place)
          made = lambda do |found, always|
            Row.new(decision: decision.with(asks: found.keys.sort, passes:), key:, last: location.end_line, first: found.select { |_, first| first }.keys,
                    later: known.later.include?(key), place:, flag: nil, cases: {}, always:)
          end #: ^(Hash[String, bool], Row?) -> Row
          # The class says more than the methods, so where a caller takes it
          # away, the interface of the methods is asked about again.
          methods = value.except(*taken(value.keys))
          row = made.call(shown(value, answers), methods.empty? || methods == value ? nil : made.call(methods, nil))
          next here << row unless value.empty?

          free = !any.nil? && [key, *family].all? { any.takes?(_1, place) }
          lost = [key, *family].filter_map { needs.unfollowed(_1, place) }.first unless free
          silent << row.with(decision: decision.with(reason: free ? ANY : lost || "no method is called on it on every way through the body"))
        end
        # A parameter that takes any value may be a flag, and hangs on none.
        here, silent = InterfaceFlags.told(definition.node, here, silent, hangs: ->(row) { !any?(row.decision) }) do |place, flag, truth|
          asked = [key, *family].map { needs.given(_1, place, flag, truth) }
          next if asked.any?(&:nil?)

          value, passes = read.call(asked, place)
          if value.empty? && !any.nil? && [key, *family].all? { any.takes_where?(_1, place, flag, truth) }
            called = [key, *family].flat_map { needs.some_given(_1, place, flag, truth).to_a }.uniq.select { known.everyone.call(_1) }
            next [[TOP, *called].to_h { [_1, false] }, passes]
          end
          [shown(value, answers), passes]
        end
        free, silent = silent.partition { any?(_1.decision) }
        objects, silent = silent.partition { |row| family.empty? && !needs.object(key, row.place, known.families).nil? } if name == "initialize"
        (objects || []).each do |row|
          value, passes = kept(needs.object(key, row.place, known.families) || {}, known)
          # The run is over before anything asks, so no line is ever sure.
          value.empty? ? silent << row : rows << row.with(decision: row.decision.with(asks: value, passes:, reason: nil, kept: true), later: true)
        end
        rows.concat(here, free.filter_map do |row|
          called = [key, *family].flat_map { |each| needs.some(each, row.place).to_h.values.flat_map(&:to_a) }.uniq.select { known.everyone.call(_1) }
          if called == ["to_s"] && skips_string?(definition.node, row.decision.parameter)
            refused << row.decision.with(reason: "a path through the method does not ask the parameter for to_s")
            next
          end
          row.with(decision: row.decision.with(asks: [TOP, *called.sort], reason: nil))
        end)
        refused.concat(silent.map(&:decision))
      end
      [rows, refused]
    end

    # An early return or a short circuit can accept even a BasicObject.
    # A call that converts the parameter before that point still needs to_s.
    # @rbs node: Prism::DefNode
    # @rbs name: String
    #: (Prism::DefNode, String) -> bool
    def self.skips_string?(node, name)
      body = node.body
      return false unless body.is_a?(Prism::StatementsNode)

      unused = ->(part) { !part || Trees.nodes(part).none? { _1.is_a?(Prism::LocalVariableReadNode) && _1.name.to_s == name } } #: ^(Prism::Node?) -> bool
      # A skipped conversion need not be the last expression. Keep looking
      # for a later use that the caller cannot skip.
      optional = false
      body.body.each do |part|
        case part
        when Prism::IfNode, Prism::UnlessNode
          return false unless unused.call(part.predicate)

          exit = part.statements&.body&.first
          return true if exit.is_a?(Prism::ReturnNode) && unused.call(exit)

          other = part.is_a?(Prism::IfNode) ? part.subsequent : part.else_clause
          return false unless unused.call(part.statements) || unused.call(other)
        when Prism::AndNode, Prism::OrNode
          return false unless unused.call(part.left)
        else
          return false unless unused.call(part)
          next
        end
        optional = true unless unused.call(part)
      end
      optional
    end

    # What is asked beside a class: the methods that its signature shows are
    # said by its name.
    # @rbs value: Hash[String, bool]
    # @rbs answers: ^(String, String) -> bool
    #: (Hash[String, bool], ^(String, String) -> bool) -> Hash[String, bool]
    def self.shown(value, answers)
      classes = taken(value.keys)
      value.reject { |name, _| !classes.include?(name) && classes.any? { |type| Results.arms(type.delete_prefix(Needs::WANTED)).all? { answers.call(_1, name) } } }
    end

    # Whether a default is a literal that the type of a place takes. There
    # may be none.
    # @rbs default: Prism::node?
    # @rbs wanted: String
    # @rbs passes: Array[String] -- what the place takes beside the type
    #: (Prism::node?, String, Array[String]) -> bool
    def self.fits?(default, wanted, passes)
      takes = [*Results.arms(wanted.delete_prefix(Needs::WANTED)), *passes]
      case default
      when nil then true
      when Prism::NilNode then takes.include?("nil")
      when Prism::TrueNode then takes.intersect?(%w[bool true])
      when Prism::FalseNode then takes.intersect?(%w[bool false])
      when Prism::StringNode then takes.intersect?(["::String", default.unescaped.inspect])
      when Prism::SymbolNode then takes.intersect?(["::Symbol", default.unescaped.to_sym.inspect])
      when Prism::IntegerNode then takes.intersect?(["::Integer", default.value.to_s])
      when Prism::FloatNode then takes.include?("::Float")
      else false
      end
    end

    # What an object asks of a value that its initialize has kept: each
    # method that every run of one of its public methods calls on it. An
    # object with a value that has not all of them has a public method that
    # no run of ends without an exception. A method that a class below
    # answers itself has to ask there too, and one that the text does not
    # settle says nothing.
    # @rbs asked: Hash[String, Array[Hash[Symbol, Hash[String, bool]]?]] -- by the keys of the public methods, for each and those that may answer in its place
    # @rbs known: Known
    #: (Hash[String, Array[Hash[Symbol, Hash[String, bool]]?]], Known) -> [Array[String], Array[String]]
    def self.kept(asked, known)
      settled = asked.reject { |key, _| known.open.key?(key) }.values
      value = settled.flat_map { |each| common(each, :value).keys }.uniq.reject { |name| taken([name]).any? || known.everyone.call(name) }.sort
      passes = [] #: Array[String]
      passes << "nil" if settled.all? { |each| common(each, :null).keys.all? { known.null.call(_1) } }
      passes << "false" if settled.all? { |each| common(each, :falsy).keys.all? { known.falsy.call(_1) } }
      [value, passes]
    end

    # What the bodies ask, with one type at most of the places they hand the
    # value on to: the one that all the others take. There is none where a
    # body does another thing with the value, which the block says. Where a
    # library raises without a class, the class says more, and a place of
    # that class says beside it that it does not take false, or nil.
    # @rbs asked: Array[Hash[Symbol, Hash[String, bool]]?]
    # @rbs &only: () -> bool
    #: (Array[Hash[Symbol, Hash[String, bool]]?]) { () -> bool } -> Array[Hash[Symbol, Hash[String, bool]]?]
    def self.agreed(asked, &only)
      names = common(asked, :value).keys
      wanted, classes = taken(names).partition { wanted?(_1) }
      parts = wanted.to_h { [_1, Results.arms(_1.delete_prefix(Needs::WANTED))] }
      kept = wanted.find { |each| parts.each_value.all? { (parts.fetch(each) - _1).empty? } } if !wanted.empty? && only.call
      kept = nil unless classes.empty? || parts[kept] == classes
      asked.map { |each| each&.to_h { |reading, found| [reading, found.reject { |name, _| wanted?(name) && (name != kept || (reading == :value && !classes.empty?)) }] } }
    end

    # What all the bodies ask of a value, but what every object answers, and
    # which of nil and false they take beside it.
    # @rbs asked: Array[Hash[Symbol, Hash[String, bool]]?]
    # @rbs known: Known
    #: (Array[Hash[Symbol, Hash[String, bool]]?], Known) -> [Hash[String, bool], Array[String]]
    def self.asks(asked, known)
      value = common(asked, :value).reject { |each, _| known.everyone.call(each) }
      passes = [] #: Array[String]
      return [value, passes] if value.empty?

      passes << "nil" if common(asked, :null).keys.all? { known.null.call(_1) }
      passes << "false" if common(asked, :falsy).keys.all? { known.falsy.call(_1) }
      [value, passes]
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
        queue = [[Trees.of(text).value, false]] #: Array[[Prism::node, bool]]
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
      # never fits this one, so a caller has to pass what the other one asks for.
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
    # @rbs held: Hash[Array[String], String] -- see names
    #: (Array[Row], Array[Line], calls: Array[Parameters::Call], doubted: Set[[String, Integer]], texts: Hash[String, String], makes: Set[String], everyone: ^(String) -> bool, may: ^(String, String) -> bool, own: ^(String) -> bool, ?literal_may: ^(String, String) -> bool, ?held: Hash[Array[String], String]) -> [Hash[Row, String], Hash[Row, String]]
    def self.refuted(rows, lines, calls:, doubted:, texts:, makes:, everyone:, may:, own:, literal_may: may, held: {})
      found = {} #: Hash[Row, String]
      looser = {} #: Hash[Row, String]
      return [found, looser] if lines.empty?

      names = names(rows.map(&:decision), held)
      asked = ->(row, text) { text.to_s.match?(mark(row.decision.asks, names)) } #: ^(Row, String?) -> bool
      definitions = Redefined.definitions(texts)
      # An iterator that the app writes too may do anything with its block.
      plain = Parameters::ITERATORS.reject { |name| definitions.any? { ClosedWorld.gives?(_1, name) } }
      by_line = calls.group_by { [_1.path, _1.line] }
      reached = by_line.transform_values { |group| group.flat_map(&:reached).map { built(_1, makes) }.to_set }
      unfit = lines.reject(&:gone).to_h { [[_1.path, _1.line], _1.message[UNFIT, 1]] }
      lines.each do |line|
        place = "#{line.path}:#{line.line}"
        # Every method that the checker names for the calls of the name there
        # is one of the wanted, and it names one for each.
        reaches = lambda do |node, wanted|
          called = node.name == :new ? %w[new initialize] : [node.name.to_s]
          group = by_line.fetch([line.path, (node.message_loc || node.location).start_line], []).select { called.include?(_1.name) }
          !group.empty? && group.all? { |call| call.kind == "typed" && !call.reached.empty? && call.reached.all? { wanted.call(_1) } }
        end #: ^(Prism::CallNode, ^(String) -> bool) -> bool
        # A new object, or what a method of the app gives.
        given = ->(node) { reaches.call(node, ->(key) { key == NEW || own.call(key[/\A::([\w:]+)[#.]/, 1].to_s) }) } #: ^(Prism::CallNode) -> bool
        around = Around.of(texts[line.path], line.line, line.column) { |call| plain.include?(call.name.to_s) && reaches.call(call, ->(key) { key.match?(CORE) }) }
        here = rows.select { |row| around.starts.any? { reached.fetch([line.path, _1], nil)&.include?(row.key) } }
        inside = rows.select { |row| row.decision.path == line.path && line.line.between?(row.decision.line, row.last) && row.decision.body != BODIES.last }
        passed, taken = line.message.match(REFUSED)&.captures
        # The body itself asks more of the value than every run does.
        beyond = inside.select { asked.call(_1, passed || line.message) }
        if !beyond.empty?
          extra = line.message[MISSING, 1]
          beyond.each { |row| looser[row] = !extra.nil? && everyone.call(extra) && row.decision.asks != [TOP] && looser.fetch(row, "object") == "object" && row.decision.body != "object" ? "object" : "untyped" }
        elsif passed && taken && !line.gone
          named = rows.select { asked.call(_1, taken) }
          next named.each { found[_1] ||= "the checker does not say what the call at #{place} reaches" } if (named & here).empty?

          example = line.path.match?(TESTS)
          sure = !line.column.zero? && (named & here).all? { _1.flag.nil? } && !line.plain && (example ? line.path.start_with?("test/", "spec/") && around.example_literal? : !around.guarded) && around.starts.none? { doubted.include?([line.path, _1]) } &&
                 around.settled?(&given) &&
                 (named & here).all? { !_1.later && refuses?(_1.decision.asks, _1.first, passed.to_s, example ? literal_may : may) }
          (named & here).each { |row| let(row, passed) ? looser[row] = LET : found[row] ||= "the value passed at #{place} may have what the body asks for, though its type does not show it" } unless sure
        elsif (name = line.message[UNFIT, 1]) && !line.gone && !(named = here.select { !_1.decision.given.empty? || _1.decision.body == BODIES.last }).empty?
          node = around.called(name)
          called = name == "new" ? %w[new initialize] : [name]
          group = by_line.fetch([line.path, (node&.message_loc || node&.location)&.start_line.to_i], []).select { called.include?(_1.name) }
          sure = !line.column.zero? && !line.plain && !around.guarded && !line.path.match?(TESTS) && !node.nil? && group.one? && around.starts.none? { doubted.include?([line.path, _1]) } &&
                 named.all? { |row| !row.later && raises?(row, node, group.fetch(0), may) { |value| around.value?(value, &given) } }
          unless sure
            types = named.to_h { |row| [row, node && group.one? ? passed(row, node, group.fetch(0)) : nil] }
            free = named.select { |row| (type = types[row]) && let(row, type) }
            free.each { looser[_1] = LET }
            named.each { found[_1] ||= "the value passed at #{place} may have what the body asks for, though its type does not show it" } if free.empty?
          end
        elsif !inside.empty?
          inside.each { looser[_1] = "untyped" }
        else
          # A call that no overload takes says the name, though the checker
          # says nothing of what the call reaches. It may have said another
          # thing of the call before, which is gone.
          called = [line.message[UNFIT, 1], *around.starts.map { unfit[[line.path, _1]] }].compact
          called << "initialize" if called.include?("new")
          near = here.empty? ? rows.select { called.include?(_1.decision.method.delete_prefix("self.")) } : here
          spoken = near.select { asked.call(_1, line.message) }
          near = spoken unless spoken.empty?
          # A line that names an interface, as one on a block made of a method
          # does, speaks of the parameters that have it and of no other.
          near = rows.select { asked.call(_1, line.message) } if near.empty?
          # Then the methods whose names the line holds, and then the file. Their
          # rows are gone the next time, so a line that still stands takes every row.
          if near.empty?
            words = texts[line.path].to_s.lines[line.line - 1].to_s.scan(/\w+[?!]?/)
            words << "initialize" if words.include?("new")
            near = rows.select { words.include?(_1.decision.method.delete_prefix("self.")) }
          end
          near = rows.select { _1.decision.path == line.path } if near.empty?
          near = rows if near.empty?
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
        if gone.key?(row) then row.always
        elsif looser[row] == LET then row.with(decision: row.decision.with(passes: [*row.decision.passes, "nil"].uniq, body: BODIES.last))
        elsif looser.key?(row) then row.with(decision: row.decision.with(body: looser.fetch(row)))
        else row
        end
      end
      [left, gone.filter_map { |row, why| row.decision.with(asks: [], passes: [], body: BODIES.fetch(0), given: [], reason: top?(row.decision) ? ANY : why) unless row.always }]
    end

    # In place of a body's reading: nil fits the interface from now on.
    LET = "nil" #: String

    # Whether a value that the checker refuses may be refused for its nil
    # alone, where the body does not take nil. A caller that may pass nil
    # says nothing of the other callers, so the parameter takes nil then,
    # and a value of a class without the methods is refused as before. The
    # body reads such a parameter untyped, since nil has none of them. The
    # type of a place that a value is handed on to does not take nil so: the
    # callee refuses that nil too. An object that keeps its value may be made
    # with nil and never be asked, so there a caller may also pass nil alone.
    # @rbs row: Row
    # @rbs type: String -- as the checker prints it
    #: (Row, String) -> bool
    def self.let(row, type)
      arms = Results.arms(type)
      row.flag.nil? && row.decision.asks.none? { wanted?(_1) } && !row.decision.passes.include?("nil") && arms.include?("nil") && (row.decision.kept || !arms.all? { VALUES.include?(_1) })
    end

    # The type of what a call passes to the parameter, nil where the text
    # does not show it.
    # @rbs row: Row
    # @rbs node: Prism::CallNode
    # @rbs call: Parameters::Call
    #: (Row, Prism::CallNode, Parameters::Call) -> String?
    def self.passed(row, node, call)
      return nil if call.spread || Needs.argument(node, row.place).nil?

      row.place.is_a?(Integer) ? call.arguments[row.place]&.last : call.keywords[row.place]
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
    # the checker may refuse for another arm. The type of a place that a
    # value is handed on to says no more than the callee's own signature: a
    # call stays refused where no part of the value is of that type, as the
    # same value written at the place is, whether the body raises or not.
    # @rbs asks: Array[String]
    # @rbs first: Array[String] -- those that the body calls ahead of anything else
    # @rbs type: String -- as the checker prints it
    # @rbs may: ^(String arm, String name) -> bool
    #: (Array[String], Array[String], String, ^(String, String) -> bool) -> bool
    def self.refuses?(asks, first, type, may)
      arms = Results.arms(type)
      return arms.all? { |arm| asks.any? { |name| wanted?(name) && !may.call(arm, name) } } if asks.any? { wanted?(_1) }
      return arms.all? { |arm| first.any? { |name| !may.call(arm, name) } } if arms.all? { VALUES.include?(_1) }

      arms.one? && (asks - first).empty? && asks.none? { may.call(arms.first.to_s, _1) }
    end

    # Whether a call that no overload takes surely makes the body raise for
    # this parameter, if the parameter is why. The block says whether an
    # argument is what the checker says.
    # @rbs row: Row
    # @rbs node: Prism::CallNode
    # @rbs call: Parameters::Call -- the same call, as the checker read it with no interface
    # @rbs may: ^(String arm, String name) -> bool
    # @rbs &settled: (Prism::node) -> bool
    #: (Row, Prism::CallNode, Parameters::Call, ^(String, String) -> bool) { (Prism::node) -> bool } -> bool
    def self.raises?(row, node, call, may, &settled)
      value = Needs.argument(node, row.place)
      type = passed(row, node, call)
      return false if value.nil? || type.nil? || !settled.call(value)
      return refuses?(row.decision.asks, row.first, type, may) if row.flag.nil?

      flag = Needs.argument(node, row.flag)
      given = row.decision.given.find { flag ? _1.truth == InterfaceFlags.truth(flag) : _1.omitted }
      !given.nil? && !given.asks.empty? && refuses?(given.asks, row.cases.fetch(given.truth), type, may)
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
      # @rbs @wrapped: bool
      # @rbs @scope: Prism::node
      # @rbs @place: [Integer, Integer]
      # @rbs @calls: Array[Prism::CallNode]

      # The checker counts a column in characters. The block says whether a
      # call with a block is one of Ruby's own iterators.
      # @rbs text: String?
      # @rbs line: Integer
      # @rbs column: Integer
      # @rbs &plain: (Prism::CallNode) -> bool
      #: (String?, Integer, Integer) { (Prism::CallNode) -> bool } -> Around
      def self.of(text, line, column, &plain) = new(Trees.parse(text.to_s).value, line, column, &plain)

      # @rbs tree: Prism::node
      # @rbs line: Integer
      # @rbs column: Integer
      # @rbs &plain: (Prism::CallNode) -> bool
      #: (Prism::node, Integer, Integer) { (Prism::CallNode) -> bool } -> void
      def initialize(tree, line, column, &plain)
        @starts = [] #: Array[Integer]
        @guarded = false
        @wrapped = false
        @scope = tree
        @value = nil
        @place = [line, column] #: [Integer, Integer]
        @calls = [] #: Array[Prism::CallNode]
        queue = [tree] #: Array[Prism::node]
        while (node = queue.pop)
          location = node.location
          next unless within?(location)

          case node
          when Prism::CallNode
            @starts << location.start_line
            @calls << node
            @guarded ||= !node.block.nil? && within?(node.block.location) && !plain.call(node)
          when Prism::LambdaNode, Prism::RescueModifierNode then @guarded = @wrapped = true
          when Prism::SuperNode, Prism::ForwardingSuperNode then @starts << location.start_line
          when Prism::BeginNode
            @guarded = @wrapped = true if node.rescue_clause || Needs.escapes?(node.ensure_clause)
          when Prism::DefNode then @scope = node
          when Prism::ArgumentsNode then @value ||= argument(node, @place)
          end
          queue.concat(node.compact_child_nodes)
        end
        # In a template, whose lines come with no column, each call that
        # starts on the line may be the one.
        @starts << line if @starts.empty? || column.zero?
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
        !value.nil? && value?(value, &own)
      end

      # A direct call in an example can pass a literal to the wrong
      # parameter. Leave helpers, rescues and nested blocks alone: the
      # caller may be testing the exception itself.
      #: () -> bool
      def example_literal?
        return false if @wrapped

        value = @value
        return false unless value.is_a?(Prism::IntegerNode) || value.is_a?(Prism::StringNode) || value.is_a?(Prism::SymbolNode) || value.is_a?(Prism::FloatNode)

        owner, call = @calls.last(2)
        scope = @scope
        if scope.is_a?(Prism::DefNode)
          return false unless !scope.receiver && scope.name.to_s.start_with?("test_") && @calls.one?
          return false if Trees.nodes(scope).any? { _1.is_a?(Prism::CallNode) && %i[skip pending].include?(_1.name) }
          body = scope.body
          return body.is_a?(Prism::StatementsNode) && body.body.include?(owner)
        end
        return false unless call && owner && !owner.receiver && %i[test it specify].include?(owner.name)
        return false unless @calls.take(@calls.size - 2).all? do |group|
          next false unless %i[describe context].include?(group.name) && [nil, "RSpec", "::RSpec"].include?(group.receiver&.slice)

          args = group.arguments
          !args || Trees.nodes(args).none? { _1.is_a?(Prism::SymbolNode) && %w[pending skip].include?(_1.unescaped) }
        end

        block = owner.block
        return false unless block.is_a?(Prism::BlockNode)
        return false if Trees.nodes(owner).any? do |node|
          (node.is_a?(Prism::CallNode) && %i[skip pending].include?(node.name)) ||
            (node.is_a?(Prism::SymbolNode) && %w[skip pending].include?(node.unescaped))
        end

        body = block.body
        body.is_a?(Prism::StatementsNode) && body.body.include?(call)
      end

      # The one call of the name that starts at the place.
      # @rbs name: String
      #: (String) -> Prism::CallNode?
      def called(name)
        found = @calls.select { _1.name.to_s == name && starts?(_1, @place) }
        found.first if found.one?
      end

      # Whether a value is what the checker says, where the block says it of
      # a call: see settled?.
      # @rbs node: Prism::node
      # @rbs &own: (Prism::CallNode) -> bool
      #: (Prism::node) { (Prism::CallNode) -> bool } -> bool
      def value?(node, &own) = holds?(node, [], &own)

      private

      # @rbs location: Prism::Location
      #: (Prism::Location) -> bool
      def within?(location)
        (@place <=> [location.start_line, location.start_character_column]).to_i >= 0 && (@place <=> [location.end_line, location.end_character_column]).to_i <= 0
      end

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
      def holds?(node, seen, &own)
        return true if LITERALS.any? { node.is_a?(_1) }

        case node
        when Prism::ImplicitNode then holds?(node.value, seen, &own)
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.size == 1 && holds?(body.body.fetch(0), seen, &own)
        when Prism::CallNode then own.call(node)
        when Prism::LocalVariableReadNode
          return false if seen.include?(node.name)

          writes = writes(node.name)
          writes.none?(&:nil?) && writes.compact.all? { holds?(_1, seen + [node.name], &own) }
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
