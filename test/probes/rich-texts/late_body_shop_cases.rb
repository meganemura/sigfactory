# frozen_string_literal: true

# Code that runs after the boot answers the body of each rich text, the
# association that a reader of a model reads, and new of a fragment.
letter = ->(name, code) { "class #{name} < ApplicationRecord\n  self.table_name = \"orders\"\n#{code.gsub(/^(?=.)/, '  ')}end\n" }
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "app/models/letter.rb" => letter.("Letter", "has_rich_text :words\n\ndef whole = words\ndef told = words?\ndef held = words.body\ndef plain = words.to_plain_text\n"),
    "app/models/odd.rb" => <<~RUBY,
      class Odd
        def to_s = :odd
        def to_plain_text = self
      end
    RUBY
    "app/models/changes.rb" => <<~RUBY,
      class Changes
        def self.body = ActionText::RichText.class_eval { def body = Odd.new }
        def self.words = Letter.define_method(:rich_text_words) { :odd }
        def self.fragment = ActionText::Fragment.define_singleton_method(:new) { |*| :odd }
      end
    RUBY
    "app/models/scissors.rb" => <<~RUBY
      class Scissors
        def self.wrapped = ActionText::Fragment.wrap("<b>a</b>")
        def self.parsed = ActionText::Fragment.from_html("<b>a</b>")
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
  ["LB1 the reader, by the association", nil, ":odd", "Letter#whole"],
  ["LB2 the body", nil, "Instance[%w[Odd]]", "Letter#held"],
  ["LB3 the text of another body", nil, ":odd", "Letter#plain"],
  ["LB4 a wrapped text", nil, ":odd", "Scissors.wrapped"],
  ["LB5 a parsed text", nil, ":odd", "Scissors.parsed"]
].freeze
