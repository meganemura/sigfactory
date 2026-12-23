# frozen_string_literal: true

# A call by a common name, as `x.none?`, on a value with no type. Each form
# gives the app an object whose body of the name gives another kind of value,
# though no line of the app shows it under that name. One booted shop a form
# (`ONLY` picks one, `NAMES=1` lists them).
# [name, code beside the reader, the reader's body, x at run time, value]
FORMS = [
  ["control: a list", "", "x.none?", "[1]", "false"],
  ["a body that calls a changed name", "class Crate\n  def zero? = 3\n  def none? = zero?\nend\n", "x.none?", "Crate.new", "3"],
  ["present? by any?", "class Crate\n  def any? = 3\n  def present? = any?\nend\n", "x.present?", "Crate.new", "3"],
  ["in? on no type", "class Crate\n  def include?(x) = [4, x].index(x)\nend\n", "x.in?(Crate.new)", "5", "1"],
  ["a bool by a name that may give nil", "class Crate\n  def empty? = (true if @made)\n  def none? = empty?\nend\n", "x.none?", "Crate.new", "nil"],
  ["delegate_missing_to with allow_nil, a question", "class Crate\n  attr_reader :owner\n  delegate_missing_to :owner, allow_nil: true\nend\n", "x.zero?", "Crate.new", "nil"],
  ["a setting nobody set, to_i", "", "Rails.configuration.x.page_size.to_i", "1", "nil"],
  ["a setting nobody set, positive?", "", "Rails.configuration.x.page_size.positive?", "1", "nil"],
  ["a setting nobody set, start_with?", "", "Rails.configuration.x.host.start_with?('a')", "1", "nil"],
  ["a node of a rich text", "", "ActionText::Content.new('<div><b>a</b></div>').fragment.source.children.first > 'b'", "1", "3"], # Nokogiri gives a NodeSet
  ["a method of String written again", "class String\n  def swapcase = 3\nend\nclass Crate\n  def to_s = 'a'.swapcase\nend\n", "x.to_s", "Crate.new", "3"],
  ["a body in a task file", "task", "x.blank?", "3", "3"],
  ["a body in a file an initializer loads", "vendor", "x.blank?", "3", "3"]
].freeze
if ENV["NAMES"]
  puts FORMS.map(&:first)
  exit
end
FORM = ENV["ONLY"] ? FORMS.find { _1[0] == ENV["ONLY"] } : FORMS.first
SHOP = { "write" => {
  "app/models/crate.rb" => FORM[1].start_with?("class String") ? "class Crate\n  def to_s = 'a'.swapcase\nend\n" : !FORM[1].start_with?("class") ? "class Crate\nend\n" : FORM[1],
  "config/initializers/crate.rb" => FORM[1].start_with?("class String") ? "class String\n  def swapcase = 3\nend\n" : FORM[1] == "vendor" ? "load Rails.root.join(\"vendor/own/number.rb\")\n" : "",
  "vendor/own/number.rb" => FORM[1] == "vendor" ? "class Integer\n  def blank? = self\nend\n" : "",
  "lib/tasks/number.rake" => FORM[1] == "task" ? "class Integer\n  def blank? = self\nend\n" : "",
  "app/models/crate_reader.rb" => "class CrateReader\n  def held(x) = #{FORM[2]}\nend\n"
} }.freeze
CASES = [[FORM[0], nil, FORM[4], "CrateReader#held"]].freeze
