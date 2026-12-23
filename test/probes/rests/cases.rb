# [name, source, run-time expression, target]: the type written for the target must hold the value.
# The type of a rest is the union of what the calls pass, so it speaks of the
# list as it came. A body, or a caller that got the list, may put another
# value in it, and a call may fill it by a way that names no value.
BACK = {
  "control" => "list.max_by { |x| x.size }",
  "written again" => "list = [5]\nlist.max_by { |x| x.size }",
  "a push" => "list << 5\nlist.max_by { |x| x.size }",
  "a push through another name" => "(other = list) << 5\nlist.max_by { |x| x.size }",
  "a push on what each gives back" => "list.each { |x| x } << 5\nlist.max_by { |x| x.size }",
  "a push on what a branch gives back" => "(list.empty? ? [] : list) << 5\nlist.max_by { |x| x.size }",
  "a block writes it" => "[1].each { list = [5] }\nlist.max_by { |x| x.size }",
  "a multiple write" => "list, = [[5]]\nlist.max_by { |x| x.size }",
  "a pattern" => "[5] => list\nlist.max_by { |x| x.size }",
  "map!" => "list.map! { 5 }\nlist.max_by { |x| x.size }",
  "a binding" => "binding.local_variable_get(:list) << 5\nlist.max_by { |x| x.size }",
  "a string run as code" => "eval(\"list << 5\")\nlist.max_by { |x| x.size }",
  "handed to a method" => "fill(list)\nlist.max_by { |x| x.size }",
  "handed on by a splat" => "fill(*list)",
  "the parameter of the block is written" => "list.max_by { |x|\n  x = 5\n  x\n}",
  "a block takes a list apart" => "list.max_by { |x, y| y }",
  "the next of a block" => "list.max_by { |x|\n  next 5 if x\n  x\n}",
  "a yield ahead of the ask" => "list.each { |x| yield x if block_given? }\nlist.max_by { |x| x.size }",
  "itself of each" => "list.map(&:itself).push(5).max_by { |x| x.size }",
  "tapped" => "list.tap { |l| l << 5 }\nlist.max_by { |x| x.size }"
}.freeze
CASES = BACK.map do |name, body|
  [name, "class Q\n  def go = get(\"a\")\n  private\n  def fill(list) = list << 5\n  def get(*list)\n#{body.gsub(/^/, "    ")}\n  end\nend\n", "Q.new.go", "Q#get"]
end + [
  ["a splat", "class Q\n  def go = get(\"a\")\n  def all = get(*[5])\n  private def get(*list) = list.max_by { |x| x.size }\nend\n", "Q.new.all", "Q#get"],
  ["a keyword goes into the list", "class Q\n  def go = get(\"a\")\n  def all = get(\"a\", b: 5)\n  private def get(*list) = list.max_by { |x| x.size }\nend\n", "Q.new.all", "Q#get"],
  ["a call with fewer values than the required ones", "class Q\n  def go = get(1, \"a\", :b)\n  private def get(one, *list, last) = list.max_by { |x| x.size }\nend\n", "Q.new.go", "Q#get"],
  ["a list the caller changes", "class Q\n  def go = get(\"a\") << 5\n  def later = @later.call\n  private\n  def get(*list)\n    @later = -> { list.max_by { |x| x.size } }\n    list.each { |x| x }\n  end\nend\n", "q = Q.new; q.go; q.later", "Q#later"],
  ["a value that is a list", "class Q\n  def go = get([\"a\"])\n  private def get(*rows) = rows.map { |row| (row << 5).last }\nend\n", "Q.new.go", "Q#get"],
  ["a method below", "class Q\n  def go = get(\"a\")\n  private def get(*list) = list.max_by { |x| x.size }\nend\nclass R < Q\n  private def get(*list) = super(5)\nend\n", "R.new.go", "Q#get"],
  ["a bare super", "class Q\n  def go = get(\"a\")\n  private def get(*list) = list.max_by { |x| x.size }\nend\nclass R < Q\n  private def get(*list)\n    list = [5]\n    super\n  end\nend\n", "R.new.go", "Q#get"],
  ["map on Array is the app's", "class Array\n  def max_by = 5\nend\nclass Q\n  def go = get(\"a\")\n  private def get(*list) = list.max_by { |x| x.size }\nend\n", "Q.new.go", "Q#get"]
]
