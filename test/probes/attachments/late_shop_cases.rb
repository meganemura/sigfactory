# frozen_string_literal: true

# Readers of has_one_attached that another macro replaces after the boot.
model = ->(name, code) { "class #{name} < ApplicationRecord\n  self.table_name = \"orders\"\n#{code.gsub(/^(?=.)/, '  ')}end\n" }
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "app/models/carton.rb" => model.("Carton", "has_one_attached :label\n\ndef whole = label\n"),
    "app/models/crate.rb" => model.("Crate", "has_one_attached :lid\n\ndef whole = lid\n"),
    "app/models/later.rb" => "class Later\n  def self.go = Carton.has_one :label, class_name: \"Order\", foreign_key: :customer_id\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_cable/engine\"\n", "require \"active_storage/engine\"\n"],
    ["db/schema.rb", "  add_foreign_key \"line_items\", \"orders\"\n", <<-RUBY]
      create_table "active_storage_attachments", force: :cascade do |t|
        t.string "name", null: false
        t.string "record_type", null: false
        t.bigint "record_id", null: false
        t.bigint "blob_id", null: false
        t.datetime "created_at", null: false
      end

      create_table "active_storage_blobs", force: :cascade do |t|
        t.string "key", null: false
        t.string "filename", null: false
        t.string "content_type"
        t.text "metadata"
        t.string "service_name", null: false
        t.bigint "byte_size", null: false
        t.string "checksum"
        t.datetime "created_at", null: false
      end

    RUBY
  ]
}.freeze
CASES = [
  ["AT1 a has_one declared later under the name", nil, "nil", "Carton#whole"],
  ["AT2 a reader that nothing touches", nil, "Instance[%w[ActiveStorage::Attached::One ActiveStorage::Attached]]", "Crate#whole"]
].freeze
