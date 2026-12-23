# A booted app of its own, since each case here can reach any macro of the
# app: methods that a macro of the app's own makes, which
# sigfactory reads as defs behind the call of the macro (WrittenOut). Each
# case gives such a method another body, or another value to read, by a way
# that the call does not show.
# [name, nil, run-time value, target]
MODEL = "ApplicationRecord\n  self.table_name = \"customers\"\n"
BLOCK = lambda do |macro, made|
  "  def self.#{macro}(field, kind:)\n    define_method(:#{made}) do\n      send(field)\n    end\n  end\n"
end
STRING = lambda do |macro|
  "  def self.#{macro}(name)\n    class_eval <<~CODE, __FILE__, __LINE__ + 1\n      def \#{name}\n        first_\#{name}\n      end\n    CODE\n  end\n"
end
READ = "  def words = \"a\"\n  def count = 1\n"
SHOP = { "write" => {
  "app/models/w3.rb" => "class W3 < #{MODEL}#{BLOCK.("w3_field", "shown3")}#{READ}  w3_field :words, kind: :text\n  def self.turn(name) = send(name, :count, kind: :text)\nend\n",
  "app/models/w6.rb" => "class W6 < #{MODEL}#{STRING.("w6_field")}  def first_label = \"a\"\n  w6_field :label\n  def self.turn(code) = class_eval(code)\nend\n"
} }.freeze
CASES = [
  ["W3 the macro runs again by a computed name", nil, "1", "W3#shown3"],
  ["W6 any code runs on the class", nil, "1", "W6#label"]
].freeze
