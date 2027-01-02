# frozen_string_literal: true

# The first read of a rich text builds a record with no row, on a saved
# model too, so its key and its times are nil.
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "app/models/letter.rb" => "class Letter < ApplicationRecord\n  self.table_name = \"orders\"\n  has_rich_text :words\nend\n",
    "app/models/desk.rb" => "class Desk\n  def made = Letter.first!.words.created_at\n  def key = Letter.first!.words.id\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_cable/engine\"\n", "require \"active_storage/engine\"\nrequire \"action_text/engine\"\n"],
    ["db/schema.rb", "  add_foreign_key \"line_items\", \"orders\"\n", <<-RUBY]
  create_table "action_text_rich_texts", force: :cascade do |t|
    t.string "name", null: false
    t.text "body"
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

    RUBY
  ]
}.freeze
CASES = [
  ["UR1 the time of a rich text that the read built", nil, "nil", "Desk#made"],
  ["UR2 the key of a rich text that the read built", nil, "nil", "Desk#key"]
].freeze
