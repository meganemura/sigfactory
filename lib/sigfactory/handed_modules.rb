# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "held_constants"
require_relative "outline"

module Sigfactory
  # Which modules the texts may put on an object of a library's class. The
  # direct body of a class or a module of the texts' own that includes,
  # prepends, or extends one puts it on that class alone. Every other place
  # that hands a module to a mixer, or to a method of a library that may be
  # one, may put it anywhere. It is pure: the texts in, the last names of
  # the modules out. It knows Prism and nothing of files, Rails, or what the
  # booted app holds.
  class HandedModules
    # The methods of libraries that mix their arguments in, besides Ruby's
    # own mixers: a relation takes modules, and so does a refinement.
    LIBRARY_MIXERS = %i[extending extending! import_methods].freeze #: Array[Symbol]

    # The keyword that hands a module to a macro, as in
    # `has_many :lines, extend: Totals`.
    KEYWORD = "extend" #: String

    # The calls that take a module and mix it into no object: they ask about
    # it, or name what a group of examples is about. A group that mixes in
    # `described_class` hands on a value that is no constant.
    ASKING = %i[is_a? kind_of? instance_of? === == != < <= > >= include? describe context].freeze #: Array[Symbol]

    # Where the code of a body runs.
    # own: self is a class or module of the texts' own. top: self is the
    # main object, whose include reaches Object. any: it may be any object.

    # The modules that may land on any object, nil where any module may.
    attr_reader :names #: Set[String]?

    # The modules that only the top of a file includes. Object holds them,
    # so they answer after every other class.
    attr_reader :above #: Set[String]

    # @rbs @found: Set[String]
    # @rbs @any: bool
    # @rbs @library: ^(String) -> bool
    # @rbs @opened: Set[String]
    # @rbs @own: Set[String]
    # @rbs @constants: HeldConstants
    # @rbs @boot: ClosedWorld::Boot
    # @rbs @modules: Set[String]
    # @rbs @locals: Hash[Symbol, Array[Prism::Node?]]

    # spaces are the classes and modules that the texts open, library says
    # of a name whether the signatures of a library declare it, and boot is
    # what the texts make modules with.
    # @rbs texts: Hash[String, String]
    # @rbs spaces: Array[Outline::Namespace]
    # @rbs library: ^(String) -> bool
    # @rbs boot: ClosedWorld::Boot
    #: (Hash[String, String], Array[Outline::Namespace], ^(String) -> bool, ClosedWorld::Boot) -> void
    def initialize(texts, spaces, library, boot)
      trees = texts.transform_values { Prism.parse(_1).value }
      @library = library
      @opened = spaces.select { library.(_1.name) }.to_set { last(_1.name) }
      @own = spaces.to_set { last(_1.name) } - @opened
      @boot = boot
      @constants = HeldConstants.new(trees.values)
      @modules = spaces.select { _1.kind == "module" }.to_set { last(_1.name) }
      @found = Set.new
      @above = Set.new
      @any = false
      @locals = {}
      trees.each do |path, tree|
        @locals = ClosedWorld.locals(texts.fetch(path))
        walk(tree, :top, [])
      end
      written = texts.each_value.flat_map { Outline.constant_writes(_1) }.to_set(&:to_s)
      @any ||= (@found | @above).any? { written.include?(_1) || @constants.held?(_1) }
      @names = @any ? nil : @found
    end

    private

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # Around holds the full names of the bodies that a node stands in.
    # @rbs node: Prism::Node
    # @rbs home: :own | :top | :any
    # @rbs around: Array[String]
    #: (Prism::Node, :own | :top | :any, Array[String]) -> void
    def walk(node, home, around)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        written = node.constant_path.slice
        full = written.start_with?("::") ? written.delete_prefix("::") : [*around.last, written].join("::")
        walk(node.superclass, home, around) if node.is_a?(Prism::ClassNode) && node.superclass
        body = node.body or return
        library = @opened.include?(last(written)) || @constants.opened?(written, around)
        walk(body, library ? :any : :own, [*around, full])
      when Prism::SingletonClassNode then inside(node, home == :own && node.expression.is_a?(Prism::SelfNode) ? :own : :any, around)
      when Prism::DefNode, Prism::LambdaNode then inside(node, :any, around)
      when Prism::CallNode then call(node, home, around)
      else inside(node, home, around)
      end
    end

    # @rbs node: Prism::Node
    # @rbs home: :own | :top | :any
    # @rbs around: Array[String]
    #: (Prism::Node, :own | :top | :any, Array[String]) -> void
    def inside(node, home, around) = node.compact_child_nodes.each { walk(_1, home, around) }

    # @rbs node: Prism::CallNode
    # @rbs home: :own | :top | :any
    # @rbs around: Array[String]
    #: (Prism::CallNode, :own | :top | :any, Array[String]) -> void
    def call(node, home, around)
      block = node.block if node.block.is_a?(Prism::BlockNode)
      mixed = ClosedWorld.handed_modules(node)
      direct = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      if mixed then mix(node, mixed, direct, home, around)
      elsif !ASKING.include?(node.name) then pass(node, around)
      end
      name, given = Redefined.sent(node)
      code = given.first if ClosedWorld::STRING_EVALS.include?(name)
      walk(Prism.parse(code.unescaped).value, :any, around) if code.is_a?(Prism::StringNode)
      (node.compact_child_nodes - [block].compact).each { walk(_1, home, around) }
      walk(block, ClosedWorld::LEXICAL_BLOCKS.include?(node.name) ? home : :any, around) if block
    end

    # @rbs node: Prism::CallNode
    # @rbs mixed: Array[Prism::Node?]
    # @rbs direct: bool
    # @rbs home: :own | :top | :any
    # @rbs around: Array[String]
    #: (Prism::CallNode, Array[Prism::Node?], bool, :own | :top | :any, Array[String]) -> void
    def mix(node, mixed, direct, home, around)
      return if direct ? home == :own : own?(node.receiver)

      mixed.each do |each|
        # `extend self` puts a module on itself, wherever it stands.
        next if each.is_a?(Prism::SelfNode) && direct && node.name == :extend

        # Rails keeps what a file includes at its top on Object.
        direct && home == :top && node.name == :include && constant?(each) ? @above << last(each&.slice.to_s) : hand(each, around)
      end
    end

    # Whether a receiver is a class or a module of the texts' own.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def own?(node)
      written = node&.slice.to_s.delete_prefix("::")
      constant?(node) && @own.include?(last(written)) && !@library.(written) && !@library.(last(written)) && !@constants.held?(written)
    end

    # What a call that is no mixer of Ruby's hands on: any module that it
    # names, since the texts do not show what a library does with one.
    # @rbs node: Prism::CallNode
    # @rbs around: Array[String]
    #: (Prism::CallNode, Array[String]) -> void
    def pass(node, around)
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      return given.each { hand(_1, around) } if LIBRARY_MIXERS.include?(node.name)

      given.each do |each|
        if each.is_a?(Prism::KeywordHashNode) || each.is_a?(Prism::HashNode)
          each.elements.each do |pair|
            next unless pair.is_a?(Prism::AssocNode)

            key = pair.key
            key.is_a?(Prism::SymbolNode) && key.unescaped == KEYWORD ? parts(pair.value).each { |value| hand(value, around) } : name(pair.value)
          end
        else name(each)
        end
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def name(node)
      parts(node).each { |each| @found << last(each.slice) if constant?(each) && @modules.include?(last(each.slice)) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def parts(node) = node.is_a?(Prism::ArrayNode) ? node.elements.flat_map { parts(_1) } : [node]

    # @rbs node: Prism::Node?
    # @rbs around: Array[String]
    #: (Prism::Node?, Array[String]) -> void
    def hand(node, around)
      if constant?(node) then @found << last(node&.slice.to_s)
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
  end
end
