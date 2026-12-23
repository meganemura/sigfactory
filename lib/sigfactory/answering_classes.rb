# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "facts"
require_relative "outline"

module Sigfactory
  # The classes that answer names no signature can hold, since a
  # method_missing of the app's own code, of `delegate_missing_to`, or of a
  # delegator takes them: `Row.new(order).total` runs where Row has
  # `delegate_missing_to :order`. A refusal of a name on such a class is no
  # finding, on the side, the class or its objects, that has the
  # method_missing. Which names it raises for is not read, so a misspelled
  # one is not reported there either.
  #
  # A model hands the names on to the model of an association, and the
  # signatures declare those, so a refusal on a model stays, unless the
  # target is not one model or the app writes the method_missing itself.
  #
  # It is pure: a diagnostic, the text of its file, the facts, and the
  # outlines of the code the autoloaders do not load in. It knows Prism and
  # nothing of Steep or files.
  class AnsweringClasses
    REFUSED = /\AType `(.+)` does not have method `([^`]+)`\z/m #: Regexp
    # What the checker says of `rows.map(&:total)` where Row has no `total`.
    PASSED = /\ACannot pass a value of type `::Proc` as a block-pass-argument of type `\(?\^\((.+?)\) -> .+`\z/m #: Regexp
    MISSING = "method_missing" #: String
    DELEGATES = "delegate_missing_to" #: String

    # Ruby's own classes that hand every name to another object, and Active
    # Support's Hashes that read every name as a key.
    DELEGATORS = %w[Delegator SimpleDelegator ActiveSupport::OrderedOptions ActiveSupport::InheritableOptions].freeze #: Array[String]

    # Rails' configurations keep a value under any name. One that was not
    # written raises when it is read.
    SETTINGS = %w[Rails::Railtie::Configuration Rails::Engine::Configuration Rails::Application::Configuration].freeze #: Array[String]

    # Active Model's method_missing answers the names of the Hash that
    # `attributes` gives, so a class with no method `attributes` answers none
    # but its own. With ActiveModel::Attributes those are declared.
    HASHED = %w[ActiveModel::AttributeMethods ActiveModel::Dirty].freeze #: Array[String]
    DECLARED = "ActiveModel::Attributes" #: String

    # The classes and modules of libraries that say something here.
    LIBRARY = [*DELEGATORS, *HASHED, DECLARED].freeze #: Array[String]

    # What a class or a module says of itself: its superclass and mixins by
    # every name each may stand for, and whether it takes any name, on its
    # objects and on itself.
    Side = Data.define(
      :supers, #: Array[String]
      :includes, #: Array[String]
      :extends, #: Array[String]
      :instance, #: bool
      :singleton, #: bool
      :hashed, #: bool
      :methods, #: Array[String]
      :own #: Array[String]
    )

    # @rbs @facts: Facts
    # @rbs @text: ^(String) -> String?
    # @rbs @outlines: ^() -> Array[Outline::Namespace]
    # @rbs @read: Hash[String, Side]?

    # outlines gives the classes of the checked files that the facts do not
    # hold. It is asked only for a class that the facts do not know. text
    # gives the text of a file by its path from the root.
    # @rbs facts: Facts
    # @rbs text: ^(String) -> String?
    # @rbs &outlines: () -> Array[Outline::Namespace]
    #: (Facts, ^(String) -> String?) { () -> Array[Outline::Namespace] } -> void
    def initialize(facts, text, &outlines)
      @facts = facts
      @text = text
      @outlines = outlines
    end

    # Whether the diagnostic refuses a name on a value whose class may
    # answer it, whichever class of a union the value has: another class of
    # the union may have the method.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answers?(diagnostic)
      return passed?(diagnostic) if diagnostic.id == "Ruby::BlockTypeMismatch"

      type, name = REFUSED.match(diagnostic.message)&.captures if diagnostic.id == "Ruby::NoMethod"
      return false unless type && name

      members = Diagnosis.members(Diagnosis.saved(type))
      members.any? { any?(_1, name) } && members.all? { any?(_1, name) || sides(_1).any? { |owner, singleton| has?(owner, name, singleton) } }
    end

    private

    # `rows.map(&:total)`, where each class takes the name and none has a
    # method of it: one that does was refused for what it takes.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def passed?(diagnostic)
      type = PASSED.match(diagnostic.message)&.[](1) or return false
      return false unless Diagnosis.balanced?(type) && !type.include?(", ")

      name = symbol(Prism.parse(@text.call(diagnostic.path) || "").value, [diagnostic.line, diagnostic.column]) or return false
      Diagnosis.members(Diagnosis.saved(type)).all? { |member| any?(member, name) && sides(member).none? { |owner, singleton| has?(owner, name, singleton) } }
    end

    # The name in the `&:name` at the place.
    # @rbs node: Prism::Node
    # @rbs at: [Integer, Integer]
    #: (Prism::Node, [Integer, Integer]) -> String?
    def symbol(node, at)
      if node.is_a?(Prism::BlockArgumentNode)
        symbol = node.expression
        places = [node, symbol].compact.map { [_1.location.start_line, _1.location.start_character_column] }
        return symbol.unescaped if symbol.is_a?(Prism::SymbolNode) && places.include?(at)
      end
      node.compact_child_nodes.lazy.filter_map { symbol(_1, at) }.first
    end

    # Whether a member of a type takes the name.
    # @rbs member: String
    # @rbs name: String
    #: (String, String) -> bool
    def any?(member, name)
      sides(member).any? { |owner, singleton| takes?(owner, singleton) || (!singleton && name.end_with?("=") && SETTINGS.include?(owner)) }
    end

    # The classes a member of a type names, each with whether the value is
    # the class itself.
    # @rbs member: String
    #: (String) -> Array[[String, bool]]
    def sides(member)
      member.delete_prefix("(").delete_suffix(")").split(" & ").filter_map do |part|
        name = part[/\Asingleton\(::([\w:]+)\)?\z/, 1]
        if name then [name, true]
        elsif part.match?(/\A::[\w:]+\z/) then [part.delete_prefix("::"), false]
        end
      end
    end

    # Whether the class or one of its ancestors that the app writes has a
    # method of the name, or the model a column or an association.
    # @rbs name: String
    # @rbs method: String
    # @rbs singleton: bool
    # @rbs seen: Array[[String, bool]]
    #: (String, String, bool, ?Array[[String, bool]]) -> bool
    def has?(name, method, singleton, seen = [])
      return false if seen.include?([name, singleton])

      model = @facts.model(name) unless singleton
      return true if model && (model.aliases.key?(method) || [*model.attributes, *model.virtual_attributes, *model.associations].any? { _1.name == method })

      side = side(name) or return false
      here = [name, singleton] #: [String, bool]
      seen += [here]
      return true if (singleton ? side.own : side.methods).include?(method)

      side.supers.any? { has?(_1, method, singleton, seen) } || (singleton ? side.extends : side.includes).any? { has?(_1, method, false, seen) }
    end

    # Whether the class or one of its ancestors takes any name.
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs seen: Array[[String, bool]]
    #: (String, bool, ?Array[[String, bool]]) -> bool
    def takes?(name, singleton, seen = [])
      return false if seen.include?([name, singleton])
      return true if !singleton && DELEGATORS.include?(name)

      side = side(name) or return false
      return true if seen.empty? && !singleton && @facts.model(name).nil? && hashed?(name) && has?(name, "attributes", false)

      here = [name, singleton] #: [String, bool]
      seen += [here]
      return true if singleton ? side.singleton : side.instance
      return true if side.supers.any? { takes?(_1, singleton, seen) }

      (singleton ? side.extends : side.includes).any? { takes?(_1, false, seen) }
    end

    # @rbs name: String
    #: (String) -> Side?
    def side(name)
      found = @facts.namespace(name)
      return read[name] unless found

      model = @facts.model(name)
      own = found.defined_methods + (model ? [] : found.generated_methods)
      unknown = model ? model.untyped.any? { _1.subject.start_with?("#{DELEGATES} ") } : false
      Side.new(supers: [found.superclass].compact, includes: found.includes + found.prepends, extends: found.extends, instance: unknown || own.any? { _1.name == MISSING && !_1.singleton },
               singleton: own.any? { _1.name == MISSING && _1.singleton }, hashed: hashed(found.includes), **names(own))
    end

    # @rbs includes: Array[String]
    #: (Array[String]) -> bool
    def hashed(includes) = HASHED.any? { includes.include?(_1) } && !includes.include?(DECLARED)

    # Whether Active Model's method_missing is the class's, by its own
    # mixins or by those of a class above it.
    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, ?Array[String]) -> bool
    def hashed?(name, seen = [])
      side = side(name)
      return false if side.nil? || seen.include?(name)

      side.hashed || side.supers.any? { hashed?(_1, seen + [name]) }
    end

    # The names of the methods, those of the objects and those of the class.
    # @rbs methods: Array[Facts::Method]
    #: (Array[Facts::Method]) -> { methods: Array[String], own: Array[String] }
    def names(methods)
      own, objects = methods.partition(&:singleton)
      { methods: objects.map(&:name), own: own.map(&:name) }
    end

    # The classes that the facts do not hold, by name.
    #: () -> Hash[String, Side]
    def read
      @read ||= @outlines.call.then do |outlines|
        known = outlines.to_set(&:name)
        outlines.to_h do |outline|
          own = outline.defined_methods.select { _1.name == MISSING }
          includes = meant(outline.includes, known)
          [outline.name, Side.new(supers: meant([outline.superclass].compact, known), includes: includes, extends: meant(outline.extends, known),
                                  instance: own.any? { !_1.singleton } || outline.ran.any? { _1.start_with?("#{DELEGATES} ", "#{DELEGATES}(") }, singleton: own.any?(&:singleton),
                                  hashed: hashed(includes), **names(outline.defined_methods))]
        end
      end
    end

    # What each reference means: the nearest class of the name that is
    # known, through the nesting it is written in, as Ruby looks it up. One
    # that is known nowhere means none.
    # @rbs references: Array[Outline::Reference]
    # @rbs known: Set[String]
    #: (Array[Outline::Reference], Set[String]) -> Array[String]
    def meant(references, known)
      references.filter_map do |one|
        names = one.path.start_with?("::") ? [one.path.delete_prefix("::")] : [*one.nesting.map { "#{_1}::#{one.path}" }, one.path]
        names.find { known.include?(_1) || LIBRARY.include?(_1) || @facts.namespace(_1) || @facts.model(_1) }
      end
    end
  end
end
