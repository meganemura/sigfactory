# frozen_string_literal: true

# The rich text of a model, its content, and the fragments made of it. The
# last models answer a reader, or a step of one, with a value of their own.
letter = ->(name, code) { "class #{name} < ApplicationRecord\n  self.table_name = \"orders\"\n#{code.gsub(/^(?=.)/, '  ')}end\n" }
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "app/models/letter.rb" => letter.("Letter", <<~RUBY),
      has_rich_text :words

      def whole = words
      def told = words?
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
text = 'Letter.new(words: "<p>a <b>b</b></p>")'
CASES = [
  ["RT1 the reader", nil, "#{text}.whole", "Letter#whole"],
  ["RT2 the reader of a model with no text", nil, "Letter.new.whole", "Letter#whole"],
  ["RT3 the predicate", nil, "#{text}.told", "Letter#told"],
  ["RT4 the content", nil, "#{text}.held", "Letter#held"],
  ["RT5 the content of a rich text with none", nil, "Letter.new.held", "Letter#held"],
  ["RT6 the text", nil, "Letter.new.plain", "Letter#plain"],
  ["RT7 the text of the content", nil, "#{text}.said", "Letter#said"],
  ["RT8 the fragment", nil, "#{text}.cut", "Letter#cut"],
  ["RT9 a fragment with a part replaced", nil, "#{text}.swapped", "Letter#swapped"],
  ["RT10 a fragment made again", nil, "#{text}.redone", "Letter#redone"],
  ["RT11 a wrapped text", nil, "Scissors.wrapped", "Scissors.wrapped"],
  ["RT12 a parsed text", nil, "Scissors.parsed", "Scissors.parsed"],
  ["RT13 an encrypted rich text", nil, "SealedLetter.new.whole", "SealedLetter#whole"],
  ["RT14 a reader of the model's own", nil, "BareLetter.new.whole", "BareLetter#whole"],
  ["RT15 an association that the model answers", nil, "KeptLetter.new.whole", "KeptLetter#whole"]
].freeze
