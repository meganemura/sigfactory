# frozen_string_literal: true
# rbs_inline: enabled

# Records what Rails is given and keeps no record of: the options of an
# enum, the body and the extension of a scope, and the target of
# delegate_missing_to. It must see the calls while the app boots, since an
# app may load its models then: every app that eager loads does, as a new
# Rails app does in the test environment where CI is set. So it runs from
# the first line of the process (boot.rb), before the app's bundle is
# set up, and requires nothing: a default gem loaded here could be another
# version than the app's lock names, which Bundler refuses.
#
# It watches Rails' own defs with a trace of each, and puts no module in
# front of them. A library that keeps the old def under another name and
# calls it from its own would call a prepended module again, without end.
# A trace also sees what Rails is given in the end, after any def that
# stands in front of it.
module Sigfactory
  module Reflect
    # The options of each enum call, by class and enum name. Rails keeps only
    # the mapping, and the method names depend on the options.
    # A class hashes by identity, so two classes of one name stay apart.
    ENUM_OPTIONS = {} #: Hash[untyped, Hash[String, Hash[Symbol, untyped]]]

    # The target of each delegate_missing_to call, by class. Rails keeps it
    # only inside the method_missing it writes.
    MISSING_TARGETS = {} #: Hash[untyped, String]

    # The module each scope's block makes, by class and scope name, nil for
    # a scope with no block. Rails keeps it only inside the method it
    # defines for the scope.
    SCOPE_EXTENSIONS = {} #: Hash[untyped, Hash[String, Module?]]

    # The file and line of each scope's body, by class and scope name, nil
    # for a body that is not a block. Rails keeps the body only inside the
    # method it defines, and the method's own place is Rails's file.
    SCOPE_BODIES = {} #: Hash[untyped, Hash[String, [String, Integer]?]]

    # The traces that record, empty until Active Record is there.
    RECORDING = [] #: Array[TracePoint]

    # Records from the moment ActiveRecord::Base is defined, which is
    # before any model can be.
    #: () -> void
    def self.record_from_boot
      name = Module.instance_method(:name)
      watch = TracePoint.new(:end) do |trace|
        next unless name.bind_call(trace.self) == "ActiveRecord::Base"

        trace.disable
        record
      end
      watch.enable
    end

    # Records every call from here on. It does nothing the second time.
    #: () -> void
    def self.record
      return unless RECORDING.empty?

      base = ActiveRecord::Base #: untyped
      traced(rails_def(base.method(:enum), "ActiveRecord::Enum")) { |model, given| recorded_enum(model, given) }
      traced(rails_def(base.method(:scope), "ActiveRecord::Scoping::Named::ClassMethods")) { |model, given| recorded_scope(model, given) }
      traced(Module.instance_method(:delegate_missing_to)) { |owner, given| MISSING_TARGETS[owner] = given.fetch(:target).to_s if given.key?(:target) }
    end

    # Rails' own def of a method that another module or the class itself
    # may answer ahead of it, nil where Rails has none of that name there:
    # what it defines is then not recorded, and stays untyped.
    # @rbs method: untyped
    # @rbs owner: String
    #: (untyped, String) -> untyped
    def self.rails_def(method, owner)
      name = Module.instance_method(:name)
      found = method
      found = found.super_method while found && name.bind_call(found.owner) != owner
      found
    end

    # Traces one def, which hands the block self and the arguments by
    # the names the def gives them, as they are when it is called.
    # @rbs method: untyped
    #: (untyped) { (untyped, Hash[Symbol, untyped]) -> void } -> void
    def self.traced(method, &seen)
      return unless method

      trace = TracePoint.new(:call) do |call|
        frame = call.binding #: untyped
        parameters = call.parameters #: untyped
        names = parameters.filter_map { |_, name| name if name && frame.local_variable_defined?(name) }
        seen.call(call.self, names.to_h { [_1, frame.local_variable_get(_1)] })
      end
      trace.enable(target: method)
      RECORDING << trace
    end

    # An enum call with no list of values takes its keywords for the
    # values, so they are no options.
    # @rbs model: untyped
    # @rbs given: Hash[Symbol, untyped]
    #: (untyped, Hash[Symbol, untyped]) -> void
    def self.recorded_enum(model, given)
      return unless given.key?(:name) && given.key?(:values) && given.key?(:options)

      options = given.fetch(:values) ? given.fetch(:options).dup : {} #: Hash[Symbol, untyped]
      (ENUM_OPTIONS[model] ||= {})[given.fetch(:name).to_s] = options
    end

    # The extension is built from the block as Rails builds it. A scope with
    # no block is recorded too, as it replaces a superclass's scope of the
    # same name.
    # @rbs model: untyped
    # @rbs given: Hash[Symbol, untyped]
    #: (untyped, Hash[Symbol, untyped]) -> void
    def self.recorded_scope(model, given)
      return unless given.key?(:name) && given.key?(:body) && given.key?(:block)

      name = given.fetch(:name).to_s
      block = given.fetch(:block)
      body = given.fetch(:body)
      (SCOPE_EXTENSIONS[model] ||= {})[name] = block && Module.new(&block)
      file, line = body.is_a?(Proc) ? body.source_location : nil
      (SCOPE_BODIES[model] ||= {})[name] = file && line ? [file, line] : nil
    end
  end
end
