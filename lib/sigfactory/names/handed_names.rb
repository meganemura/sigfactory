# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "kept_objects"
require_relative "../name_definers"
require_relative "../outline"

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

    # The methods of Ruby's own that run a block as it was written, with the
    # self around it.
    RUNS = %i[
      all? any? collect count downto each each_key each_pair each_slice each_value each_with_index each_with_object filter filter_map find flat_map group_by index_by index_with inject loop map
      none? partition reduce reject reverse_each select sort_by step sum tap then times to_h transform_values upto with_index with_object
    ].to_set.freeze #: Set[Symbol]

    # What gives a new class or module.
    MAKES = %w[Class.new Data.define Module.new Struct.new].freeze #: Array[String]

    # Where a node stands: its text, the full name of the class or the module
    # around it, nil where the text does not settle it, what self is there
    # (`:body` for the class itself, `:object` for one of its objects,
    # `:routes` in the block that draws them, `:view` in a template, `:any`
    # in a block that a call may run on another object), the name of the def,
    # whether the node runs after the boot, and the locals of the text that
    # hold a new object.
    Place = Data.define(
      :path, #: String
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
    # @rbs @defs: Set[[String, Symbol, String, String?]]
    # @rbs @gone: Set[String]
    # @rbs @written: Set[Symbol]
    # @rbs @below: Set[String]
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
      @defs = Set.new #: Set[[String, Symbol, String, String?]]
      @gone = Set.new #: Set[String]
      @written = Set.new #: Set[Symbol]
      @below = Set.new #: Set[String]
      @named = Set.new #: Set[String]
      @above = Set.new #: Set[String]
      @held = Set.new #: Set[String]
      @passed = Set.new #: Set[String]
      trees.each do |path, root|
        note(root, [])
        own(root, "", @ran.include?(path) ? nil : path)
      end
    end

    # Each such place, as `path:line`.
    # @rbs asked: Array[String]
    #: (Array[String]) -> Array[String]
    def places(asked)
      @asked = asked
      @trees.flat_map do |path, root|
        found = [] #: Array[Integer]
        walk(root, Place.new(path: path, owner: "", module: false, side: @views.include?(path) ? :view : :any, method: nil, later: !@ran.include?(path), objects: objects(root)), found)
        found.uniq.map { "#{path}:#{_1}" }
      end
    end

    private

    # Notes the constants that hold a value, the methods that a text takes
    # away or writes, and the names that stand above a class or go to a mixer.
    # @rbs node: Prism::Node
    # @rbs owner: Array[String]
    #: (Prism::Node, Array[String]) -> void
    def note(node, owner)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        above = node.superclass if node.is_a?(Prism::ClassNode)
        @below << last(above).to_s if above
        [node.constant_path, above].compact.each { |each| (0..owner.size).each { |size| @above << [*owner.first(size), each.slice.delete_prefix("::")].join("::") } }
        owner += node.constant_path.slice.split("::").reject(&:empty?)
      when Prism::ConstantWriteNode then @held << node.name.to_s unless made?(node.value)
      when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then @held << node.name.to_s
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then @held << node.target.name.to_s
      when Prism::ConstantReadNode, Prism::ConstantPathNode then @named << node.name.to_s
      when Prism::DefNode then @written << node.name
      when Prism::UndefNode then @gone.merge(node.names.filter_map { Outline.spelled(_1) })
      when Prism::CallNode
        spelled = (node.arguments&.arguments || []).map { Outline.spelled(_1) || last(_1) }
        @held << spelled.first.to_s if node.name == :const_set
        @below << spelled.first.to_s if node.name == :new && last(node.receiver) == "Class"
        @gone.merge(spelled.compact) if %i[remove_method undef_method].include?(node.name)
      end
      node.compact_child_nodes.each do |each|
        @passed << last(each).to_s unless last(each).nil? || plain?(node, each)
        note(each, owner)
      end
    end

    # Notes the defs that stand in the body of a class itself, by the full name
    # of the class: one in a block or behind a condition may be another's, or
    # none. path is that of a text that the boot did not load.
    # @rbs node: Prism::Node?
    # @rbs owner: String
    # @rbs path: String?
    # @rbs singleton: bool
    #: (Prism::Node?, String, String?, ?singleton: bool) -> void
    def own(node, owner, path, singleton: false)
      case node
      when Prism::ProgramNode then own(node.statements, owner, path)
      when Prism::StatementsNode then node.body.each { own(_1, owner, path, singleton: singleton) }
      when Prism::ClassNode, Prism::ModuleNode then (name = full(owner, node.constant_path)) && own(node.body, name, path)
      when Prism::SingletonClassNode then own(node.body, owner, path, singleton: true) if node.expression.is_a?(Prism::SelfNode)
      when Prism::DefNode then @defs << [owner, singleton || node.receiver ? :body : :object, node.name.to_s, path] if !owner.empty? && (node.receiver.nil? || (node.receiver.is_a?(Prism::SelfNode) && !singleton))
      when Prism::CallNode
        # `private def scope(name)`.
        node.arguments&.arguments&.each { own(_1, owner, path, singleton: singleton) if _1.is_a?(Prism::DefNode) } if node.receiver.nil?
      end
    end

    # The full name of a class that a text opens, nil where the first part of a
    # path may be found somewhere else than right here.
    # @rbs owner: String?
    # @rbs path: Prism::Node
    #: (String?, Prism::Node) -> String?
    def full(owner, path)
      name = path.slice
      return name.delete_prefix("::") if name.start_with?("::") || owner == ""

      "#{owner}::#{name}" if owner && !name.include?("::")
    end

    # Whether the class around a place answers the name itself on that side,
    # ahead of every library, for its own objects and for those of any class
    # below it.
    # @rbs place: Place
    # @rbs side: Symbol
    # @rbs name: String
    #: (Place, Symbol, String) -> bool
    def answers?(place, side, name)
      owner = place.owner or return false
      return false if place.module && side == :object
      return false if @gone.include?(name) || @below.include?(owner.split("::").last.to_s)

      [nil, place.path].any? { @defs.include?([owner, side, name, _1]) }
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
      # A `new` of the app's own may give anything.
      @defs.any? { |_, side, name, _| side == :body && name == "new" } ? Set.new : new - other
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
      when Prism::ClassNode, Prism::ModuleNode then place = place.with(owner: full(place.owner, node.constant_path), module: node.is_a?(Prism::ModuleNode), side: :body)
      when Prism::SingletonClassNode then place = place.with(side: :singleton, owner: node.expression.is_a?(Prism::SelfNode) ? place.owner : nil)
      when Prism::DefNode
        side = place.side == :singleton || node.receiver ? :body : :object
        # A def in a block, or on another object, may be another class's.
        sure = place.side != :any && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        place = place.with(side: side, method: node.name, later: true, owner: sure ? place.owner : nil)
      when Prism::LambdaNode, Prism::BlockNode then place = place.with(side: place.side == :view ? :view : :any, owner: nil, later: true) unless place.side == :routes
      when Prism::CallNode
        found << node.location.start_line if place.later && hands?(node, place)
        block = node.block
        if RUNS.include?(node.name) && !@written.include?(node.name) && block.is_a?(Prism::BlockNode)
          [node.receiver, node.arguments].compact.each { walk(_1, place, found) }
          return block.compact_child_nodes.each { walk(_1, place.side == :routes ? place : place.with(later: true), found) }
        end
        # The boot ran the block that draws the routes.
        if node.name == :draw && !place.later && block.is_a?(Prism::BlockNode)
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
      return false if answers?(place, place.side, definer.name)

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
