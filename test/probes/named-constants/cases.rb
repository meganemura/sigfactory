# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A `new` on a constant with no type may be a call of the app's class only where
# the app gives the constant that class.
BOX = "class Box\n  def initialize(held) = @held = held\n  def held = @held\nend\nclass Maker\n  def make = Box.new(\"a\")\n"
KEPT = "Maker.new.make.held"
OTHER = "Maker.new.other.held"
CASES = [
  ["NC1 a class of a gem with no signature", "#{BOX}  def other = Gone::Tool.new(1)\nend\n", KEPT, "Box#held"],
  ["NC2 a constant that a computed value fills", "#{BOX}  def other = Tool.new(1)\nend\nTool = [Box].sample\n", OTHER, "Box#held"],
  ["NC3 const_set", "#{BOX}  def other = Tool.new(1)\nend\nObject.const_set(:Tool, Box)\n", OTHER, "Box#held"],
  ["NC4 const_set by a computed name", "#{BOX}  def other = Tool.new(1)\nend\nObject.const_set([\"To\", \"ol\"].join, Box)\n", OTHER, "Box#held"],
  ["NC5 const_missing", "#{BOX}  def other = Tool.new(1)\nend\nclass Maker\n  def self.const_missing(name) = Box\nend\n", OTHER, "Box#held"],
  ["NC6 a multiple write", "#{BOX}  def other = Tool.new(1)\nend\nTool, Rest = [Box, 1]\n", OTHER, "Box#held"],
  ["NC7 a class below, in a namespace", "#{BOX}  def other = Kit::Tool.new(1)\nend\nKit = Module.new\nclass Kit::Tool < Box\nend\n", OTHER, "Box#held"],
  ["NC8 a class below, in a string", "#{BOX}  def other = Tool.new(1)\nend\neval(\"class Tool < Box; end\")\n", OTHER, "Box#held"],
  ["NC9 a constant written with a path", "#{BOX}  def other = Kit::Tool.new(1)\nend\nKit = Module.new\nKit::Tool = [Box].sample\n", OTHER, "Box#held"],
  ["NC10 two on one line", "#{BOX}  def other = Gone::Tool.then { nil } || Part.new(1)\nend\nmodule Gone\n  Tool = nil\nend\nPart = [Box].sample\n", OTHER, "Box#held"],
  ["NC11 a computed call of const_set", "#{BOX}  def other = Tool.new(1)\nend\nObject.public_send([\"const\", \"_set\"].join, :Tool, Box)\n", OTHER, "Box#held"],
  ["NC12 a constant of an included module", "#{BOX}  include Module.new { const_set(:Tool, Box) }\n  def other = Tool.new(1)\nend\n", OTHER, "Box#held"],
  ["NC13 a loop writes it", "#{BOX}  def other = Tool.new(1)\nend\nfor Tool in [Box] do end\n", OTHER, "Box#held"],
  ["NC14 the name on the next line", "#{BOX}  def other\n    Tool\n      .new(1)\n  end\nend\nTool = [Box].sample\n", OTHER, "Box#held"],
  ["NC15 an old name of Active Support", "#{BOX}  def other = Tool.new(1)\nend\nmodule DeprecatedConstantAccessor\n  def old(from) = singleton_class.define_method([\"const\", \"missing\"].join(\"_\")) { |_| from }\nend\nMaker.extend(DeprecatedConstantAccessor)\nMaker.old(Box)\n", OTHER, "Box#held"]
].freeze
