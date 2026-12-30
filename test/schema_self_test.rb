# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/schema_self"

# Which blocks of a schema file SchemaSelf notes, and which texts take the
# note away.
class SchemaSelfTest < Minitest::Test
  SCHEMA = "ActiveRecord::Schema[8.1].define(version: 1) do\n  create_table \"orders\"\nend\n"
  SELF = { "db/schema.rb" => { 1 => "::ActiveRecord::Migration::Current" } }.freeze

  def test_the_block_of_a_schema_file_runs_on_a_migration
    assert_equal SELF, notes(SCHEMA)
    assert_equal SELF, notes(SCHEMA.sub("[8.1]", ""))
    assert_equal SELF, notes("::#{SCHEMA}")
  end

  def test_another_call_gets_no_note
    assert_empty notes(SCHEMA.sub("define", "defin"))
    assert_empty notes(SCHEMA.sub("ActiveRecord::Schema", "ActiveRecord::Schemas"))
    assert_empty notes(SCHEMA.sub("ActiveRecord::Schema", "Shop::ActiveRecord::Schema"))
    assert_empty notes("module Shop\n#{SCHEMA}end\n")
    assert_empty notes("load do\n#{SCHEMA}end\n")
  end

  def test_a_computed_name_on_an_unknown_object_keeps_the_note
    ["def load_tables = ActiveRecord::Schema.define { create_table(:notes) }\n",
     "ActiveRecord::Schema[8.1].define { create_table(:notes) }\nputs ActiveRecord.version, ActiveRecord::Base.name\n",
     "module ActiveRecord\n  module Quiet\n  end\nend\n",
     "class Schema < GraphQL::Schema\nend\nclass Order < ActiveRecord::Base\nend\n",
     "class Desk\n  def tell(on, name, *args) = on.send(name, self, *args)\nend\n",
     "class Desk\n  def define(name) = name\n  def [](key) = key\nend\n",
     "class Desk\n  %w[a b].each { |name| define_method(name) { 1 } }\nend\n"].each { assert_equal SELF, notes(SCHEMA, _1), _1 }
  end

  def test_another_body_on_the_way_takes_the_note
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
     "class Desk\n  def quiet(on) = on.define_singleton_method(:define) { 1 }\nend\n"].each { assert_empty notes(SCHEMA, _1), _1 }
  end

  private

  def notes(schema, other = "") = Sigfactory::SchemaSelf.notes({ "db/schema.rb" => schema }, { "lib/other.rb" => other })
end
