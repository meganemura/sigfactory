# A booted app: methods that a macro of the app's own makes, which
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
  "app/models/w0.rb" => "class W0 < #{MODEL}#{BLOCK.("w0_field", "shown0")}#{READ}  w0_field :words, kind: :text\nend\n",
  "app/models/w1.rb" => "class W1 < #{MODEL}#{STRING.("w1_field")}  def first_label = \"a\"\n  w1_field :label\nend\n",
  "app/models/w2.rb" => "class W2 < #{MODEL}#{BLOCK.("w2_field", "shown2")}#{READ}  w2_field :words, kind: :text\n  def self.turn = w2_field(:count, kind: :text)\nend\n",
  "app/models/w4.rb" => "class W4 < #{MODEL}#{BLOCK.("w4_field", "shown4")}#{READ}  w4_field :words, kind: :text\n  def use = shown4\nend\n",
  "app/models/w4_small.rb" => "class W4Small < W4\n  w4_field :count, kind: :text\nend\n",
  "app/models/w5.rb" => "class W5 < #{MODEL}  def self.w5_field(field, kind:)\n    field = :count if field == :words\n    define_method(:shown5) do\n      send(field)\n    end\n  end\n#{READ}  w5_field :words, kind: :text\nend\n",
  "app/models/w7.rb" => "class W7 < #{MODEL}#{BLOCK.("w7_field", "shown7")}#{READ}  w7_field :words, kind: :text\n  def self.turn = define_method(:shown7) { 1 }\nend\n",
  "app/models/w8.rb" => "class W8 < #{MODEL}#{BLOCK.("w8_field", "shown8")}#{READ}  w8_field :words, kind: :text\n  def self.inherited(below)\n    super\n    below.w8_field(:count, kind: :text)\n  end\n  def use = shown8\nend\n",
  "app/models/w8_small.rb" => "class W8Small < W8\nend\n",
  "app/models/w9.rb" => "module W9Kind\n  SIZE = 1\n  def w9_field(field, kind:)\n    define_method(:shown9) do\n      SIZE\n    end\n  end\nend\nclass W9 < #{MODEL}  extend W9Kind\n  SIZE = \"a\"\n  w9_field :words, kind: :text\nend\n",
  "app/models/w10.rb" => "class W10 < #{MODEL}#{BLOCK.("w10_field", "shown10")}#{READ}  w10_field :words, kind: :text\n  w10_field :count, kind: :text\nend\n",
  "app/models/w11.rb" => "class W11 < #{MODEL}#{BLOCK.("w11_field", "shown11")}#{READ}  w11_field :words, kind: :text\n  def words = 2\nend\n",
  "app/models/w12.rb" => "class W12 < #{MODEL}#{BLOCK.("w12_field", "shown12")}#{READ}  w12_field :words, kind: :text\n  def self.turn = alias_method(:words, :count)\nend\n",
  "app/models/w13.rb" => "class W13 < #{MODEL}  def self.w13_field(field, kind:)\n    define_method(:shown13) do\n      field = :count if field == :words\n      send(field)\n    end\n  end\n#{READ}  w13_field :words, kind: :text\nend\n"
} }.freeze
CASES = [
  ["W0 a block with a symbol sent", nil, "\"a\"", "W0#shown0"],
  ["W1 a string with a symbol in it", nil, "\"a\"", "W1#label"],
  ["W2 the macro runs again later", nil, "1", "W2#shown2"],
  ["W4 a class below runs the macro too", nil, "1", "W4#use"],
  ["W5 the macro writes its parameter", nil, "1", "W5#shown5"],
  ["W7 define_method replaces it", nil, "1", "W7#shown7"],
  ["W8 a hook runs the macro on a class below", nil, "1", "W8#use"],
  ["W9 a constant of the macro's own module", nil, "1", "W9#shown9"],
  ["W10 the macro runs twice", nil, "1", "W10#shown10"],
  ["W11 a later def of the method that is sent", nil, "2", "W11#shown11"],
  ["W12 an alias over the method that is sent", nil, "1", "W12#shown12"],
  ["W13 the block writes the parameter", nil, "1", "W13#shown13"]
].freeze
