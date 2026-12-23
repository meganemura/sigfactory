# frozen_string_literal: true
# rbs_inline: enabled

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
  # It is pure: a diagnostic, the facts, and the outlines of the code the
  # autoloaders do not load in. It knows nothing of Steep or files.
  class AnsweringClasses
    REFUSED = /\AType `(.+)` does not have method `[^`]+`\z/m #: Regexp
    MISSING = "method_missing" #: String
    DELEGATES = "delegate_missing_to" #: String

    # Ruby's own classes that hand every name to another object.
    DELEGATORS = %w[Delegator SimpleDelegator].freeze #: Array[String]

    # Active Model's method_missing answers the names of the Hash that
    # `attributes` gives. With ActiveModel::Attributes those are declared.
    HASHED = "ActiveModel::AttributeMethods" #: String
    DECLARED = "ActiveModel::Attributes" #: String

    # What a class or a module says of itself: its superclass and mixins by
    # every name each may stand for, and whether it takes any name, on its
    # objects and on itself.
    Side = Data.define(
      :supers, #: Array[String]
      :includes, #: Array[String]
      :extends, #: Array[String]
      :instance, #: bool
      :singleton #: bool
    )

    # @rbs @facts: Facts
    # @rbs @outlines: ^() -> Array[Outline::Namespace]
    # @rbs @read: Hash[String, Side]?

    # outlines gives the classes of the checked files that the facts do not
    # hold. It is asked only for a class that the facts do not know.
    # @rbs facts: Facts
    # @rbs &outlines: () -> Array[Outline::Namespace]
    #: (Facts) { () -> Array[Outline::Namespace] } -> void
    def initialize(facts, &outlines)
      @facts = facts
      @outlines = outlines
    end

    # Whether the diagnostic refuses a name on a value whose class may
    # answer it, whichever class of a union the value has.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answers?(diagnostic)
      type = REFUSED.match(diagnostic.message)&.[](1) if diagnostic.id == "Ruby::NoMethod"
      return false unless type

      Diagnosis.members(Diagnosis.saved(type)).all? do |member|
        member.delete_prefix("(").delete_suffix(")").split(" & ").any? do |part|
          name = part[/\Asingleton\(::([\w:]+)\)?\z/, 1]
          name ? takes?(name, true) : part.match?(/\A::[\w:]+\z/) && takes?(part.delete_prefix("::"), false)
        end
      end
    end

    private

    # Whether the class or one of its ancestors takes any name.
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs seen: Array[String]
    #: (String, bool, ?Array[String]) -> bool
    def takes?(name, singleton, seen = [])
      return false if seen.include?(name)
      return true if !singleton && DELEGATORS.include?(name)

      side = side(name) or return false
      seen += [name]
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
      Side.new(supers: [found.superclass].compact, includes: found.includes + found.prepends, extends: found.extends,
               instance: (model.nil? && hashed?(found.includes)) || unknown || own.any? { _1.name == MISSING && !_1.singleton }, singleton: own.any? { _1.name == MISSING && _1.singleton })
    end

    # @rbs includes: Array[String]
    #: (Array[String]) -> bool
    def hashed?(includes) = includes.include?(HASHED) && !includes.include?(DECLARED)

    # The classes that the facts do not hold, by name. A mixin's name is
    # looked up through the nesting it is written in, so each name it may
    # stand for counts.
    #: () -> Hash[String, Side]
    def read
      @read ||= @outlines.call.to_h do |outline|
        own = outline.defined_methods.select { _1.name == MISSING }
        includes = names(outline.includes)
        [outline.name, Side.new(supers: names([outline.superclass].compact), includes: includes, extends: names(outline.extends),
                                instance: hashed?(includes) || own.any? { !_1.singleton } || outline.ran.any? { _1.start_with?("#{DELEGATES} ", "#{DELEGATES}(") }, singleton: own.any?(&:singleton))]
      end
    end

    # @rbs references: Array[Outline::Reference]
    #: (Array[Outline::Reference]) -> Array[String]
    def names(references)
      references.flat_map { |one| one.path.start_with?("::") ? [one.path.delete_prefix("::")] : [*one.nesting.map { "#{_1}::#{one.path}" }, one.path] }
    end
  end
end
