# frozen_string_literal: true
# rbs_inline: enabled

require "json"

module Sigfactory
  # Runs inside the booted app: what answers each name there. For every class
  # and module it gives the ancestors of its objects and of itself, and the
  # place of each method it defines, and it names the constants that hold a
  # class or a module. Reading::Classes is what reads it back.
  #
  # It gives names and places and never a value, and asks through the methods
  # of Module itself, since a class may define `name` or `instance_method` of
  # its own. It knows nothing of types.
  module Lookup
    NAME = Module.instance_method(:name) #: UnboundMethod
    ANCESTORS = Module.instance_method(:ancestors) #: UnboundMethod
    SINGLETON = Kernel.instance_method(:singleton_class) #: UnboundMethod
    IS_SINGLETON = Module.instance_method(:singleton_class?) #: UnboundMethod
    PUBLIC = Module.instance_method(:instance_methods) #: UnboundMethod
    PRIVATE = Module.instance_method(:private_instance_methods) #: UnboundMethod
    METHOD = Module.instance_method(:instance_method) #: UnboundMethod
    DEFINED = Module.instance_method(:method_defined?) #: UnboundMethod
    HIDDEN = Module.instance_method(:private_method_defined?) #: UnboundMethod
    CONSTANTS = Module.instance_method(:constants) #: UnboundMethod
    CONSTANT = Module.instance_method(:const_get) #: UnboundMethod
    AUTOLOAD = Module.instance_method(:autoload?) #: UnboundMethod

    # @rbs path: String
    #: (String) -> void
    def self.write(path)
      File.write(path, JSON.generate(read), encoding: "UTF-8")
    end

    #: () -> Hash[Symbol, untyped]
    def self.read
      names = {} #: Hash[Module, String]
      names.compare_by_identity
      modules = ObjectSpace.each_object(Module).reject { IS_SINGLETON.bind_call(_1) }
      constants = [] #: Array[String]
      later = [] #: Array[String]
      others = [] #: Array[String]
      rows = modules.to_h do |mod|
        itself = SINGLETON.bind_call(mod)
        if NAME.bind_call(mod)
          mine, other, waiting = held(mod)
          constants.concat(mine)
          others.concat(other)
          later.concat(waiting)
        end
        [named(mod, names), {
          class: mod.is_a?(Class), objects: ANCESTORS.bind_call(mod).map { named(_1, names) }, itself: ANCESTORS.bind_call(itself).map { named(_1, names) },
          methods: methods(mod), own: methods(itself)
        }]
      end
      { modules: rows, constants: constants.sort, later: later.sort, others: others.sort, loaded: $LOADED_FEATURES.map(&:to_s).select { _1.start_with?("/") && _1.end_with?(".rb") } }
    end

    # A singleton class is named after the module it is of, in angle
    # brackets, and what has no name gets a number.
    # @rbs mod: Module
    # @rbs names: Hash[Module, String]
    #: (Module, Hash[Module, String]) -> String
    def self.named(mod, names)
      names[mod] ||= if IS_SINGLETON.bind_call(mod)
        of = (_ = mod).attached_object
        Module === of ? "<#{named(of, names)}>" : "##{names.size}"
      else
        NAME.bind_call(mod)&.to_s || "##{names.size}"
      end
    end

    # Each method the module defines itself: the file and line of its text and
    # the name it was written under, or 0 where it has no text.
    # @rbs mod: Module
    #: (Module) -> Hash[String, ([String, Integer, String] | Integer)?]
    def self.methods(mod)
      found = undefined(mod) #: Hash[String, ([String, Integer, String] | Integer)?]
      (PUBLIC.bind_call(mod, false) + PRIVATE.bind_call(mod, false)).uniq.each do |name|
        method = METHOD.bind_call(mod, name)
        next unless method.owner.equal?(mod)

        file, line = method.source_location
        found[name.to_s] = file ? [file, line, method.original_name.to_s] : 0
      rescue NameError
        next
      end
      found
    end

    # The methods that a class takes away from its objects with undef, which
    # its superclass answers, as nil.
    # @rbs mod: Module
    #: (Module) -> Hash[String, ([String, Integer, String] | Integer)?]
    def self.undefined(mod)
      above = mod.is_a?(Class) && mod.superclass
      return {} unless above

      (PUBLIC.bind_call(above) + PRIVATE.bind_call(above)).reject { DEFINED.bind_call(mod, _1) || HIDDEN.bind_call(mod, _1) }.to_h { [_1.to_s, nil] }
    end

    # The constants of the module by name: those that hold a class or a module
    # of that very name, those that hold something else, and those that Ruby
    # loads when a line first names them, since asking for one loads it.
    # @rbs mod: Module
    #: (Module) -> [Array[String], Array[String], Array[String]]
    def self.held(mod)
      prefix = mod.equal?(Object) ? "" : "#{NAME.bind_call(mod)}::"
      waiting, names = CONSTANTS.bind_call(mod, false).partition { AUTOLOAD.bind_call(mod, _1, false) }
      mine, other = names.map { "#{prefix}#{_1}" }.zip(names).partition do |path, name|
        value = CONSTANT.bind_call(mod, name, false)
        Module === value && NAME.bind_call(value) == path
      rescue NameError, LoadError
        false
      end
      [mine.map(&:first), other.map(&:first), waiting.map { "#{prefix}#{_1}" }]
    end
  end
end
