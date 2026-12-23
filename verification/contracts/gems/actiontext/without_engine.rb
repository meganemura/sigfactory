# frozen_string_literal: true

# Loads Action Text for a conformance, which boots no engine: an
# application may hold the gem in its bundle and load none of it. The
# engine is what finds the files of the gem's app folder and what gives
# the rich text its editor, so this file does both. It defines no method
# that a contract of this folder reads.
module WithoutEngine
  module_function

  def load
    require "action_text"
    # The railtie of globalid gives signed ids their verifier; an attachment is found by such an id.
    require "global_id"
    require "active_support/message_verifier"
    SignedGlobalID.verifier ||= GlobalID::Verifier.new("without an engine")
    require File.join(app, "helpers/action_text/content_helper") unless ActionText.const_defined?(:ContentHelper)
  end

  def app = File.join(Gem.loaded_specs.fetch("actiontext").full_gem_path, "app")

  # A content asks the rich text for its editor in the versions of Action
  # Text that have one, and Trix is the editor the engine sets.
  def edited(rich_text)
    return rich_text unless ActionText.const_defined?(:Editor)

    require "action_text/editor/trix_editor"
    rich_text.singleton_class.attr_accessor(:editor) unless rich_text.respond_to?(:editor)
    rich_text.editor ||= ActionText::Editor::TrixEditor.new
    rich_text
  end

  # The gem's own rich text, a model that needs Active Storage: where the
  # application boots none, no text has an attachment, and the macro gives
  # only the writer that a save calls.
  def rich_text
    unless ActionText.const_defined?(:RichText)
      require File.join(app, "models/action_text/record")
      storage = Object.const_defined?(:ActiveStorage) ? ActiveStorage : Object.const_set(:ActiveStorage, Module.new)
      storage.const_set(:Blob, Class.new) unless storage.const_defined?(:Blob)
      ActionText::Record.define_singleton_method(:has_many_attached) { |name, **| define_method(:"#{name}=") { |_| } } unless ActionText::Record.respond_to?(:has_many_attached)
      require File.join(app, "models/action_text/rich_text")
    end
    edited(ActionText::RichText)
  end

  # A stand-in for the rich text where only its editor is read.
  def stand_in
    ActionText.const_set(:RichText, Class.new) unless ActionText.const_defined?(:RichText)
    edited(ActionText::RichText)
  end
end
