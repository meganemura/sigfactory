# A value handed to a changed collection, or to a call beside it, and then
# changed through the collection while the def still reads it by its name.
box = ->(body) { "class Box\n  def initialize; @xs = []; @ys = [1]; end\n#{body.gsub(/^/, "  ")}\nend\n" }
go = ->(name, body, expr: "Box.new.go", target: "Box#go") { [name, box.(body), expr, target] }
CASES = [
  go.("a local, changed as an element", "def go\n  row = [1]\n  @xs << row\n  @xs.first.unshift(\"s\")\n  row.first\nend"),
  go.("a parameter, changed as an element", "def go = add([1])\nprivate def add(row)\n  @xs << row\n  @xs.first.unshift(\"s\")\n  row.first\nend"),
  go.("a parameter, changed under a local of the element", "def go = add([1])\nprivate def add(row)\n  @xs << row\n  last = @xs.last\n  last.unshift(\"s\")\n  row.first\nend"),
  go.("a parameter, changed in a walk", "def go = add([1])\nprivate def add(row)\n  @xs << row\n  @xs.each { |x| x.unshift(\"s\") }\n  row.first\nend"),
  go.("a parameter, changed by a splat of the element", "def go = add([1])\nprivate def add(row)\n  @xs << row\n  @xs.first[0] = \"s\"\n  row.first\nend"),
  go.("a parameter, changed by another method", "def go = add([1])\ndef spoil = @xs.first.unshift(\"s\")\nprivate def add(row)\n  @xs << row\n  spoil\n  row.first\nend"),
  go.("a variable, changed by another method", "def spoil = @xs.first.unshift(\"s\")\ndef go\n  @xs << @ys\n  spoil\n  @ys.first\nend"),
  go.("an element kept in a variable", "def go = add([1])\nprivate def add(row)\n  @xs << row\n  @last = @xs.last\n  @last.unshift(\"s\")\n  row.first\nend"),
  go.("a hash's value", "def go = add([1])\nprivate def add(row)\n  all = {}\n  all[:a] = row\n  all[:a].unshift(\"s\")\n  row.first\nend"),
  go.("an operator write on an element", "def go = add([1])\nprivate def add(row)\n  @xs << row\n  @xs.first[0] ||= 2\n  @xs.last[0] = \"s\"\n  row.first\nend"),
  go.("control: a value that nothing changes", "def go = add([1])\nprivate def add(row)\n  @xs << row.first.to_s\n  @xs.count\nend")
].freeze
