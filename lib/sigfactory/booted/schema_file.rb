# frozen_string_literal: true
# rbs_inline: enabled

# What db/schema.rb or db/structure.sql says of the tables, given to Active
# Record in place of the database, so sigfactory reads a booted app whose
# database is down.
#
# Runs inside the app process, after the boot. It runs the schema file with
# Active Record's own table definitions and with a connection that never
# connects, and puts the columns in the schema cache each pool already asks
# before its database. A schema of SQL is read as text where pg_dump wrote
# it, and runs on a database in memory where it is SQLite's. So the adapter
# of the app decides the type of a column, as for a column the database
# lists, and no table of the app is written.
#
# A table is taken from the file only where the file settles every column
# of it. Any other table is asked of the database, as is a table the file
# does not name: Rails leaves a view, an ignored table, and a table it
# cannot write in Ruby out of db/schema.rb. An adapter not listed here, and
# Rails before 8.1, whose columns do not hold their type, ask the database
# for every table. So does an adapter that the app or a gem changed
# (adapter_changes.rb).

require_relative "adapter_changes"
require_relative "../inputs"
require_relative "structure_sql"

module Sigfactory
  class SchemaFile
    # The adapters whose types can be decided with no connection. A subclass
    # of one, such as PostGIS's, may give a column another type.
    ADAPTERS = ["ActiveRecord::ConnectionAdapters::SQLite3Adapter", "ActiveRecord::ConnectionAdapters::PostgreSQLAdapter"].freeze #: Array[String]

    # The statements of a schema file that change no column of a table.
    SILENT = %i[add_index enable_extension create_schema add_check_constraint add_exclusion_constraint add_unique_constraint
      change_table_comment validate_foreign_key validate_check_constraint].to_set.freeze #: Set[Symbol]

    # The statements whose first argument names the one thing they make or
    # change. Any other statement, such as execute, may do anything.
    NAMED = %i[create_view create_function create_trigger create_virtual_table create_join_table add_column change_column
      change_column_null change_column_default remove_column rename_column add_reference add_timestamps change_table drop_table
      remove_foreign_key].to_set.freeze #: Set[Symbol]

    # What the versions of a schema file ask the connection about itself.
    QUESTIONS = %i[adapter_name compatibility_behavior_for].to_set.freeze #: Set[Symbol]

    # PostgreSQL's own name of each type that a definition spells another
    # way. Active Record looks a type up by PostgreSQL's name.
    POSTGRESQL = {
      "character varying" => "varchar", "character" => "bpchar", "char" => "bpchar",
      "smallint" => "int2", "integer" => "int4", "int" => "int4", "bigint" => "int8",
      "smallserial" => "int2", "serial" => "int4", "bigserial" => "int8", "bigserial primary key" => "int8",
      "real" => "float4", "float" => "float8", "double precision" => "float8", "decimal" => "numeric",
      "boolean" => "bool", "bit varying" => "varbit",
      "timestamp without time zone" => "timestamp", "timestamp with time zone" => "timestamptz", "time without time zone" => "time"
    }.freeze #: Hash[String, String]

    # The type of the values of each of PostgreSQL's range types.
    RANGES = { "int4range" => "int4", "int8range" => "int8", "numrange" => "numeric", "daterange" => "date",
               "tsrange" => "timestamp", "tstzrange" => "timestamptz" }.freeze #: Hash[String, String]

    # A column whose type the file does not settle.
    class Unsettled < StandardError; end

    # Gives each pool of the app, and each that a model opens from now on,
    # what its schema file says. The handler alone is changed, and no class
    # of Active Record: the app is asked later which of its methods another
    # definition displaced.
    #: () -> void
    def self.install
      return unless defined?(ActiveRecord::Base) && ActiveRecord.version >= Gem::Version.new("8.1.0.a")

      handler = ActiveRecord::Base.connection_handler #: untyped
      handler.connection_pool_list(:all).each { give(_1) }
      establish = handler.method(:establish_connection)
      handler.define_singleton_method(:establish_connection) do |config, **options|
        # @type var options: Hash[Symbol, untyped]
        establish.call(config, **options).tap { SchemaFile.give(_1) }
      end
    end

    # @rbs pool: untyped
    #: (untyped) -> void
    def self.give(pool)
      return if pool.schema_reflection.respond_to?(:schema_file)

      file = read(pool) or return
      reflection = ActiveRecord::ConnectionAdapters::SchemaReflection.new(nil, file.cache) #: untyped
      reflection.define_singleton_method(:schema_file) { file }
      pool.schema_reflection = reflection
    end

    # The schema file of the pool's database, nil where it has none that
    # can be read here.
    # @rbs pool: untyped
    #: (untyped) -> SchemaFile?
    def self.read(pool)
      config = pool.db_config
      return nil unless ADAPTERS.include?(config.adapter_class.name)

      given = ActiveRecord::Tasks::DatabaseTasks.schema_dump_path(config) or return nil
      path = File.expand_path(given, Rails.root)
      new(config, path, AdapterChanges.of(pool)) if File.file?(path)
    end

    # The foreign keys of the table as the file gives them, nil where only
    # the database can say.
    # @rbs pool: untyped
    # @rbs table: String
    #: (untyped, String) -> Array[untyped]?
    def self.foreign_keys(pool, table)
      reflection = pool.respond_to?(:schema_reflection) ? pool.schema_reflection : nil #: untyped
      reflection.respond_to?(:schema_file) ? reflection.schema_file.foreign_keys[table] : nil
    end

    # @rbs @config: untyped
    # @rbs @adapter: untyped
    # @rbs @enums: Set[String]
    # @rbs @domains: Hash[String, String]
    # @rbs @absent: Set[String]
    # @rbs @types: untyped
    # @rbs @reached: bool?

    attr_reader :path #: String
    attr_reader :columns #: Hash[String, Array[untyped]]
    attr_reader :primary_keys #: Hash[String, untyped]
    attr_reader :foreign_keys #: Hash[String, Array[untyped]]
    # Why each table that the file names and does not settle is not taken
    # from it.
    attr_reader :unsettled #: Hash[String, String]
    # Why nothing is taken from the file, nil where something may be.
    attr_reader :unread #: String?

    # @rbs config: untyped
    # @rbs path: String
    # @rbs changed: String?
    #: (untyped, String, ?String?) -> void
    def initialize(config, path, changed = nil)
      @config = config
      @path = path
      @columns = {}
      @primary_keys = {}
      @foreign_keys = {}
      @unsettled = {}
      @enums = Set.new
      @domains = {}
      @absent = Set.new
      # An adapter that belongs to no pool: it connects when a query needs
      # it to, and none is sent here.
      @adapter = config.new_connection
      if changed then give_up(changed)
      elsif config.schema_format == :ruby then run
      elsif postgresql? then read_structure
      else load_structure
      end
    rescue StandardError, ScriptError => e
      give_up("#{e.class}: #{e.message.lines.first.to_s.chomp}")
    end

    # Raises where the database holds nothing to ask about. One with no
    # table was made and never loaded, and Rails makes such a file itself
    # when it is asked for its own version: every table would read as gone.
    #: () -> void
    def reach_database
      return if @reached
      raise ActiveRecord::NoDatabaseError, "there is no file at the path config/database.yml gives" if missing_database?
      raise ActiveRecord::NoDatabaseError, "it holds no table" if @adapter.data_sources.empty?

      @reached = true
    end

    # Whether the database is a SQLite file that is not there. It is not
    # asked, since Active Record would make an empty one and answer from it.
    #: () -> bool
    def missing_database?
      return false unless @adapter.adapter_name == "SQLite"

      database = @config.database.to_s
      !database.start_with?("file:") && database != ":memory:" && !File.exist?(File.expand_path(database, Rails.root))
    end

    # The schema cache of a pool, which starts from the file. For a table
    # the file does not settle it asks the database, as Active Record's does.
    #: () -> untyped
    def cache
      file = self
      cache = ActiveRecord::ConnectionAdapters::SchemaCache.new #: untyped
      cache.init_with("columns" => @columns.dup, "primary_keys" => @primary_keys.dup, "data_sources" => @columns.transform_values { true })
      exists = cache.method(:data_source_exists?)
      columns = cache.method(:columns)
      cache.define_singleton_method(:data_source_exists?) { |pool, name| file.exists?(name) { exists.call(pool, name) } }
      cache.define_singleton_method(:columns) { |pool, name| file.asking(name) { columns.call(pool, name) } }
      cache
    end

    # Whether there is a table of the name. Where the database is not there
    # to say more, one that the file does not name does not exist.
    # @rbs name: String
    #: (String) { () -> bool? } -> bool?
    def exists?(name, &ask)
      return false if @absent.include?(name)

      asking(name, &ask)
    rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::NoDatabaseError
      raise if @unread || @unsettled.key?(name)

      @absent << name
      false
    end

    # Asks for a table, and says why the database was needed where it does
    # not answer.
    # @rbs name: String
    #: [T] (String) { () -> T } -> T
    def asking(name)
      return yield if @columns.key?(name)

      reach_database
      yield
    rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::NoDatabaseError => e
      reason = @unread || @unsettled.fetch(name, nil)
      raise unless reason

      raise e.class, "#{File.basename(@path)} does not settle the table #{name} (#{reason}), and the database does not answer: #{e.message}"
    end

    # Answers a statement of the schema file, as the connection would.
    # @rbs name: Symbol
    #: (Symbol, *untyped, **untyped) ?{ (untyped) -> void } -> untyped
    def statement(name, *args, **options, &block)
      return question(name, args) if QUESTIONS.include?(name)

      table = args.first.to_s
      return if SILENT.include?(name)
      return leave(table, "#{name} changes it") if NAMED.include?(name)

      case name
      when :create_table then create_table(table, options, &block)
      when :add_foreign_key then add_foreign_key(table, args.fetch(1), options)
      when :create_enum then @enums << table
      else raise Unsettled, "it calls #{name}"
      end
    end

    # @rbs name: Symbol
    # @rbs args: Array[untyped]
    #: (Symbol, Array[untyped]) -> untyped
    def question(name, args) = args.empty? ? @adapter.public_send(name) : @adapter.public_send(name, args.first)

    # @rbs name: Symbol
    #: (Symbol) -> bool
    def answers?(name) = NAMED.include?(name) || (name != :revert && @adapter.respond_to?(name))

    # What Schema.define asks for a connection while the file runs: every
    # statement goes to the file's reader.
    class Statements < BasicObject
      # @rbs @file: SchemaFile

      # @rbs file: SchemaFile
      #: (SchemaFile) -> void
      def initialize(file)
        @file = file
      end

      # A connection that answers revert would be a recorder of Rails's own.
      #: (Symbol, ?bool) -> bool
      def respond_to?(name, _private = false) = @file.answers?(name)

      #: (Symbol, *untyped, **untyped) ?{ (untyped) -> void } -> untyped
      def send(name, ...) = @file.statement(name, ...)

      #: (Symbol, *untyped, **untyped) ?{ (untyped) -> void } -> untyped
      def method_missing(name, ...) = @file.statement(name, ...)
    end

    private

    # Runs the file. Its one call, ActiveRecord::Schema[version].define,
    # is answered here for as long as the file runs, and the method Rails
    # defines is put back after it. The class it is called on stays Rails's,
    # so a file of an older version keeps that version's defaults.
    #: () -> void
    def run
      statements = Statements.new(self)
      methods = ActiveRecord::Schema::Definition::ClassMethods #: untyped
      original = methods.instance_method(:define)
      methods.define_method(:define) do |_info = {}, &block|
        schema = public_send(:new) #: untyped
        schema.instance_variable_set(:@connection, statements)
        schema.instance_variable_set(:@execution_strategy, ActiveRecord::Migration::DefaultStrategy.new(schema))
        schema.suppress_messages { schema.instance_eval(&block) }
      end
      begin
        load @path
      ensure
        methods.define_method(:define, original)
      end
      Inputs.text(@path).scan(/^# Could not dump table "([^"]+)"/) do |(table)|
        leave(table.to_s, "Rails could not write it there")
      end
    end

    #: () -> bool
    def postgresql? = @adapter.adapter_name == "PostgreSQL"

    # Reads the SQL that pg_dump wrote. Its names are those the default
    # search path finds, so an app that sets another is not read.
    #: () -> void
    def read_structure
      raise Unsettled, "config/database.yml sets schema_search_path" if @config.configuration_hash[:schema_search_path]

      structure = StructureSql.new(Inputs.text(@path))
      @enums = structure.enums
      @domains = structure.domains
      structure.unsettled.each { |table, reason| leave(table, reason) }
      structure.tables.each { |name, table| take(name, table, structure) }
    end

    # @rbs name: String
    # @rbs table: StructureSql::Table
    # @rbs structure: StructureSql
    #: (String, StructureSql::Table, StructureSql) -> void
    def take(name, table, structure)
      made = table.columns.find { structure.made.include?(StructureSql.named(_1.type.delete_suffix("[]"))) }
      return leave(name, "its column #{made.name} has the type #{made.type}, which the file makes") if made

      @columns[name] = table.columns.map { structure_column(_1) }
      @primary_keys[name] = table.keys.size > 1 ? table.keys : table.keys.first
      @foreign_keys[name] = table.foreign_keys.map do |key|
        one = key.columns.one?
        ActiveRecord::ConnectionAdapters::ForeignKeyDefinition.new(
          name, key.table, { column: one ? key.columns.first : key.columns, primary_key: one ? key.keys.first : key.keys, validate: key.valid, deferrable: key.deferrable }
        )
      end
    rescue Unsettled => e
      leave(name, e.message)
    end

    # A column of pg_dump's, read as the adapter reads what PostgreSQL lists.
    # @rbs column: StructureSql::Column
    #: (StructureSql::Column) -> untyped
    def structure_column(column)
      # A type of an extension or of the app stands in a schema; one of
      # PostgreSQL's own does not.
      sql = column.type.include?(".") ? StructureSql.named(column.type.delete_suffix("[]")) + column.type[/(?:\[\])?\z/].to_s : column.type
      value = @adapter.send(:extract_value_from_default, column.default)
      function = column.generated || @adapter.send(:extract_default_function, value, column.default)
      postgresql_column(column.name, sql, value, column.null, function, serial: function.to_s.start_with?("nextval("), generated: column.generated ? "s" : "",
                                                                        identity: column.identity || nil, collation: column.collation)
    end

    # Runs the SQL of a SQLite schema on a database in memory, which the
    # adapter then lists as it lists a file.
    #: () -> void
    def load_structure
      config = ActiveRecord::DatabaseConfigurations::HashConfig.new(@config.env_name, @config.name, @config.configuration_hash.merge(database: ":memory:")) #: untyped
      memory = config.new_connection #: untyped
      begin
        # SQLite makes some tables itself, and refuses to make them again: its
        # own sequence, and the ones behind a full-text index.
        text = Inputs.text(@path).gsub(/^CREATE TABLE sqlite_sequence\(.*\);$/, "").gsub(/^CREATE TABLE (?=['"])/, "CREATE TABLE IF NOT EXISTS ")
        memory.raw_connection.execute_batch(text)
        memory.data_sources.each do |table|
          keys = memory.primary_keys(table)
          @columns[table] = memory.columns(table)
          @primary_keys[table] = keys.size > 1 ? keys : keys.first
          @foreign_keys[table] = memory.foreign_keys(table)
        end
      ensure
        memory.disconnect!
      end
    end

    # @rbs reason: String
    #: (String) -> void
    def give_up(reason)
      @unread = reason
      [@columns, @primary_keys, @foreign_keys, @unsettled].each(&:clear)
    end

    # @rbs table: String
    # @rbs reason: String
    #: (String, String) -> void
    def leave(table, reason)
      @unsettled[table] ||= reason
      [@columns, @primary_keys, @foreign_keys].each { _1.delete(table) }
    end

    # @rbs table: String
    # @rbs options: Hash[Symbol, untyped]
    #: (String, Hash[Symbol, untyped]) ?{ (untyped) -> void } -> void
    def create_table(table, options, &block)
      return leave(table, "it has options: #{options[:options]}") if options[:as] || options[:options].to_s.match?(/INHERITS|PARTITION OF/i)

      definition = @adapter.build_create_table_definition(table, **options, &block)
      keys = definition.primary_keys&.name || definition.columns.select { _1.options[:primary_key] }.map(&:name)
      keys = [*keys].map(&:to_s)
      columns = definition.columns.map { column(table, _1, keys) }
      return if @unsettled.key?(table)

      @columns[table] = columns
      @primary_keys[table] = keys.size > 1 ? keys : keys.first
      @foreign_keys[table] = definition.foreign_keys.map { |key| foreign_key(table, key.to_table, key.options) }
    rescue StandardError => e
      leave(table, e.message.lines.first.to_s.chomp)
    end

    # @rbs table: String
    # @rbs to: untyped
    # @rbs options: Hash[Symbol, untyped]
    #: (String, untyped, Hash[Symbol, untyped]) -> void
    def add_foreign_key(table, to, options)
      return unless @adapter.use_foreign_keys?

      @foreign_keys[table]&.push(foreign_key(table, to.to_s, options))
    end

    # A foreign key as the database lists it, which names the column it
    # refers to where the file leaves the usual one out.
    # @rbs table: String
    # @rbs to: String
    # @rbs options: Hash[Symbol, untyped]
    #: (String, String, Hash[Symbol, untyped]) -> untyped
    def foreign_key(table, to, options)
      # @type return: ::ActiveRecord::ConnectionAdapters::ForeignKeyDefinition
      settled = @adapter.foreign_key_options(table, to, options)
      ActiveRecord::ConnectionAdapters::ForeignKeyDefinition.new(table, to, { primary_key: "id", deferrable: false }.merge(settled.compact))
    end

    # @rbs table: String
    # @rbs definition: untyped
    # @rbs keys: Array[String]
    #: (String, untyped, Array[String]) -> untyped
    def column(table, definition, keys)
      options = definition.options
      name = definition.name.to_s
      written = options.slice(:limit, :precision, :scale, :array, :enum_type) #: Hash[Symbol, untyped]
      sql = @adapter.type_to_sql(definition.type, **written).to_s
      # PostgreSQL reads bit as one bit.
      sql = sql.sub(/\Abit(?=\[|\z)/, "bit(1)") if postgresql?
      type = postgresql? ? postgresql_type(name, sql) : @adapter.lookup_cast_type(sql)
      value = default(type, options[:default])
      function = options[:default].is_a?(Proc) ? options[:default].call.to_s : nil
      null = options[:null] != false && !(keys.include?(name) && (postgresql? || keys.size == 1))
      rest = { collation: options[:collation], comment: options[:comment] } #: Hash[Symbol, untyped]
      if postgresql?
        serial = definition.type.to_s.match?(/\A(?:primary_key|(?:big|small)?serial)\z/)
        function ||= "nextval('#{table}_#{name}_seq'::regclass)" if serial
        postgresql_column(name, sql, value, null, options[:as] || function, serial: serial, generated: options[:as] ? "s" : "", **rest)
      else
        ActiveRecord::ConnectionAdapters::SQLite3::Column.new(
          name, type, value, metadata(sql, type), null, options[:as] || function,
          generated_type: options[:as] ? (options[:stored] ? :stored : :virtual) : nil, rowid: definition.type.to_s == "primary_key", **rest
        )
      end
    end

    # @rbs name: String
    # @rbs sql: String
    # @rbs value: String?
    # @rbs null: bool
    # @rbs function: String?
    #: (String, String, String?, bool, String?, **untyped) -> untyped
    def postgresql_column(name, sql, value, null, function, **rest)
      # @type return: ::ActiveRecord::ConnectionAdapters::PostgreSQL::Column
      type = postgresql_type(name, sql)
      kind = ActiveRecord::ConnectionAdapters::PostgreSQL::TypeMetadata.new(metadata(sql, type))
      ActiveRecord::ConnectionAdapters::PostgreSQL::Column.new(name, type, value, kind, null, function, **rest)
    end

    # @rbs sql: String
    # @rbs type: untyped
    #: (String, untyped) -> untyped
    def metadata(sql, type)
      # @type return: ::ActiveRecord::ConnectionAdapters::SqlTypeMetadata
      ActiveRecord::ConnectionAdapters::SqlTypeMetadata.new(sql_type: sql, type: type.type, limit: type.limit, precision: type.precision, scale: type.scale)
    end

    # The default as text, the way a database lists it.
    # @rbs type: untyped
    # @rbs value: untyped
    #: (untyped, untyped) -> String?
    def default(type, value)
      return nil if value.nil? || value.is_a?(Proc)

      stored = type.serialize(type.cast(value))
      stored = stored.encoder.encode(stored.values) if stored.respond_to?(:encoder)
      stored&.to_s
    end

    # The type the adapter gives a column of PostgreSQL: the entry of the
    # adapter's own map that PostgreSQL's name of the type leads to. The
    # database adds to that map the types an app or an extension made; of
    # those, only an enum the file itself makes is known here.
    # @rbs name: String
    # @rbs sql: String
    #: (String, String) -> untyped
    def postgresql_type(name, sql)
      element = sql.delete_suffix("[]")
      word = element.sub(/\s*\([^)]*\)/, "").downcase
      type = named_type(word, element) || raise(Unsettled, "its column #{name} has the type #{sql}")
      sql == element ? type : ActiveRecord::ConnectionAdapters::PostgreSQL::OID::Array.new(type, word == "box" ? ";" : ",")
    end

    # @rbs word: String
    # @rbs sql: String
    #: (String, String) -> untyped
    def named_type(word, sql)
      oid = ActiveRecord::ConnectionAdapters::PostgreSQL::OID
      return oid::Enum.new if @enums.include?(sql)

      if (base = @domains[sql])
        # A domain reads as the type it stands on, without its modifier.
        return named_type(base.sub(/\s*\([^)]*\)/, "").downcase, base.sub(/\s*\([^)]*\)/, ""))
      end

      digits = sql[/\((.*)\)/, 1].to_s.split(",").map(&:to_i)
      known = POSTGRESQL.fetch(word, word)
      # float(1) to float(24) is PostgreSQL's float4.
      known = "float4" if word == "float" && digits.first&.between?(1, 24)
      if (values = RANGES[known])
        return oid::Range.new(types.lookup(values, -1, values), known.to_sym)
      end
      return nil unless types.key?(known)

      # PostgreSQL's type modifier, which the adapter reads the scale of a
      # numeric from.
      modifier = known == "numeric" && digits.any? ? ((digits.fetch(0) << 16) | digits.fetch(1, 0)) + 4 : -1
      types.lookup(known, modifier, sql)
    end

    # The adapter's map of types by name, filled as on a new connection,
    # with what a gem adds to it, less what it asks the database for.
    #: () -> untyped
    def types
      @types ||= begin
        @adapter.define_singleton_method(:load_additional_types) { |*| nil }
        ActiveRecord::Type::HashLookupTypeMap.new.tap { @adapter.send(:initialize_type_map, _1) }
      end
    end
  end
end
