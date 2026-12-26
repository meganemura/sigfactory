# frozen_string_literal: true

# Runs has_rich_text on a model of its own, and reads both methods it
# makes: on a new record, on one with a text, on that one read again, and
# on one with a blank text.

require_relative "../../../conformance"
require_relative "../without_engine"

Contracts::Conformance.run("rich_text_readers", database: :memory, plan: :required) do |check|
  WithoutEngine.load

  check.table(:sigfactory_letters)
  WithoutEngine.rich_text
  check.table(ActionText::RichText.table_name) { |t| t.string :name; t.text :body; t.string :record_type; t.integer :record_id; t.timestamps }
  Object.const_set(:SigfactoryLetter, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_letters" })
  SigfactoryLetter.include(ActionText::Attribute) unless SigfactoryLetter.respond_to?(:has_rich_text)
  SigfactoryLetter.has_rich_text(:content)

  rows = check.observing do
    written = SigfactoryLetter.create!(content: "<p>a</p>")
    letters = { "new" => SigfactoryLetter.new, "written" => written, "stored" => SigfactoryLetter.find(written.id), "blank" => SigfactoryLetter.create!(content: "") }
    letters.transform_values { |letter| [letter.content?.class.name, letter.content.class.name] }
  end
  check.saw(rows:)
end
