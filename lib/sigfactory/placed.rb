# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "receivers"
require_relative "results"
require_relative "trees"

module Sigfactory
  # Which links between the classes and modules a text settles, and which
  # writes of an instance variable no class statement places. A hierarchy
  # read from texts says that a write in one class cannot land on another
  # class's objects, and that holds only where every link on the way is the
  # one Ruby makes: a superclass or a mixin written once, in a statement
  # that runs for sure, under a name that Ruby finds where the text does.
  #
  # Every link that is not shown to be so is reported here, and the caller
  # takes it for a link to anything. Pure: texts and the hierarchy in,
  # names and places out. It knows Prism and nothing of the checker, Rails,
  # or files.
  module Placed
    # loose: the names of the variables that some code writes on an object
    # the text does not show, each with the place of every such write. mixed: the modules that a
    # statement mixes in under a name the text does not settle, or in a
    # class statement that may not run or run elsewhere, as written, or nil
    # for any. unsettled: the classes, by full name, whose superclass the
    # texts do not settle, each with a place. apart: the places of the
    # writes in a class that only a block opens and no other class shares
    # objects with; the checker names Object as the owner of one.
    Scan = Data.define(
      :loose, #: Hash[String, Array[String]]
      :mixed, #: Array[[String?, String]]
      :unsettled, #: Hash[String, String]
      :apart #: Set[String]
    )

    # Every object runs the methods of these.
    EVERYWHERE = %w[Object BasicObject Kernel].freeze #: Array[String]

    MIXERS = %i[include extend prepend].freeze #: Array[Symbol]

    # The calls that run their block with their receiver as self.
    RUNNERS = %i[instance_exec instance_eval class_exec class_eval module_exec module_eval].freeze #: Array[Symbol]

    # Where a node stands. nesting: the full names of the namespaces around
    # it, innermost last. sure: a statement of the file or of a class body,
    # which runs once as the file loads. stray: the last name of the class
    # statement around it that is not such a statement. foreign: in a def or
    # a body on an object that the text does not show. inside: in a def.
    # block: in a block or a lambda since the last class statement.
    Spot = Data.define(
      :nesting, #: Array[String]
      :sure, #: bool
      :stray, #: String?
      :foreign, #: bool
      :inside, #: bool
      :block #: bool
    )

    # second holds the last names of the constants that a text gives a value
    # (Outline.second_names), booted the full names of the classes and
    # modules whose links the booted app says, and known the mixers it ran,
    # by path and offset. library says whether the signatures of a library
    # declare a name.
    # @rbs texts: Hash[String, String]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs second: Set[String?]
    # @rbs booted: Set[String]
    # @rbs known: Hash[String, Set[Integer]]
    # @rbs templates: Hash[String, String]
    # @rbs library: ^(String) -> bool
    #: (Hash[String, String], Receivers::Hierarchy, second: Set[String?], ?booted: Set[String], ?known: Hash[String, Set[Integer]], ?templates: Hash[String, String], ?library: ^(String) -> bool) -> Scan
    def self.scan(texts, hierarchy, second:, booted: Set.new, known: {}, templates: {}, library: ->(_) { false })
      found = Reader.new(texts, hierarchy, second, booted, known, library).scan
      # A template writes on its view, but in the block of a call that runs
      # it on another object.
      loose = found.loose.transform_values(&:dup)
      templates.sort.each { |path, code| handed(code).each { (loose[_1] ||= []) << "a block in #{path}" } }
      found.with(loose:)
    end

    # The names of the variables that a block of instance_exec and its kind,
    # on another receiver, writes in the text.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.handed(text)
      found = [] #: Array[String]
      queue = [[Trees.parse(text).value, false]] #: Array[[Prism::Node, bool]]
      queue.each do |node, inside|
        case node
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode,
             Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          found << node.name.to_s if inside
        when Prism::CallNode
          runs = !node.receiver.nil? && RUNNERS.include?(node.name)
        end
        node.compact_child_nodes.each { queue << [_1, inside || (runs == true && _1.is_a?(Prism::BlockNode))] }
      end
      found.uniq
    end

    # The hierarchy with each unsettled superclass unknown, and with each
    # module open that a text may mix in unseen, the modules those mix in
    # included. late are the modules mixed in where no static mixin says so
    # (Outline.dynamic_mixins), as written, or nil for any.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs scan: Scan
    # @rbs late: Array[[String?, String]]
    #: (Receivers::Hierarchy, Scan, Array[[String?, String]]) -> Receivers::Hierarchy
    def self.loosened(hierarchy, scan, late)
      names = (late + scan.mixed).map(&:first)
      open = names.include?(nil) ? hierarchy.modules.dup : hierarchy.modules.select { |one| names.any? { ends?(one, _1.to_s) } }.to_set
      # What runs on every object, or on an object of any class.
      hosts = [*EVERYWHERE, *scan.unsettled.keys]
      open |= hosts.flat_map { hierarchy.mixins.fetch(_1, []) }
      open |= hierarchy.hosts.select { |_, mixing| mixing.any? { EVERYWHERE.include?(_1) } }.keys
      queue = open.to_a
      while (name = queue.pop)
        hierarchy.mixins.fetch(name, []).each { queue << _1 if open.add?(_1) }
      end
      hierarchy.with(parents: hierarchy.parents.except(*scan.unsettled.keys), open: hierarchy.open | open)
    end

    # What a write that the texts do not place does to the variables it may
    # land on: one in scan.loose, or one of another class or module where the
    # text settles too little of either of the two. Where the checker gives
    # the write a plain type, the variable's type takes it in, which holds
    # wherever the write lands; else the variable has no type.
    # writes are the writes the checker and the outlines show, as the owner,
    # the variable's name, a place, and the type of the value where the
    # checker gives one.
    # @rbs variables: Array[Results::Variable]
    # @rbs writes: Array[[String, String, String, String?]]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs scan: Scan
    #: (Array[Results::Variable], Array[[String, String, String, String?]], Receivers::Hierarchy, Scan) -> Array[Results::Variable]
    def self.settle(variables, writes, hierarchy, scan)
      anywhere = {} #: Hash[String, bool]
      loose = lambda do |owner|
        anywhere.fetch(owner) do
          anywhere[owner] = EVERYWHERE.include?(owner) || hierarchy.open.include?(owner) ||
                            Receivers.ancestry(hierarchy.parents, owner).first.any? { scan.unsettled.key?(_1) }
        end
      end #: ^(String) -> bool
      by_name = writes.reject { scan.apart.include?(_1[2]) }.group_by { _1[1] }
      variables.map do |row|
        type = row.type or next row
        owner = row.owner.delete_prefix("::")
        named = by_name.fetch(row.name, [])
        found = named.select { |one| one[0] != owner && (loose.(one[0]) || loose.(owner)) }
        # The checker says nothing of a write in a file it does not read, and
        # one place holds two writes where a line has two.
        unread = nil #: String?
        places = scan.loose.fetch(row.name, [])
        places.uniq.each do |place|
          there = named.select { _1[2] == place }
          if there.size == places.count(place)
            found |= there
          else
            unread ||= place
          end
        end
        place = unread || found.find { !plain?(_1[3]) }&.[](2)
        next row.with(type: nil, reason: "#{place} writes #{row.name} on an object whose class the text does not settle, so sigfactory leaves it untyped") if place

        types = found.filter_map { _1[3] }
        types.empty? ? row : row.with(type: Results.union([type, *types]))
      end
    end

    # The rows with each variable of a module untyped where a class or a
    # module that holds the module gives the variable another type. RBS keeps
    # one type for a variable along all of the ancestors, and an open module
    # takes in writes that its known hosts do not see (settle), so the two
    # can part. The host keeps its own, which holds on its objects.
    # @rbs variables: Array[Results::Variable]
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Array[Results::Variable], Receivers::Hierarchy) -> Array[Results::Variable]
    def self.agreed(variables, hierarchy)
      typed = variables.filter_map { |row| (type = row.type) && [[row.owner.delete_prefix("::"), row.name], Results.arms(type).sort] }.to_h #: Hash[[String, String], Array[String]]
      variables.map do |row|
        owner = row.owner.delete_prefix("::")
        next row unless row.type && hierarchy.modules.include?(owner)

        seen = Set[owner]
        queue = [owner]
        queue.each { |name| (hierarchy.hosts.fetch(name, []) + hierarchy.below.fetch(name, [])).each { queue << _1 if seen.add?(_1) } }
        mine = typed.fetch([owner, row.name])
        other = queue.sort.find { typed.fetch([_1, row.name], mine) != mine } or next row
        row.with(type: nil, reason: "#{other}, which holds the module, gives #{row.name} another type, and RBS keeps one for both, so sigfactory leaves the module's untyped")
      end
    end

    # Whether a type names classes and nil alone, so it says the same on any
    # object. self does not, and what a collection holds may change later.
    # @rbs type: String?
    #: (String?) -> bool
    def self.plain?(type) = !type.nil? && Results.arms(type).all? { _1.match?(/\A(?:nil|bool|::[A-Z]\w*(?:::[A-Z]\w*)*)\z/) }

    # Whether a full name ends in the name as written.
    # @rbs name: String
    # @rbs written: String
    #: (String, String) -> bool
    def self.ends?(name, written) = "::#{name}".end_with?("::#{written.delete_prefix("::")}")

    # Reads the texts of one scan.
    class Reader
      # @rbs @texts: Hash[String, String]
      # @rbs @hierarchy: Receivers::Hierarchy
      # @rbs @second: Set[String?]
      # @rbs @booted: Set[String]
      # @rbs @known: Hash[String, Set[Integer]]
      # @rbs @names: Hash[String, Array[String]]
      # @rbs @spaces: Set[String]
      # @rbs @loose: Array[[String, String, String?]]
      # @rbs @mixed: Array[[String?, String, String?]]
      # @rbs @unsettled: Hash[String, String]
      # @rbs @sure: Set[String]
      # @rbs @below: Set[String]
      # @rbs @library: ^(String) -> bool
      # @rbs @missing: bool

      # @rbs texts: Hash[String, String]
      # @rbs hierarchy: Receivers::Hierarchy
      # @rbs second: Set[String?]
      # @rbs booted: Set[String]
      # @rbs known: Hash[String, Set[Integer]]
      # @rbs library: ^(String) -> bool
      #: (Hash[String, String], Receivers::Hierarchy, Set[String?], Set[String], Hash[String, Set[Integer]], ^(String) -> bool) -> void
      def initialize(texts, hierarchy, second, booted, known, library)
        @texts = texts
        @hierarchy = hierarchy
        @second = second
        @booted = booted
        @known = known
        @spaces = hierarchy.modules | hierarchy.parents.keys
        @names = @spaces.group_by { _1.split("::").last.to_s }
        @loose = []
        @mixed = []
        @unsettled = {}
        # The last names of the class statements that surely run, and of the
        # stray ones that name a superclass or are modules.
        @sure = booted.to_set { _1.split("::").last.to_s }
        @below = Set.new
        @library = library
        @missing = texts.each_value.any? { missing?(_1) }
      end

      #: () -> Scan
      def scan
        @texts.sort.each { |path, text| read(path, text) }
        @hierarchy.parents.each_key do |name|
          next if @booted.include?(name)

          @unsettled[name] ||= "a constant write of #{name}" if second?(name)
        end
        # A module statement under a second name opens a module of another
        # name, whose hosts then run what stands in it.
        @hierarchy.modules.each { |name| @mixed << [name, "a constant write of #{name}", nil] if !@booted.include?(name) && second?(name) }
        # A class that only stray statements open, all with no superclass and
        # under a name of its own, is a class apart, so its writes stay there.
        apart = ->(stray) { !stray.nil? && !@sure.include?(stray) && !@below.include?(stray) && !@second.include?(stray) && !@second.include?(nil) } #: ^(String?) -> bool
        loose = {} #: Hash[String, Array[String]]
        away = Set.new #: Set[String]
        @loose.each { |name, place, stray| apart.(stray) ? away << place : (loose[name] ||= []) << place }
        Scan.new(loose:, mixed: @mixed.reject { apart.(_1[2]) }.map { [_1[0], _1[1]] }, unsettled: @unsettled, apart: away)
      end

      private

      # Whether a constant write may give the namespace, or one around it,
      # its name.
      # @rbs name: String
      #: (String) -> bool
      def second?(name) = @second.include?(nil) || name.split("::").any? { @second.include?(_1) }

      # Whether a text gives the method that Ruby asks for a constant it does
      # not find.
      # @rbs text: String
      #: (String) -> bool
      def missing?(text)
        # An escape can hide any letter of the name until Prism reads it.
        return false unless text.valid_encoding? && (text.include?("\\") || text.match?(/\bconst_missing\b/))

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        nodes.any? do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::DefNode then node.name == :const_missing
          when Prism::SymbolNode, Prism::StringNode then node.unescaped.scrub.match?(/\bconst_missing\b/)
          end
        end
      end

      # @rbs path: String
      # @rbs text: String
      #: (String, String) -> void
      def read(path, text)
        queue = [[Trees.parse(text).value, Spot.new(nesting: [], sure: true, stray: nil, foreign: false, inside: false, block: false)]] #: Array[[Prism::Node, Spot]]
        queue.each do |node, spot|
          place = "#{path}:#{node.location.start_line}"
          case node
          when Prism::ProgramNode, Prism::StatementsNode
            node.compact_child_nodes.each { queue << [_1, spot] }
          when Prism::ClassNode, Prism::ModuleNode
            space(node, spot, place, queue)
          when Prism::SingletonClassNode
            far = spot.foreign || spot.inside || !own?(node.expression)
            node.compact_child_nodes.each { queue << [_1, spot.with(sure: false, foreign: far)] }
          when Prism::DefNode
            receiver = node.receiver
            # A def at the top of a file is a method of every object.
            far = spot.foreign || (receiver.nil? ? spot.nesting.empty? && !spot.block : spot.inside || !own?(receiver))
            node.compact_child_nodes.each { queue << [_1, spot.with(sure: false, foreign: far, inside: true)] }
          else
            write(node, spot, place)
            mixer(node, spot, path, place) if node.is_a?(Prism::CallNode)
            block = spot.block || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
            node.compact_child_nodes.each { queue << [_1, spot.with(sure: false, block:)] }
          end
        end
      end

      # @rbs node: Prism::ClassNode | Prism::ModuleNode
      # @rbs spot: Spot
      # @rbs place: String
      # @rbs queue: Array[[Prism::Node, Spot]]
      #: (Prism::ClassNode | Prism::ModuleNode, Spot, String, Array[[Prism::Node, Spot]]) -> void
      def space(node, spot, place, queue)
        written = node.constant_path.slice
        around = spot.nesting.last
        name = written.start_with?("::") || around.nil? ? written.delete_prefix("::") : "#{around}::#{written}"
        last = written.split("::").last.to_s
        above = node.is_a?(Prism::ClassNode) ? node.superclass : nil
        if spot.sure
          @sure << last
          @unsettled[name] ||= place if above && constant?(above) && !settled?(above.slice, spot.nesting) && !@booted.include?(name)
        else
          @below << last if above || node.is_a?(Prism::ModuleNode)
          @unsettled[name] ||= place if above && !@booted.include?(name)
        end
        queue << [above, spot.with(sure: false)] if above
        body = node.body or return

        queue << [body, Spot.new(nesting: [*spot.nesting, name], sure: spot.sure, stray: spot.sure ? nil : last, foreign: false, inside: false, block: false)]
      end

      # @rbs node: Prism::Node
      # @rbs spot: Spot
      # @rbs place: String
      #: (Prism::Node, Spot, String) -> void
      def write(node, spot, place)
        case node
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode,
             Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          @loose << [node.name.to_s, place, spot.foreign ? nil : spot.stray] if spot.foreign || spot.stray
        end
      end

      # A statement that mixes a module into the class around it, which the
      # outlines read. One on another receiver, in a def, or in a block is
      # Outline.dynamic_mixins' to give.
      # @rbs node: Prism::CallNode
      # @rbs spot: Spot
      # @rbs path: String
      # @rbs place: String
      #: (Prism::CallNode, Spot, String, String) -> void
      def mixer(node, spot, path, place)
        return unless MIXERS.include?(node.name) && !@known.fetch(path, []).include?(node.location.start_offset)
        return unless spot.stray || spot.sure

        (node.arguments&.arguments || []).each do |argument|
          if !constant?(argument)
            @mixed << [nil, place, spot.stray] unless argument.is_a?(Prism::SelfNode) || ClosedWorld::NOT_MODULES.any? { argument.is_a?(_1) }
          elsif spot.stray || !settled?(argument.slice, spot.nesting)
            named = @second.include?(argument.slice.split("::").last) || unfound?(argument.slice, spot.nesting) ? nil : argument.slice
            @mixed << [named, place, spot.stray]
          end
        end
      end

      # Whether Ruby finds the constant where the text says: in a namespace
      # around it, or at the top with no other constant of the name in what
      # the innermost namespace inherits or mixes in. A name that no text
      # declares is a library's.
      # @rbs written: String
      # @rbs nesting: Array[String]
      #: (String, Array[String]) -> bool
      def settled?(written, nesting)
        parts = written.delete_prefix("::").split("::")
        return false if parts.any? { @second.include?(_1) } || unfound?(written, nesting)
        return true if written.start_with?("::")

        head = parts.first.to_s
        all = @names.fetch(head, [])
        return true if all.size <= 1 || nesting.any? { @spaces.include?("#{_1}::#{head}") }

        innermost = nesting.last or return true
        homes = all.map { _1.delete_suffix(head).delete_suffix("::") }.reject(&:empty?)
        found = Set[innermost]
        queue = [innermost]
        while (name = queue.pop)
          return false if homes.include?(name)

          [@hierarchy.parents[name], *@hierarchy.mixins.fetch(name, [])].compact.each { queue << _1 if found.add?(_1) }
        end
        true
      end

      # Whether const_missing may give the constant: a text defines that
      # method, and none declares the name where Ruby looks first.
      # @rbs written: String
      # @rbs nesting: Array[String]
      #: (String, Array[String]) -> bool
      def unfound?(written, nesting)
        return false unless @missing

        name = written.delete_prefix("::")
        !@spaces.include?(name) && nesting.none? { @spaces.include?("#{_1}::#{name}") } && !@library.(name)
      end

      # Whether a def or a body on this object is one on the class around it
      # or on a class or a module that a text declares.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def own?(node)
        return true if node.is_a?(Prism::SelfNode)
        return false unless constant?(node)

        last = node.slice.split("::").last.to_s
        @names.key?(last) && !@second.include?(last)
      end

      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> bool
      def constant?(node) = node.is_a?(Prism::ConstantReadNode) || (node.is_a?(Prism::ConstantPathNode) && node.slice.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/))
    end
  end
end
