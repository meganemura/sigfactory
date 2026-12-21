# frozen_string_literal: true

require_relative "../readers/schema"

# Whole dump allowlist. Schema.tables alone deliberately ignores indexes
# and checks, so never infer the absence of extra constraints from it.
module BatchSchema
  def self.accepts?(source, owner)
    return false unless owner.to_s.match?(/\A[A-Z][a-z]+\z/)
    table = "#{owner.to_s.downcase}s"
    rows = source.lines.map(&:strip).reject(&:empty?).drop_while { _1.start_with?("#") }
    return false unless rows.first&.match?(/\AActiveRecord::Schema\[8\.1\]\.define\(version: [0-9_]+\) do\z/)
    return false unless rows.drop(1) == [
      %(create_table "#{table}", force: :cascade do |t|),
      't.integer "alternate", null: false',
      't.integer "payload", null: false',
      %(t.index ["alternate"], name: "index_#{table}_on_alternate", unique: true),
      "end", "end"
    ]
    columns = Schema.tables(source).fetch(table)
    columns.fetch("id")[:implicit] && %w[alternate payload].all? do |name|
      col = columns.fetch(name)
      col[:kind] == :integer && col[:required]
    end
  rescue RuntimeError, KeyError, ArgumentError
    false
  end
end
