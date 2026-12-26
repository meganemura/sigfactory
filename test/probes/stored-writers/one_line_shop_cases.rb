# frozen_string_literal: true

# A writer called twice on one line, once by a form of which the checkers say
# nothing, as `note &&= 1` and `note, _ = 1, 2`: the other call would give a
# type that this one breaks. Each attribute is read once more by its own
# reader, and olright is a control.
# [name, nil, run-time value, target]
LINES = {
  "oland" => ["box.oland = \"\"; box.oland &&= 1", "1"],
  "olor" => ["box.olor = nil; box.olor ||= 1", "1"],
  "olplus" => ["box.olplus = 1; box.olplus += 0.5", "1.5"],
  "olpair" => ["box.olpair = \"\"; box.olpair, _ = 1, 2", "1"],
  "olthree" => ["box.olthree = \"\"; box.olthree = \"b\"; box.olthree &&= 1", "1"],
  "olback" => ["box.olback, _ = 1, 2; box.olback = \"\"", "1"],
  "olloop" => ["box.olloop = \"\"; [1].each { |one| box.olloop &&= one }", "1"],
  "olright" => ["box.olright = \"\"; box.olright = \"b\"", "\"b\""]
}.freeze
SHOP = { "write" => {
  "app/models/ol_box.rb" => "class OlBox\n  attr_accessor #{LINES.keys.map { ":#{_1}" }.join(", ")}\n  def self.fill\n    box = new\n    #{LINES.values.map(&:first).join("\n    ")}\n    box\n  end\nend\n"
} }.freeze
CASES = LINES.map { |name, (line, value)| ["#{"right: " if name == "olright"}#{line}", nil, value, "OlBox##{name}"] }.freeze
