# frozen_string_literal: true

# The step can change the type of the elements yielded by an integer range.
def self.row(name, body)
  code = "class Ladder\n  def climb\n    #{body}\n    nil\n  end\nend\n"
  [name, code, "Ladder.new.climb", "::Ladder#climb"]
end

CASES = [
  row("fraction", "(1..2).step(0.5) { |x| return x if x > 1 }"),
  row("fraction on another line", "(1..2).step(0.5) do |x|\n      return x if x > 1\n    end"),
  row("local", "n = 0.5; (1..2).step(n) { |x| return x if x > 1 }"),
  row("rational", "(1..2).step(1r / 2) { |x| return x if x > 1 }"),
  row("rational endpoints", "(2r..8r).step(0.25r) { |x| return x if x > 2 }"),
  row("endless rational", "(4r..).%(1r/3) { |x| return x if x > 4 }"),
  row("endless float", "(1.0..).step(0.25) { |x| return x if x > 1 }"),
  row("endless mixed", "(4r..).%(0.5) { |x| return x if x > 4 }"),
  row("float with rational endpoints", "(2r..8r).step(0.5) { |x| return x if x > 2 }"),
  row("step with no block", "return (1..2).step(0.5).to_a[1]"),
  row("percent", "return ((1..2) % 0.5).to_a[1]"),
  row("percent with a block", "(1..2).%(0.5) { |x| return x if x > 1 }"),
  row("default", "(1..3).step { |x| return x }"),
  row("integer", "(1..3).step(2) { |x| return x }"),
  row("integer local", "n = 2; (1..3).step(n) { |x| return x }"),
  row("float range", "(1.0..2.0).step(0.5) { |x| return x }")
].freeze
