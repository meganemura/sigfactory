# frozen_string_literal: true

# A store gives the list back, so a block that ends with one hands the list to
# whoever runs the block. Ruby's own iterators drop it; other code may not.
CASES = [
  ["each", "class Q\n  def run\n    rows = Array.new(1) { 1 }\n    [1].each { rows << 2 }\n    rows.last\n  end\nend\n", "Q.new.run", "Q#run"],
  ["times", "class Q\n  def run\n    rows = Array.new(1) { 1 }\n    2.times { rows << 2 }\n    rows.last\n  end\nend\n", "Q.new.run", "Q#run"],
  ["map", "class Q\n  def run\n    rows = Array.new(1) { 1 }\n    [1].map { rows << 2 }.each { _1 << \"s\" }\n    rows.last\n  end\nend\n", "Q.new.run", "Q#run"],
  ["each of map", "class Q\n  def run\n    rows = Array.new(1) { 1 }\n    [1].map.each { rows << 2 }.first << \"s\"\n    rows.last\n  end\nend\n", "Q.new.run", "Q#run"],
  ["an each of the code", "class W\n  def each = (yield(1) << \"s\")\nend\nclass Q\n  def run\n    rows = Array.new(1) { 1 }\n    W.new.each { rows << 2 }\n    rows.last\n  end\nend\n", "Q.new.run", "Q#run"],
  ["an each of a list's own class", "class W < Array\n  def each = (yield(1) << \"s\")\nend\nclass Q\n  def run\n    rows = Array.new(1) { 1 }\n    W.new([1]).each { rows << 2 }\n    rows.last\n  end\nend\n", "Q.new.run", "Q#run"],
  ["an each that takes the place of Ruby's", "class Array\n  def each = (yield(1).push(\"s\"))\nend\nclass Q\n  def run\n    rows = Array.new(1) { 1 }\n    [1].each { rows << 2 }\n    rows.last\n  end\nend\n", "Q.new.run", "Q#run"],
  ["an each of any object", "class Q\n  def run(any)\n    rows = Array.new(1) { 1 }\n    any.each { rows << 2 }\n    rows.last\n  end\nend\n", "o = Object.new; def o.each = (yield << \"s\"); Q.new.run(o)", "Q#run"]
].freeze
