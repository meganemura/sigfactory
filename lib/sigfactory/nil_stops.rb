# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "conditions"
require_relative "outline"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # The parameters whose nil no code can see, since every way through the
  # method calls something on it that nil does not have:
  #
  #     def perform(user, force: false)
  #       return if !force && skip?(user)       # skip? calls user.unsubscribed?
  #
  #       items = user.items_to_deliver         # raises on nil
  #       Digest.new(user, items).deliver       # so no nil comes here
  #     end
  #
  # A test that passes `User.first` may pass nil, as the checker reads it.
  # The run then ends in a NoMethodError, so in the body, and in each method
  # that the body hands the value to, it is a User wherever it is read.
  #
  # Each read of the parameter has to be one of these:
  #
  # - the receiver of a call that raises on nil, or that a test answers with
  #   a def of its own on that very object (`def user.items = []`),
  # - an argument of a call on self, where the same holds of the parameter
  #   that takes it, in every def of the texts that may answer the call,
  # - behind a statement that surely makes a call that raises.
  #
  # The caller's own file then gets a refusal where the checker reads a nil
  # that a guard somewhere else rules out, so only a caller that no check
  # reports on is asked about (from), and one whose own text tests the
  # variable in front of the call (tested?), as `@user && skip?(@user)` does:
  # a check reads that test. The test is no reason for the type, since other
  # code may write the variable behind it. The body is.
  #
  # Any other read may see the nil: a test of it, a variable that keeps it, a
  # method of a library. Code that reads the parameter through a Binding is
  # not asked about, since what it gets has no type.
  #
  # It is pure: the app's texts, their definitions, and which classes run
  # each other's methods in, whether a parameter is such a one out. It knows
  # Prism and nothing of Steep, Rails, or files.
  class NilStops
    # @rbs @texts: Hash[String, String]
    # @rbs @related: Hash[String, Array[String]]
    # @rbs @raises: ^(String) -> bool
    # @rbs @hides: ^(String) -> bool
    # @rbs @from: Set[String]
    # @rbs @above: ^(String) -> bool
    # @rbs @named: Hash[String, Array[Redefined::Definition]]
    # @rbs @open: Array[Redefined::Definition]
    # @rbs @defs: Hash[String, Hash[Integer, Prism::DefNode]]
    # @rbs @found: Hash[[String, String, String], bool]
    # @rbs @passing: Hash[String, Array[Passing]]

    # The classes whose methods Redefined gives a module made in place.
    ROOTS = %w[Object BasicObject].freeze #: Array[String]

    # A parameter of one def, in the class whose text holds the def.
    Place = Data.define(
      :node, #: Prism::DefNode
      :parameter, #: Symbol
      :home #: String?
    )

    # The app's texts, checked or not, what they define, and for each class of
    # the app the others whose methods its objects may run.
    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs related: Hash[String, Array[String]]
    # @rbs above: ^(String) -> bool -- whether the name is one of a library's class
    # @rbs hides: ^(String) -> bool -- whether a call of the name on nil raises, or runs a def written on that object alone
    # @rbs from: Set[String] -- the files whose nil may be left out
    # @rbs &raises: (String) -> bool -- whether a call of the name on nil raises, whatever runs
    #: (Hash[String, String], Array[Redefined::Definition], Hash[String, Array[String]], above: ^(String) -> bool, hides: ^(String) -> bool, from: Set[String]) { (String) -> bool } -> void
    def initialize(texts, definitions, related, above:, hides:, from:, &raises)
      @from = from
      @above = above
      @hides = hides
      @texts = texts
      @related = related
      @raises = raises
      @open, named = definitions.partition { |each| each.names.nil? || (each.names || []).any?(Regexp) }
      @named = {} #: Hash[String, Array[Redefined::Definition]]
      named.each { |each| (each.names || []).each { |name| (@named[name.to_s] ||= []) << each } }
      @defs = {} #: Hash[String, Hash[Integer, Prism::DefNode]]
      @found = {} #: Hash[[String, String, String], bool]
      @passing = {} #: Hash[String, Array[Passing]]
    end

    # Whether a nil that a call in the file passes may be left out.
    # @rbs path: String
    #: (String) -> bool
    def from?(path) = @from.include?(path)

    # Whether the text tests each instance variable that a call of the name on
    # the line hands on, in front of the call and in the same def.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs name: String
    #: (String, Integer, String) -> bool
    def tested?(path, line, name)
      word = name.delete_prefix("self.")
      calls = variable_calls(path).select { |each| each.name == word && each.lines.cover?(line) }
      calls.any? && calls.all?(&:tested)
    end

    # Whether no code sees a nil that a call passes for the parameter. A
    # class method is named `self.name`, as Parameters names it.
    # @rbs owner: String
    # @rbs name: String
    # @rbs parameter: String
    #: (String, String, String) -> bool
    def stops?(owner, name, parameter)
      key = [owner, name, parameter] #: [String, String, String]
      @found.fetch(key) { @found[key] = every_place?(owner, name, parameter) }
    end

    private

    # A call that hands on instance variables.
    Passing = Data.define(
      :name, #: String
      :lines, #: Range[Integer]
      :tested #: bool -- whether a test in front of it rules out the nil of each
    )

    # @rbs path: String
    #: (String) -> Array[Passing]
    def variable_calls(path)
      @passing[path] ||= begin
        found = [] #: Array[Passing]
        text = @texts.fetch(path, nil)
        waiting = text ? [[Trees.of(text).value, []]] : [] #: Array[[Prism::Node, Array[Prism::Node]]]
        while (node, around = waiting.pop)
          inside = node.is_a?(Prism::DefNode) ? [node] : around + [node] #: Array[Prism::Node]
          if node.is_a?(Prism::CallNode) && (read = variables_in(node)).any?
            held = Conditions.holding(inside).reject(&:outside).filter_map { held_variable(_1) }
            found << Passing.new(name: node.name.to_s, lines: node.location.start_line..node.location.end_line, tested: (read - held).empty?)
          end
          node.compact_child_nodes.each { waiting << [_1, inside] }
        end
        found
      end
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Symbol]
    def variables_in(call)
      given = (call.arguments&.arguments || []).flat_map { |one| one.is_a?(Prism::KeywordHashNode) ? one.elements.grep(Prism::AssocNode).map(&:value) : [one] }
      given.filter_map { _1.name if _1.is_a?(Prism::InstanceVariableReadNode) }
    end

    # The variable that the test shows to hold a value: `@user` where it is
    # true, and `@user.nil?` where it is not.
    # @rbs held: Conditions::Held
    #: (Conditions::Held) -> Symbol?
    def held_variable(held)
      test = held.test
      if held.truth
        test.name if test.is_a?(Prism::InstanceVariableReadNode)
      elsif test.is_a?(Prism::CallNode) && test.name == :nil? && test.receiver.is_a?(Prism::InstanceVariableReadNode)
        test.receiver.name
      end
    end

    # Asks each place that the value may come to, once. Two methods that
    # hand the value to each other show it to nobody else.
    # @rbs owner: String
    # @rbs name: String
    # @rbs parameter: String
    #: (String, String, String) -> bool
    def every_place?(owner, name, parameter)
      singleton = name.start_with?("self.")
      waiting = own(owner, singleton, name.delete_prefix("self."), parameter.to_sym) or return false
      seen = Set.new #: Set[[Integer, Symbol]]
      while (place = waiting.shift)
        next unless seen.add?([place.node.object_id, place.parameter])

        more = hidden(place, owner, singleton) or return false
        waiting.concat(more)
      end
      true
    end

    # The parameter in each def that gives the class the method, or nil where
    # one of them is no def with a parameter of that name.
    # @rbs owner: String
    # @rbs singleton: bool
    # @rbs name: String
    # @rbs parameter: Symbol
    #: (String, bool, String, Symbol) -> Array[Place]?
    def own(owner, singleton, name, parameter)
      given = @named.fetch(name, []).select { |each| each.singleton != !singleton && (each.owners.nil? || each.owners.include?(owner.delete_prefix("::"))) }
      return unless given.any? { of?(_1, owner) }

      # Another object's own def, as a test's `def @job.perform(*)`, takes no
      # type from the class's.
      given.reject { _1.def && _1.owners.nil? }.map do |each|
        node = each.def ? defs(each.path)[each.offset] : nil
        return if node.nil? || named(node).none?(parameter)

        Place.new(node:, parameter:, home: owner)
      end
    end

    # The names a def has for its values, one by one.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Array[Symbol]
    def named(node)
      list = node.parameters or return []
      [*list.requireds, *list.optionals, *list.keywords].filter_map do |one|
        one.name unless one.is_a?(Prism::MultiTargetNode)
      end
    end

    # The parameter that takes the value in each def that may answer the name
    # on the object, or nil where something else may answer it, or where the
    # class that calls has no def of its own: a library may then.
    # @rbs owner: String
    # @rbs singleton: bool
    # @rbs name: String
    # @rbs home: String?
    # @rbs &takes: (Prism::DefNode) -> (Symbol | bool) -- false where nothing in the def can read it, true where that is not known
    #: (String, bool, String, String?) { (Prism::DefNode) -> (Symbol | bool) } -> Array[Place]?
    def places(owner, singleton, name, home)
      answering = @named.fetch(name, []) + @open.select { |each| ClosedWorld.gives_in_sight?(each, name) { spelled(each.path, name) } }
      answering = answering.select { answers?(_1, owner, singleton) }
      return if home.nil? || answering.none? { of?(_1, home) }

      found = [] #: Array[Place]
      answering.each do |each|
        node = each.def ? defs(each.path)[each.offset] : nil
        return if node.nil?

        taken = yield(node)
        return if taken == true

        found << Place.new(node:, parameter: taken, home: each.owners&.one? ? "::#{each.owners.first}" : nil) if taken.is_a?(Symbol)
      end
      found
    end

    # Whether the definition may be one that the object runs in place of the
    # def in the class that calls. One of another class of the app, whose
    # objects run no method of the owner's, is not, and neither is one of a
    # library's class: it stands above the app's, if anywhere.
    # @rbs definition: Redefined::Definition
    # @rbs owner: String
    # @rbs singleton: bool
    #: (Redefined::Definition, String, bool) -> bool
    def answers?(definition, owner, singleton)
      return false if definition.singleton && !singleton

      owners = definition.owners or return true
      # A module's methods are a class's own once the class extends it.
      return false if definition.singleton == false && singleton && owners.any? && owners.all? { @related.key?("::#{_1}") }

      owners.empty? || owners.any? do |each|
        name = "::#{each}"
        name == owner || (@related.key?(name) ? @related.fetch(owner, []).include?(name) : ROOTS.include?(each) || !@above.call(each))
      end
    end

    # @rbs definition: Redefined::Definition
    # @rbs home: String
    #: (Redefined::Definition, String) -> bool
    def of?(definition, home) = definition.def && definition.settled && definition.owners == [home.delete_prefix("::")]

    # The places that the def hands the value on to, or nil where a read of
    # the parameter there may see a nil.
    # @rbs place: Place
    # @rbs owner: String
    # @rbs singleton: bool
    #: (Place, String, bool) -> Array[Place]?
    def hidden(place, owner, singleton)
      found = [] #: Array[Place]
      waiting = [[place.node, []]] #: Array[[Prism::Node, Array[Prism::Node]]]
      while (node, around = waiting.pop)
        case node
        when Prism::ForwardingSuperNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          # A bare super passes the value on, and a write may put a nil back.
          return if node.is_a?(Prism::ForwardingSuperNode) || node.name == place.parameter
        when Prism::LocalVariableReadNode
          if node.name == place.parameter && !on?(node, around, @hides) && !behind?(node, around, place.parameter)
            more = handed(node, around, owner, singleton, place.home) or return
            found.concat(more)
          end
        end
        node.compact_child_nodes.each { waiting << [_1, around + [node]] }
      end
      found
    end

    # Whether the node is what a call is made on whose name is one of the
    # asked. A call that `defined?` holds does not run.
    # @rbs node: Prism::Node
    # @rbs around: Array[Prism::Node]
    # @rbs asked: ^(String) -> bool
    #: (Prism::Node, Array[Prism::Node], ^(String) -> bool) -> bool
    def on?(node, around, asked)
      call = around.last
      call.is_a?(Prism::CallNode) && call.receiver.equal?(node) && !call.safe_navigation? && asked.call(call.name.to_s) && around.none?(Prism::DefinedNode)
    end

    # Whether a statement in front of the node, in its own list or in one
    # around it, surely makes a call that raises on nil.
    # @rbs node: Prism::Node
    # @rbs around: Array[Prism::Node]
    # @rbs parameter: Symbol
    #: (Prism::Node, Array[Prism::Node], Symbol) -> bool
    def behind?(node, around, parameter)
      [*around, node].each_cons(2).any? do |outer, inner|
        outer.is_a?(Prism::StatementsNode) && outer.body.take_while { !_1.equal?(inner) }.any? { surely?(_1, parameter) }
      end
    end

    # Whether the node, once it has run to its end, has made such a call: the
    # parts that always run are asked, and no other.
    # @rbs node: Prism::Node?
    # @rbs parameter: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def surely?(node, parameter)
      case node
      when Prism::CallNode
        receiver = node.receiver
        return true if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == parameter && on?(receiver, [node], @raises)

        surely?(receiver, parameter) || (!node.safe_navigation? && (node.arguments&.arguments || []).any? { surely?(_1, parameter) })
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then surely?(node.value, parameter)
      when Prism::IfNode, Prism::UnlessNode then surely?(node.predicate, parameter)
      when Prism::AndNode, Prism::OrNode then surely?(node.left, parameter)
      when Prism::KeywordHashNode, Prism::HashNode, Prism::ArrayNode then node.elements.any? { surely?(_1, parameter) }
      when Prism::AssocNode then surely?(node.value, parameter)
      when Prism::ParenthesesNode then surely?(node.body, parameter)
      when Prism::StatementsNode then node.body.any? { surely?(_1, parameter) }
      else false
      end
    end

    # The places that take the node as an argument of a call on self, or nil
    # where it is no such argument.
    # @rbs node: Prism::Node
    # @rbs around: Array[Prism::Node]
    # @rbs owner: String
    # @rbs singleton: bool
    # @rbs home: String?
    #: (Prism::Node, Array[Prism::Node], String, bool, String?) -> Array[Place]?
    def handed(node, around, owner, singleton, home)
      # Self may be another object in a block, which a method may run on
      # whatever it likes.
      return if around.any? { _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) || _1.is_a?(Prism::DefinedNode) } || around.grep(Prism::DefNode).size != 1

      *around, last = around
      *around, last = around if last.is_a?(Prism::ImplicitNode)
      if last.is_a?(Prism::AssocNode)
        key = last.key
        hash = around.last
        *around, last = around.first(around.size - 1)
        return unless key.is_a?(Prism::SymbolNode) && hash.is_a?(Prism::KeywordHashNode)
      end
      list = last
      call = around.last
      return unless list.is_a?(Prism::ArgumentsNode) && call.is_a?(Prism::CallNode) && (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode))
      return if list.arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) || (_1.is_a?(Prism::KeywordHashNode) && !_1.elements.all?(Prism::AssocNode)) }

      if key
        word = key.unescaped.to_sym
        places(owner, singleton, call.name.to_s, home) { |one| keyword(one, word) }
      else
        index = list.arguments.index { _1.equal?(node) } or return
        places(owner, singleton, call.name.to_s, home) { |one| positional(one, index) }
      end
    end

    # The parameter that takes the argument at the index, false where the def
    # has no name for it and hands nothing on, or true where neither holds.
    # @rbs node: Prism::DefNode
    # @rbs index: Integer
    #: (Prism::DefNode, Integer) -> (Symbol | bool)
    def positional(node, index)
      list = node.parameters or return true
      return true unless list.posts.empty?

      named = [*list.requireds, *list.optionals]
      return !nameless?(node, list.rest) if index >= named.size

      one = named.fetch(index)
      one.is_a?(Prism::MultiTargetNode) || one.name
    end

    # @rbs node: Prism::DefNode
    # @rbs word: Symbol
    #: (Prism::DefNode, Symbol) -> (Symbol | bool)
    def keyword(node, word)
      list = node.parameters or return true
      return word if list.keywords.any? { _1.name == word }

      !nameless?(node, list.keyword_rest || (list.rest if list.keywords.empty?))
    end

    # Whether the rest is a `*` or a `**` with no name, in a def that hands
    # it on to nothing.
    # @rbs node: Prism::DefNode
    # @rbs rest: Prism::Node?
    #: (Prism::DefNode, Prism::Node?) -> bool
    def nameless?(node, rest)
      return false unless (rest.is_a?(Prism::RestParameterNode) || rest.is_a?(Prism::KeywordRestParameterNode)) && rest.name.nil?

      waiting = [node.body].compact #: Array[Prism::Node]
      while (one = waiting.pop)
        return false if one.is_a?(Prism::ForwardingSuperNode) || (one.is_a?(Prism::SplatNode) && one.expression.nil?) || (one.is_a?(Prism::AssocSplatNode) && one.value.nil?)

        waiting.concat(one.compact_child_nodes)
      end
      true
    end

    # The defs of a text by the place each opens at.
    # @rbs path: String
    #: (String) -> Hash[Integer, Prism::DefNode]
    def defs(path)
      @defs[path] ||= begin
        found = {} #: Hash[Integer, Prism::DefNode]
        waiting = [Trees.of(@texts.fetch(path)).value] #: Array[Prism::Node]
        while (node = waiting.pop)
          found[node.location.start_offset] = node if node.is_a?(Prism::DefNode)
          waiting.concat(node.compact_child_nodes)
        end
        found
      end
    end

    # @rbs path: String
    # @rbs name: String
    #: (String, String) -> Set[String]
    def spelled(path, name) = Outline.spelled_in(@texts.fetch(path), [name]).to_set
  end
end
