# frozen_string_literal: true

# Two variables that read each other, where the write of the second one tests the second one itself. A value that stands beside the
# read in the same write (`one ? @b : :x`) is lost with it. Found by random_cases.rb at SEED=4.
b = ->(id, body, run) { [id, "class Left#{id}\n#{body}  def seen = @a\nend\n", "one = Left#{id}.new; #{run}; one.seen", "Left#{id}@a"] }
S = "  def set = @a = \"s\"\n  def pick(one) = @a = (one ? @b : :x)\n"
CASES = [
 b.("D", "  def set = @a = \"s\"\n  def pick = @a = (@b ? @b : :x)\n  def keep = @b = (@a if @b)\n", "one.pick"),
 b.("J", "#{S}  def keep = @b = (@b && @a)\n", "one.pick(false)"),
 b.("M", "#{S}  def keep = @b = (@b ? @a : nil)\n  def start = @b = 1\n", "one.pick(false)"),
 b.("N", "#{S}  def keep = @b = (@b ? @a : 2)\n", "one.pick(false)"),
 b.("O", "#{S}  def keep = @b = @b&.to_s\n", "one.pick(false)"),
 b.("P", "#{S}  def keep = @b = @b\n", "one.pick(false)"),
 b.("Q", "#{S}  def keep = @b = @b.then { |x| x }\n", "one.pick(false)"),
 b.("R", "  def set = @a = \"s\"\n  def pick(one) = @a = (one ? later : :x)\n  def later = @b\n  def keep = @b = (@b && @a)\n", "one.pick(false)"),
 b.("T", "#{S}  def keep = @b = (@c && @a)\n  def more = @c = @b\n", "one.pick(false)"),
 b.("U", "  def set = @a = \"s\"\n  def pick(one) = @a = [one, @b].compact.empty? ? @b : 2\n  def keep = @b = (@b && @a)\n", "one.pick(false)"),
].freeze
