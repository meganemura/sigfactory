# frozen_string_literal: true

# Reads the text of Action Text's own record: with a body, with a blank
# one, and with none. Where the application boots no Active Storage, the
# gem's file is loaded with an attachment macro that does nothing.

require_relative "../../../conformance"

Contracts::Conformance.run("rich_text_texts", database: :memory, plan: :required) do |check|
  require "action_text"
  unless ActionText.const_defined?(:RichText)
    app = File.join(Gem.loaded_specs.fetch("actiontext").full_gem_path, "app")
    require File.join(app, "helpers/action_text/content_helper") unless ActionText.const_defined?(:ContentHelper)
    require File.join(app, "models/action_text/record")
    ActionText::Record.define_singleton_method(:has_many_attached) { |*| } unless ActionText::Record.respond_to?(:has_many_attached)
    require File.join(app, "models/action_text/rich_text")
  end
  check.table(ActionText::RichText.table_name) { |t| t.string :name; t.text :body; t.string :record_type; t.integer :record_id; t.timestamps }

  rows = check.observing do
    { "body" => "<p>a <b>b</b></p>", "blank" => "", "none" => nil }.transform_values do |body|
      record = ActionText::RichText.new(name: "words", body:)
      [record.body, record.to_plain_text].map { Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(_1)) }
    end
  end
  check.saw(rows:)
end
