# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "assigned"
require_relative "closed_world"
require_relative "names/computed_names"
require_relative "facts"
require_relative "checker/implements"
require_relative "specs"
require_relative "trees"

module Sigfactory
  # What self is in the defs of a module that the tests define and mix into
  # their classes, as a helper that signs a user in:
  #
  #     module SessionTestHelper
  #       def sign_in(customer)
  #         post session_url, params: { email: customer.email }
  #       end
  #     end
  #
  # The module may be mixed into every test, where `post` is no method, while
  # only the integration tests call `sign_in`. So self in a def is what the
  # classes of its callers have in common: each class and module that all of
  # them hold. An object the def runs on is one of each, so the checker may
  # answer a call with any of them, and a name that only some callers answer
  # stays refused.
  #
  # The callers are read by the def's name. A call with no receiver, a symbol
  # it is given (`setup :sign_in`), and a `super` in a def of the name run on
  # the class they are written in, and in another such module on what calls
  # that. A class that a def of the name in the tests answers first is no
  # caller. Any other mention of the name in a test, a call by a computed name,
  # or a call in a block that runs on another self may reach the def from
  # any class, so then, and where nothing calls the def, every class that
  # holds the module counts.
  #
  # A module that the texts hand to anything but `include`, `prepend`, or
  # RSpec's `config.include` gets no note, since what holds it is not known.
  #
  # It is pure: the texts, and what the facts and signatures say of the
  # classes in; the notes out. It knows Prism and nothing of Steep, files,
  # or Rails.
  module TestHelperSelf
    # What is known of the classes: held gives the classes that hold a
    # module, below the ones among them that are the class named or inherit
    # from it, common the type of what the classes and the module have in
    # common, nil where that is the module alone, and called whether a
    # library may call the method on a class that holds the module. above
    # gives a class with every class and module above it, and ahead the ones
    # of a class that Ruby looks in before it comes to the module.
    Known = Data.define(
      :held, #: ^(String) -> Array[String]
      :below, #: ^(Array[String], String) -> Array[String]
      :common, #: ^(Array[String], String) -> String?
      :called, #: ^(String, String) -> bool
      :above, #: ^(String) -> Array[String]
      :ahead #: ^(String, String) -> Array[String]
    )

    # A note for the checker: at the end of a line of a def, the type of
    # self there.
    Note = Data.define(
      :path, #: String
      :line, #: Integer
      :owner, #: String
      :method, #: String
      :type #: String
    )

    # Whether a path holds a test.
    #: (String) -> bool
    def self.test?(path) = path.start_with?("test/", "spec/")

    # tests are the test files by path, and others the texts of the app's
    # other files.
    # @rbs tests: Hash[String, String]
    # @rbs others: Array[String]
    # @rbs known: Known
    #: (Hash[String, String], Array[String], Known) -> Array[Note]
    def self.notes(tests, others, known)
      Reader.new(tests, others, known).notes
    end

    # The mentions of the tests, and which classes they reach a def from.
    class Reader
      # Where a node stands: its file, the class or module around it, nil
      # where that is not known, the def's name, and whether a block around
      # it runs on another self.
      Place = Data.define(
        :path, #: String
        :owner, #: String?
        :method, #: String?
        :rebound #: bool
      )

      # The calls that run a method by a name they are given.
      NAMING = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS + %i[alias_method]).to_set.freeze #: Set[Symbol]
      # The calls whose block runs on another self, or whose string may.
      ELSEWHERE = (ClosedWorld::BODIES + ClosedWorld::STRING_EVALS + %i[define_method define_singleton_method instance_exec]).to_set.freeze #: Set[Symbol]
      # The calls that keep a block for a class the text does not name.
      SHARED = %i[shared_examples shared_examples_for shared_context configure included].to_set.freeze #: Set[Symbol]
      # What Minitest calls by its name's start.
      RUN = /\Atest_/ #: Regexp
      # Any name, which is spelled as no method is: `*` is one.
      ANYWHERE = "<any>" #: String

      # @rbs @tests: Hash[String, String]
      # @rbs @others: Array[String]
      # @rbs @known: Known
      # @rbs @defs: Array[[String, String, Prism::DefNode]]
      # @rbs @modules: Set[String]
      # @rbs @written: Set[[String, String]]
      # @rbs @mixers: Hash[String, Set[String]]
      # @rbs @handed: Set[String]
      # @rbs @named: Hash[String, Set[[String, String?]]]
      # @rbs @open: Set[String]
      # @rbs @groups: Hash[Integer, String]

      # @rbs tests: Hash[String, String]
      # @rbs others: Array[String]
      # @rbs known: Known
      #: (Hash[String, String], Array[String], Known) -> void
      def initialize(tests, others, known)
        @tests = tests
        @others = others
        @known = known
        @defs = []
        @modules = Set.new
        @written = Set.new
        @mixers = Hash.new { |all, key| all[key] = Set.new }
        @handed = Set.new
        @named = Hash.new { |all, key| all[key] = Set.new }
        @open = Set.new
        @groups = {}
      end

      #: () -> Array[Note]
      def notes
        trees = @tests.transform_values { Trees.parse(_1).value }
        trees.each { |path, tree| define(tree, nil, path) }
        return [] if @defs.empty?

        names = ComputedNames.new(Set.new, trees.each_value.flat_map { Assigned::Code.defined_names(_1) }.to_set)
        trees.each do |path, tree|
          @open << ANYWHERE if names.places(tree).any?
          @groups = Specs.groups(tree, path).to_h { [_1.line, _1.name] }
          walk(tree, Place.new(path: path, owner: "Object", method: nil, rebound: false))
        end
        @defs.filter_map do |path, owner, node|
          next if handed?(owner)

          line = Implements.note_line(node) or next
          type = type_of(owner, node.name.to_s) or next
          Note.new(path: path, line: line, owner: owner, method: node.name.to_s, type: type)
        end
      end

      private

      # The defs in the bodies of the modules of a file.
      # @rbs node: Prism::Node
      # @rbs owner: String?
      # @rbs path: String
      #: (Prism::Node, String?, String) -> void
      def define(node, owner, path)
        case node
        when Prism::ProgramNode then node.statements.body.each { define(_1, nil, path) }
        when Prism::ModuleNode, Prism::ClassNode
          name = within(owner, node.constant_path) or return
          @modules << name if node.is_a?(Prism::ModuleNode)
          body = node.body
          return unless body.is_a?(Prism::StatementsNode)

          body.body.each do |each|
            each = each.arguments&.arguments&.first || each if each.is_a?(Prism::CallNode) && each.receiver.nil? && %i[private protected public].include?(each.name)
            if each.is_a?(Prism::DefNode)
              next unless each.receiver.nil?

              @written << [name, each.name.to_s]
              @defs << [path, name, each] if node.is_a?(Prism::ModuleNode)
            else
              define(each, name, path)
            end
          end
        end
      end

      # The type of self in a def, nil where there is nothing to say.
      # @rbs owner: String
      # @rbs name: String
      #: (String, String) -> String?
      def type_of(owner, name)
        held = @known.held.call(owner)
        return if held.empty?

        callers = @known.called.call(owner, name) || name.match?(RUN) ? nil : callers(owner, name, held, Set.new)
        @known.common.call(callers.nil? || callers.empty? ? held : callers.uniq.sort, owner)
      end

      # The classes that hold the module and may call the def, nil where any
      # may.
      # @rbs owner: String
      # @rbs name: String
      # @rbs held: Array[String]
      # @rbs seen: Set[[String, String]]
      #: (String, String, Array[String], Set[[String, String]]) -> Array[String]?
      def callers(owner, name, held, seen)
        return [] unless seen.add?([owner, name])
        return if @open.include?(name) || @open.include?(ANYWHERE)

        found = [] #: Array[String]
        (@named.fetch(name, []).to_a + @named.fetch(ANYWHERE, []).to_a).each do |from, within|
          if @modules.include?(from)
            # The module's own calls run on what calls the def they are in.
            above = within && callers(from, within, held, seen) or return
            found.concat(above)
          else
            # A def that calls the one above it stands ahead itself.
            found.concat(@known.below.call(held, from).select { within == name || !answered?(_1, owner, name) })
          end
        end
        found
      end

      # Whether a def of the tests answers the name on the class before the
      # module's does.
      # @rbs holder: String
      # @rbs owner: String
      # @rbs name: String
      #: (String, String, String) -> bool
      def answered?(holder, owner, name) = @known.ahead.call(holder, owner).any? { @written.include?([_1, name]) }

      # Whether a text names the module, or one that mixes it in, for
      # another use than a mixin.
      # @rbs name: String
      # @rbs seen: Set[String]
      #: (String, ?Set[String]) -> bool
      def handed?(name, seen = Set.new)
        return false unless seen.add?(name)

        @mixers.fetch(name, []).any? { handed?(_1, seen) } || @handed.any? { name == _1 || name.end_with?("::#{_1}") } || @others.any? { _1.include?(name.split("::").last.to_s) }
      end

      # The full name of a class or module that a body opens, nil where the
      # text does not say it.
      # @rbs owner: String?
      # @rbs path: Prism::Node
      #: (String?, Prism::Node) -> String?
      def within(owner, path)
        written = Implements.path(path) or return
        return written if owner.nil? || owner == "Object" || (path.is_a?(Prism::ConstantPathNode) && path.parent.nil?)

        "#{owner}::#{written}"
      end

      # @rbs node: Prism::Node
      # @rbs place: Place
      #: (Prism::Node, Place) -> void
      def walk(node, place)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          walk(node.superclass, place) if node.is_a?(Prism::ClassNode) && node.superclass
          owner = place.owner && !place.rebound ? within(place.owner, node.constant_path) : nil
          walk(node.body, place.with(owner: owner, method: nil, rebound: false)) if node.body
          return
        when Prism::SingletonClassNode
          walk(node.expression, place)
          walk(node.body, place.with(owner: nil, method: nil)) if node.body
          return
        when Prism::DefNode
          name = node.name.to_s
          mention(name, place.with(method: name)) if node.receiver.nil? && holds_super?(node)
          # A def at the top of a file is every object's, and one in a def or
          # on one object runs where the text does not say.
          place = place.with(method: name, owner: node.receiver || place.method || place.owner == "Object" ? nil : place.owner)
        when Prism::SymbolNode, Prism::StringNode
          @open << node.unescaped
          @handed << node.unescaped.delete_prefix("::")
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          @handed << node.slice.delete_prefix("::")
        when Prism::CallNode then return called(node, place)
        end
        node.compact_child_nodes.each { walk(_1, place) }
      end

      # @rbs node: Prism::CallNode
      # @rbs place: Place
      #: (Prism::CallNode, Place) -> void
      def called(node, place)
        receiver = node.receiver
        own = receiver.nil? || receiver.is_a?(Prism::SelfNode)
        own ? mention(node.name.to_s, place) : @open << node.name.to_s
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        by_name(node, given.first, own, place) if NAMING.include?(node.name)
        # A string that runs as Ruby may spell any call.
        @open << ANYWHERE if ClosedWorld::STRING_EVALS.include?(node.name) && (given.any? || node.block.nil?)
        walk(receiver, place) if receiver
        given.each do |each|
          next if mixin?(node, each, place)

          if own && (each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode))
            mention(each.unescaped, place)
            @handed << each.unescaped.delete_prefix("::")
          else
            walk(each, place)
          end
        end
        body = node.block or return
        walk(body, block_place(node, place))
      end

      # Where the block of a call runs.
      # @rbs node: Prism::CallNode
      # @rbs place: Place
      #: (Prism::CallNode, Place) -> Place
      def block_place(node, place)
        group = Specs.opening(node)&.then { @groups[_1] }
        return place.with(owner: group, method: nil, rebound: false) if group

        making = %i[new define].include?(node.name) && %w[Class Module Struct Data].include?(node.receiver&.slice.to_s.delete_prefix("::"))
        making || ELSEWHERE.include?(node.name) || SHARED.include?(node.name) ? place.with(rebound: true) : place
      end

      # A call of the name on self there.
      # @rbs name: String
      # @rbs place: Place
      #: (String, Place) -> void
      def mention(name, place)
        owner = place.owner
        if owner.nil? || place.rebound then @open << name
        else @named[name] << [owner, place.method]
        end
      end

      # A call that runs a method by a name it is given: any one, where the
      # text computes it. A class or a module holds no test's methods.
      # @rbs node: Prism::CallNode
      # @rbs named: Prism::Node?
      # @rbs own: bool
      # @rbs place: Place
      #: (Prism::CallNode, Prism::Node?, bool, Place) -> void
      def by_name(node, named, own, place)
        return if named.nil? || named.is_a?(Prism::SymbolNode) || named.is_a?(Prism::StringNode)
        return mention(ANYWHERE, place) if own

        @open << ANYWHERE unless node.receiver.is_a?(Prism::ConstantReadNode) || node.receiver.is_a?(Prism::ConstantPathNode)
      end

      # Whether an argument is a module that the call mixes into a class the
      # facts know to hold it.
      # @rbs call: Prism::CallNode
      # @rbs given: Prism::Node
      # @rbs place: Place
      #: (Prism::CallNode, Prism::Node, Place) -> bool
      def mixin?(call, given, place)
        return false unless %i[include prepend].include?(call.name) && place.method.nil? && Specs.constant(given)

        receiver = call.receiver
        # `config.include`, in the block of RSpec.configure (Specs.included).
        return typed?(call) if receiver.is_a?(Prism::LocalVariableReadNode) && place.owner == "Object" && call.name == :include

        into = receiver.nil? ? (place.owner unless place.rebound) : Specs.constant(receiver)&.delete_prefix("::")
        return false if into.nil?

        written = given.slice.delete_prefix("::")
        named = @modules.select { _1 == written || _1.end_with?("::#{written}") }
        named.each { @mixers[_1] << into } if @modules.include?(into)
        named.empty? || @modules.include?(into) || named.any? { @known.held.call(_1).include?(into) }
      end

      # Whether a `config.include` names its groups by nothing or by their
      # type, which is what the groups' signatures follow.
      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def typed?(call)
        metadata = call.arguments&.arguments&.last
        return !metadata.is_a?(Prism::SymbolNode) unless metadata.is_a?(Prism::KeywordHashNode)

        metadata.elements.all? do |each|
          each.is_a?(Prism::AssocNode) && each.key.is_a?(Prism::SymbolNode) && each.key.unescaped == "type" && each.value.is_a?(Prism::SymbolNode)
        end
      end

      # Whether a def calls the def above it.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def holds_super?(node)
        node.compact_child_nodes.any? { _1.is_a?(Prism::SuperNode) || _1.is_a?(Prism::ForwardingSuperNode) || (!_1.is_a?(Prism::DefNode) && holds_super?(_1)) }
      end
    end
  end
end
