# frozen_string_literal: true

require "test_helper"

# The readers that has_rich_text makes, in a copy of the shop, whose
# models hold the association that the macro declares.
class RichTextReadersTest < Minitest::Test
  TABLE = <<~RUBY.gsub(/^(?=.)/, "  ")
    create_table "action_text_rich_texts", force: :cascade do |t|
      t.string "name", null: false
      t.text "body"
      t.string "record_type", null: false
      t.bigint "record_id", null: false
      t.datetime "created_at", null: false
      t.datetime "updated_at", null: false
    end

  RUBY

  def test_the_association_of_the_macro_leaves_the_readers_their_types
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      application = File.join(dir, "config/application.rb")
      File.write(application, File.read(application).sub(%(require "action_cable/engine"\n)) { %(#{_1}require "active_storage/engine"\nrequire "action_text/engine"\n) })
      File.write(File.join(dir, "config/storage.yml"), "local:\n  service: Disk\n  root: tmp\n")
      schema = File.join(dir, "db/schema.rb")
      File.write(schema, File.read(schema).sub(%(  add_foreign_key "line_items", "orders"\n)) { TABLE + _1 })
      letter = File.join(dir, "app/models/letter.rb")
      File.write(letter, %(class Letter < ApplicationRecord\n  self.table_name = "orders"\n  has_rich_text :words\nend\n))
      config = File.join(dir, "config/sigfactory.rb")
      File.write(config, "Sigfactory.infer_types = true\n", mode: "a")
      File.write(File.join(dir, "app/models/desk.rb"), "class Desk\n  def made = Letter.first!.words.created_at\nend\n")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      read = -> { File.read(Dir[File.join(dir, "sig/sigfactory/**/letter.rbs")].first) }
      assert_includes read.(), "def words: () -> (::ActionText::RichText & ::ActionText::RichText::_Unsaved)"
      # The first read builds a record with no row.
      assert_includes File.read(Dir[File.join(dir, "sig/sigfactory/**/desk.rbs")].first), "def made: () ?{ (?) -> untyped } -> (::ActiveSupport::TimeWithZone | nil)"
      File.write(config, "Sigfactory.infer_types = false\n", mode: "a")

      File.write(File.join(dir, "app/models/later.rb"), "class Later\n  def self.change = Letter.define_method(:rich_text_words) { 1 }\nend\n")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      refute_includes read.(), "def words: () -> (::ActionText::RichText"
    end
  end
end
