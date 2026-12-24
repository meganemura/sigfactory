# frozen_string_literal: true

# Plain projects, in the form of bin/probe.
#
# called_*: a local that a method calls clears a variable that the method tested before, by a way
# that no block of the texts shows. `called_right` is the control, `called_block` one it sees.
# keys_*: a parameter that a hash keeps as a key, and a line that gives it back.
AFTER = lambda do |made, more = "", beside = ""|
  "#{beside}class Desk\n  def initialize = @name = nil\n\n  def fill = @name = \"a\"\n\n  def clear = @name = nil\n#{more}\n  def after\n    fill\n    hook = #{made}\n    return \"\" unless @name\n\n    hook.call\n    @name\n  end\nend\n"
end
KEEPS = ->(more, beside) { "class Cart\n#{more}  def initialize = @rates = {}\n\n  def rate(key) = @rates[key] ||= 1\nend\n#{beside}" }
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
  "keys_right" => [KEEPS.("", "Cart.new.rate(:a)\n"), ":a", "Cart#rate(key)"],
  "keys_given" => [KEEPS.("", "class Cart\n  def names = @rates.keys.map(&:name)\nend\nCart.new.rate(:a)\n"), ":a", "Cart#rate(key)"],
  "keys_reader" => [KEEPS.("  attr_reader :rates\n\n", "class Page\n  def names(cart = Cart.new) = cart.rates.keys.map(&:name)\nend\nCart.new.rate(:a)\n"), ":a", "Cart#rate(key)"],
  "keys_by_name" => [KEEPS.("", "class Page\n  def names(cart = Cart.new) = cart.instance_variable_get(:@rates).keys.map(&:name)\nend\nCart.new.rate(:a)\n"), ":a", "Cart#rate(key)"]
}.freeze
only = ENV["ONLY"].to_s.split(",")
CASES = FORMS.select { |name, _| only.empty? || only.include?(name) }.map { |name, (source, value, target)| [name, source, value, target] }.freeze
