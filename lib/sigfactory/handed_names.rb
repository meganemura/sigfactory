# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "kept_objects"
require_relative "name_definers"
require_relative "outline"

module Sigfactory
  # Finds a text that hands a name in hand to a method of a library that
  # defines one by it, as `Data.define(*header)` and `klass.scope(name, body)`
  # do, where the name may be one of those asked about.
  #
  # Pure: the tree of each text and the methods that NameDefiners found in the
  # libraries in, a place out. A call counts by its name unless something
  # shows that it reaches no such method: a def of its own class that answers
  # first, or a receiver that cannot be what the method is called on. It knows
  # Prism and nothing of files.
  class HandedNames
    # What gives the same name again.
    SAME = %i[dup freeze itself strip to_s to_sym].freeze #: Array[Symbol]

    # What gives a new class or module.
    MAKES = %w[Class.new Data.define Module.new Struct.new].freeze #: Array[String]

    # Where a node stands: the class or the module around it, by the last part
    # of its name, what self is there (`:body` for the class itself, `:object`
    # for one of its objects, `:routes` in the block that draws them,
    # `:view` in a template, `:any` where a call may have changed it), the name of the def, whether the node
    # runs after the boot, and the locals of the text that hold a new object.
    Place = Data.define(
      :owner, #: String?
      :module, #: bool
      :side, #: Symbol
      :method, #: Symbol?
      :later, #: bool
      :objects #: Set[Symbol]
    )

    # @rbs @trees: Hash[String, Prism::Node]
    # @rbs @ran: Set[String]
    # @rbs @views: Set[String]
    # @rbs @definers: Hash[String, Array[NameDefiners::Definer]]
    # @rbs @asked: Array[String]
    # @rbs @defs: Set[[String, Symbol, String]]
    # @rbs @named: Set[String]
    # @rbs @above: Set[String]
    # @rbs @held: Set[String]
    # @rbs @passed: Set[String]

    # ran are the paths that the boot loaded, and views the ones of templates.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs ran: Set[String]
    # @rbs views: Set[String]
    # @rbs definers: Array[NameDefiners::Definer]
    #: (Hash[String, Prism::Node], Set[String], Set[String], Array[NameDefiners::Definer]) -> void
    def initialize(trees, ran, views, definers)
      @trees = trees
      @ran = ran
      @views = views
      @definers = definers.group_by(&:name)
      @asked = [] #: Array[String]
      @defs = Set.new #: Set[[String, Symbol, String]]
      @named = Set.new #: Set[String]
      @above = Set.new #: Set[String]
      @held = Set.new #: Set[String]
      @passed = Set.new #: Set[String]
      trees.each_value { note(_1, [], false) }
    end

    # Each such place, as `path:line`.
    # @rbs asked: Array[String]
    #: (Array[String]) -> Array[String]
    def places(asked)
      @asked = asked
      @trees.flat_map do |path, root|
        found = [] #: Array[Integer]
        walk(root, Place.new(owner: nil, module: false, side: @views.include?(path) ? :view : :any, method: nil, later: !@ran.include?(path), objects: objects(root)), found)
        found.uniq.map { "#{path}:#{_1}" }
      end
    end

    private

    # Notes the defs of each class, the constants that hold a value, and the
    # names that stand above a class or go to a mixer.
    # @rbs node: Prism::Node
    # @rbs owner: Array[String]
    # @rbs singleton: bool
    #: (Prism::Node, Array[String], bool) -> void
    def note(node, owner, singleton)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        above = node.superclass if node.is_a?(Prism::ClassNode)
        [node.constant_path, above].compact.each { |each| (0..owner.size).each { |size| @above << [*owner.first(size), each.slice.delete_prefix("::")].join("::") } }
        owner += node.constant_path.slice.split("::").reject(&:empty?)
        singleton = false
      when Prism::SingletonClassNode then singleton = true
      when Prism::DefNode then @defs << [owner.last.to_s, singleton || node.receiver ? :body : :object, node.name.to_s]
      when Prism::ConstantWriteNode then @held << node.name.to_s unless made?(node.value)
      when Prism::ConstantReadNode, Prism::ConstantPathNode then @named << node.name.to_s
      end
      node.compact_child_nodes.each do |each|
        @passed << last(each).to_s unless last(each).nil? || plain?(node, each)
        note(each, owner, singleton)
      end
    end

    # The locals of a text that nothing but `SomeClass.new` gives a value.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Set[Symbol]
    def objects(root)
      new, other = Set.new, Set.new #: [Set[Symbol], Set[Symbol]]
      nodes = [root] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        name = KeptObjects.written(node) or next
        value = node.value if node.is_a?(Prism::LocalVariableWriteNode)
        (value.is_a?(Prism::CallNode) && value.name == :new && last(value.receiver) && !made?(value) ? new : other) << name
      end
      new - other
    end

    # Whether a value is a new class or module.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def made?(value) = value.is_a?(Prism::CallNode) && MAKES.include?("#{last(value.receiver)}.#{value.name}")

    # Whether a node uses a constant below it other than as a value.
    # @rbs node: Prism::Node
    # @rbs each: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def plain?(node, each)
      case node
      when Prism::ConstantPathNode, Prism::ClassNode, Prism::ModuleNode, Prism::RescueNode then true
      when Prism::CallNode then node.receiver.equal?(each)
      else false
      end
    end

    # @rbs node: Prism::Node
    # @rbs place: Place
    # @rbs found: Array[Integer]
    #: (Prism::Node, Place, Array[Integer]) -> void
    def walk(node, place, found)
      case node
      when Prism::ClassNode, Prism::ModuleNode then place = place.with(owner: last(node.constant_path), module: node.is_a?(Prism::ModuleNode), side: :body)
      when Prism::SingletonClassNode then place = place.with(side: :singleton)
      when Prism::DefNode then place = place.with(side: place.side == :singleton || node.receiver ? :body : :object, method: node.name, later: true)
      when Prism::LambdaNode, Prism::BlockNode then place = place.with(side: place.side == :view ? :view : :any, later: true) unless place.side == :routes
      when Prism::CallNode
        found << node.location.start_line if place.later && hands?(node, place)
        # The boot ran the block that draws the routes.
        if node.name == :draw && !place.later && (block = node.block).is_a?(Prism::BlockNode)
          return (body = block.body) && walk(body, place.with(side: :routes), found)
        end
      when Prism::SuperNode, Prism::ForwardingSuperNode then found << node.location.start_line if place.method && above?(node, place)
      end
      node.compact_child_nodes.each { walk(_1, place, found) }
    end

    # @rbs call: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> bool
    def hands?(call, place)
      given = call.arguments&.arguments || []
      name = call.name.to_s
      sent = NameDefiners::SENDS.include?(name) && given.any? && Outline.spelled(given.fetch(0))
      name, given = sent.to_s, given.drop(1) if sent
      return false if given.empty?

      @definers.fetch(name, []).any? { |each| reaches?(call.receiver, each, place, sent ? true : false) && takes?(given, each, place) }
    end

    # Whether a def of the texts hands on to the library's method that it
    # stands in front of.
    # @rbs node: Prism::SuperNode | Prism::ForwardingSuperNode
    # @rbs place: Place
    #: (Prism::SuperNode | Prism::ForwardingSuperNode, Place) -> bool
    def above?(node, place)
      given = node.is_a?(Prism::SuperNode) ? node.arguments&.arguments || [] : nil
      @definers.fetch(place.method.to_s, []).any? { |each| (each.kind != "singleton" || opened?(each)) && (place.side != :object || each.within) && (given.nil? || takes?(given, each, place)) }
    end

    # Whether a call on the receiver may reach the method.
    # @rbs receiver: Prism::Node?
    # @rbs definer: NameDefiners::Definer
    # @rbs place: Place
    # @rbs sent: bool
    #: (Prism::Node?, NameDefiners::Definer, Place, bool) -> bool
    def reaches?(receiver, definer, place, sent)
      return own?(definer, place) if receiver.nil? || receiver.is_a?(Prism::SelfNode)
      return false if definer.hidden && !sent

      name = last(receiver)
      return definer.kind != "singleton" || @passed.include?(definer.owner.split("::").last.to_s) if name.nil? && !(receiver.is_a?(Prism::LocalVariableReadNode) && place.objects.include?(receiver.name))
      return definer.kind != "singleton" && !definer.owner.end_with?("ClassMethods") if name.nil?
      return true if @held.include?(name)
      return false if @defs.include?([name, :body, definer.name])

      case definer.kind
      when "singleton" then definer.owner.split("::").last == name || opened?(definer)
      when "core" then true
      when "class" then name.match?(/\A[A-Z0-9_]+\z/)
      else definer.extended || spelled?(definer)
      end
    end

    # Whether self may answer with the method.
    # @rbs definer: NameDefiners::Definer
    # @rbs place: Place
    #: (NameDefiners::Definer, Place) -> bool
    def own?(definer, place)
      sides = place.side == :any ? %i[body object] : [place.side]
      return false if place.owner && sides.any? { @defs.include?([place.owner.to_s, _1, definer.name]) }
      return true if definer.kind == "core"
      return opened?(definer) if definer.kind == "singleton"
      return definer.within if definer.kind == "class" && place.side == :view
      return true unless place.side == :object && !place.module

      definer.within || spelled?(definer)
    end

    # Whether the texts open the method's owner or a class below it.
    # @rbs definer: NameDefiners::Definer
    #: (NameDefiners::Definer) -> bool
    def opened?(definer) = @above.include?(definer.owner)

    # @rbs definer: NameDefiners::Definer
    #: (NameDefiners::Definer) -> bool
    def spelled?(definer) = @named.include?(definer.owner.split("::").last.to_s)

    # @rbs given: Array[Prism::Node]
    # @rbs definer: NameDefiners::Definer
    # @rbs place: Place
    #: (Array[Prism::Node], NameDefiners::Definer, Place) -> bool
    def takes?(given, definer, place)
      given.each_with_index.any? { |node, index| handed?(node, index, definer, place) }
    end

    # @rbs node: Prism::Node
    # @rbs index: Integer
    # @rbs definer: NameDefiners::Definer
    # @rbs place: Place
    #: (Prism::Node, Integer, NameDefiners::Definer, Place) -> bool
    def handed?(node, index, definer, place)
      meets = ->(at) { definer.places.any? { NameDefiners.meets?(_1, at) } } #: ^(String) -> bool
      return meets.call("0+") if node.is_a?(Prism::ForwardingArgumentsNode)
      return meets.call(node.is_a?(Prism::SplatNode) ? "#{index}+" : index.to_s) && open?(node, place) unless node.is_a?(Prism::KeywordHashNode)

      node.elements.any? do |each|
        key = Outline.spelled(each.key) if each.is_a?(Prism::AssocNode)
        key && each.is_a?(Prism::AssocNode) ? meets.call("#{key}:") && open?(each.value, place) : meets.call("**") && open?(each, place)
      end || (!definer.keywords && meets.call(index.to_s) && open?(node, place))
    end

    # Whether a value may be, or hold, one of the names, with no text that
    # spells it.
    # @rbs node: Prism::Node?
    # @rbs place: Place
    #: (Prism::Node?, Place) -> bool
    def open?(node, place)
      case node
      when nil, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RegularExpressionNode, Prism::LambdaNode, Prism::SymbolNode, Prism::StringNode then false
      # An object of a class with a table is no name.
      when Prism::SelfNode then place.side != :object || place.module
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then NameDefiners.fits?(node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : nil }, @asked)
      when Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode then node.elements.any? { open?(_1, place) }
      when Prism::AssocNode then open?(node.key, place) || open?(node.value, place)
      when Prism::SplatNode then node.expression.nil? || open?(node.expression, place)
      when Prism::ParenthesesNode, Prism::StatementsNode then node.compact_child_nodes.any? { open?(_1, place) }
      when Prism::CallNode then SAME.include?(node.name) && node.receiver ? open?(node.receiver, place) : true
      else true
      end
    end

    # The last part of a constant's name.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def last(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode) ? node.name.to_s : nil
  end
end
