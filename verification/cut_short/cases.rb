# frozen_string_literal: true

# A body that a rescue cuts short: the local still holds what an earlier
# write of the body gave it, and the checkers join only the value before the
# body and the last write in it. Run it under bin/probe.
HEAD = "class Q\n  def bad = raise(\"a\")\n"
form = ->(name, body) { [name, "#{HEAD}  def get\n#{body}\n  end\nend\n", "Q.new.get"] }
CASES = [
  form.("a call of the app's raises", "x = nil\nbegin\nx = \"s\"\nbad\nx = 1\nrescue RuntimeError\nend\nx"),
  form.("a call of Ruby's raises", "x = nil\nbegin\nx = \"s\"\nInteger(\"q\")\nx = 1\nrescue ArgumentError\nend\nx"),
  form.("read in the rescue", "begin\nx = \"s\"\nbad\nx = 1\nrescue RuntimeError\nx\nend"),
  form.("no write before the body", "begin\nx = \"s\"\nbad\nx = 1\nrescue RuntimeError\nend\nx"),
  form.("a def with a rescue", "x = \"s\"\nbad\nx = 1\nrescue RuntimeError\nx"),
  form.("nil in between", "x = 1\nbegin\nx = nil\nbad\nx = 2\nrescue RuntimeError\nend\nx"),
  form.("a rescue modifier", "x = nil\n(x = \"s\"; bad; x = 1) rescue nil\nx"),
  form.("the last write raises", "x = nil\nbegin\nx = \"s\"\nx = bad ? 1 : 2\nrescue RuntimeError\nend\nx"),
  form.("an operator's write", "x = 1\nbegin\nx += 0.5\nbad\nx = 1\nrescue RuntimeError\nend\nx"),
  form.("in a branch of the body", "x = nil\nbegin\nif rand < 2\nx = \"s\"\nbad\nend\nx = 1\nrescue RuntimeError\nend\nx"),
  form.("handed to another method", "x = nil\nbegin\nx = \"s\"\nbad\nx = 1\nrescue RuntimeError\nend\nkept(x)\nend\nprivate def kept(y)\ny"),
  form.("control: one write in the body", "x = nil\nbegin\nx = 1\nbad\nrescue RuntimeError\nend\nx"),
  form.("control: one write that raises", "x = \"s\"\nbegin\nx = bad ? 1 : 2\nrescue RuntimeError\nend\nx"),
  form.("control: two writes of one type", "x = nil\nbegin\nx = 1\nbad\nx = 2\nrescue RuntimeError\nend\nx")
].freeze
