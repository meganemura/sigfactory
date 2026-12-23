# frozen_string_literal: true

# A block or a lambda that reads a local and runs after a write that follows
# it in the text. The checker reads its body with the type the local had
# before that write.
at = ->(body, more = "") { "class Q\n#{more}  def go\n#{body.gsub(/^/, "    ")}\n  end\nend\n" }
CASES = [
  ["a lambda", at.("x = 1\nrun = -> { x }\nx = \"a\"\nrun.call"), "Q.new.go", "Q#go"],
  ["a proc", at.("x = 1\nrun = proc { x }\nx = \"a\"\nrun.()"), "Q.new.go", "Q#go"],
  ["a kept block", at.("x = 1\nkeep { x }\nx = \"a\"\n@run.call", "  def keep(&run) = @run = run\n"), "Q.new.go", "Q#go"],
  ["a branch", at.("x = 1\nrun = -> { x }\nx = nil if x\nrun.call"), "Q.new.go", "Q#go"],
  ["a lambda in a lambda", at.("x = 1\nrun = -> { -> { x } }\nx = \"a\"\nrun.call.call"), "Q.new.go", "Q#go"],
  ["a parameter", "class Q\n  def go = said(1)\n  private def said(x)\n    run = -> { x }\n    x = \"a\"\n    run.call\n  end\nend\n", "Q.new.go", "Q#go"],
  ["control: one type", at.("x = 1\nrun = -> { x }\nx = 2\nrun.call"), "Q.new.go", "Q#go"],
  ["control: the write is first", at.("x = 1\nx = \"a\"\nrun = -> { x }\nrun.call"), "Q.new.go", "Q#go"]
].freeze
