# frozen_string_literal: true

# A string that a class body runs as code reads as a block (StringBodies), but
# the checker still reads a string: what the code in it calls counts as in a
# file that the check leaves out. The app's plain text gives only strings to
# the methods here, and the string gives 1.
run = ->(code) { "  %i[one two].each do |field|\n    class_eval <<~CODE, __FILE__, __LINE__ + 1\n#{code.lines.map { "      #{_1}" }.join}      def packnote\n        \"\#{field}\"\n      end\n    CODE\n  end\n" }
FILES = {
  "app/models/pack.rb" => <<~RUBY,
    class Pack
      def self.kept = new.tap { |pack| [pack.packmark("a"), pack.packline("a"), pack.packleft("a")] }
      def packmark(given) = given.to_s
      def packline(given) = given.to_s
      def packleft(given) = given.to_s
    #{run.("def packed\n  packline(1)\nend\n")}
    end
  RUBY
  "app/models/pack_kind.rb" => "class PackKind\n  def self.kept = new(\"a\")\n  def initialize(given) = @given = given\nend\n",
  "app/models/pack_form.rb" => "class PackForm\n#{run.("def form_x(pack)\n  pack.packmark(1)\n  PackKind.new(1)\nend\n")}end\n"
}.freeze
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => FILES }.freeze
CASES = [
  ["a fixed def of the string calls it on a value", nil, "1", "Pack#packmark(given)"],
  ["a fixed def of the string calls it on self", nil, "1", "Pack#packline(given)"],
  ["a fixed def of the string builds one", nil, "1", "PackKind#initialize(given)"],
  ["no string calls it", nil, "\"a\"", "Pack#packleft(given)"]
].freeze
