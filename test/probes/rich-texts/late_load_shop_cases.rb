# frozen_string_literal: true

# Code that runs after the boot answers the load of Action Text's content,
# which reads the body of each rich text.
letter = ->(name, code) { "class #{name} < ApplicationRecord\n  self.table_name = \"orders\"\n#{code.gsub(/^(?=.)/, '  ')}end\n" }
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "app/models/letter.rb" => letter.("Letter", "has_rich_text :words\n\ndef held = words.body\n"),
    "app/models/scissors.rb" => "class Scissors\n  def self.cut = ActionText::Content.new(\"a\").fragment\nend\n",
    "app/models/changes.rb" => <<~RUBY
      class Changes
        def self.go = ActionText::Content.define_singleton_method(:load) { |_| :odd }
        def self.fragment = ActionText::Content.define_method(:fragment) { :odd }
      end
    RUBY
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
  ["LL1 the body, by the load", nil, ":odd", "Letter#held"],
  ["LL2 the fragment of a content", nil, ":odd", "Scissors.cut"]
].freeze
