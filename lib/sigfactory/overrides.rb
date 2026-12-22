# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "outline"
require_relative "redefined"

module Sigfactory
  # The methods that a class below may answer with a body no namespace lists:
  # `Sub.class_eval { def title = 1 }`, `def Sub.title`, a def in the block of
  # `Class.new(Base)`, a def in a def. A call that the checker reads as
  # Base#title gets that body on such an object, so Base#title has no result
  # that holds for every call. Pure: texts and outlines in, the place of the
  # other body out. It knows Prism and nothing of Steep, Rails, or files; the
  # caller says which classes stand in one ancestry.
  #
  # A method that a namespace lists is not asked about here. The family of a
  # method (Signatures::Writer#own_methods) compares its body with the others.
  #
  # A file that the check leaves out, and that the boot does not load, may
  # still run later and make a class below one of the app's. No namespace
  # lists that class, so it is one of the unread here.
  class Overrides
    # What a superclass is written as where it makes a new class of its own.
    MAKES = [["Struct", :new], ["Data", :define]].freeze #: Array[[String, Symbol]]

    # A class or module that an unread text states: the last names of what it
    # stands below and of what it mixes in, and its methods with the side of
    # each.
    Space = Data.define(
      :name, #: String
      :path, #: String
      :parents, #: Array[String]
      :mixins, #: Array[String]
      :defined #: Set[[String, bool]]
    )

    # The calls that run their block on an object of another class.
    MOVES = %i[class_eval class_exec module_eval module_exec instance_eval instance_exec define_method define_singleton_method new tap then].to_set.freeze #: Set[Symbol]

    # The classes and modules of the texts whose ancestry no text settles, by
    # name: each may stand below any class. In `class Sub < pick`, a call gives
    # the superclass, and in `Parent = Base` or `Sub = Class.new(Base)` a
    # constant does that is written with a value.
    attr_reader :loose #: Set[String]

    # @rbs @named: Hash[String, Array[Redefined::Definition]]
    # @rbs @open: Array[Redefined::Definition]

    # The classes and modules of the unread texts.
    attr_reader :unread #: Array[Space]

    # The variables that an unread text writes, each with the place: by the
    # class and the name where the write is on self in a class statement, and
    # by the name alone where it may be on any object.
    attr_reader :written_on #: Hash[[String, String], String]
    attr_reader :written_anywhere #: Hash[String, String]

    # outlines are the namespaces of the texts, and settled the names of those
    # whose superclass the booted app gave. unread are the texts among them
    # that the outlines do not hold.
    # @rbs texts: Hash[String, String]
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs settled: Set[String]
    # @rbs unread: Hash[String, String]
    # @rbs hooks: Array[String]
    #: (Hash[String, String], Array[Outline::Namespace], Set[String], ?unread: Hash[String, String], ?hooks: Array[String]) -> void
    def initialize(texts, outlines, settled, unread: {}, hooks: [])
      @open, named = Redefined.definitions(texts).reject { _1.owners.nil? }.partition { _1.names.nil? || _1.names.any?(Regexp) }
      @named = {}
      named.each { |each| (each.names || []).each { |name| (@named[name.to_s] ||= []) << each } }
      written, any = values(texts)
      stated = unread.flat_map { |path, text| Outline.of(text, hooks: hooks).map { |outline| [path, outline] } } #: Array[[String, Outline::Namespace]]
      outlines += stated.map(&:last)
      held = outlines.to_set { last(_1.name) }
      @loose = outlines.reject { settled.include?(_1.name) }.select { loose?(_1, written, held, any) }.to_set(&:name)
      @unread = stated.map { |path, outline| space(path, outline) }
      # A module that the text does not name may be any.
      @loose.merge(@unread.select { |each| each.mixins.any? { written.include?(_1) } }.map(&:name))
      @written_on = {}
      @written_anywhere = {}
      unread.each { |path, text| variables(path, Prism.parse(text).value, [], true) }
      mix(texts)
    end

    # The place of a definition of the name that may answer ahead of a listed
    # method, or nil. listed says whether a namespace lists the method of an
    # owner, and below whether an owner may stand in one ancestry with it.
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs listed: ^(String) -> bool
    # @rbs below: ^(String) -> bool
    #: (String, bool, ^(String) -> bool, ^(String) -> bool) -> String?
    def place(name, singleton, listed, below)
      found = [*@named[name], *@open].find do |each|
        next unless each.singleton.nil? || each.singleton == singleton
        next unless each.names.nil? || ClosedWorld.gives?(each, name)

        (each.owners || []).any? { |owner| !listed.(owner) && below.(owner) }
      end
      return "#{found.label} at #{found.path}:#{found.line}" if found

      space = @unread.find { |each| each.defined.include?([name, singleton]) && below.(each.name) }
      space && "#{space.name}#{singleton ? "." : "#"}#{name} in #{space.path}"
    end

    private

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # Whether no text settles the superclass of a class. held is what the
    # texts define, and any says that one of them writes a constant that it
    # does not name, which may then be any that no text defines.
    # @rbs outline: Outline::Namespace
    # @rbs written: Set[String]
    # @rbs held: Set[String]
    # @rbs any: bool
    #: (Outline::Namespace, Set[String], Set[String], bool) -> bool
    def loose?(outline, written, held, any)
      return true if outline.kind == "class" && written.include?(last(outline.name))

      parent = outline.superclass&.path
      return false if parent.nil?

      path = parent[/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/]
      # `ActiveRecord::Migration[8.1]` is the library's to answer.
      library = parent[/\A((?:::)?[A-Z]\w*(?:::[A-Z]\w*)*)\[\d+(?:\.\d+)?\]\z/, 1] unless path
      return !makes?(Prism.parse(parent).value.statements.body.first) unless path || library
      return true if written.include?(last((path || library).to_s))

      library ? held.include?(last(library)) : any && !held.include?(last(path.to_s))
    end

    # Whether a value is a new class that stands below none of the project's.
    # A call on that class may give any other (`Struct.new(:a).then { Base }`).
    # @rbs value: Prism::Node?
    #: (Prism::Node?) -> bool
    def makes?(value)
      value.is_a?(Prism::CallNode) && MAKES.include?([value.receiver&.slice.to_s.delete_prefix("::"), value.name])
    end

    # @rbs path: String
    # @rbs outline: Outline::Namespace
    #: (String, Outline::Namespace) -> Space
    def space(path, outline)
      Space.new(name: outline.name, path: path, parents: [outline.superclass].compact.map { last(_1.path) },
                mixins: [*outline.includes, *outline.extends].map { last(_1.path) },
                defined: outline.defined_methods.to_set { [_1.name, _1.singleton] })
    end

    # Records on each unread class the variables that a module it mixes in
    # writes, whichever text states the module.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def mix(texts)
      return if @unread.all? { _1.mixins.empty? }

      own = @written_on
      @written_on = {}
      mixed = {} #: Hash[String, Array[String]]
      texts.each do |path, text|
        next unless text.include?("module")

        variables(path, Prism.parse(text).value, [], true)
        Outline.of(text).each { |outline| (mixed[last(outline.name)] ||= []).concat([*outline.includes, *outline.extends].map { last(_1.path) }) }
      end
      writes = @written_on.group_by { |(owner, _), _| last(owner) }
      @written_on = own
      @unread.each do |space|
        names = space.mixins.uniq
        names.each { |name| names.concat((mixed[name] || []) - names) }
        names.flat_map { writes[_1] || [] }.each { |(_, name), place| @written_on[[space.name, name]] ||= place }
      end
    end

    # Records the instance variables that a text writes. nesting holds the
    # names of the class statements around the node, and own says whether self
    # there is of the innermost one, or the program's own object.
    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs own: bool
    #: (String, Prism::Node, Array[String], bool) -> void
    def variables(path, node, nesting, own)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        nesting = name.start_with?("::") ? [name.delete_prefix("::")] : [*nesting, name]
        own = true
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        if !nesting.empty? && Outline::MIXERS.include?(node.name) && given.any? { !_1.is_a?(Prism::ConstantReadNode) && !_1.is_a?(Prism::ConstantPathNode) && !_1.is_a?(Prism::SelfNode) }
          @loose << nesting.join("::")
        end
        block = node.block
        if block.is_a?(Prism::BlockNode) && (MOVES.include?(node.name) || (nesting.empty? && node.receiver))
          node.compact_child_nodes.each { variables(path, _1, nesting, own && !_1.equal?(block)) }
          return
        end
      when Prism::DefNode
        own &&= node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) || node.receiver&.slice == nesting.last
      when Prism::SingletonClassNode
        own &&= node.expression.is_a?(Prism::SelfNode)
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode,
           Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
        place = "#{path}:#{node.location.start_line}"
        if !own then @written_anywhere[node.name.to_s] ||= place
        elsif !nesting.empty? then @written_on[[nesting.join("::"), node.name.to_s]] ||= place
        end
      end
      node.compact_child_nodes.each { variables(path, _1, nesting, own) }
    end

    # The last names of the constants that a text writes with a value other
    # than a literal, and whether a text writes one it does not name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> [Set[String], bool]
    def values(texts)
      found = Set.new #: Set[String]
      any = false
      texts.each_value do |text|
        nodes = [Prism.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode then found << node.name.to_s if class?(node.value)
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode then found << node.target.name.to_s if class?(node.value)
          when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then found << node.name.to_s
          when Prism::SymbolNode, Prism::StringNode then any = true if node.unescaped == "const_set"
          when Prism::CallNode
            next unless node.name == :const_set

            name = node.arguments&.arguments&.first
            name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) ? found << name.unescaped : any = true
          end
        end
      end
      [found, any]
    end

    # Whether a value may be a class with a superclass of the project's.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def class?(value)
      return false if makes?(value)

      Redefined::Walk::LITERALS.none? { value.is_a?(_1) }
    end
  end
end
