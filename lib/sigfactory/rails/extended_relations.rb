# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../facts"
require_relative "../scope_bodies"

module Sigfactory
  # Which relations of a model a module may extend, so that a method of the
  # app stands in place of Active Record's def, and which are of a class the
  # signatures do not name. Pure: the facts in, a yes or a no out. Both the
  # selection of the contracts' types and the model's signature ask here: a
  # type that the selection keeps and the signature takes back is a claim
  # that no file holds.
  class ExtendedRelations
    # What Reflect says of a default scope, and of the scope of an
    # association that holds the model, that it does not show to give a
    # plain relation.
    OWN = "grouped relation" #: String
    HELD = "grouped proxy" #: String

    # @rbs @facts: Facts
    # @rbs @namespaces: Hash[String, Facts::Namespace]
    # @rbs @outside: Hash[String, Facts::Outside]
    # @rbs @collections: Hash[String, Array[[Facts::Model, Facts::Association]]]
    # @rbs @scopes: Hash[String, bool]
    # @rbs @alls: Hash[String, bool]
    # @rbs @associations: Hash[[String, Array[String], bool], bool]

    # @rbs facts: Facts
    def initialize(facts) #: void
      @facts = facts
      # A model and its siblings often extend the same modules. Keep the
      # first match for each name, as Facts#namespace and Array#find do.
      @namespaces = facts.namespaces.reverse.to_h { [_1.name, _1] }
      @outside = (facts.outside || []).reverse.to_h { [_1.namespace.name, _1] }
      # Keep every owner, including multiple collections of the same model.
      # A collection with no known target cannot match a model name.
      @collections = {} #: Hash[String, Array[[Facts::Model, Facts::Association]]]
      facts.models.each do |owner|
        owner.associations.each do |association|
          target = association.model
          (@collections[target] ||= []) << [owner, association] if target && association.collection
        end
      end
      # Every receiver of a model and every member of a contract asks.
      @scopes = {} #: Hash[String, bool]
      @alls = {} #: Hash[String, bool]
      @associations = {} #: Hash[[String, Array[String], bool], bool]
    end

    # Whether the model's class may answer its queries from a relation that
    # something extends: a default scope that is not shown to give a plain
    # relation (the reason Reflect gives for a grouped relation), or an all
    # that the app defines on the model, on one of its app superclasses, or
    # in a module the model extends, since a class's query method calls all
    # first. Without grouping, a default scope that only groups counts for
    # none: its relation answers with Active Record's own methods.
    # @rbs model: Facts::Model
    # @rbs grouping: bool
    #: (Facts::Model, ?grouping: bool) -> bool
    def scope?(model, grouping: true)
      return unshown?([model], [OWN]) || all?(model) unless grouping

      @scopes.fetch(model.name) { @scopes[model.name] = model.untyped.any? { _1.subject == OWN } || all?(model) }
    end

    # Whether an association that holds the model may extend the
    # association relation it makes with one of the names: a scope of the
    # association or the model's default scope that is not shown to give a
    # plain relation, which may call extending (the reasons Reflect gives
    # for a grouped proxy), or an extension module that is not the app's
    # own plain module defining none of them and no method on itself, since
    # a hook such as extended may define any name on the relation. Only such
    # a module is read:
    # Rails names a block's module and a gem may ship one, and neither is
    # among the facts' namespaces; a module with no name Reflect leaves out
    # of the facts and says why on the owner; a mixin or a method_missing
    # may answer any name.
    # Without grouping, a scope that only groups extends nothing.
    # @rbs model: Facts::Model
    # @rbs names: Array[String]
    # @rbs grouping: bool
    #: (Facts::Model, Array[String], ?grouping: bool) -> bool
    def association?(model, names, grouping: true)
      @associations.fetch([model.name, names, grouping]) { @associations[[model.name, names, grouping]] = extended_association?(model, names, grouping) }
    end

    # Whether a collection with disable_joins holds the model. It answers
    # its queries with a relation of a class that no signature names, and
    # so does the model's class inside that collection's scoping.
    # @rbs model: Facts::Model
    #: (Facts::Model) -> bool
    def joinless?(model) = @collections.fetch(model.name, []).any? { _2.disable_joins }

    private

    # @rbs model: Facts::Model
    # @rbs names: Array[String]
    # @rbs grouping: bool
    #: (Facts::Model, Array[String], bool) -> bool
    def extended_association?(model, names, grouping)
      # Active Record finds a subclass's current scope on its superclasses
      # too, so an association of a superclass reaches the subclass.
      line = @facts.model_line(model.name)
      return true if grouping ? line.any? { |each| each.untyped.any? { [OWN, HELD].include?(_1.subject) } } : unshown?(line, [OWN, HELD])

      replaced = names + %w[method_missing respond_to_missing?]
      line.any? do |target|
        @collections.fetch(target.name, []).any? do |owner, association|
          next true if owner.untyped.any? { _1.subject == "association #{association.name}" && _1.reason.start_with?("it extends a module with no name") }

          association.extensions.any? do |name|
            extension = @namespaces.fetch(name, nil)
            next true unless extension && extension.kind == "module" && extension.includes.empty? && extension.extends.empty? && extension.prepends.empty?

            extension.defined_methods.any? { _1.singleton || replaced.include?(_1.name) }
          end
        end
      end
    end

    # Whether one of the models has a scope that is not shown to give a
    # plain relation, and that for more than its grouping.
    # @rbs models: Array[Facts::Model]
    # @rbs subjects: Array[String]
    #: (Array[Facts::Model], Array[String]) -> bool
    def unshown?(models, subjects)
      models.any? { |model| model.untyped.any? { subjects.include?(_1.subject) && !_1.reason.end_with?(ScopeBodies::GROUPS_ALONE) } }
    end

    # Whether the app defines an all that the model's class answers.
    # @rbs model: Facts::Model
    #: (Facts::Model) -> bool
    def all?(model)
      @alls.fetch(model.name) do
        # The model and its superclasses the facts hold, nearest first; each
        # walks the ones it appends.
        chain = [@namespaces.fetch(model.name, nil)].compact
        chain.each do |namespace|
          parent = namespace.superclass&.delete_prefix("::")
          found = parent && @namespaces.fetch(parent, nil)
          chain << found if found && !chain.include?(found)
        end
        @alls[model.name] = chain.any? do |namespace|
          writes_all?(namespace, true) || mixed(namespace.extends).any? { writes_all?(_1, false) }
        end
      end
    end

    # The modules named and each module they include or prepend, as far
    # as the facts hold them: Ruby looks for a method of an extended
    # module in those too.
    # @rbs names: Array[String]
    #: (Array[String]) -> Array[Facts::Namespace]
    def mixed(names)
      found = names.filter_map { @namespaces.fetch(_1, nil) }
      found.each do |mod|
        (mod.prepends + mod.includes).each do |name|
          inner = @namespaces.fetch(name, nil)
          found << inner if inner && !found.include?(inner)
        end
      end
      found
    end

    # Whether a file of the app defines all on the namespace, on itself or
    # on its instances. A library's own all, as Active Record's in a module
    # its base class extends, is the def the contracts read, so only one the
    # app writes counts: of a namespace outside the app's code, the methods
    # a file of the app defines there, and of the app's own, those no gem
    # defines.
    # @rbs namespace: Facts::Namespace
    # @rbs singleton: bool
    #: (Facts::Namespace, bool) -> bool
    def writes_all?(namespace, singleton)
      outside = @outside.fetch(namespace.name, nil)
      written = outside ? outside.app_methods : namespace.defined_methods.reject { namespace.gem_method?(_1) }
      written.any? { _1.singleton == singleton && _1.name == "all" }
    end
  end
end
