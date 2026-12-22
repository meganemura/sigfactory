# frozen_string_literal: true
# rbs_inline: enabled

# Whether code outside Active Record can change the type a connection gives
# a column: what the app or a gem put in place of a method of Active
# Record's on the adapter, on the pool that hands connections out, or on the
# configuration that makes them.
#
# Runs inside the app process, for SchemaFile, which asks the adapter for
# types with no connection. It asks one question of every method and holds
# no list of the ones that matter: a list would miss the next one. So a
# change that has nothing to do with types counts too, and the database is
# asked, which is never wrong. The one change read further is the set-up of
# a SQLite connection, which many apps have (connection_setup.rb).

require_relative "connection_setup"

module Sigfactory
  module AdapterChanges
    # The gems whose definitions are Rails's own.
    GEMS = %w[activerecord activesupport activemodel].freeze #: Array[String]

    # What Active Record runs on each new connection.
    CONFIGURE = :configure_connection #: Symbol

    # What only bin/rails dbconsole calls. It hands the process to the
    # shell of the database and opens no connection.
    CONSOLE = %i[dbconsole find_cmd_and_exec].freeze #: Array[Symbol]

    # The first change found, as the end of a sentence, nil for none.
    # @rbs pool: untyped
    #: (untyped) -> String?
    def self.of(pool)
      config = pool.db_config
      adapter = config.adapter_class
      sqlite = adapter.name == "ActiveRecord::ConnectionAdapters::SQLite3Adapter"
      open = pool.connections #: Array[untyped]
      [adapter, *open.map(&:singleton_class), adapter.singleton_class, pool.singleton_class, config.singleton_class].each do |owner|
        name = displaced(owner, sqlite ? [CONFIGURE] : [])
        name ||= configured(owner) if sqlite && owner <= adapter
        return "the app or a gem defines #{name}" if name
      end

      event = adapter.__callbacks.find { |_, callbacks| callbacks.any? }&.first
      return "the app or a gem adds a callback to #{adapter.name} (#{event})" if event

      # PostgreSQL's map of types belongs to one connection, and whoever held
      # it may have added to it. Its database is there to ask.
      "the app connected while it booted" if !sqlite && open.any?(&:connected?)
    end

    # The app's own set-up of a SQLite connection where its text does not
    # show that it leaves the types alone. Each override that super reaches
    # is read, down to Active Record's own.
    # @rbs owner: untyped
    #: (untyped) -> String?
    def self.configured(owner)
      method = owner.instance_method(CONFIGURE) #: untyped
      until method.nil? || written_by_rails?(method)
        file, line = method.source_location
        reason = file && File.file?(file) ? ConnectionSetup.reason(File.read(file, encoding: "UTF-8"), line, CONFIGURE) : "its text is in no file"
        return "#{CONFIGURE}#{" at #{File.basename(file)}:#{line}" if file}, and #{reason}" if reason

        name = ConnectionSetup::BLOCK.find { !ruby?(owner, _1) }
        return "#{name}, which its #{CONFIGURE} may call" if name

        method = method.super_method
      end
      nil
    end

    # Whether no one but Ruby answers the name for the objects of the class.
    # @rbs owner: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def self.ruby?(owner, name)
      return true unless owner.method_defined?(name) || owner.private_method_defined?(name)

      owner.instance_method(name).owner == Kernel
    end

    # A method of Active Record's that another definition answers for the
    # objects of the class, or one written into a class of Active Record's.
    # @rbs owner: untyped
    # @rbs except: Array[Symbol]
    #: (untyped, Array[Symbol]) -> String?
    def self.displaced(owner, except)
      ancestors = owner.ancestors #: Array[untyped]
      names = owner.instance_methods + owner.private_instance_methods #: Array[Symbol]
      (names - CONSOLE - except).each do |name|
        method = owner.instance_method(name)
        next if written_by_rails?(method)

        behind = ancestors.drop(ancestors.index(method.owner) || 0)
        next unless behind.any? { rails?(_1) && (_1.method_defined?(name, false) || _1.private_method_defined?(name, false)) }

        file, line = method.source_location
        return "#{method.owner.inspect}##{name}#{" at #{File.basename(file)}:#{line}" if file}"
      end
      nil
    end

    # Whether the module is Active Record's, by its name. A singleton class
    # has none and counts as the class it belongs to.
    # @rbs owner: untyped
    #: (untyped) -> bool
    def self.rails?(owner)
      owner = owner.attached_object if owner.singleton_class?
      owner = owner.class unless owner.is_a?(Module)
      owner.name.to_s.start_with?("ActiveRecord::")
    end

    # Whether the text of the method stands in a file of Rails. Ruby gives a
    # method made from a string the place of the call that made it.
    # @rbs method: UnboundMethod
    #: (UnboundMethod) -> bool
    def self.written_by_rails?(method)
      file = method.source_location&.first.to_s.delete_prefix("(eval at ")
      folders.any? { file.start_with?(_1) }
    end

    # @rbs self.@folders: Array[String]?

    #: () -> Array[String]
    def self.folders
      @folders ||= GEMS.filter_map { |name| Gem.loaded_specs[name]&.full_gem_path }.flat_map { ["#{_1}/", "#{File.realpath(_1)}/"] }.uniq
    end
  end
end
