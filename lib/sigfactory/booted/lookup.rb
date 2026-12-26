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
    SAME = BasicObject.instance_method(:equal?) #: UnboundMethod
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
    HELD = Module.instance_method(:const_defined?) #: UnboundMethod
    CONSTANT = Module.instance_method(:const_get) #: UnboundMethod
    LOCATION = Module.instance_method(:const_source_location) #: UnboundMethod
    CLASS = Kernel.instance_method(:class) #: UnboundMethod
    ITS_OWN = Kernel.instance_method(:singleton_methods) #: UnboundMethod
    AUTOLOAD = Module.instance_method(:autoload?) #: UnboundMethod

    # A call that hides constants, with what it is given up to the end of the
    # statement, and the names in it.
    HIDES = /\bprivate_constant\b((?:[^\n]*[,(\[]\s*(?:#[^\n]*)?\n)*[^\n]*)/ #: Regexp
    NAMED = /\b[[:upper:]]\w*/ #: Regexp

    # @rbs path: String
    #: (String) -> void
    def self.write(path)
      File.write(path, JSON.generate(read), encoding: "UTF-8")
    end

    # Rails makes the readers of a model's columns when a record first asks
    # for one, so a fresh boot would say that nothing of the model answers a
    # name that a column has.
    #: () -> void
    def self.define_columns
      return unless defined?(ActiveRecord::Base)

      ActiveRecord::Base.descendants.each { |model| model.define_attribute_methods if !model.abstract_class? && model.table_exists? }
    end

    #: () -> Hash[Symbol, untyped]
    def self.read
      define_columns
      names = {} #: Hash[Module, String]
      names.compare_by_identity
      singles, modules = ObjectSpace.each_object(Module).partition { IS_SINGLETON.bind_call(_1) }
      constants = [] #: Array[String]
      later = [] #: Array[String]
      others = [] #: Array[String]
      values = {} #: Hash[String, [String, String, bool]]
      hidden, beside = hides(texts)
      rows = modules.to_h do |mod|
        itself = SINGLETON.bind_call(mod)
        if NAME.bind_call(mod)
          mine, other, waiting = held(mod, hidden + beside.fetch(NAME.bind_call(mod).to_s.split("::").last.to_s, []))
          constants.concat(mine)
          others.concat(other)
          values.update(values(mod, other))
          later.concat(waiting)
        end
        [named(mod, names), {
          class: mod.is_a?(Class), objects: ANCESTORS.bind_call(mod).map { named(_1, names) }, itself: ANCESTORS.bind_call(itself).map { named(_1, names) },
          methods: methods(mod), own: methods(itself), writers: writers(mod), own_writers: writers(itself)
        }]
      end
      rows.merge!(singles.filter_map { single(_1, names) }.to_h)
      { modules: rows, constants: constants.sort, later: later.sort, others: others.sort, values: values, loaded: texts, compiled: compiled }
    end

    # The texts that the process has loaded, without those of sigfactory, which
    # touch no object of the app.
    #: () -> Array[String]
    def self.texts
      mine = "#{File.dirname(__dir__.to_s)}/"
      $LOADED_FEATURES.map(&:to_s).select { _1.start_with?("/") && _1.end_with?(".rb") && !_1.start_with?(mine) }
    end

    # The compiled files that the process has loaded and those its gems hold,
    # since a line may load one later. Fat gems bundle binaries for several
    # Ruby minor versions side by side; skip another version's copy when the
    # running Ruby's own copy sits beside it.
    #: () -> Array[String]
    def self.compiled
      folders = Gem.loaded_specs.values.flat_map(&:full_require_paths).select { _1.include?("/gems/") || _1.include?("/extensions/") }
      loaded = $LOADED_FEATURES.map(&:to_s).select { _1.start_with?("/") && !_1.end_with?(".rb") }
      found = (loaded + folders.uniq.flat_map { Dir.glob("#{_1}/**/*.{so,bundle}") }).uniq
      without_other_ruby_binaries(found, loaded, RUBY_VERSION[/\A\d+\.\d+/])
    end

    # @rbs found: Array[String]
    # @rbs loaded: Array[String]
    # @rbs current: String?
    #: (Array[String], Array[String], String?) -> Array[String]
    def self.without_other_ruby_binaries(found, loaded, current)
      return found.sort unless current

      loaded_set = loaded.to_h { [_1, true] }
      found_set = found.to_h { [_1, true] }
      found.reject do |path|
        next false if loaded_set.key?(path)
        next false unless path =~ %r{\A(.+)/(\d+\.\d+)/([^/]+\.(?:so|bundle))\z}

        $2 != current && found_set.key?("#{$1}/#{current}/#{$3}")
      end.sort
    end

    # The names that the texts hide with private_constant, which
    # Module#constants leaves out. Where the text of a call holds more than names, as
    # `private_constant(*constants)` does, each name of its file may be one, for a
    # class or a module that the file names: by the last name of that.
    # @rbs paths: Array[String]
    #: (Array[String]) -> [Array[String], Hash[String, Array[String]]]
    def self.hides(paths)
      names = [] #: Array[String]
      beside = {} #: Hash[String, Array[String]]
      paths.each do |path|
        text = File.binread(path)
        next unless text.include?("private_constant")

        text = text.force_encoding(Encoding::UTF_8).scrub
        given = text.scan(HIDES).map { |found| Array(found).join.gsub(/#[^\n]*/, "") }
        names.concat(given.flat_map { |found| found.scan(NAMED).map(&:to_s) })
        next if given.all? { |found| found.match?(NAMED) && !found.gsub(NAMED, "").match?(/[\w*]/) }

        every = text.scan(NAMED).map(&:to_s).uniq
        every.each { |name| (beside[name] ||= []).concat(every) }
      rescue SystemCallError
        next
      end
      [names.uniq, beside]
    end

    # The class of one object that is no module, where it answers a name
    # otherwise than its class does: with a method of its own or a module it
    # was extended with. Its row says which class that is.
    # @rbs mod: Module
    # @rbs names: Hash[Module, String]
    #: (Module, Hash[Module, String]) -> [String, Hash[Symbol, untyped]]?
    def self.single(mod, names)
      return nil if Module === (_ = mod).attached_object

      line = ANCESTORS.bind_call(mod)
      of = line.find { Class === _1 && !IS_SINGLETON.bind_call(_1) } or return nil
      mine = methods(mod)
      return nil if mine.empty? && line.size == ANCESTORS.bind_call(of).size + 1

      [named(mod, names), { class: true, of: named(of, names), objects: line.map { named(_1, names) }, itself: [], methods: mine, own: {}, writers: writers(mod), own_writers: [] }]
    end

    # The variables that the attribute writers of the module write, whatever
    # made them: attr_internal_writer of Active Support sends a name that no
    # text shows. Ruby gives the parameter of such a writer no name, and an
    # alias keeps the variable of the name it was made with. It gives no line
    # where the writer was made through a send, so a method of C counts too.
    # @rbs mod: Module
    #: (Module) -> Array[String]
    def self.writers(mod)
      (PUBLIC.bind_call(mod, false) + PRIVATE.bind_call(mod, false)).uniq.filter_map do |name|
        method = METHOD.bind_call(mod, name)
        made = method.original_name.to_s
        "@#{made.delete_suffix("=")}" if made.end_with?("=") && SAME.bind_call(method.owner, mod) && method.parameters.flatten.size == 1
      rescue NameError
        next
      end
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
        next unless SAME.bind_call(method.owner, mod)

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
    # @rbs hidden: Array[String] -- names that it may hold as private
    #: (Module, Array[String]) -> [Array[String], Array[String], Array[String]]
    def self.held(mod, hidden)
      prefix = SAME.bind_call(mod, Object) ? "" : "#{NAME.bind_call(mod)}::"
      every = CONSTANTS.bind_call(mod, false).map(&:to_s)
      every |= hidden.select { HELD.bind_call(mod, _1, false) }
      waiting, names = every.partition { AUTOLOAD.bind_call(mod, _1, false) }
      mine, other = names.map { "#{prefix}#{_1}" }.zip(names).partition do |path, name|
        value = CONSTANT.bind_call(mod, name, false)
        Module === value && NAME.bind_call(value) == path
      rescue NameError, LoadError
        false
      end
      [mine.map(&:first), other.map(&:first), waiting.map { "#{prefix}#{_1}" }]
    end

    # The file that gave each of the constants its value, with the class of the
    # value, or the name of the class or module that it is. An object with
    # methods of its own answers otherwise than its class says.
    # @rbs mod: Module
    # @rbs paths: Array[String]
    #: (Module, Array[String]) -> Hash[String, [String, String, bool]]
    def self.values(mod, paths)
      found = {} #: Hash[String, [String, String, bool]]
      paths.each do |path|
        name = path.split("::").last.to_s
        file, line = LOCATION.bind_call(mod, name, false)
        value = CONSTANT.bind_call(mod, name, false)
        itself = Module === value
        next if file.nil? || line.to_i.zero? || (!itself && !ITS_OWN.bind_call(value).empty?)

        named = NAME.bind_call(itself ? value : CLASS.bind_call(value))
        found[path] = [file, named, itself] if named
      rescue NameError, LoadError, TypeError
        next
      end
      found
    end
  end
end
