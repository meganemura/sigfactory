# frozen_string_literal: true

# An array whose element type arrives after the usual round limit must
# neither cut off a separate chain nor preserve a stale dependent result.
chain = ["class Chain", "  def step0 = 1"]
18.times { |i| chain << "  def step#{i + 1} = step#{i}" }
chain << "end"
body = ["class Other", "  def item0(value)", "    raise TypeError unless String === value", "    value", "  end"]
11.times { |i| body << "  def item#{i + 1}(value) = item#{i}(value)" }
body << "  def collect(value) = [item11(value)]" << "end"
program = (chain + body).join("\n")
dependent = program + "\nclass Reader\n  def read = Other.new.collect('ok').first\nend"
CASES = [
  ["independent result", program, "Chain.new.step18", "Chain#step18"],
  ["refined array", program, "Other.new.collect('ok')", "Other#collect"],
  ["dependent result", dependent, "Reader.new.read", "Reader#read"],
  ["unknown input", program.sub("    raise TypeError unless String === value", ""), "Other.new.collect(1)", "Other#collect"]
].freeze
