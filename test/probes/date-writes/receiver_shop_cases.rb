# frozen_string_literal: true

# The constructor runs before the column read, even when both begin
# at the same offset or a parenthesis starts before the constructor.
methods = []
rows = []
%w[created_at placed_at].each do |column|
  ["VisitNote.new(JSON.parse(text))", "(VisitNote.new(JSON.parse(text)))", "((VisitNote.new(JSON.parse(text))))",
   "(record = VisitNote.new(JSON.parse(text)))", "(@record = VisitNote.new(JSON.parse(text)))",
   "(row = JSON.parse(text); VisitNote.new(row))", "(VisitNote.new(**JSON.parse(text)))",
   "(VisitNote.new(JSON.parse(text))).itself", "VisitNote.new(JSON.parse(text)).tap { |note| note.id }",
   "(note = VisitNote.new; note.assign_attributes(JSON.parse(text)); note)", "(VisitNote.new)"].each_with_index do |receiver, i|
    name = "read_#{column}_#{i}"
    methods << "  def self.#{name}(text)\n    #{receiver}.#{column}\n  end"
    rows << [name, nil, receiver == "(VisitNote.new)" ? "nil" : "5", "DayReader.#{name}"]
  end
end
SHOP = {
  "write" => {
    "app/models/visit_note.rb" => 'class VisitNote < ApplicationRecord; self.table_name = "orders"; end',
    "app/models/day_reader.rb" => "class DayReader\n#{methods.join("\n")}\nend\n"
  }
}.freeze
CASES = rows.freeze
