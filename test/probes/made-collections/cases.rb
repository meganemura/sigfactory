# A list or a hash that a call made, or that has a second name, gets an
# element of another type later: the type the call gave no longer holds it.
# The controls add an element of the same type, or none.
box = ->(body, after = "") { "class Box\n#{body.gsub(/^/, "  ")}\nend\n#{after}" }
go = ->(name, body, expr: "Box.new.go", target: "Box#go", after: "") { [name, box.(body, after), expr, target] }
made = "row = [1, 2].map { |x| x + 1 }"
CASES = [
  go.("second name: a pattern", "def go\n  row = [1]\n  row => same\n  same.unshift(\"s\")\n  row.first\nend"),
  go.("second name: case in", "def go\n  row = [1]\n  case row\n  in Array => same then same.unshift(\"s\")\n  end\n  row.first\nend"),
  go.("second name: a list of one taken apart", "def go\n  row = [1]\n  same, = [row]\n  same.unshift(\"s\")\n  row.first\nend"),
  go.("second name: a rest of a pattern", "def go\n  row = [1]\n  { a: row } => { a: same }\n  same.unshift(\"s\")\n  row.first\nend"),
  go.("made by a call: stored in by a method of the class", "def take(r) = r.unshift(\"s\")\ndef go\n  #{made}\n  take(row)\n  row.first\nend"),
  go.("made by a call: stored in by another class", "def go(h)\n  #{made}\n  h.take(row)\n  row.first\nend", expr: "Box.new.go(Hand.new)", after: "class Hand\n  def take(r) = r.unshift(\"s\")\nend\n"),
  go.("made by a call: under a second local", "def go\n  #{made}\n  same = row\n  same.unshift(\"s\")\n  row.first\nend"),
  go.("made by a call: in the def itself", "def go\n  #{made}\n  row.unshift(\"s\")\n  row.first\nend"),
  go.("made by a call: kept in a variable, stored in by another method", "def spoil = @row.unshift(\"s\")\ndef go\n  @row = [1, 2].map { |x| x + 1 }\n  spoil\n  @row.first\nend"),
  go.("made by a call: a total row put in front", "def go\n  row = [1, 2].map { |x| x + 1 }\n  row.unshift(\"Total\")\n  row\nend"),
  go.("made by a call: split, and a number added", "def go\n  row = \"a,b\".split(\",\")\n  row << 5\n  row.last\nend"),
  go.("made by a call: split, and an untyped value added", "def go(extra)\n  row = \"a,b\".split(\",\")\n  row << extra\n  row.last\nend", expr: "Box.new.go(5)"),
  go.("made by a call: a hash of group_by", "def go\n  h = %w[a b].group_by { |x| x.size }\n  h[1] = 5\n  h[1]\nend"),
  go.("made by a call: a list with an untyped value, returned", "def go(extra)\n  row = \"a,b\".split(\",\")\n  row << extra\n  row\nend", expr: "Box.new.go(5)"),
  go.("made by a call: every, a wider list", "def go(on)\n  row = \"a,b\".split(\",\")\n  wide = on ? row : [1]\n  wide << 5\n  row.last\nend", expr: "Box.new.go(true)"),
  go.("control: a String added to a list of String", "def go\n  row = \"a,b\".split(\",\")\n  row << \"c\"\n  row.last\nend"),
  go.("a literal: stored in by a method of the class", "def take(r) = r.unshift(\"s\")\ndef go\n  row = [1]\n  take(row)\n  row.first\nend"),
  go.("a literal: stored in by another class", "def go(h)\n  row = [1]\n  h.take(row)\n  row.first\nend", expr: "Box.new.go(Hand.new)", after: "class Hand\n  def take(r) = r.unshift(\"s\")\nend\n"),
  go.("control: a list that nothing stores in", "def go\n  #{made}\n  row.first\nend")
].freeze
