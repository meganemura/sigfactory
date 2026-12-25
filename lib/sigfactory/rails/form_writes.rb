# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../loaders"
require_relative "../outline"
require_relative "../trees"

module Sigfactory
  # Finds where the app's code may change what an attribute of
  # ActiveModel::Attributes reads as, in a way the booted app cannot say:
  # it declares or renames an attribute after the boot, or it writes the
  # set of values around the cast. Pure: texts in, places out. It knows
  # Prism and nothing of files or Steep. What gives a reader another body
  # is Redefined's, and a value that the cast cannot read is the writer's
  # type to refuse.
  #
  # A name counts wherever a text spells it, and not only in the calls that
  # are known to use it: a list of those calls is never whole.
  class FormWrites
    # The class methods of Active Model that change which attributes a class
    # has, what they are called, or their types. A test holds them to the
    # ones the installed Active Model defines.
    CHANGERS = %i[
      attribute alias_attribute decorate_attributes normalizes
      define_attribute_method define_attribute_methods undefine_attribute_methods define_attribute_method_pattern
      attribute_method_prefix attribute_method_suffix attribute_method_affix
      eagerly_generate_alias_attribute_methods generate_alias_attribute_methods alias_attribute_method_definition
    ].freeze #: Array[Symbol]

    # What only Active Model's own code reads: the set a class starts its
    # objects with, and the changes it is made of.
    HIDDEN = %w[_default_attributes pending_attribute_modifications apply_pending_attribute_modifications reset_default_attributes reset_default_attributes! hook_attribute_type generated_attribute_methods].freeze #: Array[String]

    # The set of values, and the variables that hold the sets and the types.
    SET = "@attributes" #: String
    VARIABLES = [SET, "@default_attributes", "@attribute_types", "@pending_attribute_modifications", "@scale", "@precision", "@limit"].freeze #: Array[String]
    BY_NAME = %i[instance_variable_get instance_variable_set].freeze #: Array[Symbol]
    # What to look for: the calls that change a declaration, and the names
    # and variables that reach one some other way. GraphqlUses gives the
    # ones of graphql-ruby, which are held the same way.
    Words = Data.define(
      :changers, #: Array[Symbol] -- the methods that change a declaration
      :naming, #: Array[Symbol] -- the ones whose first argument names what they change
      :bare, #: Array[Symbol] -- the ones that change it with no argument too
      :hidden, #: Array[String] -- the methods only the library's own code calls
      :variables, #: Array[String]
      :spelled, #: Array[String] -- the names that count as a symbol or a string anywhere
      :code, #: Regexp -- the text that holds code which reaches one of them
      :renaming, #: Array[String] -- the options that give what the first argument names another name
      :blocks #: Array[Symbol] -- the changers that run their block once, at the latest when the app was read
    )
    # The calls that run a text. One that is no literal hides its code,
    # which may change any attribute.
    EVALS = ClosedWorld::STRING_EVALS #: Array[Symbol]
    # A text that holds code which reaches one of them.
    CODE = /(?:\A|[^\w.#:-])(?:#{CHANGERS.join("|")})[ (]+:|@attributes\b|instance_variable_[gs]et|instance_values|\b(?:#{HIDDEN.first(2).join("|")})\b/ #: Regexp
    WORDS = Words.new(changers: CHANGERS, naming: %i[attribute alias_attribute], bare: %i[undefine_attribute_methods], hidden: HIDDEN, variables: VARIABLES,
                      spelled: CHANGERS.map(&:to_s) + HIDDEN + VARIABLES.first(4) + ["instance_values"], code: CODE, renaming: [], blocks: []) #: Words
    # The blocks that run on another object than the text around them says.
    ELSEWHERE = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec define_method define_singleton_method].freeze #: Array[Symbol]

    # What the caller knows of the booted app. All names are last names.
    Known = Data.define(
      :ran, #: Set[String] -- the files whose top level the boot ran
      :boot, #: ClosedWorld::Boot
      :mixed, #: Set[String]? -- the modules that code run after the boot mixes in, nil for any
      :family, #: Set[String] -- the forms, and the classes and modules above and below them
      :held, #: Set[String] -- the classes and modules of the booted app
      :declaring #: Set[String] -- the classes whose own objects hold a declaration, so an instance may change one
    )

    # Where a node stands: the class or module around it, whether self is
    # one of its instances, and whether the text says what self is.
    Place = Data.define(
      :name, #: String?
      :kind, #: Symbol
      :parent, #: String?
      :instance, #: bool
      :sure, #: bool
      :singleton, #: bool -- whether a def with no receiver is one of the class itself
      :hosted, #: [String, Integer]? -- the concern whose included block this is, and where the call of the block stands
      :method #: String? -- the name of the def around the node, where its self may be a class
    )
    TOP = Place.new(name: nil, kind: :top, parent: nil, instance: false, sure: true, singleton: false, hosted: nil, method: nil) #: Place

    # Each attribute that a text may change, by name, with the place, and
    # nil for a text that may change any.
    # @rbs texts: Hash[String, String]
    # @rbs known: Known
    # @rbs words: Words
    #: (Hash[String, String], Known, ?words: Words) -> Hash[String?, String]
    def self.of(texts, known, words: WORDS)
      trees = texts.transform_values { Trees.parse(_1).value } #: Hash[String, Prism::Node]
      owned = trees.values.map { Loaders.owned(_1) }.reduce(Set.new, :|) #: Set[String?]
      macros = Set.new #: Set[String]
      loop do
        found = {} #: Hash[String?, String]
        passed = Set.new #: Set[String]
        trees.sort.each do |path, tree|
          one = FormWrites.new(path, texts.fetch(path), tree, known, Loaders.new(owned), macros, words)
          one.found.each { |name, line| found[name] ||= "#{path}:#{line}" }
          passed |= one.passed
        end
        # A class method that calls another one may come first.
        return found if passed.subset?(macros)

        macros |= passed
      end
    end

    # Whether a text that is not Ruby alone, such as a template that no
    # reader compiled, names a changer or the set anywhere.
    # @rbs text: String
    #: (String) -> bool
    def self.names?(text) = text.match?(CODE)

    # @rbs @path: String
    # @rbs @tree: Prism::Node
    # @rbs @known: Known
    # @rbs @loaders: Loaders
    # @rbs @skipped: Array[Range[Integer]]
    # @rbs @found: Array[[String?, Integer]]
    # @rbs @read: Set[Prism::Node]
    # @rbs @macros: Set[String]
    # @rbs @words: Words
    # @rbs @passed: Set[String]

    # The class methods that call a changer on the class itself, such as
    # `def self.money(name) = attribute(name, :decimal)`.
    attr_reader :passed #: Set[String]

    # @rbs path: String
    # @rbs text: String
    # @rbs tree: Prism::Node
    # @rbs known: Known
    # @rbs loaders: Loaders
    # @rbs macros: Set[String]
    # @rbs words: Words
    #: (String, String, Prism::Node, Known, Loaders, Set[String], Words) -> void
    def initialize(path, text, tree, known, loaders, macros, words)
      @words = words
      @macros = macros
      @passed = Set.new
      @path = path
      @tree = tree
      @known = known
      @loaders = loaders
      @skipped = known.ran.include?(path) ? ClosedWorld.skipped(text, known.boot) : [0..text.bytesize]
      @found = []
      read = Set.new #: Set[Prism::Node]
      @read = read.compare_by_identity
    end

    #: () -> Array[[String?, Integer]]
    def found
      walk(@tree, TOP)
      @found
    end

    private

    # @rbs node: Prism::Node
    # @rbs place: Place
    #: (Prism::Node, Place) -> void
    def walk(node, place)
      any(node) if @loaders.builds?(node)
      open(node, place) if node.is_a?(Prism::CallNode) && @words.blocks.include?(node.name)
      case node
      when Prism::CallNode then call(node, place)
      when Prism::DefNode then any(node) if @words.hidden.include?(node.name.to_s)
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
           Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
        any(node) if @words.variables.include?(node.name.to_s) && own?(place)
      when Prism::AssocNode
        # A label is a word of its own: `attribute: "email"` names no method.
        @read << node.key if @words.changers.map(&:to_s).include?(spelled(node.key))
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode then name(node)
      end
      node.compact_child_nodes.each { |child| walk(child, inside(node, child, place)) }
    end

    # Counts the block of a changer that the boot ran as run too, but for
    # the lambdas, the defs, and the blocks of other calls in it.
    # @rbs node: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> void
    def open(node, place)
      block = node.block
      return unless block.is_a?(Prism::BlockNode) && place.sure && !place.instance && place.method.nil? && boot_ran?(node, place)

      ranges = @skipped.partition { _1.begin == block.location.start_offset }
      @skipped = ranges.last
      pending = block.compact_child_nodes
      while (inner = pending.pop)
        if inner.is_a?(Prism::LambdaNode) || inner.is_a?(Prism::DefNode) || inner.is_a?(Prism::BlockNode)
          @skipped << (inner.location.start_offset...inner.location.end_offset)
        else pending.concat(inner.compact_child_nodes)
        end
      end
    end

    #: (Prism::Node) -> void
    def any(node) = @found << [nil, node.location.start_line]

    # The names that reach a changer, the set, or a variable when something
    # sends them, and a string of code that holds one.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def name(node)
      return if @read.include?(node)

      text = Outline.spelled(node)&.scrub || Outline.code(node) or return
      names = @words.spelled + BY_NAME.map(&:to_s) + EVALS.map(&:to_s)
      return any(node) if names.include?(text)
      return unless Outline.code(node) && text.match?(@words.code)

      any(node)
    end

    # @rbs node: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> void
    def call(node, place)
      return any(node) if @words.hidden.include?(node.name.to_s) || (node.name == :instance_values && lands?(node, place)) || hides_code?(node, place)
      return variable(node, node.arguments&.arguments || [], place) if BY_NAME.include?(node.name)

      given = node.arguments&.arguments || []
      if ClosedWorld::SENDS.include?(node.name) && (first = given.first) && BY_NAME.map(&:to_s).include?(spelled(first))
        @read << first
        return variable(node, given.drop(1), place)
      end
      if ClosedWorld::SENDS.include?(node.name) && @macros.include?(spelled(given.first))
        return any(node)
      end
      return unless @macros.include?(node.name.to_s) || (@words.changers.include?(node.name) && (node.arguments || @words.bare.include?(node.name)))

      @passed << place.method.to_s if place.method && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
      changed(node, given) unless settled?(node, place)
    end

    # A read of a variable by a name the text gives is that variable's; one
    # by another name may be the set's. The set changes in place, so to read
    # it is to be able to write it.
    # @rbs node: Prism::CallNode
    # @rbs given: Array[Prism::Node]
    # @rbs place: Place
    #: (Prism::CallNode, Array[Prism::Node], Place) -> void
    def variable(node, given, place)
      slot = given.first
      name = spelled(slot)
      @read << slot if slot && name
      any(node) if (name.nil? || @words.variables.include?(name)) && lands?(node, place)
    end

    # Whether the call runs code that the text does not show, after the boot
    # and where it may reach a form: on one, or in a frame, from which it
    # reaches every class.
    # @rbs node: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> bool
    def hides_code?(node, place)
      given = node.arguments&.arguments || []
      name = node.name
      if ClosedWorld::SENDS.include?(name) && (first = given.first) && EVALS.map(&:to_s).include?(spelled(first))
        @read << first
        name = spelled(first).to_s.to_sym
        given = given.drop(1)
      end
      return false unless EVALS.include?(name) && !given.empty? && !given.first.is_a?(Prism::StringNode)
      return false if boot_ran?(node, place)

      name == :eval || lands?(node, place)
    end

    # The attributes a changer names, or any where the text does not say.
    # @rbs node: Prism::CallNode
    # @rbs given: Array[Prism::Node]
    #: (Prism::CallNode, Array[Prism::Node]) -> void
    def changed(node, given)
      names = if @words.naming.include?(node.name)
                [(spelled(given.first) unless renamed?(given))]
              elsif node.name == :normalizes
                given.reject { _1.is_a?(Prism::KeywordHashNode) }.map { spelled(_1) }
              else
                [nil]
              end
      names = [nil] if names.empty? || names.include?(nil)
      names.each { |name| @found << [name, node.location.start_line] }
    end

    # Whether an option says that the first argument is not the name.
    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def renamed?(given)
      return false if @words.renaming.empty?

      pairs = given.flat_map { |node| node.is_a?(Prism::KeywordHashNode) ? node.elements : [] } #: Array[Prism::Node]
      pairs.any? { |pair| !pair.is_a?(Prism::AssocNode) || (label = spelled(pair.key)).nil? || @words.renaming.include?(label) }
    end

    # Whether the call changes no form after the boot: the boot ran it, or
    # self is an instance, which has none of the changers, or it is on a
    # class that is no form.
    # @rbs node: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> bool
    def settled?(node, place)
      receiver = node.receiver
      on_self = receiver.nil? || receiver.is_a?(Prism::SelfNode)
      return true if on_self && place.sure && place.instance && place.kind == :class && !@known.declaring.include?(place.name.to_s)
      return true unless lands?(node, place)
      # A class method that declares what it is told to is read where it is
      # called.
      return true if on_self && place.method && @macros.include?(place.method)

      boot_ran?(node, place)
    end

    # Whether the boot ran the call, and nothing runs it again.
    # @rbs node: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> bool
    def boot_ran?(node, place)
      receiver = node.receiver
      on_self = receiver.nil? || receiver.is_a?(Prism::SelfNode)
      concern, offset = place.hosted
      return false if @skipped.any? { _1.cover?(offset || node.location.start_offset) }
      # The concern's block runs where a class body mixes the concern in,
      # and code run later may mix it in again.
      return false unless on_self || receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)

      mixed = @known.mixed
      concern ? !mixed.nil? && !mixed.include?(concern) : place.kind != :block
    end

    # Whether the receiver of a call may be a form, or an object of one.
    # @rbs node: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> bool
    def lands?(node, place)
      case receiver = node.receiver
      when nil, Prism::SelfNode then own?(place)
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        name = receiver.name.to_s
        @known.family.include?(name) || !@known.held.include?(name)
      else true
      end
    end

    # Whether self may be a form or an object of one. A class that the
    # booted app does not hold is one of its own, unless what it inherits
    # from is a form or is not known.
    # @rbs place: Place
    #: (Place) -> bool
    def own?(place)
      return true unless place.sure

      name = place.name
      # A def at the top of a file is a method of every object.
      return place.kind != :top || place.instance if name.nil?
      return true if @known.family.include?(name)
      # A module that the boot saw in no form may be mixed into one later.
      if place.kind == :module
        mixed = @known.mixed
        return !@known.held.include?(name) || mixed.nil? || mixed.include?(name)
      end
      return false if @known.held.include?(name)

      parent = place.parent
      !parent.nil? && (@known.family.include?(parent) || !@known.held.include?(parent))
    end

    # Where the child of a node stands.
    # @rbs node: Prism::Node
    # @rbs child: Prism::Node
    # @rbs place: Place
    #: (Prism::Node, Prism::Node, Place) -> Place
    def inside(node, child, place)
      case node
      when Prism::ClassNode
        return place unless child.equal?(node.body)

        above = node.superclass
        parent = above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode) ? above.name.to_s : above && ""
        TOP.with(name: node.name.to_s, kind: :class, parent:)
      when Prism::ModuleNode
        child.equal?(node.body) ? TOP.with(name: node.name.to_s, kind: :module) : place
      when Prism::SingletonClassNode
        place.with(singleton: true, sure: place.sure && node.expression.is_a?(Prism::SelfNode))
      when Prism::DefNode
        on = node.receiver
        # A def in a def, or in a block that runs elsewhere, is not followed.
        sure = place.sure && !place.instance && place.method.nil? && (on.nil? || on.is_a?(Prism::SelfNode))
        instance = on.nil? && !place.singleton
        place.with(instance:, sure:, hosted: nil, method: (node.name.to_s if sure && (!instance || place.kind == :module)))
      when Prism::LambdaNode then place.with(sure: false)
      when Prism::CallNode then child.equal?(node.block) ? block(node, place) : place
      else place
      end
    end

    # Self in the block of a call: a concern's included block runs on the
    # class that mixes it in, and the evals run theirs on their receiver.
    # @rbs node: Prism::CallNode
    # @rbs place: Place
    #: (Prism::CallNode, Place) -> Place
    def block(node, place)
      if node.name == :included && node.receiver.nil?
        name = place.name
        hosted = [name, node.location.start_offset] if name && place.kind == :module && place.sure && place.method.nil? #: [String, Integer]?
        return TOP.with(kind: hosted ? :included : :block, sure: false, hosted:)
      end
      return place.with(sure: false, kind: :block) if ELSEWHERE.include?(node.name) || node.name == :new

      place
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def spelled(node) = Outline.spelled(node)&.scrub
  end
end
