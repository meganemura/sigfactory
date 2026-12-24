# [name, source, run-time expression, target]: arms of which each is untyped
# where another is not. A caller hands `free` a value the checker does not know.
J = ->(rest) { "require \"json\"\nclass Q\n  def free = JSON.parse(\"[\\\"k\\\"]\").first\n#{rest.gsub(/^/, "  ")}\nend\n" }
ARMS = "def one = { a: free, b: \"s\" }\ndef two = { a: 1, b: free }\n"
CASES = [
  ["RJ1 two records", J.("#{ARMS}def get(c = true) = c ? one : two"), "Q.new.get", "Q#get"],
  ["RJ2 the other arm", J.("#{ARMS}def get(c = false) = c ? one : two"), "Q.new.get", "Q#get"],
  ["RJ3 a key of the join", J.("#{ARMS}def get(c = true) = (c ? one : two)[:a]"), "Q.new.get", "Q#get"],
  ["RJ4 the other key", J.("#{ARMS}def get(c = false) = (c ? one : two)[:b]"), "Q.new.get", "Q#get"],
  ["RJ5 fetch", J.("#{ARMS}def get(c = false) = (c ? one : two).fetch(:b)"), "Q.new.get", "Q#get"],
  ["RJ6 its values", J.("#{ARMS}def get(c = false) = (c ? one : two).values"), "Q.new.get", "Q#get"],
  ["RJ7 the value of a pair", J.("#{ARMS}def get(c = false) = (c ? one : two).map { |_, v| v }.last"), "Q.new.get", "Q#get"],
  ["RJ8 a list of both", J.("#{ARMS}def get = [one, two].map { |each| each[:a] }"), "Q.new.get", "Q#get"],
  ["RJ9 the first of a list", J.("#{ARMS}def get = [one, two].first"), "Q.new.get", "Q#get"],
  ["RJ10 a local", J.("#{ARMS}def get(c = false)\n  y = c ? one : two\n  y[:b]\nend"), "Q.new.get", "Q#get"],
  ["RJ11 a hash and a record", J.("def one = { \"a\" => 1, \"b\" => \"s\" }.transform_keys(&:to_sym)\ndef two = { a: free, b: \"s\" }\ndef get(c = false) = c ? one : two"), "Q.new.get", "Q#get"],
  ["RJ12 a key of a hash or a record", J.("def one = { \"a\" => 1, \"b\" => \"s\" }.transform_keys(&:to_sym)\ndef two = { a: free, b: \"s\" }\ndef get(c = false) = (c ? one : two)[:a]"), "Q.new.get", "Q#get"],
  ["RJ13 three arms", J.("#{ARMS}def three = { a: nil, b: nil }\ndef get(c = 3)\n  case c\n  when 1 then one\n  when 2 then two\n  else three\n  end\nend"), "Q.new.get", "Q#get"],
  ["RJ14 a key of three arms", J.("#{ARMS}def three = { a: nil, b: :kept }\ndef get(c = 3)\n  x = case c\n  when 1 then one\n  when 2 then two\n  else three\n  end\n  x[:b]\nend"), "Q.new.get", "Q#get"],
  ["RJ15 a rescue", J.("#{ARMS}def get\n  raise ArgumentError if free\n  one\nrescue ArgumentError\n  two\nend"), "Q.new.get", "Q#get"],
  ["RJ16 an or", J.("#{ARMS}def get(c = nil) = ((c ? one : nil) || two)[:b]"), "Q.new.get", "Q#get"],
  ["RJ17 a type parameter that both solve", J.("#{ARMS}def get = [1].inject(one) { |_, _| two }"), "Q.new.get", "Q#get"],
  ["RJ18 its key", J.("#{ARMS}def get = [1].inject(one) { |_, _| two }[:b]"), "Q.new.get", "Q#get"],
  ["RJ19 hashes of a free key and a free value", J.("def one = { free => \"s\" }\ndef two = { a: 1 }.to_h { |k, _| [k, free] }\ndef get(c = false) = (c ? one : two).values.first"), "Q.new.get", "Q#get"],
  ["RJ20 an update of the join", J.("#{ARMS}def get(c = false) = (c ? one : two).merge(b: 2)[:b]"), "Q.new.get", "Q#get"],
  ["RJ21 taken apart", J.("#{ARMS}def get(c = false)\n  (c ? one : two) => { b: }\n  b\nend"), "Q.new.get", "Q#get"],
  ["RJ22 a proc of either", J.("def one = ->(x) { free }\ndef two = ->(x) { 1 }\ndef get(c = true) = (c ? one : two).call(1)"), "Q.new.get", "Q#get"],
  ["RJ23 an instance variable", J.("#{ARMS}def initialize = @kept = free ? two : one\ndef get = @kept[:b]"), "Q.new.get", "Q#get"]
].freeze
