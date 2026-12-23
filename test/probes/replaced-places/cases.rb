# frozen_string_literal: true

# The checkers answer a read of a tuple or a record from its places and name
# no declaration of Array or Hash for it, so a definition of the project that
# stands in place of `Array#first` has to be found by the name. The last rows
# change nothing and keep their type.
PATCHED = "class Array\n  alias_method :kept_first, :first\n  def first(*) = :patched\n  def [](*) = :patched\nend\n"
CASES = [
  ["first of a tuple", "class Q\n  def run = 7.divmod(2).first\nend\n#{PATCHED}", "Q.new.run", "Q#run"],
  ["first of a tuple in a local", "class Q\n  def run\n    pair = 7.divmod(2)\n    pair.first\n  end\nend\n#{PATCHED}", "Q.new.run", "Q#run"],
  ["[] of a tuple", "class Q\n  def run = 7.divmod(2)[0]\nend\n#{PATCHED}", "Q.new.run", "Q#run"],
  ["[] of a tuple that may be nil", "class Q\n  def initialize(n) = @n = n\n  def run\n    pair = 7.divmod(2) if @n\n    pair&.[](0)\n  end\nend\n#{PATCHED}", "Q.new(1).run", "Q#run"],
  ["first by a module put in front of Array", "module First\n  def first(*) = :patched\nend\nArray.prepend(First)\nclass Q\n  def run = 7.divmod(2).first\nend\n", "Q.new.run", "Q#run"],
  ["last by define_method", "class Q\n  def run = 7.divmod(2).last\nend\nArray.define_method(:last) { |*| :patched }\n", "Q.new.run", "Q#run"],
  ["first of a tuple, nothing replaced", "class Q\n  def run = 7.divmod(2).first\nend\n", "Q.new.run", "Q#run"],
  ["first of a tuple, a method of another class", "class Q\n  def run = 7.divmod(2).first\nend\nclass Row\n  def first = :row\nend\n", "Q.new.run", "Q#run"],
  ["last of a tuple, first replaced", "class Q\n  def run = 7.divmod(2).last\nend\nclass Array\n  def first(*) = :patched\nend\n", "Q.new.run", "Q#run"]
].freeze
