# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "literal"
require_relative "outline"
require_relative "closed_world"
require_relative "handed_modules"
require_relative "parameters"

module Sigfactory
  # The calls that a definition of the texts may answer in place of the
  # method the checker names: a method of a library, or of Ruby's own, that
  # the project defines too (`class Array; def count`, a refinement, a
  # module prepended to String, a method given to one object), and any
  # method whose name a module has that code mixes in while it runs. Pure:
  # texts and the checker's calls in, the defs and lines that hold no
  # evidence out. It knows Prism and nothing of Steep, Rails, or files.
  #
  # The name alone decides, on any receiver. The object that a definition
  # lands on is often a local or a constant that no text gives a class, and
  # a rule that asks for the receiver would have to know every such object.
  class ReplacedCalls
    # @rbs @library: ^(String) -> bool
    # @rbs @giving: Array[Redefined::Definition]
    # @rbs @mixed: Array[Redefined::Definition]
    # @rbs @last: Array[Redefined::Definition]
    # @rbs @definitions: Array[Redefined::Definition]
    # @rbs @places: Hash[[Symbol, String], Array[Redefined::Definition]]
    # @rbs @spans: Hash[String, Array[[Integer, Integer]]]
    # @rbs @lengths: Hash[String, Integer]
    # @rbs @unwritten: Array[[String, Integer, String]]

    # What a call that the checker does not list reaches: a method of an
    # owner it does not name, which counts as a library's.
    UNNAMED = ["?"].freeze #: Array[String]

    # The checkers narrow a value by the answer of these, whichever class
    # gives it, so a definition on any class counts. They narrow by `==`,
    # `<`, and `<=` too, but keep in the union the class that a definition
    # of its own is on.
    BY_NAME = %w[is_a? kind_of? instance_of? nil? ! ===].freeze #: Array[String]

    # The classes and the module that every object ends with.
    LAST = %w[Object Kernel BasicObject].freeze #: Array[String]

    # The methods that every object of Ruby's answers.
    OBJECTS = (Object.instance_methods + Object.private_instance_methods).to_set(&:to_s).freeze #: Set[String]

    # texts are all the texts that may run, checked those whose calls the
    # checker answers. library says of the name of a class or module
    # whether the signatures of a library declare it. booted is what the
    # booted app says, nil for a project that nothing boots: the files it
    # ran, the last names of its classes, and the load hooks it ran.
    # @rbs texts: Hash[String, String]
    # @rbs checked: Hash[String, String]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs library: ^(String) -> bool
    # @rbs booted: { ran: Set[String], held: Set[String], hooks: Set[String] }?
    #: (Hash[String, String], Hash[String, String], Receivers::Hierarchy, ^(String) -> bool, ?booted: { ran: Set[String], held: Set[String], hooks: Set[String] }?) -> void
    def initialize(texts, checked, hierarchy, library, booted: nil)
      @library = library
      @places = {} #: Hash[[Symbol, String], Array[Redefined::Definition]]
      @spans = {} #: Hash[String, Array[[Integer, Integer]]]
      @lengths = {} #: Hash[String, Integer]
      @unwritten = [] #: Array[[String, Integer, String]]
      apart = made_classes(texts)
      @definitions = Redefined.definitions(texts).reject { apart.include?([_1.path, _1.offset]) }
      spaces = texts.each_value.flat_map { Outline.of(_1) }
      handed = HandedModules.new(texts, spaces, library, ClosedWorld.boot(texts, Set.new, @definitions))
      any = handed.names && held(handed.names, hierarchy)
      above = held(handed.above, hierarchy) - (any || [])
      opened, own = spaces.map(&:name).partition { @library.(_1) }
      own = own.to_set { last(_1) } - opened.map { last(_1) }
      @giving = reaching(any && (any | above), hierarchy.modules, own)
      @last = any ? @giving.select { |each| last?(each, any) } : [] #: Array[Redefined::Definition]
      # What the boot mixed in, the checker finds in the facts' ancestors.
      later = booted ? handed(texts, hierarchy, booted[:ran], booted[:held], booted[:hooks]) : any
      @mixed = @definitions.select { |each| !each.names.nil? && (each.owners || []).any? { |owner| mixed?(each, owner, later, hierarchy.modules) } }
      return if @giving.empty? && @mixed.empty? && BY_NAME.none? { |name| place(name, []) }

      checked.each { |path, text| scan(path, Prism.parse(text).value) }
    end

    # The defs that hold such a call, each with the reason, and the lines
    # whose values stand on one. A def is held whole, since the value of the
    # call may go on in a local. Outside every def, the rest of the file is.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> [Hash[[String, Integer], String], Set[[String, Integer]]]
    def affected(calls)
      reasons = {} #: Hash[[String, Integer], String]
      lines = Set.new #: Set[[String, Integer]]
      return [reasons, lines] if @lengths.empty?

      written = calls.filter_map { [_1.path, _1.line, _1.name, _1.reached] if _1.kind == "typed" } #: Array[[String, Integer, String, Array[String]]]
      unwritten = @unwritten.map { |path, line, name| [path, line, name, UNNAMED] } #: Array[[String, Integer, String, Array[String]]]
      (written.uniq + unwritten).each do |path, line, name, reached|
        why = place(name, reached) or next
        spans = @spans.fetch(path, []) #: Array[[Integer, Integer]]
        around = spans.select { |from, to| line.between?(from, to) }
        lines << [path, line]
        around.each do |from, to|
          reasons[[path, from]] ||= "#{why} may answer `#{name}` on line #{line} in place of the method the checker reads"
          (from..to).each { lines << [path, _1] }
        end
        next unless around.empty?

        (1..@lengths.fetch(path, 0)).each { |each| lines << [path, each] unless spans.any? { |from, to| each.between?(from, to) } }
      end
      [reasons, lines]
    end

    private

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # The last names of the modules that code mixes in on something other
    # than the class whose body the code stands in, with the modules that
    # those hold, or nil for any module.
    # @rbs texts: Hash[String, String]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs ran: Set[String]
    # @rbs held: Set[String]
    # @rbs hooks: Set[String]
    #: (Hash[String, String], Receivers::Hierarchy, Set[String], Set[String], Set[String]) -> Set[String]?
    def handed(texts, hierarchy, ran, held, hooks)
      found = ClosedWorld.mixed_later(texts, ran:, held:, boot: ClosedWorld.boot(texts, hooks, @definitions))
      found && held(found, hierarchy)
    end

    # The last names of some modules, with those of the modules they hold.
    # @rbs found: Set[String]
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Set[String], Receivers::Hierarchy) -> Set[String]
    def held(found, hierarchy)
      names = found.to_a
      names.each { |name| hierarchy.mixins.each { |host, held_there| names.concat(held_there.map { last(_1) } - names) if last(host) == name } }
      names.to_set
    end

    # Whether a definition answers after every class but Object: one on
    # Object, as a def at the top of a file is, one on Kernel, and one of a
    # module that Object alone includes. handed names the modules that may
    # be on any object.
    # @rbs definition: Redefined::Definition
    # @rbs handed: Set[String]
    #: (Redefined::Definition, Set[String]) -> bool
    def last?(definition, handed)
      owners = (definition.owners || []).map { _1.delete_prefix("::") }
      !owners.empty? && owners.all? { |owner| LAST.include?(owner) || (!@library.(owner) && !mixed?(definition, owner, handed, Set.new)) }
    end

    # A module's own singleton methods stay with the module, and what a
    # concern's ClassMethods holds goes where the concern does.
    # @rbs definition: Redefined::Definition
    # @rbs owner: String
    # @rbs handed: Set[String]?
    # @rbs modules: Set[String]
    #: (Redefined::Definition, String, Set[String]?, Set[String]) -> bool
    def mixed?(definition, owner, handed, modules)
      return false if definition.singleton == true
      return modules.include?(owner.delete_prefix("::")) unless handed

      concern, _, name = owner.rpartition("::")
      handed.include?(name) || (name == "ClassMethods" && handed.include?(last(concern)))
    end

    # The places of the defs that stand in the block of a call that makes a
    # class from nothing, such as `Point = Struct.new(:x) do`: Redefined
    # gives them no owner, and their class is no library's.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[[String, Integer]]
    def made_classes(texts)
      found = Set.new #: Set[[String, Integer]]
      texts.each do |path, text|
        next unless text.match?(/\b(?:Struct|Class)\.new\b|\bData\.define\b/)

        nodes = [Prism.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode) && (block = node.block).is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode)
          next unless %w[Struct.new Data.define].include?("#{node.receiver&.slice}.#{node.name}") || (node.receiver&.slice == "Class" && node.name == :new && node.arguments.nil?)

          body.body.each { |each| found << [path, each.location.start_offset] if each.is_a?(Prism::DefNode) && (each.receiver.nil? || each.receiver.is_a?(Prism::SelfNode)) }
        end
      end
      found
    end

    # The definitions that may land on an object of a library's class: one
    # on such a class, one on an object that the text does not name the
    # class of, and one of a module that some code hands to a mixer on
    # anything but a class of the project's own, in its body.
    #
    # A definition of a name the text does not give counts only on a
    # library's class or on one object. PlainShadows asks about the others,
    # and a module that a prepend names answers with its own defs.
    # @rbs handed: Set[String]?
    # @rbs modules: Set[String]
    # @rbs own: Set[String]
    #: (Set[String]?, Set[String], Set[String]) -> Array[Redefined::Definition]
    def reaching(handed, modules, own)
      @definitions.select do |definition|
        owners = definition.owners || []
        next !definition.names.nil? || definition.label.start_with?("define_singleton_method") if owners.empty?

        added = definition.label[/\Aprepend of (\S+)\z/, 1] if definition.names.nil?
        owners.any? do |owner|
          name = owner.delete_prefix("::")
          next added.nil? || !own.include?(last(added)) if @library.(name)

          !definition.names.nil? && mixed?(definition, owner, handed, modules)
        end
      end
    end

    # The lines of each def of a file, and the calls that Ruby makes with
    # no call written there, which the checker does not list.
    # @rbs path: String
    # @rbs tree: Prism::Node
    #: (String, Prism::Node) -> void
    def scan(path, tree)
      @lengths[path] = tree.location.end_line
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        line = node.location.start_line
        case node
        when Prism::DefNode then (@spans[path] ||= []) << [line, node.location.end_line]
        when Prism::SplatNode then @unwritten << [path, line, "to_a"]
        when Prism::MultiWriteNode then @unwritten << [path, line, "to_ary"]
        when Prism::ForNode then @unwritten << [path, line, "each"]
        when Prism::WhenNode, Prism::InNode, Prism::MatchRequiredNode, Prism::MatchPredicateNode, Prism::RescueNode
          @unwritten << [path, line, "==="]
        when Prism::BlockArgumentNode
          symbol = node.expression
          @unwritten << [path, line, symbol.is_a?(Prism::SymbolNode) ? Literal.symbol(symbol.unescaped).to_s : "to_proc"]
        when Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::ClassVariableOperatorWriteNode,
             Prism::GlobalVariableOperatorWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantPathOperatorWriteNode,
             Prism::IndexOperatorWriteNode, Prism::CallOperatorWriteNode
          @unwritten << [path, line, node.binary_operator.to_s]
        end
      end
    end

    # The place that may give the name a body ahead of the methods the
    # checker names ("::Array#count", "::Time.now"), or nil.
    # @rbs name: String
    # @rbs reached: Array[String]
    #: (String, Array[String]) -> String?
    def place(name, reached)
      owners = reached.map { _1[/\A(?:::)?((?:[A-Z]\w*::)*_?[A-Z]\w*)[#.]/, 1] }
      found = named(:any, name, @definitions).first if BY_NAME.include?(name)
      # An interface has no object of its own, and the ones the checker
      # names are mostly sigfactory's, so it is no library's.
      found ||= named(:library, name, @giving).find { |each| !after?(each, name, owners) } if owners.any? { |owner| owner.nil? || @library.(owner) }
      # A module's own method that the checker names is the one that answers.
      found ||= named(:mixed, name, @mixed).find { |each| owners.any? { |owner| (each.owners || []).none? { _1.delete_prefix("::") == owner } } }
      found && "#{found.label} at #{found.path}:#{found.line}"
    end

    # Whether a definition on Object comes after the methods that the
    # checker names: each is a class's or a module's that comes ahead of
    # Object, and Ruby's signatures say so. They list a few methods of
    # Object and Kernel again on a class, so no name that every object
    # answers is one.
    # @rbs definition: Redefined::Definition
    # @rbs name: String
    # @rbs owners: Array[String?]
    #: (Redefined::Definition, String, Array[String?]) -> bool
    def after?(definition, name, owners)
      @last.include?(definition) && !OBJECTS.include?(name) && owners.none? { _1.nil? || LAST.include?(_1) || _1.split("::").last.to_s.start_with?("_") }
    end

    # @rbs kind: Symbol
    # @rbs name: String
    # @rbs among: Array[Redefined::Definition]
    #: (Symbol, String, Array[Redefined::Definition]) -> Array[Redefined::Definition]
    def named(kind, name, among)
      key = [kind, name] #: [Symbol, String]
      @places.fetch(key) { @places[key] = among.select { ClosedWorld.gives?(_1, name) || (kind == :library && _1.names.nil?) } }
    end
  end
end
