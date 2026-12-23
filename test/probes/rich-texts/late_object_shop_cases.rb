# frozen_string_literal: true

# A record put in the association with no question of its class, an
# association declared again after the boot, the record's class opened under
# another name, and contents that no initialize made.
letter = ->(name, code) { "class #{name} < ApplicationRecord\n  self.table_name = \"orders\"\n#{code.gsub(/^(?=.)/, '  ')}end\n" }
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "app/models/letter.rb" => letter.("Letter", "has_rich_text :words\n\ndef whole = words\ndef swap = association(:rich_text_words).target = Customer.new\n"),
    "app/models/memo.rb" => letter.("Memo", "has_rich_text :notes\n\ndef whole = notes\ndef told = notes.body\ndef self.again = has_one(:rich_text_notes, class_name: \"Customer\", foreign_key: :id)\n"),
    "app/models/slip.rb" => letter.("Slip", "has_rich_text :marks\n\ndef whole = marks\n"),
    "app/models/sheet.rb" => letter.("Sheet", "has_rich_text :lines\n\ndef whole = lines\n"),
    "lib/below.rb" => "class Below < Slip\n  has_one :rich_text_marks, class_name: \"Customer\", foreign_key: :id\nend\n",
    "lib/kit.rb" => "Kit = ActionText::RichText\nclass Kit\n  def body = :odd\nend\n",
    "config/initializers/sieve.rb" => "ActiveSupport.on_load(:action_text_content) { require Rails.root.join(\"lib/sieve\").to_s }\n",
    "lib/sieve.rb" => "class Sieve < ActionText::Content\n  delegate :fragment, to: :itself\nend\n",
    "app/models/scissors.rb" => <<~RUBY
      class Scissors
        def self.made = ActionText::Content.new("a").fragment
        def self.bare = ActionText::Content.allocate.fragment
        def self.revived = YAML.unsafe_load("--- !ruby/object:ActionText::Content {}").fragment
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
  ["LO1 the reader of a record put there", nil, "Instance[%w[Customer]]", "Letter#whole"],
  ["LO2 a content with no initialize", nil, "nil", "Scissors.bare"],
  ["LO3 a content that YAML made", nil, "nil", "Scissors.revived"],
  ["LO4 a fragment that a class below the content answers", nil, ":untyped", "Scissors.made"],
  ["LO5 an association declared again", nil, "Instance[%w[Customer]]", "Memo#whole"],
  ["LO6 an association declared again on a model below", nil, "Instance[%w[Customer]]", "Slip#whole"],
  ["LO7 the body of the record's class under another name", nil, ":odd", "Memo#told"],
  ["LO8 a reader that nothing touches", nil, "Instance[%w[ActionText::RichText ActionText::Record ActiveRecord::Base]]", "Sheet#whole"]
].freeze
