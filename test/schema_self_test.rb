# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/schema_self"

# Which blocks of a schema file SchemaSelf has read on the migration, which
# texts keep it from that, and which refusals go.
class SchemaSelfTest < Minitest::Test
  SCHEMA = "ActiveRecord::Schema[8.1].define(version: 1) do\n  create_table \"orders\"\nend\n"
  READ = SCHEMA.sub("do\n", "do # @type self: ::ActiveRecord::Migration::Current\n")

  def test_the_block_of_a_schema_file_runs_on_a_migration
    assert_equal READ, read(SCHEMA)
    assert_equal READ.sub("[8.1]", ""), read(SCHEMA.sub("[8.1]", ""))
    assert_equal "::#{READ}", read("::#{SCHEMA}")
  end

  def test_another_call_is_left_as_it_is
    assert_nil read(SCHEMA.sub("define", "defin"))
    assert_nil read(SCHEMA.sub("ActiveRecord::Schema", "ActiveRecord::Schemas"))
    assert_nil read(SCHEMA.sub("ActiveRecord::Schema", "Shop::ActiveRecord::Schema"))
    assert_nil read("module Shop\n#{SCHEMA}end\n")
    assert_nil read("load do\n#{SCHEMA}end\n")
  end

  def test_a_computed_name_on_an_unknown_object_changes_nothing
    ["def load_tables = ActiveRecord::Schema.define { create_table(:notes) }\n",
     "ActiveRecord::Schema[8.1].define { create_table(:notes) }\nputs ActiveRecord.version, ActiveRecord::Base.name\n",
     "module ActiveRecord\n  module Quiet\n  end\nend\n",
     "class Schema < GraphQL::Schema\nend\nclass Order < ActiveRecord::Base\nend\n",
     "class Desk\n  def tell(on, name, *args) = on.send(name, self, *args)\nend\n",
     "class Desk\n  def define(name) = name\n  def [](key) = key\nend\n",
     "class Desk\n  %w[a b].each { |name| define_method(name) { 1 } }\nend\n"].each { assert_equal READ, read(SCHEMA, _1), _1 }
  end

  def test_another_body_on_the_way_keeps_the_refusals
    ["class ActiveRecord::Schema\n  def self.define(*) = yield\nend\n",
     "module ActiveRecord\n  class Schema\n    class << self\n      def [](version) = Desk\n    end\n  end\nend\n",
     "ActiveRecord::Schema.define_singleton_method(:define) { |*, &block| block.call }\n",
     "ActiveRecord::Schema.singleton_class.prepend(Quiet)\n",
     "ActiveRecord::Schema.extend(Quiet)\n",
     "module ActiveRecord\n  class Schema\n    extend Quiet\n  end\nend\n",
     "schema = ActiveRecord::Schema\nschema.extend(Quiet)\n",
     "ActiveRecord::Schema = Quiet\n",
     "ActiveRecord::Schema[8.1].extend(Quiet)\n",
     "schema = ActiveRecord::Schema[8.1]\nschema.extend(Quiet)\n",
     "AR = ActiveRecord\nAR::Schema.extend(Quiet)\n",
     "include ActiveRecord\nSchema.extend(Quiet)\n",
     "ActiveRecord.module_eval { self::Schema.extend(Quiet) }\n",
     "ActiveRecord.then { |all| all::Schema.extend(Quiet) }\n",
     "\"ActiveRecord::Schema::Definition\".constantize.prepend(Quiet)\n",
     "class ActiveRecord::Migration\n  def self.new(*) = Quiet\nend\n",
     "ActiveRecord.const_set(:Schema, Quiet)\n",
     "\"ActiveRecord::Schema\".constantize.extend(Quiet)\n",
     "ActiveRecord::Schema::Definition::ClassMethods.module_eval { def define(*) = yield }\n",
     "ActiveRecord::Migration::Current.define_method(name) { 1 }\n",
     "class Object\n  def instance_eval(*) = yield\nend\n",
     "class Desk\n  def quiet(on) = on.define_singleton_method(:define) { 1 }\nend\n"].each { assert_nil read(SCHEMA, _1), _1 }
  end

  # Only a refusal on Object in the block goes, and only once the checker
  # says nothing of the name on that line.
  def test_a_refusal_goes_where_the_migration_answers
    said = ->(line, type, name) { Sigfactory::Diagnostic.new(path: "db/schema.rb", line:, column: 2, severity: "error", id: "Ruby::NoMethod", model: nil, kind: nil, name: nil, nil_read: false, suggestion: nil, message: "Type `#{type}` does not have method `#{name}`") }
    before = [said.(2, "::Object", "create_table"), said.(3, "::Object", "creat_table"), said.(4, "::Order", "nmae"), said.(9, "::Object", "create_table")]
    after = [said.(3, "::ActiveRecord::Migration::Current", "creat_table")]
    assert_equal [before.first], Sigfactory::SchemaSelf.gone(before, after, [1..5])
  end

  private

  # The schema as the checker reads it again beside the other text, nil
  # where it is not read again.
  def read(schema, other = "")
    blocks = Sigfactory::SchemaSelf.blocks({ "db/schema.rb" => schema })
    return if blocks.empty? || Sigfactory::SchemaSelf.replaced?({ "db/schema.rb" => schema, "lib/other.rb" => other })

    Sigfactory::SchemaSelf.written(schema, blocks.fetch("db/schema.rb"))
  end
end
