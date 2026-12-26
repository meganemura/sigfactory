# In a booted app: writes that keep their place, and the ones that do not.
C = ->(n, more = "") { "class C#{n}\n#{more}  def initialize = @x#{n} = 1\n  def v#{n} = @x#{n}\nend\n" }
SHOP = { "write" => {
  "app/models/c40.rb" => C.(40), "app/models/o40.rb" => "class O40\n  def fill = tap { @x40 = \"s\" }\nend\n",
  "app/models/c41.rb" => C.(41), "app/models/o41.rb" => "class O41\n  def fill\n    [1, 2].map(&:to_s).each { |i| @x41 = i }\n  end\nend\n",
  "app/models/c42.rb" => C.(42), "app/models/o42.rb" => "class O42\n  def fill = around { @x42 = \"s\" }\n  def around = yield\nend\n",
  "app/models/c43.rb" => C.(43), "app/models/o43.rb" => "class O43\n  def fill\n    Order.all.to_a.each { |i| @x43 = i }\n  end\nend\n",
  "app/models/c44.rb" => C.(44), "app/models/o44.rb" => "class O44\n  def fill\n    Order.all.each { |i| @x44 = i }\n  end\nend\n",
  # a def on every object, whose block keeps its self
  "app/models/c45.rb" => C.(45), "app/models/m45.rb" => "module M45\n  def late45\n    [\"a\", \"b\"].map(&:to_s).each { |i| @x45 = i }\n  end\nend\n", "app/models/n45.rb" => "module N45\n  include M45\nend\n",
  "app/models/t45.rb" => "class T45\n  include N45\nend\n", "app/models/o45.rb" => "class O45\n  def arm = C45.include(N45)\nend\n",
  # plain write in a class statement that the boot did not run
  "app/models/c46.rb" => C.(46), "app/models/k46.rb" => "module K46\n  def late46 = @x46 = \"s\"\nend\n", "app/models/t46.rb" => "class T46\n  include K46\nend\n",
  "app/models/o46.rb" => "class O46\n  PR = proc { class ::C46; include K46; end }\nend\n",
  # a class made at boot, opened under a name by its first text only
  "app/models/c47.rb" => C.(47), "app/models/l47.rb" => "L47 = Class.new(C47)\n", "app/models/o47.rb" => "class O47\n  PR = proc { class ::L47; def late47 = @x47 = \"s\"; end }\nend\n",
} }.freeze
CASES = [
  ["KS40 control tap", nil, "1", "C40@x40"], ["KS41 control list", nil, "1", "C41@x41"], ["KS42 control yielder", nil, "1", "C42@x42"], ["KS43 control to_a", nil, "1", "C43@x43"], ["KS44 control relation", nil, "1", "C44@x44"],
  ["KS45 late transitive include with a kept block", nil, "\"s\"", "C45@x45"], ["KS46 late class statement, plain", nil, "\"s\"", "C46@x46"], ["KS47 late class statement of a subclass", nil, "\"s\"", "C47@x47"],
].freeze
