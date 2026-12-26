# frozen_string_literal: true

# Holds what lib/sigfactory/booted/schema_file.rb reads from a schema file to what
# a database made from that file lists: the name, the type with its options,
# the null, the default, and the array of each column, the primary key, and
# the foreign keys. It reads the file as it is written in tables.rb, as
# Rails dumps it from that database, and as the SQL that Rails dumps, and
# exits 1 on any difference.
#
#   ruby -S bundle exec ruby compare.rb sqlite3
#   ruby -S bundle exec ruby compare.rb postgresql://user@localhost/an_empty_database
#
# It writes the tables into the database it is given, so give it one of its
# own; SQLite's is in memory. Run it in a bundle with Rails and the adapter.

require "rails"
require "active_record/railtie"
require "tempfile"
require "tmpdir"
require_relative "../../../lib/sigfactory/booted/schema_file"

given = ARGV.fetch(0)
adapter = given == "sqlite3" ? "sqlite3" : "postgresql"
ENV["SCHEMA_FILE_ADAPTER"] = adapter
database = adapter == "sqlite3" ? { adapter: "sqlite3", database: ":memory:" } : { url: given }
Class.new(Rails::Application) do
  config.root = Dir.mktmpdir
  config.eager_load = false
  config.logger = Logger.new(nil)
end
ActiveRecord::Base.establish_connection(database)
ActiveRecord::Migration.verbose = false
connection = ActiveRecord::Base.lease_connection

# @rbs type: ActiveModel::Type::Value -- each option that changes a value
describe = lambda do |type|
  inner = type.respond_to?(:subtype) ? [describe.call(type.subtype), (type.delimiter if type.respond_to?(:delimiter))] : nil
  [type.class.name, type.type, type.limit, type.precision, type.scale, inner]
end
compare = lambda do |label, path, format = :ruby|
  given = ActiveRecord::Base.connection_db_config
  file = Sigfactory::SchemaFile.new(given.class.new(given.env_name, given.name, *(given.url if given.respond_to?(:url)), given.configuration_hash.merge(schema_format: format)), path)
  abort "#{label}: the file was not read: #{file.unread}" if file.unread
  differences = 0
  checked = 0
  tables = connection.tables + (format == :sql && connection.adapter_name == "PostgreSQL" ? ["audit.logs"] : []) - %w[schema_migrations ar_internal_metadata]
  (tables - file.columns.keys).each { |table| puts "#{label}: #{table} is left to the database: #{file.unsettled[table] || "MISSING"}"; differences += 1 unless file.unsettled[table] }
  file.columns.each do |table, columns|
    show = lambda do |column|
      default = column.cast_type.deserialize(column.default)
      { name: column.name, type: describe.call(column.cast_type), null: column.null, default: default.inspect.gsub(/0x\h+/, ""),
        function: !column.default_function.nil?, kind: column.type, collation: column.collation, virtual: column.virtual?, array: column.try(:array) }
    end
    read = columns.map(&show)
    listed = connection.columns(table).map(&show)
    checked += listed.size
    read.zip(listed).each do |a, b|
      next if a == b

      differences += 1
      puts "#{label}: #{table}.#{b&.fetch(:name)} file #{a.to_a - b.to_a} database #{b.to_a - a.to_a}"
    end
    keys = [file.primary_keys[table], connection.primary_key(table)]
    keys[1] = connection.primary_keys(table) if connection.primary_keys(table).size > 1
    references = [file.foreign_keys[table], connection.foreign_keys(table)].map { |list| list.map { [_1.column, _1.to_table, _1.primary_key, _1.validated?, _1.deferrable] }.sort_by(&:inspect) }
    [keys, references].each do |a, b|
      next if a == b

      differences += 1
      puts "#{label}: #{table} file #{a.inspect} database #{b.inspect}"
    end
  end
  puts "#{label}: #{checked} columns of #{file.columns.size} tables, #{differences} differences"
  differences
end

# The tables are made anew on each run.
connection.execute("DROP SCHEMA IF EXISTS audit CASCADE; DROP SCHEMA public CASCADE; CREATE SCHEMA public") if adapter == "postgresql"
tables = File.join(__dir__, "tables.rb")
load tables
left = compare.call("written", tables)
Tempfile.create(["schema", ".rb"]) do |dump|
  ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, dump)
  dump.flush
  left += compare.call("dumped", dump.path)
end
Tempfile.create(["structure", ".sql"]) do |dump|
  if adapter == "sqlite3"
    connection.execute("CREATE VIEW loud_words AS SELECT id, upper(body) AS body FROM words")
    # What .schema --nosys of the sqlite3 command prints, less its layout.
    dump << connection.select_values("SELECT sql || ';' FROM sqlite_master WHERE name NOT LIKE 'sqlite_%'").join("\n")
    dump.flush
  else
    connection.execute(File.read(File.join(__dir__, "postgresql.sql")))
    # A connection made anew, which knows the types made just now.
    connection.reconnect!
    ActiveRecord::Tasks::DatabaseTasks.structure_dump(ActiveRecord::Base.connection_db_config, dump.path)
  end
  left += compare.call("SQL", dump.path, :sql)
end
exit(left.zero? ? 0 : 1)
