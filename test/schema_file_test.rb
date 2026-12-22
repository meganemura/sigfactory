# frozen_string_literal: true

# The shop boots with no database: its tables come from db/schema.rb
# (lib/sigfactory/schema_file.rb). verification/readers/schema_file/compare.rb
# holds each type of a column to a real database of each adapter.

require_relative "test_helper"

class SchemaFileTest < Minitest::Test
  DATABASE = "db/development.sqlite3"

  def setup = Shop.require!(self)

  def test_the_facts_are_the_same_with_no_database
    Shop.ruby!(self)
    in_shop do |dir|
      facts = read(dir)
      left_out = %i[inputs] # The copy's own digests.
      assert_equal Shop.facts.to_h.except(*left_out), facts.to_h.except(*left_out)
    end
  end

  # Rails makes an empty file when something names Rails::Info, and a
  # database with no table says nothing of a table the file does not settle.
  def test_an_empty_database_is_not_asked
    in_shop do |dir|
      schema(dir) { _1.sub(/^end\n\z/, "  create_view \"reports\", sql_definition: \"SELECT 1\"\nend\n") }
      FileUtils.touch(File.join(dir, DATABASE))
      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 1, status
      assert_includes err, "does not answer: it holds no table"
    end
  end

  # Rails leaves a view out of db/schema.rb, so a database that is there is
  # asked for a table the file does not name.
  def test_a_table_the_file_does_not_name_is_asked_of_the_database
    in_shop(database: true) do |dir|
      sql(dir, "CREATE VIEW reports AS SELECT id, name AS title FROM customers")
      report = read(dir).models.find { _1.name == "Report" }
      assert_equal %w[id title], report&.attributes&.map(&:name)
    end
  end

  # The database may hold columns that no schema file was written for. The
  # file is what the app commits, and what the inputs of the facts name.
  def test_the_file_is_read_before_the_database
    in_shop(database: true) do |dir|
      sql(dir, "ALTER TABLE coupons ADD COLUMN secret varchar")
      refute_includes read(dir).models.find { _1.name == "Coupon" }&.attributes&.map(&:name), "secret"
    end
  end

  def test_a_table_the_file_does_not_settle_needs_the_database
    in_shop do |dir|
      schema(dir) { _1.sub(/^end\n\z/, "  create_view \"reports\", sql_definition: \"SELECT 1\"\nend\n") }
      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 1, status
      assert_includes err, "schema.rb does not settle the table reports (create_view changes it), and the database does not answer"
    end
  end

  # A statement such as execute may change any table.
  def test_a_statement_of_sql_leaves_every_table_to_the_database
    add = ->(dir) { schema(dir) { |text| text.sub(/^end\n\z/, "  execute \"SELECT 1\"\nend\n") } }
    in_shop do |dir|
      add.call(dir)
      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 1, status
      assert_includes err, "it calls execute"
    end
    in_shop(database: true) do |dir|
      add.call(dir)
      assert_equal Shop.facts.models.map(&:name), read(dir).models.map(&:name)
    end
  end

  # With config.active_record.schema_format = :sql the schema is SQL.
  def test_a_schema_of_sql_is_read_with_no_database
    in_shop(database: true) do |dir|
      script = "require 'sqlite3'; puts SQLite3::Database.new(ARGV[0]).execute(%(SELECT sql || ';' FROM sqlite_master WHERE name NOT LIKE 'sqlite_%'))"
      File.write(File.join(dir, "db/structure.sql"), bundled(dir, script, File.join(dir, DATABASE)))
      File.write(File.join(dir, "config/initializers/schema_format.rb"), "ActiveRecord.schema_format = :sql\n")
      FileUtils.rm([File.join(dir, DATABASE), File.join(dir, "db/schema.rb")])
      assert_equal Shop.facts.models.map(&:to_h), read(dir).models.map(&:to_h)
    end
  end

  # An older version of the schema class asks the connection about itself.
  def test_a_file_of_an_older_version_is_read_with_its_defaults
    in_shop do |dir|
      schema(dir) { _1.sub("ActiveRecord::Schema[8.1]", "ActiveRecord::Schema[7.0]") }
      assert_equal Shop.facts.models.map { |model| [model.name, model.attributes.map(&:to_h)] },
                   read(dir).models.map { |model| [model.name, model.attributes.map(&:to_h)] }
    end
  end

  # An app may add a function to SQL on each connection. No type of a column
  # follows from that, and SQLite runs it with no database file.
  def test_a_set_up_that_changes_no_type_needs_no_database
    in_shop do |dir|
      adapter(dir, <<~'RUBY')
        prepend(Module.new do
          private def configure_connection
            super
            raw_connection.create_function("twice", 1) { |fn, value| fn.result = value.to_s * 2 }
          end
        end)
      RUBY
      assert_equal Shop.facts.models.map(&:to_h), read(dir).models.map(&:to_h)
    end
  end

  # Each gives the varchar columns a number, and the file cannot say so. The
  # key is what the message names.
  LATE = <<~'RUBY'
    late = ActiveRecord::Type::TypeMap.new.tap { connection.class.send(:initialize_type_map, _1) }
    late.register_type(/varchar/i, ActiveRecord::Type::Integer.new)
    connection.define_singleton_method(:type_map) { late }
  RUBY
  CHANGES = {
    "#lookup_cast_type at" => "class_eval { def lookup_cast_type(sql) = sql.match?(/varchar/i) ? ActiveRecord::Type::Integer.new : super }\n",
    "#type_map at" => "prepend(Module.new do\n  private def type_map\n    @late ||= ActiveRecord::Type::TypeMap.new.tap { self.class.send(:initialize_type_map, _1); _1.register_type(/varchar/i, ActiveRecord::Type::Integer.new) }\n  end\nend)\n",
    # On another database than the app's, this one changes nothing.
    "and line 5 holds return" => "prepend(Module.new do\n  private def configure_connection\n    super\n    return if @config[:database] == \":memory:\"\n    connection = self\n#{LATE}  end\nend)\n",
    "a callback to ActiveRecord::ConnectionAdapters::SQLite3Adapter (checkout)" => "set_callback(:checkout, :after) do |connection|\n#{LATE}end\n"
  }.freeze

  def test_an_adapter_the_app_changed_is_asked_of_the_database
    CHANGES.each do |reason, text|
      in_shop(database: true) do |dir|
        adapter(dir, text)
        name = read(dir).models.find { _1.name == "Customer" }&.attributes&.find { _1.name == "name" }
        assert_includes name.to_h.to_s, "nteger", reason
        FileUtils.rm([File.join(dir, DATABASE), File.join(dir, Sigfactory::Workspace::FACTS)])
        status, _, err = Shop.sigfactory(dir, "facts")
        assert_equal 1, status, reason
        assert_includes err, reason
        assert_includes err, "the database does not answer"
      end
    end
  end

  private

  def in_shop(database: false)
    Dir.mktmpdir do |tmp|
      dir = Shop.copy(tmp, database: database)
      FileUtils.rm_f(File.join(dir, Sigfactory::Workspace::FACTS))
      yield dir
    end
  end

  def read(dir)
    status, _, err = Shop.sigfactory(dir, "facts")
    assert_equal 0, status, err
    Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))
  end

  # Runs the text on the adapter's class while the app boots.
  def adapter(dir, text)
    File.write(File.join(dir, "config/initializers/adapter.rb"), "ActiveSupport.on_load(:active_record_sqlite3adapter) do\n#{text}end\n")
  end

  def schema(dir)
    path = File.join(dir, "db/schema.rb")
    File.write(path, yield(File.read(path)))
  end

  def sql(dir, statement)
    bundled(dir, "require 'sqlite3'; SQLite3::Database.new(ARGV[0]).execute(ARGV[1])", File.join(dir, DATABASE), statement)
  end

  # Runs Ruby in the shop's bundle, which holds sqlite3.
  def bundled(dir, script, *args)
    output, status = Open3.capture2e(Shop::UNBUNDLED, RbConfig.ruby, "-rbundler/setup", "-e", script, *args, chdir: dir, unsetenv_others: true)
    assert status.success?, output
    output
  end
end
