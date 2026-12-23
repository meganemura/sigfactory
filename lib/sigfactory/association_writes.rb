# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "needs"
require_relative "redefined"

module Sigfactory
  # What Active Record takes for the target of a belongs_to: its writer
  # raises AssociationTypeMismatch for a value that is no object of the
  # class, other than nil and false, before it writes anything. So a method
  # whose every run hands a parameter there, as `create!(user: user)` does,
  # never comes back with another value. It is pure: the associations, the
  # definitions of the app's code, and what a call reaches in; the class
  # that each place of the call takes out. It knows Prism and Active
  # Record's names, and nothing of the checker or files. Whether the app
  # holds the bodies that raise is a shipped contract's to say
  # (Contracts.unraised), and the caller asks it first.
  #
  # Only a belongs_to of one class counts. A polymorphic one takes any
  # record, and a has_one may go through another association, which raises
  # elsewhere or not at all.
  class AssociationWrites
    # The method that raises, as the contract names it.
    RAISES = "ActiveRecord::Associations::Association#raise_on_type_mismatch!" #: String

    # The class methods that hand their keywords to a new record's writers,
    # and the instance methods that hand them to the record's own.
    MAKES = %w[new create create!].freeze #: Array[String]
    ASSIGNS = %w[assign_attributes update update!].freeze #: Array[String]

    # What a text holds that may make an object with none of Ruby's methods,
    # which may answer `is_a?` as another one does. `undef: :replace` is a
    # key, as String#encode takes it. A mock of Minitest is such an object
    # that a boot need not load.
    BARE = /\b(?:BasicObject|ProxyObject|Minitest::Mock|undef_method|undef(?!:))\b/ #: Regexp

    # A constant's name, or one part of it.
    CONSTANT = /\b[A-Z]\w*/ #: Regexp

    # What runs between such a call and the writer, on the record.
    BETWEEN = %w[initialize assign_attributes _assign_attributes _assign_attribute sanitize_for_mass_assignment public_send association].freeze #: Array[String]

    # @rbs @models: Hash[String, Hash[String, String]]
    # @rbs @columns: Hash[String, Set[String]]
    # @rbs @related: ^(String) -> Array[String]
    # @rbs @definitions: Array[Redefined::Definition]
    # @rbs @modules: Set[String]
    # @rbs @given: Hash[[String, String, bool], Integer]

    # Whether the app's code may make an object that passes for one of
    # another class: a text writes such a class, or names one that the
    # booted app holds, by the first and the last part of its name, since a
    # text may write less of it. An object that a gem makes by itself is out
    # of sight.
    # @rbs texts: Hash[String, String]
    # @rbs stand_ins: Array[String] -- the classes of the booted app whose objects do not have Ruby's own is_a?
    #: (Hash[String, String], Array[String]) -> bool
    def self.stood_in?(texts, stand_ins)
      return true if texts.each_value.any? { _1.match?(BARE) }

      named = texts.each_value.with_object(Set.new) { |text, found| found.merge(text.scan(CONSTANT)) } #: Set[untyped]
      stand_ins.any? { |name| name.split("::").values_at(0, -1).all? { named.include?(_1) } }
    end

    # The names that a text gives a method on one object: a `def self.tag` or a
    # `class << self` in a block or in another def, where self is the object
    # that the code runs on, a `def order.tag` anywhere, and what
    # define_singleton_method makes, called or named. nil among them is a
    # name that the text does not write.
    # @rbs text: String
    #: (String) -> Array[String?]
    def self.on_objects(text)
      found = [] #: Array[String?]
      queue = [[Prism.parse(text).value, false, false]] #: Array[[Prism::node, bool, bool]]
      while (entry = queue.pop)
        node, inside, opened = entry
        one = ->(object) { object.is_a?(Prism::SelfNode) ? inside : !object.is_a?(Prism::ConstantReadNode) && !object.is_a?(Prism::ConstantPathNode) } #: ^(Prism::node) -> bool
        case node
        when Prism::DefNode
          receiver = node.receiver
          found << node.name.to_s if receiver.nil? ? opened : one.(receiver)
          inside = true
        when Prism::SingletonClassNode then opened = one.(node.expression)
        when Prism::ClassNode, Prism::ModuleNode then opened = false
        when Prism::BlockNode, Prism::LambdaNode then inside = true
        when Prism::CallNode
          given = node.arguments&.arguments || [] #: Array[Prism::node]
          if node.name == ONE_OBJECT
            found << written(given.first) if (receiver = node.receiver) ? one.(receiver) : inside
          elsif (at = given.index { written(_1) == ONE_OBJECT.to_s })
            # `send(:define_singleton_method, :tag)` names it, and a method
            # object may be called with any name.
            found << written(given[at + 1])
          end
        end
        node.compact_child_nodes.each { queue << [_1, inside, opened] }
      end
      found
    end

    # The method of Ruby's that gives one object a method.
    ONE_OBJECT = :define_singleton_method #: Symbol

    # The name that a symbol or a string writes, or nil.
    # @rbs node: Prism::node?
    #: (Prism::node?) -> String?
    def self.written(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

    # models gives each model's belongs_to associations with the class each
    # takes, and columns the names whose writers Active Record makes for it,
    # all by the model's name as the checker spells it. related gives the
    # classes and modules that may answer for a model: those above it and
    # those below. modules names the modules of the app.
    # @rbs models: Hash[String, Hash[String, String]]
    # @rbs columns: Hash[String, Set[String]]
    # @rbs related: ^(String) -> Array[String]
    # @rbs definitions: Array[Redefined::Definition] -- those of all of the app's code
    # @rbs modules: Set[String]
    #: (Hash[String, Hash[String, String]], Hash[String, Set[String]], ^(String) -> Array[String], Array[Redefined::Definition], Set[String]) -> void
    def initialize(models, columns, related, definitions, modules)
      @models = models
      @columns = columns
      @related = related
      @definitions = definitions
      @modules = modules.to_set { last(_1) }
      @given = {}
    end

    # The class that each place of a call takes, with whether Active Record
    # asks for it before code of the app may end the run; nothing where one
    # of the methods it may reach is no such writer.
    # @rbs call: Prism::CallNode
    # @rbs reached: Array[String] -- the methods the call may reach, as the checker names them
    #: (Prism::CallNode, Array[String]) -> Hash[Needs::place, [String, bool]]
    def of(call, reached)
      found = reached.map { |key| places(call, key) }
      common = found.first or return {}

      common.select { |place, taken| found.all? { _1[place] == taken } }
    end

    # How many places of the app's texts may give the model a method of the
    # name in place of Active Record's: on the model, on a class or a module
    # above or below it, on a module that code may mix into it later, or on
    # an owner that the text does not show.
    # @rbs owner: String
    # @rbs name: String
    # @rbs singleton: bool
    #: (String, String, bool) -> Integer
    def givers(owner, name, singleton)
      key = [owner, name, singleton] #: [String, String, bool]
      @given.fetch(key) do
        related = @related.call(owner).to_set { last(_1) } << last(owner)
        @given[key] = @definitions.count do |each|
          gives = each.names.nil? ? !each.label.start_with?("prepend", "load of a computed path") : ClosedWorld.gives?(each, name)
          gives && reaches?(each, related, singleton)
        end
      end
    end

    private

    # @rbs call: Prism::CallNode
    # @rbs key: String
    #: (Prism::CallNode, String) -> Hash[Needs::place, [String, bool]]
    def places(call, key)
      owner, side, name = key.partition(/[.#]/)
      targets = @models.fetch(owner, nil)
      return {} if targets.nil? || targets.empty?

      if side == "#" && call.name.to_s == name && name.end_with?("=") && (target = targets[name.delete_suffix("=")])
        return given?(owner, name, false) || given?(owner, "association", false) ? {} : { 0 => [target, true] }
      end

      made = call.name.to_s
      return {} unless side == "#" && made == "new" ? name == "initialize" : made == name
      return {} unless (side == "." || made == "new" ? MAKES : ASSIGNS).include?(made)
      return {} if made != "new" && given?(owner, made, side == ".")
      return {} if MAKES.include?(made) && given?(owner, "new", true)
      return {} if BETWEEN.any? { given?(owner, _1, false) }

      keywords(call, owner, targets)
    end

    # The associations among the keywords of a call. Rails assigns them in
    # the order they are written, so a writer of the app's own that comes
    # earlier may end the run first.
    # @rbs call: Prism::CallNode
    # @rbs owner: String
    # @rbs targets: Hash[String, String]
    #: (Prism::CallNode, String, Hash[String, String]) -> Hash[Needs::place, [String, bool]]
    def keywords(call, owner, targets)
      arguments = call.arguments&.arguments || [] #: Array[Prism::node]
      given = arguments.first
      return {} unless arguments.one? && given.is_a?(Prism::KeywordHashNode)

      found = {} #: Hash[Needs::place, [String, bool]]
      plain = true
      given.elements.each do |element|
        key = element.key if element.is_a?(Prism::AssocNode)
        name = key.unescaped if key.is_a?(Prism::SymbolNode)
        own = name.nil? || given?(owner, "#{name}=", false)
        found[name] = [targets.fetch(name), plain] if name && !own && targets.key?(name)
        plain &&= !own && (targets.key?(name) || @columns.fetch(owner, Set.new).include?(name))
      end
      found
    end

    # @rbs owner: String
    # @rbs name: String
    # @rbs singleton: bool
    #: (String, String, bool) -> bool
    def given?(owner, name, singleton) = givers(owner, name, singleton).positive?

    # @rbs definition: Redefined::Definition
    # @rbs related: Set[String]
    # @rbs singleton: bool
    #: (Redefined::Definition, Set[String], bool) -> bool
    def reaches?(definition, related, singleton)
      owners = definition.owners&.map { last(_1) } or return true
      # An instance method of a module becomes a class method by an extend.
      return true if owners.any? { @modules.include?(_1) } && definition.singleton != true

      (definition.singleton.nil? || definition.singleton == singleton) && owners.any? { related.include?(_1) }
    end

    # The last part of a name, since a text may write less of it.
    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s
  end
end
