# frozen_string_literal: true

# The rich text of a model, its content, and the fragments made of it. The
# last models answer a reader, or a step of one, with a value of their own. The
# values are what the booted shop gave.
letter = ->(name, code) { "class #{name} < ApplicationRecord\n  self.table_name = \"orders\"\n#{code.gsub(/^(?=.)/, '  ')}end\n" }
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "app/models/letter.rb" => letter.("Letter", <<~RUBY),
      has_rich_text :words

      def whole = words
      def told = words?
      def size = words.body ? words.body.to_plain_text.size : 0
      def turned
        return 0 unless words.body
        words.body = nil
        words.body&.to_plain_text
      end
      def held = words.body
      def plain = words.to_plain_text
      def said = words.body.to_plain_text
      def cut = words.body.fragment
      def swapped = words.body.fragment.replace("b") { |node| node }
      def redone = words.body.fragment.update { |source| source.to_s }
    RUBY
    "app/models/sealed_letter.rb" => letter.("SealedLetter", <<~RUBY),
      has_rich_text :words, encrypted: true

      def whole = words
    RUBY
    "app/models/bare_letter.rb" => letter.("BareLetter", <<~RUBY),
      has_rich_text :words

      def words = "bare"
      def whole = words
    RUBY
    "app/models/kept_letter.rb" => letter.("KeptLetter", <<~RUBY),
      has_rich_text :notes

      def rich_text_notes = :kept
      def whole = notes
    RUBY
    "app/models/postcard.rb" => letter.("Postcard", "has_rich_text :line\n\ndef whole = line\n"),
    "app/models/odd_postcard.rb" => "class OddPostcard < Postcard\n  has_one :rich_text_line, class_name: \"Customer\", foreign_key: \"id\"\nend\n",
    "config/initializers/sieve.rb" => "require Rails.root.join(\"lib/sieve\").to_s\n",
    "lib/sieve.rb" => "ActiveSupport.on_load(:action_text_content) do\n  class ActionText::Content::Sieve\n    attr_reader :content\n    delegate :fragment, to: :content\n  end\nend\n",
    "app/models/scissors.rb" => <<~RUBY
      class Scissors
        def self.wrapped = ActionText::Fragment.wrap("<b>a</b>")
        def self.parsed = ActionText::Fragment.from_html("<b>a</b>")
      end
    RUBY
  },
  "insert" => [
    ["Steepfile", "  signature \"sig\"\n", "  check \"lib\"\n"],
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
record = 'Instance[%w[ActionText::RichText ActionText::Record ActiveRecord::Base]]'
sealed = 'Instance[%w[ActionText::EncryptedRichText ActionText::RichText ActionText::Record ActiveRecord::Base]]'
content = "Instance[%w[ActionText::Content]]"
fragment = "Instance[%w[ActionText::Fragment]]"
CASES = [
  ["RT1 the reader", nil, record, "Letter#whole"],
  ["RT2 the reader of a model with no text", nil, record, "Letter#whole"],
  ["RT3 the predicate", nil, "true", "Letter#told"],
  ["RT4 the content", nil, content, "Letter#held"],
  ["RT5 the content of a rich text with none", nil, "nil", "Letter#held"],
  ["RT6 the text", nil, %q(""), "Letter#plain"],
  ["RT7 the text of the content", nil, %q("a b"), "Letter#said"],
  ["RT8 the fragment", nil, fragment, "Letter#cut"],
  ["RT9 a fragment with a part replaced", nil, fragment, "Letter#swapped"],
  ["RT10 a fragment made again", nil, fragment, "Letter#redone"],
  ["RT11 a wrapped text", nil, fragment, "Scissors.wrapped"],
  ["RT12 a parsed text", nil, fragment, "Scissors.parsed"],
  ["RT13 an encrypted rich text", nil, sealed, "SealedLetter#whole"],
  ["RT14 a reader of the model's own", nil, %q("bare"), "BareLetter#whole"],
  ["RT15 an association that the model answers", nil, ":kept", "KeptLetter#whole"],
  ["RT16 a model below with a has_one of its own", nil, "Instance[%w[Customer]]", "Postcard#whole"],
  ["RT17 a content that a test showed", nil, "3", "Letter#size"],
  ["RT18 a content that went after the test", nil, "nil", "Letter#turned"]
].freeze
