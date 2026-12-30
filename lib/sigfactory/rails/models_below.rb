# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../facts"

module Sigfactory
  # The methods Rails makes for a model that a model below it answers another
  # way: `class CentPrice < Price` may declare an attribute or an association
  # of Price again, or define a method with a reader's name. A record of
  # CentPrice goes wherever the code takes a Price, and no checker compares the
  # two, so what Price#fee gives is what neither class alone says. Pure: the
  # models and the namespaces of the facts in, the names with the reason out,
  # by the upper model. The app's own methods are not asked about here: their
  # family (Signatures::Writer#own_methods) compares its bodies.
  class ModelsBelow
    # @rbs @models: Hash[String, Facts::Model]
    # @rbs @namespaces: Hash[String, Facts::Namespace]
    # @rbs @patterns: Hash[Symbol, Array[String]]

    # patterns are the names Rails makes for an attribute, an alias, and an
    # association, as Signatures writes them.
    # @rbs models: Array[Facts::Model]
    # @rbs namespaces: Array[Facts::Namespace]
    # @rbs patterns: Hash[Symbol, Array[String]]
    #: (Array[Facts::Model], Array[Facts::Namespace], Hash[Symbol, Array[String]]) -> void
    def initialize(models, namespaces, patterns)
      @models = models.to_h { [_1.name, _1] }
      @namespaces = namespaces.to_h { [_1.name, _1] }
      @patterns = patterns
    end

    # By the upper model and the side of the method, each name with the
    # model below that answers it another way. A nil name stands for every
    # name: the lower one mixes in a module whose methods no fact gives.
    #: () -> Hash[[String, bool], Hash[String?, String]]
    def answers
      found = {} #: Hash[[String, bool], Hash[String?, String]]
      (@models.keys | @namespaces.values.select { _1.kind == "class" }.map(&:name)).each do |below|
        above(below).each do |upper|
          model = @models[upper] or next
          lower = @models[below]
          instance = defined(below, upper, false) #: Array[String?]
          instance += made(model, lower) if lower
          { false => instance, true => defined(below, upper, true) }.each do |singleton, names|
            names.each { |name| (found[[upper, singleton]] ||= {})[name] ||= below }
          end
        end
      end
      found
    end

    private

    # The classes above a class, nearest first.
    # @rbs name: String
    #: (String) -> Array[String]
    def above(name)
      found = [] #: Array[String]
      while (parent = (@namespaces[name]&.superclass || @models[name]&.superclass)&.delete_prefix("::")) && !found.include?(parent)
        found << parent
        name = parent
      end
      found
    end

    # The methods the lower class defines itself, on the one side or the
    # other, or takes from a module that the upper one does not have.
    # @rbs below: String
    # @rbs upper: String
    # @rbs singleton: bool
    #: (String, String, bool) -> Array[String?]
    def defined(below, upper, singleton)
      namespace = @namespaces[below] or return []
      held = [upper, *above(upper)].flat_map { mixed(@namespaces[_1], singleton) }
      found = namespace.defined_methods.select { _1.singleton == singleton }.map(&:name) #: Array[String?]
      found + (mixed(namespace, singleton) - held).flat_map { names(_1) }
    end

    # The modules whose methods a class's objects have, or the class itself,
    # by its own statements or through another module.
    # @rbs namespace: Facts::Namespace?
    # @rbs singleton: bool
    #: (Facts::Namespace?, bool) -> Array[String]
    def mixed(namespace, singleton)
      return [] unless namespace

      found = singleton ? namespace.extends.dup : namespace.includes + namespace.prepends
      found.each do |name|
        mod = @namespaces[name] or next
        found.concat(mod.includes + mod.prepends - found)
      end
    end

    # @rbs mod: String
    #: (String) -> Array[String?]
    def names(mod) = @namespaces[mod]&.defined_methods&.reject(&:singleton)&.map(&:name) || [nil]

    # The names that Rails makes for both models, or for the lower one over
    # a method of the upper one, where the two differ.
    # @rbs upper: Facts::Model
    # @rbs below: Facts::Model
    #: (Facts::Model, Facts::Model) -> Array[String]
    def made(upper, below)
      [
        *(attributes(upper) | attributes(below)).reject { |name| alike?(attribute(upper, name), attribute(below, name)) }.flat_map { spelled(:attribute, _1) },
        *(upper.aliases.keys | below.aliases.keys).reject { upper.aliases[_1] == below.aliases[_1] }.flat_map { spelled(:alias, _1) },
        *associations(upper, below),
        *(below.accessors - upper.accessors).flat_map { [_1, "#{_1}="] },
        *(below.generated_methods.reject(&:singleton).map(&:name) - upper.generated_methods.map(&:name))
      ]
    end

    # @rbs model: Facts::Model
    #: (Facts::Model) -> Array[String]
    def attributes(model) = (model.attributes + model.virtual_attributes).map(&:name)

    # @rbs model: Facts::Model
    # @rbs name: String
    #: (Facts::Model, String) -> Facts::Attribute?
    def attribute(model, name) = (model.attributes + model.virtual_attributes).find { _1.name == name }

    # Whether a read of the lower model's attribute gives nothing that a read
    # of the upper one's does not.
    # @rbs upper: Facts::Attribute?
    # @rbs below: Facts::Attribute?
    #: (Facts::Attribute?, Facts::Attribute?) -> bool
    def alike?(upper, below)
      return false unless upper && below

      upper.reads == below.reads && upper.writes == below.writes && (upper.null || !below.null)
    end

    # The names of each association the two declare another way. A foreign
    # key alone changes no type, and neither does an optional record that the
    # upper reader may miss too. Where only the lower one may miss it, the
    # writers take the same class still.
    # @rbs upper: Facts::Model
    # @rbs below: Facts::Model
    #: (Facts::Model, Facts::Model) -> Array[String]
    def associations(upper, below)
      below.associations.flat_map do |association|
        same = upper.associations.find { _1.name == association.name }
        if same && same.with(foreign_key: association.foreign_key, optional: association.optional, held: association.held, keyed: association.keyed) == association
          next same.held && !association.held ? [association.name] : []
        end

        spelled(:association, association.name) + [association, same].compact.filter_map(&:ids).flat_map { [_1, "#{_1}="] }
      end
    end

    # @rbs kind: Symbol
    # @rbs name: String
    #: (Symbol, String) -> Array[String]
    def spelled(kind, name) = @patterns.fetch(kind).map { format(_1, name) }
  end
end
