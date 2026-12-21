# frozen_string_literal: true

require "minitest/autorun"
require "active_record"
require_relative "batch_diff"

class BatchSchemaTest < Minitest::Test
  class FixtureItem < ActiveRecord::Base
    self.table_name = "items"
  end

  def test_generated_dump
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
    ActiveRecord::Base.connection.create_table(:items) do |t|
      t.integer :alternate, null: false, index: {unique: true}
      t.integer :payload, null: false
    end
    dump = StringIO.new
    ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, dump)
    schema = dump.string
    a, b, c = [[1,1], [2,2], [1,2]].map { |i,j| "{id: #{i}, alternate: #{j}, payload: 0}" }
    left = "Item.insert_all([#{a},#{c},#{b}])"
    right = "Item.insert_all([#{a},#{b},#{c}])"
    assert_equal :changed_on_witness, BatchDiff.classify(left, right, schema: schema)
    # Two separate blockers require two setup rows. Replay from empty.
    prefix = "{id: 3, alternate: 2, payload: 0},"
    left, right = [left, right].map { |src| src.sub("[", "[#{prefix}") }
    setup = nil
    verdict = BatchDiff.classify(left, right, schema: schema) { |rows| setup = rows.reverse }
    assert_equal :changed_on_witness, verdict
    assert_equal 2, setup.length
    columns = %i[id alternate payload]
    outcomes = [left, right].map do |src|
      FixtureItem.delete_all
      FixtureItem.insert_all!(setup.map { |row| columns.zip(row).to_h })
      assert_equal setup.sort, FixtureItem.order(:id).pluck(*columns)
      FixtureItem.insert_all(BatchDiff.extract(src).last.map { |row| columns.zip(row).to_h })
      FixtureItem.order(:id).pluck(*columns)
    end
    refute_equal(*outcomes)
    [schema.sub("unique: true", "unique: false"), schema.sub("null: false", "null: true"),
     schema.sub("t.index", "t.check_constraint 'alternate < 3'\n    t.index"),
     schema.sub("t.index", "t.index [\"payload\"], unique: true\n    t.index"),
     schema.gsub("items", "others"), schema + "\nextra_call\n"].each do |unsupported|
      assert_equal :unsupported_schema, BatchDiff.classify(left, right, schema: unsupported)
    end
  ensure
    ActiveRecord::Base.connection_pool.disconnect!
  end
end
