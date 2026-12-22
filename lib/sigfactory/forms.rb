# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Reads what each attribute of ActiveModel::Attributes gives in the
  # booted app, for a class with no table, such as a form object. It runs
  # inside the app, beside Reflect. It asks the classes and never the text,
  # and it writes no signature: what code of the app does to a reader after
  # the boot is for Workspace to find.
  #
  # The owner of a generated reader does not say which attribute it reads:
  # an alias, a suffix, and Dirty's `total_was` stand in the same module.
  # So the reader is asked, with a stand-in for the method it calls.
  module Forms
    MODULE_NAME = Module.instance_method(:name) #: UnboundMethod
    INCLUDES = Module.instance_method(:include?) #: UnboundMethod

    # What a read gives for each type class, by its exact name. A subclass
    # can cast to anything. Date, DateTime, Time, and Binary are not here:
    # their cast hands back a value it does not know.
    READS = {
      "ActiveModel::Type::BigInteger" => "::Integer",
      "ActiveModel::Type::Boolean" => "bool",
      "ActiveModel::Type::Decimal" => "::BigDecimal",
      "ActiveModel::Type::Float" => "::Float",
      "ActiveModel::Type::ImmutableString" => "::String",
      "ActiveModel::Type::Integer" => "::Integer",
      "ActiveModel::Type::String" => "::String"
    }.freeze #: Hash[String, String]

    HANDS_BACK = %w[Date DateTime Time Binary].map { "ActiveModel::Type::#{_1}" }.freeze #: Array[String]

    # Each class with a name that declares attributes and has no table, with
    # its attributes; nil where the app has none.
    #: () -> Array[Hash[Symbol, untyped]]?
    def self.read
      return nil unless defined?(::ActiveModel::Attributes)

      classes = ObjectSpace.each_object(Class).select { |one| form?(one) } #: Array[untyped]
      return nil if classes.empty?

      classes.reject { _1.attribute_names.empty? }.sort_by { name(_1).to_s }.map do |klass|
        { name: name(klass), attributes: klass.attribute_names.map { |attribute| fact(klass, attribute) } }
      end
    end

    # Active Record's classes include the module too, and their columns are
    # the models' facts.
    # @rbs klass: untyped
    #: (untyped) -> bool
    def self.form?(klass)
      return false if klass.singleton_class? || name(klass).nil? || !INCLUDES.bind_call(klass, Object.const_get("ActiveModel::Attributes"))

      !(defined?(::ActiveRecord::Base) && klass <= ::ActiveRecord::Base)
    end

    # An attribute with what its reader gives, or the reason that is not
    # known. A class below may answer for the attribute with another reader
    # or type, and an object of it passes for one of this class.
    # @rbs klass: untyped
    # @rbs attribute: String
    #: (untyped, String) -> Hash[Symbol, untyped]
    def self.fact(klass, attribute)
      reads, reason = gives(klass, attribute)
      klass.descendants.each do |below|
        break unless reads

        other, why = gives(below, attribute)
        next if other == reads

        reads = nil
        reason = "#{name(below) || "a class with no name"} below it reads another value#{": #{why}" if why}"
      end
      { name: attribute, reads: reads, reason: reads ? nil : reason }
    end

    # @rbs klass: untyped
    # @rbs attribute: String
    #: (untyped, String) -> [String?, String?]
    def self.gives(klass, attribute)
      own = reader(klass, attribute)
      return [nil, own] if own

      type = klass.type_for_attribute(attribute)
      kind = type.class.name.to_s
      return [nil, "#{kind.split("::").last} gives back a value it does not know"] if HANDS_BACK.include?(kind)
      return [nil, "the attribute is declared without a type"] if kind == "ActiveModel::Type::Value"
      return [nil, "#{kind} is a type sigfactory does not know"] unless READS.key?(kind)
      return [nil, "the type object has methods of its own"] unless type.singleton_methods.empty?

      # BigDecimal#round gives an Integer for a scale of 0 or below.
      whole = kind == "ActiveModel::Type::Decimal" && type.scale && type.scale <= 0
      [whole ? "::Integer" : READS.fetch(kind), nil]
    end

    # Why the reader may not read its own attribute, nil where it does. The
    # object is allocated and never initialized, so no code of the app
    # runs, and neither does a body that is not in Active Model's files.
    # @rbs klass: untyped
    # @rbs attribute: String
    #: (untyped, String) -> String?
    def self.reader(klass, attribute)
      return "no public method has the name" unless klass.public_method_defined?(attribute)

      method = klass.instance_method(attribute)
      return "#{name(method.owner) || "a module with no name"} defines #{attribute}" unless generated?(klass, method)
      return "allocate is not Ruby's own" unless klass.method(:allocate).owner == Class

      token = Object.new
      asked = [] #: Array[untyped]
      object = klass.allocate #: untyped
      object.define_singleton_method(:attribute) do |*names|
        asked << names
        token
      end
      given = method.bind_call(object)
      "the reader reads another attribute" unless given.equal?(token) && asked == [[attribute]]
    rescue StandardError, NotImplementedError
      "the reader reads another attribute"
    end

    # @rbs klass: untyped
    # @rbs method: UnboundMethod
    #: (untyped, UnboundMethod) -> bool
    def self.generated?(klass, method)
      holders = klass.ancestors.grep(Class).filter_map { |one| one.send(:generated_attribute_methods) if one.respond_to?(:generated_attribute_methods, true) } #: Array[untyped]
      return false unless holders.any? { _1.equal?(method.owner) }

      file = method.source_location&.first.to_s
      folder = Gem.loaded_specs["activemodel"]&.full_gem_path
      !folder.nil? && file.start_with?("#{folder}/")
    end

    # @rbs mod: Module
    #: (Module) -> String?
    def self.name(mod) = MODULE_NAME.bind_call(mod)
  end
end
