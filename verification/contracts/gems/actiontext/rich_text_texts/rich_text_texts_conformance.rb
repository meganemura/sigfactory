# frozen_string_literal: true

# Reads the text of Action Text's own record: with a body, with a blank
# one, and with none.

require_relative "../../../conformance"
require_relative "../without_engine"

Contracts::Conformance.run("rich_text_texts", database: :memory, plan: :required) do |check|
  WithoutEngine.load
  WithoutEngine.rich_text
  check.table(ActionText::RichText.table_name) { |t| t.string :name; t.text :body; t.string :record_type; t.integer :record_id; t.timestamps }

  rows = check.observing do
    { "body" => "<p>a <b>b</b></p>", "blank" => "", "none" => nil }.transform_values do |body|
      record = ActionText::RichText.new(name: "words", body:)
      [record.body, record.to_plain_text].map { Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(_1)) }
    end
  end
  check.saw(rows:)
end
