# frozen_string_literal: true

# Plain projects, in the form of bin/probe.
#
# called_*: a local that a method calls clears a variable that the method tested before, by a way
# that no block of the texts shows. `called_right` is the control, `called_block` one it sees.
AFTER = lambda do |made, more = "", beside = ""|
  "#{beside}class Desk\n  def initialize = @name = nil\n\n  def fill = @name = \"a\"\n\n  def clear = @name = nil\n#{more}\n  def after\n    fill\n    hook = #{made}\n    return \"\" unless @name\n\n    hook.call\n    @name\n  end\nend\n"
end
CLEARER = "class Clearer\n  def initialize(desk) = @desk = desk\n\n  def call = @desk.clear\nend\n\n"
FORMS = {
  "called_right" => [AFTER.("-> { 1 }"), "Desk.new.after", "Desk#after"],
  "called_block" => [AFTER.("-> { @name = nil }"), "Desk.new.after", "Desk#after"],
  "called_object" => [AFTER.("Clearer.new(self)", "", CLEARER), "Desk.new.after", "Desk#after"],
  "called_self_as_local" => [AFTER.("(desk = self; -> { desk.clear })"), "Desk.new.after", "Desk#after"],
  "called_self_handed" => [AFTER.("-> { Clearer.new(self).call }", "", CLEARER), "Desk.new.after", "Desk#after"],
  "called_tap" => [AFTER.("tap { |desk| break -> { desk.clear } }"), "Desk.new.after", "Desk#after"],
  "called_block_elsewhere" => [AFTER.("Clear.of(self)", "", "module Clear\n  def self.of(desk) = -> { desk.clear }\nend\n\n"), "Desk.new.after", "Desk#after"],
  "called_symbol" => [AFTER.("(desk = self; :clear.to_proc.curry(1).then { |one| -> { one.call(desk) } })"), "Desk.new.after", "Desk#after"],
}.freeze
only = ENV["ONLY"].to_s.split(",")
CASES = FORMS.select { |name, _| only.empty? || only.include?(name) }.map { |name, (source, value, target)| [name, source, value, target] }.freeze
