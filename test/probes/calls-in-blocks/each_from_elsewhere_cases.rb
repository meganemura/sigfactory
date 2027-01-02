# frozen_string_literal: true

# An `each` that no def or alias of a checked file writes: a macro's name sent
# to the class, a delegator, and a file that the check leaves out. Each takes
# the place of Ruby's own on a subclass, and keeps what the block ends with.
run = ->(name) { "class Q\n  def run(any)\n    rows = Array.new(1) { 1 }\n    any.#{name} { rows << 2 } if any.is_a?(Array)\n    rows.last\n  end\nend\n" }
plain = "class W < Array\n  def each\n    yield(1).push(\"s\")\n    self\n  end\nend\n"
sent = ->(line) { "class W < Array\n  def every\n    yield(1).push(\"s\")\n    self\n  end\n  #{line}\nend\n" }
delegated = "require \"forwardable\"\nclass W < Array\n  extend Forwardable\n  def_delegators :every, :each\n  def every = Enumerator.new { |out| out.yield(1).push(\"s\") }\nend\n"
CASES = [
  *%w[each each_with_index].flat_map do |name|
    [
      ["a send of alias_method, #{name}", sent.("send(:alias_method, :each, :every)") + run.(name), "Q.new.run(W.new([1]))", "Q#run"],
      ["a delegator, #{name}", delegated + run.(name), "Q.new.run(W.new([1]))", "Q#run"],
      ["a file that the check leaves out, #{name}", { "probe.rb" => run.(name), "w.rake" => plain }, "Q.new.run(W.new([1]))", "Q#run"]
    ]
  end,
  ["a send of define_method", "class W < Array\n  send(:define_method, :each) { |&block| block.call(1).push(\"s\"); self }\nend\n" + run.("each_with_index"), "Q.new.run(W.new([1]))", "Q#run"],
  ["control, a send of alias_method of another name", sent.("send(:alias_method, :all_of, :every)") + run.("each_with_index"), "Q.new.run([1])", "Q#run"],
  ["control, a file left out with no each", { "probe.rb" => run.("each"), "w.rake" => "class W < Array\nend\n" }, "Q.new.run([1])", "Q#run"]
].freeze
