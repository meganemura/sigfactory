# frozen_string_literal: true

# Reads a serialized column whose coder is Action Text's content, on a
# model of this file: what was written as a text, a content, a number, an
# empty text, and nil, before the save and on the record read again.

require_relative "../../../conformance"

Contracts::Conformance.run("rich_text_contents", database: :memory, plan: :required) do |check|
  # An application that does not boot Action Text's engine finds no file of its app folder.
  require "action_text"
  require File.join(Gem.loaded_specs.fetch("actiontext").full_gem_path, "app/helpers/action_text/content_helper") unless ActionText.const_defined?(:ContentHelper)

  # The dump asks a value whether it is a rich text, a model that needs Active Storage.
  ActionText.const_set(:RichText, Class.new) unless ActionText.const_defined?(:RichText)
  check.table(:sigfactory_notes) { |t| t.text :body }
  Object.const_set(:SigfactoryNote, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_notes"
    serialize :body, coder: ActionText::Content
  end)

  rows = check.observing do
    { "text" => "<p>a</p>", "content" => ActionText::Content.new("a"), "number" => 7, "empty" => "", "nil" => nil }.transform_values do |body|
      note = SigfactoryNote.create!(body:)
      [note.body.class.name, SigfactoryNote.find(note.id).body.class.name]
    end
  end
  check.saw(rows:)
end
