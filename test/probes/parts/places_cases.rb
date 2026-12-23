# frozen_string_literal: true

# The checker gives each place of a tuple a type of its own and keeps it
# there after a call that moves or takes away an element, and it takes the
# first place for an index it does not know. The controls read alone.
def self.q(body, head = "def run") = "class Q\n  #{head}\n    a = 7.5.divmod(2)\n#{body.gsub(/^/, "    ")}\n  end\nend\n"

CASES = [
  ["reverse!", q("a.reverse!\na.first"), "Q.new.run", "Q#run"],
  ["shift", q("a.shift\na.first"), "Q.new.run", "Q#run"],
  ["shift with a safe call", q("a&.shift\na.first"), "Q.new.run", "Q#run"],
  ["clear", q("a.clear\na.first"), "Q.new.run", "Q#run"],
  ["sort! under another name", q("b = a\nb.sort! { 1 }\na.first"), "Q.new.run", "Q#run"],
  ["delete_if", q("a.delete_if { |x| x == 3 }\na.first"), "Q.new.run", "Q#run"],
  ["shift in a list of it", q("[a].each(&:shift)\na.first"), "Q.new.run", "Q#run"],
  ["shift in a block over a list of it", q("[a].each { |b| b.shift }\na.first"), "Q.new.run", "Q#run"],
  ["shift by a symbol", q(":shift.to_proc.call(a)\na.first"), "Q.new.run", "Q#run"],
  ["shift by a send", q("a.send(:shift)\na.first"), "Q.new.run", "Q#run"],
  ["shift by then", q("a.then(&:shift)\na.first"), "Q.new.run", "Q#run"],
  ["shift in a method of the class", "class Q\n  def cut(b) = b.shift\n  def run\n    a = 7.5.divmod(2)\n    cut(a)\n    a.first\n  end\nend\n", "Q.new.run", "Q#run"],
  ["shift in a method of another class", "class Cut\n  def of(b) = b.shift\nend\nclass Q\n  def run(cut)\n    a = 7.5.divmod(2)\n    cut.of(a)\n    a.first\n  end\nend\n", "Q.new.run(Cut.new)", "Q#run"],
  ["shift of an instance variable", "class Q\n  def initialize = @a = 7.5.divmod(2)\n  def cut = @a.shift\n  def run = @a.first\nend\n", "Q.new.tap(&:cut).run", "Q#run"],
  ["a chain", "class Q\n  def run = 7.5.divmod(2).reverse!.first\nend\n", "Q.new.run", "Q#run"],
  ["tap", "class Q\n  def run = 7.5.divmod(2).tap(&:shift).first\nend\n", "Q.new.run", "Q#run"],
  ["the list after a shift", q("a.shift\na"), "Q.new.run", "Q#run"],
  ["a store in what a block gives back", q("b = Hash.new.fetch(:key) { a }\nb.public_send(:fill, :changed)\na[0]"), "Q.new.run", "Q#run"],
  ["a store in what a lambda gives back", q("b = [].find(-> { a })\nb.public_send(:fill, :changed)\na[0]"), "Q.new.run", "Q#run"],
  ["an unknown index", q("a[i]", "def run(i)"), "Q.new.run(1)", "Q#run"],
  ["an unknown index of fetch", q("a.fetch(i)", "def run(i)"), "Q.new.run(1)", "Q#run"],
  ["an unknown index kept in a local", q("b = a.at(i)\nb", "def run(i)"), "Q.new.run(1)", "Q#run"],
  ["control: first", q("a.first"), "Q.new.run", "Q#run"],
  ["control: a read by an index", q("a.size\na[1]"), "Q.new.run", "Q#run"],
  ["control: each", q("a.each { |x| x.to_s }\na[0]"), "Q.new.run", "Q#run"]
].freeze
