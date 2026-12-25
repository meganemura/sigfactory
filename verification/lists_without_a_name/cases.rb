# frozen_string_literal: true

# A list or a hash that no variable holds is changed where it is made, and
# the changed value leaves the def. The guard of changed lists follows
# names, so a change with no name must hold the def by itself. `got` takes
# nil and a String, and the reader of it is there so that its type is known.
# In the form of bin/probe. PART (0, 1, 2) takes a third of the forms.
MAKERS = {
  "a literal" => "[1]",
  "a copy" => "ONE.dup",
  "a method's list" => "list",
  "a method's own list" => "self.list",
  "a list in a hash" => "{ a: [1] }[:a]",
  "a list that fetch gives" => "{ a: [1] }.fetch(:a)",
  "either of two" => "(rand > 2 ? [2] : [1])",
  "a mapped list" => "[1].map { |one| one }",
  "a list of a range" => "(1..1).to_a",
  "an added list" => "([] + [1])"
}.freeze
CHANGES = {
  "push" => ".push(got).last",
  "<<" => ".<<(got).last",
  "append" => ".append(got)",
  "unshift" => ".unshift(got).first",
  "insert" => ".insert(0, got).first",
  "fill" => ".fill(got).first",
  "concat" => ".concat([got]).last",
  "replace" => ".replace([got]).first",
  "map!" => ".map! { got }.first",
  "tap" => ".tap { |all| all << got }.last",
  "then" => ".then { |all| all << got }.last",
  "push by a splat" => ".push(*[got]).last",
  "push by a safe call" => "&.push(got)&.last",
  "push by a sent name" => ".public_send(:push, got).last",
  "shift of a pair" => ".zip([\"a\"]).first.reverse!.first",
  "each_with_object" => ".each_with_object([1]) { |_, all| all << got }.last"
}.freeze
HASHES = {
  "store" => "{ a: 1 }.store(:b, got)",
  "[]=, handed out" => "{ a: 1 }.tap { |all| all[:a] = got }[:a]",
  "merge!" => "{ a: 1 }.merge!(a: got)[:a]",
  "update" => "{ a: 1 }.update(a: got).values.first",
  "transform_values!" => "{ a: 1 }.transform_values! { got }[:a]",
  "replace" => "{ a: 1 }.replace(a: got)[:a]",
  "each_with_object" => "[1].each_with_object({ a: 1 }) { |_, all| all[:a] = got }[:a]"
}.freeze
OUTS = {
  "ends" => ->(value) { "def run = #{value}" },
  "a return" => ->(value) { "def run\n    return #{value} if rand < 2\n\n    1\n  end" },
  "a local" => ->(value) { "def run\n    held = #{value}\n    held\n  end" },
  "a variable" => ->(value) { "def run\n    @held = #{value}\n    @held\n  end" },
  "a string beside" => ->(value) { "def run = [#{value}, 1].first" }
}.freeze
whole = lambda do |body|
  "class Q\n  ONE = [1].freeze\n  def initialize(got) = @got = got\n  def got = @got\n  def list = [1]\n  #{body}\nend\nQ.new(nil)\nQ.new(\"a\")\n"
end
all = MAKERS.flat_map do |made, list|
  CHANGES.map.with_index do |(name, change), at|
    out, form = OUTS.to_a[(at + made.size) % OUTS.size]
    ["#{made}, #{name}, #{out}", whole.(form.("#{list}#{change}")), "Q.new(\"a\").run", "Q#run"]
  end
end
all += HASHES.flat_map { |name, value| OUTS.map { |out, form| ["a hash, #{name}, #{out}", whole.(form.(value)), "Q.new(\"a\").run", "Q#run"] } }
all += [
  ["right, a new list", whole.("def run = [1].map { |one| one + 1 }.first"), "Q.new(\"a\").run", "Q#run"],
  ["right, an added list", whole.("def run = ([1] + [2]).first"), "Q.new(\"a\").run", "Q#run"],
  ["right, a list changed beside", whole.("def run\n    [1].push(got)\n    7\n  end"), "Q.new(\"a\").run", "Q#run"]
]
CASES = (part = ENV["PART"]) ? all.select.with_index { |_, at| at % 3 == part.to_i } : all
