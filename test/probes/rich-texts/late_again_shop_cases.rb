# frozen_string_literal: true

# Code of lib/ that nothing loads at the boot: an association that a reader
# reads declared again, and the class of the record opened under another name.
letter = ->(name, code) { "class #{name} < ApplicationRecord\n  self.table_name = \"orders\"\n#{code.gsub(/^(?=.)/, '  ')}end\n" }
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "app/models/letter.rb" => letter.("Letter", "has_rich_text :words\n\ndef told = words.body\n"),
    "app/models/memo.rb" => letter.("Memo", "has_rich_text :notes\n\ndef whole = notes\ndef self.again = has_one(:rich_text_notes, class_name: \"Customer\", foreign_key: :id)\n"),
    "app/models/slip.rb" => letter.("Slip", "has_rich_text :marks\n\ndef whole = marks\n"),
    "app/models/sheet.rb" => letter.("Sheet", "has_rich_text :lines\n\ndef whole = lines\n"),
    "lib/below.rb" => "class Below < Slip\n  has_one :rich_text_marks, class_name: \"Customer\", foreign_key: :id\nend\n",
    "lib/kit.rb" => "Kit = ActionText::RichText\nclass Kit\n  def body = :odd\nend\n"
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
  ["LA1 an association declared again", nil, "Instance[%w[Customer]]", "Memo#whole"],
  ["LA2 an association declared again on a model below", nil, "Instance[%w[Customer]]", "Slip#whole"],
  ["LA3 the body of the record's class under another name", nil, ":odd", "Letter#told"],
  ["LA4 a reader that nothing touches", nil, "Instance[%w[ActionText::RichText ActionText::Record ActiveRecord::Base]]", "Sheet#whole"]
].freeze
