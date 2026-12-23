# frozen_string_literal: true

# Runs has_rich_text on a model of its own, and reads both methods it
# makes: on a new record, on one with a text, on that one read again, and
# on one with a blank text. The rich text here is a model of this file with
# the column and the delegates of Action Text's own, which needs Active
# Storage, and the shop has none.

require_relative "../../../conformance"

Contracts::Conformance.run("rich_text_readers", database: :memory, plan: :required) do |check|
  # An application that does not boot Action Text's engine finds no file of its app folder.
  require "action_text"
  require File.join(Gem.loaded_specs.fetch("actiontext").full_gem_path, "app/helpers/action_text/content_helper") unless ActionText.const_defined?(:ContentHelper)

  check.table(:sigfactory_letters)
  check.table(:sigfactory_rich_texts) { |t| t.string :name; t.text :body; t.string :record_type; t.integer :record_id }
  unless ActionText.const_defined?(:RichText, false) && ActionText::RichText.method_defined?(:body)
    ActionText.send(:remove_const, :RichText) if ActionText.const_defined?(:RichText, false)
    ActionText.const_set(:RichText, Class.new(ActiveRecord::Base) do
      def self.name = "ActionText::RichText"
      self.table_name = "sigfactory_rich_texts"
      serialize :body, coder: ActionText::Content
      belongs_to :record, polymorphic: true
      delegate :blank?, :empty?, :present?, to: :to_plain_text
      def to_plain_text = body&.to_plain_text.to_s
    end)
  end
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
