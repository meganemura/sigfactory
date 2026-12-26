# frozen_string_literal: true

# A list with no name is one branch of what a call changes. The names of the
# condition and of the other branch say nothing of it.
RECEIVERS = [
  "(rand > 2 ? [2] : [1])", "(rand > 2 ? list : [1])", "(x ? [1] : list)", "(x ? kept : [1])", "([3] || [1])", "(none || [1])", "(x && [1])", "begin; [1]; end", "(begin; raise \"a\"; rescue; [1]; end)",
  "(case rand when 1 then [2] else [1] end)", "(case x when list then [2] else [1] end)", "(case 1; in Integer then [1] end)", "(if x then [1] end)", "(unless x then kept else [1] end)", "(x ? (x ? [1] : list) : kept)",
  "(kept.size > 5 ? kept : [1])", "(kept.dup if x)", "(x ? { a: [1] } : {})[:a]", "(x ? [[1]] : []).first"
].freeze
CHANGES = [".push(got).last", " << got", ".unshift(got).first", ".insert(0, got).first", ".fill(got).first", ".concat([got]).last"].freeze
all = RECEIVERS.flat_map.with_index do |receiver, at|
  CHANGES.values_at(at % CHANGES.size, (at + 1) % CHANGES.size).map do |change|
    source = "class Q\n  def initialize(got) = @got = got\n  def got = @got\n  def go\n    kept = [1]\n    #{"kept.size\n    " unless receiver.include?("kept")}#{receiver}#{change}\n  end\n\n  private\n\n  def x = true\n  def none = nil\n  def list = [1]\nend\nQ.new(nil)\nQ.new(\"a\")\n"
    ["#{receiver}#{change}", source, "Q.new(\"a\").go", "Q#go"]
  end
end
right = "class Q\n  def go\n    (rand > 2 ? [2] : [1]).last\n  end\nend\n"
CASES = [*all, ["right: nothing is changed", right, "Q.new.go", "Q#go"]].freeze
