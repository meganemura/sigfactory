# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "../names/held_constants"
require_relative "../outline"
require_relative "../trees"

module Sigfactory
  # Which modules the texts may put on an object of a library's class. It
  # reads where the name of a module stands as a value, since any code that
  # gets the module may mix it in, and lists the places that hand it to
  # nothing: the direct body of an own class that includes it, a question
  # about it, a receiver, and the front of a longer name. It is pure: the
  # texts in, the last names of the modules out. It knows Prism and nothing
  # of files, Rails, or what the booted app holds.
  class HandedModules
    # The methods of libraries that mix their arguments in, besides Ruby's
    # own mixers: a relation takes modules, and so does a refinement.
    LIBRARY_MIXERS = %i[extending extending! import_methods].freeze #: Array[Symbol]

    # The keyword that hands a module to a macro, as in
    # `has_many :lines, extend: Totals`.
    KEYWORD = "extend" #: String

    # The calls that take a module, or its name, and give it to no code: they
    # ask about it, say how it is loaded or seen, or name what a group of
    # examples is about. A group that mixes in `described_class` hands on a
    # value that is no constant.
    ASKING = %i[is_a? kind_of? instance_of? === == != < <= > >= include? equal? eql? describe context
      autoload private_constant public_constant deprecate_constant const_defined?].freeze #: Array[Symbol]

    # The calls on a module that give it back, or give it to a block as the
    # argument or as self.
    KEEPING = %i[itself then yield_self tap freeze dup clone presence class_eval module_eval class_exec module_exec instance_eval instance_exec].freeze #: Array[Symbol]

    # The nodes whose code runs on another self, or later.
    APART = [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

    # Where a text may give the words of an expectation to every object, a
    # class too.
    EXPECTS_ANYWHERE = /\b(?:include|extend|prepend|send|include_context)\b[^\n]*\bMatchers\b/ #: Regexp

    # A text that is the name of a constant.
    NAME = /\A(?:::)?(?:[A-Z]\w*::)*([A-Z]\w*)\z/ #: Regexp

    # The modules that may land on any object, nil where any module may.
    attr_reader :names #: Set[String]?

    # @rbs!
    #   type home = :own | :singleton | :object | :any

    # @rbs @found: Set[String]
    # @rbs @any: bool
    # @rbs @library: ^(String) -> bool
    # @rbs @opened: Set[String]
    # @rbs @own: Set[String]
    # @rbs @constants: HeldConstants
    # @rbs @boot: ClosedWorld::Boot
    # @rbs @modules: Set[String]
    # @rbs @held: Hash[String, Set[String?]]
    # @rbs @mirrors: Set[String]
    # @rbs @locals: Hash[Symbol, Array[Prism::Node?]]
    # @rbs @matchers: Set[Prism::Node]

    # Whether `expect` and `is_expected` are RSpec's alone, and given to
    # examples alone.
    # @rbs texts: Hash[String, String]
    # @rbs boot: ClosedWorld::Boot
    #: (Hash[String, String], ClosedWorld::Boot) -> bool
    def self.expects?(texts, boot)
      ClosedWorld::EXPECTING.none? { boot.own.include?(_1.name) } && texts.none? { |_, text| text.scrub.match?(EXPECTS_ANYWHERE) }
    end

    # The calls of `include` that are RSpec's matcher: those in what an
    # expectation is given, as `expect(page).to include(card.title)`. Ruby
    # runs `expect` first, and on a class, where `include` would mix a module
    # in, that raises.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.matchers(tree)
      found = [] #: Array[Prism::Node]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && expectation?(node.receiver)

        given = [node.arguments].compact #: Array[Prism::Node]
        given.each do |each|
          given.concat(each.compact_child_nodes.reject { |part| APART.any? { part.is_a?(_1) } })
          found << each if each.is_a?(Prism::CallNode) && each.name == :include && each.receiver.nil?
        end
      end
      found
    end

    # Whether a call on the node runs an expectation's first word before all
    # else.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.expectation?(node)
      return false unless node.is_a?(Prism::CallNode)

      node.receiver.nil? ? ClosedWorld::EXPECTING.include?(node.name) : expectation?(node.receiver)
    end

    # spaces are the classes and modules that the texts open, library says
    # of a name whether the signatures of a library declare it, and boot is
    # what the texts make modules with.
    # @rbs texts: Hash[String, String]
    # @rbs spaces: Array[Outline::Namespace]
    # @rbs library: ^(String) -> bool
    # @rbs boot: ClosedWorld::Boot
    #: (Hash[String, String], Array[Outline::Namespace], ^(String) -> bool, ClosedWorld::Boot) -> void
    def initialize(texts, spaces, library, boot)
      trees = texts.transform_values { Trees.of(_1).value }
      @library = library
      @opened = spaces.select { library.(_1.name) }.to_set { last(_1.name) }
      @own = spaces.to_set { last(_1.name) } - @opened
      @boot = boot
      @constants = HeldConstants.new(trees.values)
      @modules = spaces.select { _1.kind == "module" }.to_set { last(_1.name) }
      @found = Set.new
      @any = false
      @held = {}
      @mirrors = trees.each_value.flat_map { mirrors(_1, nil) }.to_set
      @locals = {}
      @matchers = Set.new.compare_by_identity
      plain = HandedModules.expects?(texts, @boot)
      trees.each do |path, tree|
        @matchers.merge(HandedModules.matchers(tree)) if plain && ClosedWorld.spec?(path)
        @locals = ClosedWorld.locals(texts.fetch(path))
        walk(tree, :any, [])
      end
      found = closed(@found)
      written = texts.each_value.flat_map { Outline.constant_writes(_1) }.to_set(&:to_s)
      @any ||= found.any? { _1.nil? || written.include?(_1) || @constants.held?(_1) }
      @names = @any ? nil : found.compact.to_set
    end

    private

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # The modules with those that their bodies mix in, nil for one that the
    # text does not settle.
    # @rbs found: Set[String]
    #: (Set[String]) -> Set[String?]
    def closed(found)
      names = found.to_a #: Array[String?]
      names.each { |name| names.concat(@held.fetch(name.to_s, Set.new).to_a - names) }
      names.to_set
    end

    # Home says what self is where a node runs: :own is the class or module
    # that the last of the bodies around it opens, one of the texts' own, or
    # a class that this module lands on. :singleton is its singleton class,
    # and :object an object of it, in an instance method. :any is any object.
    # @rbs node: Prism::Node
    # @rbs home: home
    # @rbs around: Array[String]
    #: (Prism::Node, home, Array[String]) -> void
    def walk(node, home, around)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        written = node.constant_path.slice
        full = written.start_with?("::") ? written.delete_prefix("::") : [*around.last, written].join("::")
        walk(node.superclass, home, around) if node.is_a?(Prism::ClassNode) && node.superclass
        body = node.body or return
        library = @opened.include?(last(written)) || @constants.opened?(written, around)
        walk(body, library ? :any : :own, [*around, full])
      when Prism::SingletonClassNode
        own = home == :own && node.expression.is_a?(Prism::SelfNode)
        walk(node.expression, home, around) unless own
        walk(node.body, own ? :singleton : :any, around) if node.body
      when Prism::DefNode
        [node.parameters, node.body].compact.each { walk(_1, self_of(node, home, around), around) }
      when Prism::LambdaNode then inside(node, home == :object ? home : :any, around)
      when Prism::CallNode then call(node, home, around)
      when Prism::ConstantReadNode, Prism::ConstantPathNode then value(node.name.to_s)
      when Prism::SelfNode then value(last(around.last.to_s)) unless home == :object
      when Prism::StringNode, Prism::SymbolNode then value(node.unescaped.scrub[NAME, 1].to_s)
      when Prism::DefinedNode then nil
      when Prism::WhenNode, Prism::RescueNode, Prism::InNode, Prism::MatchPredicateNode, Prism::MatchRequiredNode
        asked = asked(node)
        node.compact_child_nodes.each { walk(_1, home, around) unless asked.include?(_1) }
      else inside(node, home, around)
      end
    end

    # What a node compares a value with.
    # @rbs node: Prism::WhenNode | Prism::RescueNode | Prism::InNode | Prism::MatchPredicateNode | Prism::MatchRequiredNode
    #: (Prism::WhenNode | Prism::RescueNode | Prism::InNode | Prism::MatchPredicateNode | Prism::MatchRequiredNode) -> Array[Prism::Node]
    def asked(node)
      case node
      when Prism::WhenNode then node.conditions
      when Prism::RescueNode then node.exceptions
      else [node.pattern]
      end
    end

    # @rbs node: Prism::Node
    # @rbs home: home
    # @rbs around: Array[String]
    #: (Prism::Node, home, Array[String]) -> void
    def inside(node, home, around) = node.compact_child_nodes.each { walk(_1, home, around) }

    # @rbs name: String
    #: (String) -> void
    def value(name)
      @found << name if @modules.include?(name)
    end

    # @rbs node: Prism::CallNode
    # @rbs home: home
    # @rbs around: Array[String]
    #: (Prism::CallNode, home, Array[String]) -> void
    def call(node, home, around)
      block = node.block if node.block.is_a?(Prism::BlockNode)
      matcher = @matchers.include?(node)
      mixed = ClosedWorld.handed_modules(node) unless matcher
      if mixed then mix(node, mixed, home, around)
      else hand_on(node, around)
      end
      name, given = Redefined.sent(node)
      code = given.first if ClosedWorld::STRING_EVALS.include?(name)
      walk(Trees.parse(code.unescaped).value, :any, around) if code.is_a?(Prism::StringNode)
      receiver = node.receiver
      walk(receiver, home, around) if receiver && (KEEPING.include?(node.name) || !plain?(receiver))
      arguments = node.arguments&.arguments || [] #: Array[Prism::Node]
      arguments += [node.block].compact unless block
      arguments.each { walk(_1, home, around) unless (mixed || matcher || ASKING.include?(node.name)) && (plain?(_1) || word?(_1)) }
      walk(block, block_home(node, home), around) if block
    end

    # The block of a concern runs on the classes that the concern lands on.
    # @rbs node: Prism::CallNode
    # @rbs home: home
    #: (Prism::CallNode, home) -> home
    def block_home(node, home)
      return home if ClosedWorld::LEXICAL_BLOCKS.include?(node.name)

      home == :object || (node.receiver.nil? && node.arguments.nil? && Redefined::HOOKS.include?(node.name)) ? home : :any
    end

    # A method of a module is one of the module's own objects too where the
    # module extends itself.
    # @rbs node: Prism::DefNode
    # @rbs home: home
    # @rbs around: Array[String]
    #: (Prism::DefNode, home, Array[String]) -> home
    def self_of(node, home, around)
      return :own if home == :singleton && node.receiver.nil?
      return :any unless home == :own
      return node.receiver.is_a?(Prism::SelfNode) ? :own : :any if node.receiver

      @mirrors.include?(last(around.last.to_s)) ? :any : :object
    end

    # The last names of the modules that hold their own methods.
    # @rbs node: Prism::Node
    # @rbs around: String?
    #: (Prism::Node, String?) -> Array[String]
    def mirrors(node, around)
      around = last(node.constant_path.slice) if node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::ClassNode)
      found = node.compact_child_nodes.flat_map { mirrors(_1, around) }
      return found unless node.is_a?(Prism::CallNode)

      name, given = Redefined.sent(node)
      host = constant?(node.receiver) ? last(node.receiver&.slice.to_s) : around.to_s
      itself = name == :extend && given.any? { _1.is_a?(Prism::SelfNode) || (constant?(_1) && last(_1.slice) == host) }
      name == :module_function || itself ? [host, *found] : found
    end

    # @rbs node: Prism::CallNode
    # @rbs mixed: Array[Prism::Node?]
    # @rbs home: home
    # @rbs around: Array[String]
    #: (Prism::CallNode, Array[Prism::Node?], home, Array[String]) -> void
    def mix(node, mixed, home, around)
      receiver = node.receiver
      direct = receiver.nil? || receiver.is_a?(Prism::SelfNode)
      name = Redefined.sent(node).first
      # `extend self` puts a module on itself, wherever it stands.
      mixed = mixed.reject { _1.is_a?(Prism::SelfNode) } if direct && name == :extend
      # append_features and its kin put their receiver on their argument.
      into = ClosedWorld::MIXES_INTO.include?(name)
      if !into && (direct ? %i[own singleton].include?(home) : own?(receiver))
        host = direct ? last(around.last.to_s) : last(receiver&.slice.to_s)
        (@held[host] ||= Set.new).merge(mixed.flat_map { constant?(_1) ? [last(_1&.slice.to_s)] : made(_1, around) || [nil] })
      else
        mixed.each { hand(_1, home, around) }
      end
    end

    # Whether a receiver is a class or a module of the texts' own.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def own?(node)
      written = node&.slice.to_s.delete_prefix("::")
      constant?(node) && @own.include?(last(written)) && !@library.(written) && !@library.(last(written)) && !@constants.held?(written)
    end

    # What a call hands to a library that is known to mix it in. A module
    # that any other call takes is a value, which the walk counts.
    # @rbs node: Prism::CallNode
    # @rbs around: Array[String]
    #: (Prism::CallNode, Array[String]) -> void
    def hand_on(node, around)
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      return given.each { hand(_1, :any, around) } if LIBRARY_MIXERS.include?(node.name)

      keywords = given.last
      return unless keywords.is_a?(Prism::KeywordHashNode)

      keywords.elements.each do |pair|
        next unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && key.unescaped == KEYWORD

        value = pair.value
        (value.is_a?(Prism::ArrayNode) ? value.elements : [value]).each { |part| hand(part, :any, around) }
      end
    end

    # @rbs node: Prism::Node?
    # @rbs home: home
    # @rbs around: Array[String]
    #: (Prism::Node?, home, Array[String]) -> void
    def hand(node, home, around)
      if constant?(node) then @found << last(node&.slice.to_s)
      elsif node.is_a?(Prism::SelfNode) && home == :own && @modules.include?(last(around.last.to_s)) then @found << last(around.last.to_s)
      elsif (made = made(node, around)) then @found.merge(made)
      else @any = true
      end
    end

    # The names of the bodies that the defs of a module with no name count
    # for, where the text shows that the value is such a module: a
    # Module.new, a local that holds one, what a method that ends with one
    # gives, or the module of an app's routes. Else nil.
    # @rbs node: Prism::Node?
    # @rbs around: Array[String]
    #: (Prism::Node?, Array[String]) -> Array[String]?
    def made(node, around)
      case node
      when Prism::LocalVariableReadNode
        written = @locals.fetch(node.name, [])
        made(written.first, around) if written.one? && !written.first.is_a?(Prism::LocalVariableReadNode)
      when Prism::CallNode
        receiver = node.receiver&.slice.to_s.delete_prefix("::")
        return around.map { last(_1) } if receiver == "Module" && node.name == :new && !@boot.own.include?("new")
        return [last(receiver)] if @boot.made.include?("#{last(receiver)}.#{node.name}")

        [] if %i[url_helpers mounted_helpers].include?(node.name) && receiver.end_with?(".routes") && node.arguments.nil?
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def plain?(node) = constant?(node) || node.is_a?(Prism::SelfNode)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def word?(node) = node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)
  end
end
