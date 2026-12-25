# frozen_string_literal: true

# `Tool.new(1)` counts for no class of the app when no text gives the
# constant one. Here a text does, in code that a string holds: then
# Box#held holds 1 beside what the app's own call gives. In the form of
# bin/probe.
BOX = "class Box\n  def initialize(held) = @held = held\n  def held = @held\nend\nclass Maker\n  def one = Box.new(\"a\")\n"
all = {
  "a class below" => "eval(\"class Tool < Box; end\")",
  "a write" => "eval(\"Tool = Box\")",
  "a write with no space" => "eval(\"Tool=Box\")",
  "a write in Object" => "eval(\"Object::Tool = Box\")",
  "an or write" => "eval(\"Tool ||= Box\")",
  "several targets" => "eval(\"Tool, Other = Box, 1\")",
  "several targets, the last" => "eval(\"Other, Tool = 1, Box\")",
  "several targets with a call" => "eval(\"$z, Tool = [1, Box]\")",
  "const_set" => "eval(\"Object.const_set(:Tool, Box)\")",
  "const_set of a string" => "eval(\"Object.const_set 'Tool', Box\")",
  "const_set by send" => "eval(\"Object.send(:const_set, :Tool, Box)\")",
  "a for" => "eval(\"for Tool in [Box] do end\")",
  "a class over lines" => "eval(<<~CODE)\n  class Tool <\n    Box\n  end\nCODE",
  "the name on the next line" => "eval(\"class\\nTool < Box; end\")",
  "a name filled in" => "[\"Tool\"].each { |name| eval(\"class \#{name} < Box; end\") }",
  "a word filled in" => "[\"class\"].each { |word| eval(\"\#{word} Tool < Box; end\") }",
  "a class filled in" => "[\"Box\"].each { |kind| eval(\"Tool = \#{kind}\") }",
  "the write filled in" => "[\"= Box\"].each { |kind| eval(\"Tool \#{kind}\") }",
  "added strings" => "eval(\"class \" + \"Tool < Box; end\")",
  "a format" => "eval(format(\"class %s < Box; end\", \"Tool\"))",
  "a list of words" => "eval(%w[class Tool < Box;end].join(\" \"))",
  "class_eval" => "Object.class_eval(\"Tool = Box\")",
  "const_missing in a string" => "eval(\"def Object.const_missing(_) = Box\")",
  "autoload in a string" => "File.write(\"/tmp/zz_tool.rb\", \"Tool = Box\")\neval(\"autoload :Tool, '/tmp/zz_tool.rb'\")",
  "a struct's name" => "Struct.new(\"Tool\")\nTool = Box",
  "a rescue" => "eval(\"begin; raise Box2; rescue => Tool; end\") if false\nTool = Box"
}
CASES = all.map do |name, code|
  [name, "#{BOX}  def other = Tool.new(1)\nend\n#{code}\n", "Maker.new.one; Maker.new.other.held", "Box#held"]
end + [["right, no text gives it", "#{BOX}  def other = Tool.new(1)\nend\n", "Maker.new.one.held", "Box#held"]]
