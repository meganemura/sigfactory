# frozen_string_literal: true

# Two variables that read each other, where every write of the second one
# reads the second one itself, so no write ever types it. A write of the
# first that reads the second waits for good, and what stands beside the read
# in that write (`one ? @b : :x`) must not be lost with it.
b = ->(id, body, run) { [id, "class Left#{id}\n#{body}  def seen = @a\nend\n", "one = Left#{id}.new; #{run}; one.seen", "Left#{id}#seen"] }
S = "  def set = @a = \"s\"\n  def pick(one) = @a = (one ? @b : :x)\n"
CASES = [
  b.("Pair", "#{S}  def keep = @b = (@b ? @a : 2)\n", "one.pick(false)"),
  b.("Other", "#{S}  def keep = @b = (@b ? @a : 2)\n", "one.keep; one.pick(true)"),
  b.("Both", "#{S}  def keep = @b = (@b && @a)\n", "one.pick(false)"),
  b.("Last", "  def set = @a = \"s\"\n  def pick = @a = (@b ? @b : :x)\n  def keep = @b = (@a if @b)\n", "one.pick"),
  b.("Self", "#{S}  def keep = @b = @b\n", "one.pick(false)"),
  b.("Result", "  def set = @a = \"s\"\n  def pick(one) = @a = (one ? later : :x)\n  def later = @b\n  def keep = @b = (@b && @a)\n", "one.pick(false)"),
  b.("Three", "#{S}  def keep = @b = (@c && @a)\n  def more = @c = @b\n", "one.pick(false)"),
  b.("List", "  def set = @a = \"s\"\n  def pick(one) = @a = [one, @b].compact.empty? ? @b : 2\n  def keep = @b = (@b && @a)\n", "one.pick(false)"),
  # A write from outside the cycle types the second variable, so all of the
  # cycle has its type.
  b.("Started", "#{S}  def keep = @b = (@b ? @a : nil)\n  def start = @b = 1\n", "one.start; one.pick(true)"),
  # Nothing stands beside the reads.
  b.("Plain", "  def set = @a = \"s\"\n  def pick = @a = @b\n  def keep = @b = @a\n", "one.set; one.keep; one.pick")
].freeze
