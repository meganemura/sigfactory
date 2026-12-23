# frozen_string_literal: true

# A call that gives a tuple, as `Array(1)` and `divmod` do, makes a list like
# any other: what is put in later is not in the type the checker gave it.
CASES = [
  ["Array(1) map!", "class Q\n  def run(extra)\n    x = Array(1)\n    x.map! { extra }\n    x.last\n  end\nend\n", 'Q.new.run("s")', "Q#run"],
  ["Array(1) tap", "class Q\n  def run(extra)\n    x = Array(1)\n    x.tap { _1 << extra }\n    x.last\n  end\nend\n", 'Q.new.run("s")', "Q#run"],
  ["Array(1) push", "class Q\n  def run(extra)\n    x = Array(1)\n    x.push(extra)\n    x.last\n  end\nend\n", 'Q.new.run("s")', "Q#run"],
  ["divmod", "class Q\n  def run(extra)\n    x = 7.divmod(2)\n    x.map! { extra }\n    x.last\n  end\nend\n", 'Q.new.run("s")', "Q#run"],
  ["partition", "class Q\n  def run(extra)\n    x = \"a,b\".partition(\",\")\n    x[0] = extra\n    x.first\n  end\nend\n", 'Q.new.run(1)', "Q#run"],
  ["minmax", "class Q\n  def initialize(extra)\n    @x = [1, 2].minmax\n    @x.map! { extra }\n  end\n  def run = @x.first\nend\n", 'Q.new("s").run', "Q#run"],
  ["Array(1) alone", "class Q\n  def run = Array(1).last\nend\n", "Q.new.run", "Q#run"]
].freeze
