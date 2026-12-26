# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "names/mentions"
require_relative "needs"
require_relative "results"
require_relative "trees"

module Sigfactory
  # The parameters that a method keeps in an instance variable, as
  # `@user = user` does, where a read of the variable is a read of the
  # parameter. It is pure: the methods, the writes that the checker saw, and
  # what Results decides from them in, the stores to read through out. It
  # knows Prism and nothing of the checker, files, or Rails.
  #
  # Which writes reach a variable is answered in one place, Results and what
  # stands around it. So this asks there: each store gets a type of its own
  # (marked), and the variable holds the parameter alone where the type
  # decided for it is that one. Another write, a write by a name that the
  # text does not give, an attribute writer, or a class below that writes it
  # too gives another type or none.
  class Stored
    # One store of a parameter: `@name = parameter`, or its part of
    # `@name, @other = parameter, another`.
    Store = Data.define(
      :owner, #: String
      :variable, #: Symbol
      :method, #: Needs::Method
      :node, #: Prism::InstanceVariableWriteNode | Prism::InstanceVariableTargetNode
      :mark #: String
    )

    # The type that stands for the value of one store.
    MARK = "::Sigfactory::Stored_" #: String

    # Calls that read a variable of an object by a name, or read them all.
    BY_NAME = %i[instance_variable_get instance_variables instance_values instance_variable_names].to_set.freeze #: Set[Symbol]

    attr_reader :methods #: Hash[String, Array[Needs::Method]]

    # @rbs @stores: Array[Store]
    # @rbs @readers: Hash[[String, String], String]
    # @rbs @targets: ^(String, Prism::CallNode) -> Array[String]
    # @rbs @family: ^(String) -> Set[String]?
    # @rbs @publics: ^(String) -> Array[String]
    # @rbs @texts: Array[String]
    # @rbs @mentions: Mentions
    # @rbs @called: Hash[String, Set[Symbol]]?
    # @rbs @told: Hash[String, Set[Symbol]]?
    # @rbs @passing: Hash[String, Set[Symbol]]?
    # @rbs @run: Hash[Prism::node, Store]
    # @rbs @loose: Array[Store]
    # @rbs @kept: Hash[Prism::node, Store]
    # @rbs @found: Hash[[String, Symbol], Array[Needs::Method]?]?
    # @rbs @modules: Set[Symbol]?
    # @rbs @seen: [Set[Symbol], bool]?

    # The stores of the methods' parameters, and the writes with the type of
    # the value of each store replaced by a type of its own. A line that
    # writes the same variable twice does not say which write is which.
    # @rbs methods: Hash[String, Array[Needs::Method]]
    # @rbs assignments: Array[Results::Assignment]
    #: (Hash[String, Array[Needs::Method]], Array[Results::Assignment]) -> [Array[Store], Array[Results::Assignment]]
    def self.marked(methods, assignments)
      rows = assignments.each_with_index.group_by { |write, _| [write.path, write.line, write.name] }
      written = assignments.dup
      stores = methods.each_value.flat_map { |defs| defs.flat_map { |each| stores_in(each) } }.filter_map do |method, node|
        found = rows.fetch([method.path, node.location.start_line, node.name.to_s], [])
        next unless found.one?

        write, index = found.fetch(0)
        next if write.singleton || write.within != method.node.name.to_s || write.owner.nil?

        mark = "#{MARK}#{index}"
        written[index] = write.with(type: mark, input: nil, built: false)
        Store.new(owner: write.owner.to_s, variable: node.name, method:, node:, mark:)
      end
      [stores, written]
    end

    # The stores in a def, outside the defs in it.
    #: (Needs::Method method) -> Array[[Needs::Method, Prism::InstanceVariableWriteNode | Prism::InstanceVariableTargetNode]]
    def self.stores_in(method)
      names = Needs.places(method.node).values
      found = [] #: Array[[Needs::Method, Prism::InstanceVariableWriteNode | Prism::InstanceVariableTargetNode]]
      each_node(method.node) do |node|
        pairs(node).each { |target, value| found << [method, target] if value.is_a?(Prism::LocalVariableReadNode) && names.include?(value.name) }
      end
      found
    end

    # The variables that a node writes, each with the value it takes, where
    # the text shows which.
    #: (Prism::node node) -> Array[[Prism::InstanceVariableWriteNode | Prism::InstanceVariableTargetNode, Prism::node]]
    def self.pairs(node)
      case node
      when Prism::InstanceVariableWriteNode then [[node, node.value]]
      when Prism::MultiWriteNode
        value = node.value
        return [] unless value.is_a?(Prism::ArrayNode) && node.rest.nil? && node.rights.empty? && value.elements.size == node.lefts.size && value.elements.none?(Prism::SplatNode)

        node.lefts.zip(value.elements).filter_map { |target, each| [target, each] if target.is_a?(Prism::InstanceVariableTargetNode) && each }
      else []
      end
    end

    # The value that a write in a def gives a variable.
    #: (Prism::node node, Prism::node target) -> Prism::node?
    def self.values_in(node, target)
      found = nil #: Prism::node?
      each_node(node) { |each| found ||= pairs(each).find { |variable, _| variable.equal?(target) }&.last }
      found
    end

    # Whether a store is written on the def's own self: a block may run on
    # another object.
    #: (Store store) -> bool
    def self.on_self?(store)
      queue = store.method.node.compact_child_nodes #: Array[Prism::node]
      while (current = queue.pop)
        return true if current.equal?(store.node)

        queue.concat(current.compact_child_nodes) unless current.is_a?(Prism::BlockNode) || current.is_a?(Prism::LambdaNode) || current.is_a?(Prism::DefNode)
      end
      false
    end

    # The nodes below one, but for those of a def in it.
    #: (Prism::node node) { (Prism::node) -> void } -> void
    def self.each_node(node, &block)
      queue = node.compact_child_nodes #: Array[Prism::node]
      while (current = queue.pop)
        next if current.is_a?(Prism::DefNode)

        block.call(current)
        queue.concat(current.compact_child_nodes)
      end
    end

    # Every node of a text, those of its defs too.
    #: (Prism::node node) { (Prism::node) -> void } -> void
    def self.each_node_of(node, &block)
      queue = [node] #: Array[Prism::node]
      while (current = queue.pop)
        block.call(current)
        queue.concat(current.compact_child_nodes)
      end
    end

    # No store at all.
    #: () -> Stored
    def self.none = new([], [], {}, {}, ->(_, _) { [] }, ->(_) { nil })

    # @rbs stores: Array[Store]
    # @rbs variables: Array[Results::Variable] -- what was decided from the writes that marked gave
    # @rbs methods: Hash[String, Array[Needs::Method]]
    # @rbs readers: Hash[[String, String], String] -- the variable that each reader Ruby makes returns
    # @rbs targets: ^(String, Prism::CallNode) -> Array[String]
    # @rbs family: ^(String) -> Set[String]? -- every class and module whose methods run on the objects of a class, nil where a library's code may read their variables
    # @rbs texts: Hash[String, String] -- every text of the app, by its path
    # @rbs publics: ^(String) -> Array[String] -- the public instance methods that a class defines, by their keys
    #: (Array[Store], Array[Results::Variable], Hash[String, Array[Needs::Method]], Hash[[String, String], String], ^(String, Prism::CallNode) -> Array[String], ^(String) -> Set[String]?, ?publics: ^(String) -> Array[String], ?texts: Hash[String, String]) -> void
    def initialize(stores, variables, methods, readers, targets, family, publics: ->(_) { [] }, texts: {})
      decided = variables.to_h { [[_1.owner, _1.name], _1.type] }
      @stores, others = stores.partition { |each| [each.mark, "#{each.mark} | nil"].include?(decided[[each.owner, each.variable.to_s]]) }
      @loose = others.select { |each| Stored.on_self?(each) }
      @methods = methods
      @readers = readers
      @targets = targets
      @family = family
      @publics = publics
      @texts = texts.values
      @mentions = Mentions.new(stores.empty? ? {} : texts)
      @kept = {} #: Hash[Prism::node, Store]
      @kept.compare_by_identity
      @run = {} #: Hash[Prism::node, Store]
      @run.compare_by_identity
      initializes = @stores.any? && initialized_again?
      @stores.each do |store|
        @kept[store.node] = store
        @run[store.node] = store unless store.method.node.name == :initialize && initializes
      end
      @loose.each { |store| @run[store.node] = store }
    end

    # The variables that hold the parameter from a write on, for the rest of
    # the run of the method, where holds says which values are the
    # parameter.
    #: (Prism::node node) -> Array[[Symbol, Prism::node]]
    def written(node)
      return [] if @run.empty?

      Stored.pairs(node).filter_map { |target, value| [target.name, value] if @run.key?(target) }
    end

    # The variables of a class that a method stores in which may run again on
    # the same object. Who may start it is no list that ends (a library runs
    # `done=` for `assign_attributes(done: true)`), so a read of one is a
    # read of the parameter only until some code has run (Needs::Way). An
    # initialize runs once.
    #: (String owner) -> Set[Symbol]
    def passing(owner)
      known = @passing ||= {} #: Hash[String, Set[Symbol]]
      known[owner] ||= loose(owner) | @run.values.select { |store| store.method.node.name != :initialize && met?(store, owner) }.to_set(&:variable)
    end

    # The variables of a class that other code writes too, or may. One holds
    # the parameter only from the store on, until some code has run or the
    # text writes it again, so nothing outside that run reads the parameter
    # through it.
    #: (String owner) -> Set[Symbol]
    def loose(owner) = @loose.select { met?(_1, owner) }.to_set(&:variable)

    # The variable that a call on self gives back, where every method it may
    # reach is Ruby's own reader of it.
    #: (String path, Prism::CallNode call) -> Symbol?
    def reader(path, call)
      return nil if @run.empty? || !bare?(call)

      reached = @targets.call(path, call)
      return nil if replaced?(call.name, reached)

      found = reached.map { |key| read_by(key) unless @methods.key?(key) }.uniq
      found.first if found.one?
    end

    # The public methods of each class whose initialize keeps a parameter,
    # by the key of the initialize, with the variables that it keeps one in.
    #: () -> Hash[String, [Array[String], Set[Symbol]]]
    def objects
      stores = @kept.values.select { |store| @run.key?(store.node) && store.method.node.name == :initialize }
      stores.group_by { _1.method.key }.transform_values { |found| [askers(found.fetch(0).owner), found.to_set(&:variable)] }
    end

    # What a store hands its value to, as a place of the class: whoever
    # reads the variable (AnyValue). nil where the write is no such store,
    # or something that no text shows may read the variable.
    #: (Prism::node node) -> [String, String]?
    def place(node)
      store = @kept[node] or return nil
      [store.owner, store.variable.to_s] unless readers_of(store).nil?
    end

    # The parameters whose value the object gives back to anyone, by a public
    # reader, by the method's key and the place.
    #: () -> Set[[String, Needs::place]]
    def shown
      found = Set.new #: Set[[String, Needs::place]]
      @stores.each do |store|
        names = called.fetch(store.variable.to_s, Set.new)
        next if (@family.call(store.owner) || []).none? { |owner| names.any? { |name| @publics.call(owner).include?("#{owner}##{name}") } }

        value = Stored.values_in(store.method.node, store.node)
        place = Needs.places(store.method.node).key(value.name) if value.is_a?(Prism::LocalVariableReadNode)
        found << [store.method.key, place] unless place.nil?
      end
      found
    end

    # The methods that run on the objects which hold each such place, with
    # the variable.
    #: () -> Hash[[String, String], [Array[Needs::Method], Symbol]]
    def places
      @stores.filter_map { |store| (found = readers_of(store)) && [[store.owner, store.variable.to_s], [found, store.variable]] }.to_h
    end

    # Whoever reads the variables that a def puts one of its parameters in,
    # with each variable.
    #: (Needs::Method definition, Symbol name) -> Array[[Array[Needs::Method], Symbol]]
    def keepers(definition, name)
      @stores.select { _1.method.node.equal?(definition.node) }.filter_map do |store|
        value = Stored.values_in(definition.node, store.node)
        [readers_of(store) || [], store.variable] if value.is_a?(Prism::LocalVariableReadNode) && value.name == name
      end
    end

    # Whether a call on self may be a reader of the variable. A name is
    # enough: what is held to be a read of the value and is none only takes
    # something away.
    #: (Prism::CallNode call, Symbol variable) -> bool
    def reads?(call, variable)
      bare?(call) && called.fetch(variable.to_s, Set.new).include?(call.name)
    end

    private

    # Whether methods of the class may run on an object that holds the store.
    #: (Store store, String owner) -> bool
    def met?(store, owner) = @family.call(store.owner)&.include?(owner) != false

    # The public methods that every object of a class has, those below it
    # too, by their keys in the class.
    #: (String owner) -> Array[String]
    def askers(owner)
      family = @family.call(owner) || Set[owner]
      kin = @mentions.kin([owner])
      hidden = kin.flat_map { |name| @mentions.hidden.fetch(name, Set.new).to_a }.to_set
      @publics.call(owner).select do |key|
        name = key.split("#", 2).last.to_s
        next false if !@methods.key?(key) || hidden.include?(name.to_sym) || @mentions.made.include?(name.to_sym)

        family.all? { |each| !@methods.key?("#{each}##{name}") || each == owner || @publics.call(each).include?("#{each}##{name}") }
      end
    end

    # Whether another body than Ruby's own reader may answer a reader's name
    # on an object of the class: that of a class below, of a module, or of a
    # def that stands in no body of a class.
    #: (Symbol name, Array[String] reached) -> bool
    def replaced?(name, reached)
      return true if @mentions.made.include?(name) || @mentions.coded.include?(name)

      family = reached.flat_map { |key| (@family.call(key.partition("#").first) || []).to_a }
      family.any? { @methods.key?("#{_1}##{name}") } || modules.include?(name)
    end

    # The names of the instance methods that the app's modules define.
    #: () -> Set[Symbol]
    def modules
      @modules ||= @methods.keys.map { _1.partition("#") }.select { |owner, side, _| !side.empty? && module?(owner) }.to_set { |_, _, name| name.to_sym }
    end

    #: (String owner) -> bool
    def module?(owner) = @mentions.modules.include?(owner.delete_prefix("::"))

    # The names of Ruby's own readers of each variable.
    #: () -> Hash[String, Set[Symbol]]
    def called
      @called ||= @readers.group_by(&:last).transform_values { |rows| rows.to_set { |(_, name), _| name.to_sym } } #: Hash[String, Set[Symbol]]
    end

    #: (Prism::CallNode call) -> bool
    def bare?(call) = (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)) && call.arguments.nil? && call.block.nil?

    # The variable that a method, by its key, reads as Ruby's own reader.
    #: (String key) -> Symbol?
    def read_by(key)
      owner, side, name = key.partition("#")
      @readers[[owner, name]]&.to_sym unless side.empty?
    end

    # The methods that run on the objects of a store's class. nil where the
    # variable is read by a name, in a block that runs on another object, in a
    # place that is no method, or through a reader that one of the methods
    # calls on an object, which may be its own, as in `tap { |o| o.x.title }`.
    #: (Store store) -> Array[Needs::Method]?
    def readers_of(store)
      spot = [store.owner, store.variable] #: [String, Symbol]
      found = @found ||= {} #: Hash[[String, Symbol], Array[Needs::Method]?]
      found.fetch(spot) { found[spot] = find_readers(store) }
    end

    #: (Store store) -> Array[Needs::Method]?
    def find_readers(store)
      family = @family.call(store.owner) or return nil
      names, all = by_name
      return nil if all || names.include?(store.variable) || told?(store.variable, family)

      found = @methods.flat_map { |key, defs| (parts = key.partition("#"))[1] == "#" && family.include?(parts.fetch(0)) ? defs : [] }
      names = called.fetch(store.variable.to_s, Set.new)
      return nil if found.any? { read_on_another?(_1, names) || runs_blocks?(_1) }

      known = found.to_set { [_1.path, _1.node.location.start_offset] } #: Set[[String, Integer]]
      kin = @mentions.kin([store.owner, *family])
      return nil if @mentions.reads.fetch(store.variable, []).any? { reads_ours?(_1, known, kin, in_block: true) }
      return nil if names.any? { |name| @mentions.bare.fetch(name, []).any? { reads_ours?(_1, known, kin, in_block: false) } }

      found
    end

    # Whether a place may read a variable of the objects, and is in none of
    # the methods that are known to. Another class's own def reads another
    # object. in_block says what holds of a place in no def and in no class
    # of these: a block may run on any object.
    #: (Mentions::Around around, Set[[String, Integer]] known, Set[String] kin, in_block: bool) -> bool
    def reads_ours?(around, known, kin, in_block:)
      spot = around.spot
      return false if !spot.nil? && known.include?(spot)
      return true if around.loose || around.module && !spot.nil?
      return true if !around.owner.nil? && kin.include?(@mentions.last(around.owner.to_s))

      spot.nil? && in_block
    end

    # Whether a method runs a block that it is handed on self.
    #: (Needs::Method method) -> bool
    def runs_blocks?(method)
      found = false
      Stored.each_node(method.node) { |node| found ||= node.is_a?(Prism::CallNode) && Mentions::ELSEWHERE.include?(node.name) }
      found
    end

    # Whether a method calls one of the readers on something else than self.
    #: (Needs::Method method, Set[Symbol] names) -> bool
    def read_on_another?(method, names)
      return false if names.empty?

      found = false
      Stored.each_node(method.node) { |node| found ||= node.is_a?(Prism::CallNode) && names.include?(node.name) && !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode) }
      found
    end

    # Whether a text that opens one of the classes spells the name of the
    # variable or of its reader for something else than a key of a hash, as
    # `delegate :title, to: :book` does. What takes the name may read it.
    #: (Symbol variable, Set[String] family) -> bool
    def told?(variable, family)
      names = called.fetch(variable.to_s, Set.new) | [variable]
      return true if @mentions.variables.include?(variable) || @mentions.coded.intersect?(names) || @mentions.kin(family).intersect?(@mentions.delegating)

      family.any? { |owner| (@told ||= spelled).fetch(owner[/\w+\z/].to_s, Set.new).intersect?(names) }
    end

    # The symbols and strings in the texts that open each class or module,
    # by the last part of its name.
    #: () -> Hash[String, Set[Symbol]]
    def spelled
      found = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[String, Set[Symbol]]
      @texts.each do |text|
        opened = [] #: Array[String]
        names = Set.new #: Set[Symbol]
        queue = [Trees.parse(text).value] #: Array[Prism::node]
        while (node = queue.pop)
          case node
          when Prism::ClassNode, Prism::ModuleNode, Prism::ConstantWriteNode then opened << node.name.to_s
          when Prism::SymbolNode, Prism::StringNode then names << node.unescaped.scrub.to_sym
          when Prism::AssocNode
            queue << node.value
            queue << node.key unless node.key.is_a?(Prism::SymbolNode)
            next
          when Prism::CallNode then next if Mentions::ATTRIBUTES.include?(node.name) && node.receiver.nil?
          end
          queue.concat(node.compact_child_nodes)
        end
        opened.each { found[_1].merge(names) }
      end
      found
    end

    # The variables that some text reads by name, and whether one reads a
    # name that the text does not give.
    #: () -> [Set[Symbol], bool]
    def by_name
      @seen ||= begin
        names = Set.new #: Set[Symbol]
        all = false
        @texts.each do |text|
          next unless BY_NAME.any? { text.include?(_1.name) }

          Stored.each_node_of(Trees.parse(text).value) do |node|
            case node
            when Prism::CallNode
              next unless BY_NAME.include?(node.name)

              first = node.arguments&.arguments&.first
              node.name == :instance_variable_get && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) ? names << first.unescaped.scrub.to_sym : all = true
            when Prism::SymbolNode, Prism::StringNode then all = true if BY_NAME.include?(node.unescaped.scrub.to_sym)
            end
          end
        end
        [names, all]
      end
    end

    # Whether some text may run an initialize a second time on an object.
    #: () -> bool
    def initialized_again?
      @texts.any? do |text|
        next false unless text.include?("initialize")

        found = false
        Stored.each_node_of(Trees.parse(text).value) do |node|
          case node
          when Prism::CallNode then found ||= node.name == :initialize
          when Prism::SymbolNode, Prism::StringNode then found ||= node.unescaped == "initialize"
          end
        end
        found
      end
    end
  end
end
