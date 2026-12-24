# frozen_string_literal: true

require "test_helper"

# has_and_belongs_to_many makes a model of the join table that no file defines
# and that says another name than its own.
class JoinTablesTest < Minitest::Test
  def test_the_model_of_a_join_table_is_no_model_of_the_facts
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      schema = File.join(dir, "db/schema.rb")
      File.write(schema, File.read(schema).sub(/^end\s*\z/, <<~RUBY))
          create_table "shelves", force: :cascade do |t|
            t.string "name", null: false
          end

          create_table "customers_shelves", id: false, force: :cascade do |t|
            t.integer "customer_id", null: false
            t.integer "shelf_id", null: false
          end
        end
      RUBY
      Probe.write(dir, "app/models/shelf.rb", <<~RUBY)
        class Shelf < ApplicationRecord
          has_and_belongs_to_many :customers

          def first_customer = customers.first
        end
      RUBY
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      facts = JSON.parse(File.read(File.join(dir, ".sigfactory/facts.json")))
      assert_empty facts.fetch("models").map { _1.fetch("name") }.grep(/HABTM/)
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      shelf = File.read(File.join(dir, "sig/sigfactory/shelf.rbs"))
      assert_match(/^  def customers: \(\) -> ::Customer::ActiveRecord_Associations_CollectionProxy$/, shelf)
    end
  end
end
