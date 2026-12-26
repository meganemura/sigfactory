# frozen_string_literal: true

# A list that a method of a class's own object changes. The control is the
# same body in an instance method, which is untyped.
wrap = {
  "an instance method" => ["class Q\n  def get\nBODY\n  end\nend\n", "Q.new.get", "Q#get"],
  "def self" => ["class Q\n  def self.get\nBODY\n  end\nend\n", "Q.get", "Q.get"],
  "class << self" => ["class Q\n  class << self\n  def get\nBODY\n  end\n  end\nend\n", "Q.get", "Q.get"],
  "a module's def self" => ["module Q\n  def self.get\nBODY\n  end\nend\n", "Q.get", "Q.get"],
  "extend self" => ["module Q\n  extend self\n  def get\nBODY\n  end\nend\n", "Q.get", "Q#get"]
}
bodies = {
  "split" => "x = \"a b\".split\n    x << 1\n    x.last",
  "a literal" => "x = [\"a\"]\n    x << 1\n    x.last",
  "a hash" => "x = { a: 1 }\n    x[:b] = \"s\"\n    x[:b]",
  "an alias" => "x = \"a b\".split\n    y = x\n    y << 1\n    x.last"
}
CASES = wrap.flat_map do |kind, (text, run, key)|
  bodies.map { |name, body| ["#{kind}, #{name}", text.sub("BODY", "    #{body}"), run, key] }
end.freeze
