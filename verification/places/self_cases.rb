# frozen_string_literal: true

# The three methods that self_returns.rb finds, in code. For bin/probe.
ROWS = "class Rows < Array\n  def total = sum\nend\n"
CASES = [
  ["reject of a tuple", "class Q\n  def run = 7.5.divmod(2).reject { |x| x > 2 }.first\nend\n", "Q.new.run", "Q#run"],
  ["reject of a subclass", "#{ROWS}class Q\n  def run = Rows.new([1, 2]).reject { |x| x > 1 }\nend\n", "Q.new.run", "Q#run"],
  ["reject of a subclass, kept", "#{ROWS}class Q\n  def initialize = @rows = Rows.new([1, 2]).reject { |x| x > 1 }\n  def run = @rows\nend\n", "Q.new.run", "Q#run"],
  ["reject in a subclass", "class Rows < Array\n  def small = reject { |x| x > 1 }\nend\n", "Rows.new([1, 2]).small", "Rows#small"],
  ["unicode_normalize of a subclass", "class Name < String\n  def flat = unicode_normalize\nend\n", "Name.new(\"a\").flat", "Name#flat"],
  ["each_with_index of an enumerator", "class Q\n  def run = [1].each.each_with_index { |x, i| x + i }\nend\n", "Q.new.run", "Q#run"],
  ["control: select of a subclass", "#{ROWS}class Q\n  def run = Rows.new([1, 2]).select { |x| x > 1 }\nend\n", "Q.new.run", "Q#run"],
  ["control: reject! of a subclass", "#{ROWS}class Q\n  def run = Rows.new([1, 2]).tap { |all| all.reject! { |x| x > 1 } }\nend\n", "Q.new.run", "Q#run"],
].freeze
