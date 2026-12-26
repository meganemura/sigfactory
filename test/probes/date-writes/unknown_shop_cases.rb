# frozen_string_literal: true

# Active Record returns the number 5 unchanged after writing a JSON object
# with that value for the column. The other record has never had a write.
files = {
  "app/models/visit_note.rb" => <<~RUBY,
    class VisitNote < ApplicationRecord
      self.table_name = "orders"

      def self.read_back(text)
        note = new(JSON.parse(text))
        note.created_at
      end

      def self.read_new
        note = new
        note.created_at
      end
    end
  RUBY
  "app/models/expiry.rb" => "class Expiry < ApplicationRecord; self.table_name = 'coupons'; end"
}
rows = [["constructor", nil, "5", "VisitNote.read_back"], ["fresh", nil, "nil", "VisitNote.read_new"]]
methods = []
["VisitNote.created_at", "VisitNote.placed_at", "Expiry.expires_on"].each do |pair|
  model, column = pair.split(".")
  [
    "note = #{model}.new(JSON.parse(text))",
    "note = #{model}.new; note.assign_attributes(JSON.parse(text))",
    "note = #{model}.new; note.attributes = JSON.parse(text)",
    "row = JSON.parse(text); note = #{model}.new(row)",
    "other = #{model}.new(JSON.parse(text)); note = other",
    "note = #{model}.new; other = note; other.assign_attributes(JSON.parse(text))",
    "note = #{model}.new(**JSON.parse(text))",
    "note = #{model}.new; [1].each { note.assign_attributes(JSON.parse(text)) }"
  ].each_with_index do |setup, i|
    name = "read_#{column}_#{i}"
    methods << "  def self.#{name}(text)\n    #{setup}\n    note.#{column}\n  end"
    rows << [name, nil, "5", "DayReader.#{name}"]
  end
  name = "separate_#{column}"
  methods << "  def self.#{name}(text)\n    other = #{model}.new\n    note = #{model}.new\n    other.assign_attributes(JSON.parse(text))\n    note.#{column}\n  end"
  rows << [name, nil, "nil", "DayReader.#{name}"]
  name = "fresh_#{column}"
  methods << "  def self.#{name}(text)\n    other = #{model}.new(JSON.parse(text))\n    note = #{model}.new\n    note.#{column}\n  end"
  rows << [name, nil, "nil", "DayReader.#{name}"]
end
files["app/models/day_reader.rb"] = "class DayReader\n#{methods.join("\n")}\nend\n"
SHOP = { "write" => files }.freeze
CASES = rows.freeze
