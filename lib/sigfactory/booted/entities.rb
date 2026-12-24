# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Reads which names each Grape entity of the booted app surely sends to
  # the object it is given, and what its documentation says of their
  # values. It runs inside the app, beside Endpoints. It asks the
  # exposures and never the text, so inherited and nested ones are there
  # already. It says nothing of the objects and writes no signature.
  #
  # A name that a working request may leave unread is not in the answer,
  # since a finding on code that works is worse than a miss.
  module Entities
    MODULE_NAME = Module.instance_method(:name) #: UnboundMethod

    # The options that let an exposure go unread, or read without a raise.
    CONDITIONS = %i[if unless if_extras unless_extras safe].freeze #: Array[Symbol]

    # The formats of Grape that read an entity.
    READING = %i[json xml serializable_hash jsonapi].freeze #: Array[Symbol]

    # Whether each endpoint presents an object as Grape itself does, and
    # each entity by name with what it reads; nil where the app has no
    # entity. An entity that decides for itself what it reads is listed
    # with a reason and no names.
    #: () -> Array[Hash[Symbol, untyped]]?
    def self.read
      return nil unless defined?(::Grape::Entity) && defined?(::Grape::Endpoint)

      base = Object.const_get("Grape::Entity") #: untyped
      entities = ObjectSpace.each_object(base.singleton_class).select { |entity| !entity.equal?(base) && named?(entity) } #: Array[untyped]
      replaced = presented_otherwise
      entities.sort_by { name(_1).to_s }.map do |entity|
        reason = replaced || unlike(entity, base)
        { name: name(entity), superclass: name(entity.superclass), reason: reason, reads: reason ? [] : reads(entity) }
      end
    end

    # The classes whose objects answer a name in method_missing, which no
    # signature shows, as a SimpleDelegator does. Exception's own in Ruby
    # answers none. Active Record's own answers
    # only the names of a record's attributes, which the facts hold, or
    # those a query made.
    #: () -> Array[String]
    def self.answering
      ObjectSpace.each_object(Class).filter_map do |mod|
        next if mod.singleton_class?

        owner = name(mod.instance_method(:method_missing).owner)
        name(mod) unless %w[BasicObject Exception].include?(owner) || owner.to_s.match?(/\AActive(?:Record|Model)::/)
      rescue NameError
        nil
      end.uniq.sort
    end

    # Why present may not send the exposures of an entity, or nil: it is
    # not the one Grape defines, or a format of an API does not read them.
    #: () -> String?
    def self.presented_otherwise
      endpoint = Object.const_get("Grape::Endpoint") #: untyped
      %i[present entity_representation_for].each do |method|
        owner = endpoint.instance_method(method).owner
        return "#{name(owner) || "a module with no name"} defines #{method}" unless name(owner).to_s.start_with?("Grape::")
      rescue NameError
        return "this version of Grape has no #{method}"
      end
      ObjectSpace.each_object(endpoint) do |each|
        next unless each.inheritable_setting

        settings = Endpoints.settings(each)
        return "an API has a formatter of its own" if settings.fetch(:formatters).any?
        return "an API answers in a format that reads no entity" if (settings.fetch(:formats) - READING).any?

        helpers = settings.fetch(:helpers)
        return "a helper defines present" if helpers.any? { _1.method_defined?(:present) || _1.private_method_defined?(:present) }
      end
      nil
    end

    # Why the entity may read other names than its exposures say, or nil:
    # it replaces a method of Grape::Entity, or wraps a list in a hash.
    # @rbs entity: untyped
    # @rbs base: untyped
    #: (untyped, untyped) -> String?
    def self.unlike(entity, base)
      own = (base.instance_methods(false) + base.private_instance_methods(false)).find { |method| !entity.instance_method(method).owner.equal?(base) }
      own ||= %i[respond_to? method_missing respond_to_missing? send].find { |method| ![Kernel, BasicObject, Object].include?(entity.instance_method(method).owner) }
      return "it defines #{own}" if own

      single = base.singleton_methods(false).find { |method| !entity.method(method).owner.equal?(base.singleton_class) }
      single ||= :new unless entity.method(:new).owner.equal?(Class)
      return "it defines self.#{single}" if single

      "it calls present_collection" if entity.instance_variable_get(:@present_collection)
    end

    # The names the entity sends to its object, each with the entity that
    # presents its value (using) or the type its documentation gives.
    # @rbs entity: untyped
    #: (untyped) -> Array[Hash[Symbol, untyped]]
    def self.reads(entity)
      record = defined?(::ActiveRecord::Base) ? Object.const_get("ActiveRecord::Base") : nil #: untyped
      sure(entity.root_exposures).group_by { _1.attribute.to_s }.sort.filter_map do |name, exposures|
        next if entity.method_defined?(name) || entity.private_method_defined?(name)

        kinds = exposures.map { [using(_1), documented(_1)] }.uniq
        using, type = kinds.size == 1 ? kinds.fetch(0) : [nil, nil]
        { name: name, using: using, type: type, record: !record.nil? && (record.method_defined?(name) || record.private_method_defined?(name)) }
      end
    end

    # The exposures that every request reads from the object. The last of
    # those with one key can take the place of the others unread.
    # @rbs exposures: untyped
    #: (untyped) -> Array[untyped]
    def self.sure(exposures)
      last = {} #: Hash[untyped, untyped]
      exposures.each do |exposure|
        key = options(exposure)[:as] || exposure.attribute
        # A proc may give any key.
        last.clear if key.respond_to?(:call)
        last[key.respond_to?(:to_sym) ? key.to_sym : key] = exposure
      end
      last.values.flat_map do |exposure|
        options = options(exposure)
        next [] if options.any? { |option, value| CONDITIONS.include?(option) && value }
        next sure(exposure.nested_exposures) if exposure.nesting?

        options[:proc] ? [] : [exposure]
      end
    end

    # The entity a value is presented with, by name.
    # @rbs exposure: untyped
    #: (untyped) -> String?
    def self.using(exposure)
      using = options(exposure)[:using] or return
      using = Object.const_get(using.to_s) unless using.is_a?(Module)
      name(using)
    rescue NameError
      nil
    end

    # The type the documentation gives the value as it is, by its name.
    # @rbs exposure: untyped
    #: (untyped) -> String?
    def self.documented(exposure)
      options = options(exposure)
      return if options[:using] || options[:format_with] || !options[:default].nil?

      documentation = options[:documentation]
      return unless documentation.is_a?(Hash) && !documentation[:is_array]

      type = documentation[:type]
      type.is_a?(Module) ? name(type) : (type.to_s if type.is_a?(String) || type.is_a?(Symbol))
    end

    # @rbs exposure: untyped
    #: (untyped) -> Hash[Symbol, untyped]
    def self.options(exposure) = exposure.send(:options)

    # @rbs mod: untyped
    #: (untyped) -> String?
    def self.name(mod) = MODULE_NAME.bind_call(mod)

    # Whether the entity is still the one its name gives, since a reload
    # leaves the old class behind.
    # @rbs entity: untyped
    #: (untyped) -> bool
    def self.named?(entity)
      name = name(entity)
      !name.nil? && name.match?(/\A[A-Z]\w*(::[A-Z]\w*)*\z/) && Object.const_get(name).equal?(entity)
    rescue NameError
      false
    end
  end
end
