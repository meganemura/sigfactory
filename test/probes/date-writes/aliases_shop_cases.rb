# frozen_string_literal: true

# A block argument and the target in a parallel assignment can name the
# same record that the method reads after the write.
forms = [
  "VisitNote.new.tap { |v| v.assign_attributes(row) }",
  "a = VisitNote.new; a.tap { |v| v.assign_attributes(row) }; a",
  "a = VisitNote.new; a.tap { _1.assign_attributes(row) }; a",
  "a = VisitNote.new; a.tap { it.attributes = row }; a",
  "a = VisitNote.new; a.tap { |v| b = v; b.attributes = row }; a",
  "a = VisitNote.new(row); b, = [a]; b",
  "a = VisitNote.new(row); _, b = nil, a; b",
  "b, = [VisitNote.new(row)]; b",
  "a = VisitNote.new; b, = [a]; b.assign_attributes(row); a",
  "a = VisitNote.new; (b, _), = [[a, nil]]; a.attributes = row; b"
]
controls = [
  "a = VisitNote.new; a.tap { |v| v.id }; a",
  "VisitNote.new.tap { |v| v.assign_attributes(row) }; VisitNote.new.tap { |v| v.id }",
  "b, _ = [VisitNote.new, VisitNote.new(row)]; b"
]
methods = []
rows = []
%w[created_at placed_at].each do |column|
  (forms + controls).each_with_index do |body, i|
    name = "read_#{column}_#{i}"
    methods << "  def self.#{name}(text)\n    row = JSON.parse(text)\n    #{body}.#{column}\n  end"
    rows << [name, nil, i < forms.size ? "5" : "nil", "AliasReader.#{name}"]
  end
end
SHOP = {
  "write" => {
    "app/models/visit_note.rb" => 'class VisitNote < ApplicationRecord; self.table_name = "orders"; end',
    "app/models/alias_reader.rb" => "class AliasReader\n#{methods.join("\n")}\nend\n"
  }
}.freeze
CASES = rows.freeze
