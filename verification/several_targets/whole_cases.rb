# frozen_string_literal: true

# What each target takes from a value that is a list, may be none, is too short, or is no list at all.
# One plain project a form; bin/probe holds the type to Ruby's value.
VALUES = {
  "a hash" => "{ x: 1 }", "a range" => "(1..2)", "a range by a call" => "span", "a hash by a call" => "table", "nil" => "nil", "a list or nil" => "maybe", "no list" => "never", "a short list" => "[1]", "a list too short" => "short", "an empty list" => "none", "a pair" => "pair",
  "a struct" => "row", "one with to_ary" => "like", "one with to_a" => "nearly", "a word" => "\"w\"", "a set" => "Set[1, 2]", "an enumerator" => "[1, 2].each", "a list by a condition" => "@on ? [1, 2] : nil", "a hash by a condition" => "@on ? { x: 1 } : [1, 2]",
  "an or" => "(maybe || { x: 1 })", "a safe call" => "never&.first(2)", "a splat" => "[*none, 1]", "a splat alone" => "*short", "a splat of a hash" => "*table", "a partition" => "[1, 2].partition(&:odd?)", "a split" => "\"a\".split(\"-\")", "a match" => "\"a\".match(/(a)(b)?/).captures", "a divmod" => "7.divmod(2)",
  "a local" => "held", "a variable" => "@list", "a hash's list" => "{ x: [1, 2] }[:x]", "a hash's none" => "{ x: [1, 2] }[:y]", "a first" => "[[1, 2]].first", "a first of none" => "none_of_pairs.first", "a sent call" => "send(:table)", "a block's value" => "yielded { { x: 1 } }", "over lines" => "[1, 2]\n    .first(1)", "an Array call" => "Array(table)"
}.freeze
SHAPES = {
  "two" => ["@a, @b = V", "[@a, @b]"], "one and a comma" => ["@a, = V", "@a"], "a rest" => ["*@a = V", "@a"], "the last" => ["*, @a = V", "@a"], "a rest behind" => ["@b, *@a = V", "@a"], "three" => ["@a, @b, @c = V", "@c"], "nested" => ["(@a, @b), @c = V, 1", "[@a, @b]"], "a nested first" => ["(@a,), @c = V", "@a"],
  "a writer" => ["self.a, self.b = V", "@a"], "an index" => ["h = {}\n    h[:a], h[:b] = V", "h[:a]"], "a local" => ["a, b = V", "[a, b]"], "a local rest" => ["a, *b = V", "b"], "a block's" => ["1.times { @a, @b = V }", "[@a, @b]"], "a value of it" => ["x = (@a, @b = V)", "x"]
}.freeze
number = 0
forms = VALUES.flat_map do |value, code|
  SHAPES.map do |shape, (write, read)|
    next if shape == "nested" && code.start_with?("*")

    number += 1
    klass = "Wh#{number}"
    text = <<~RUBY
      class #{klass}
        Row = Struct.new(:one, :two)
        class Like
          def to_ary = [1, "a"]
        end
        class Nearly
          def to_a = [1, "a"]
        end
        #{"attr_writer :a, :b" if shape == "a writer"}
        def initialize
          @on = false
          @list = [1]
        end
        def go
          held = { x: 1 }
          #{write.sub("V", code)}
          #{read}
        end
        def yielded = yield
        def span = (1..2)
        def table = { x: 1 }
        def maybe = @on ? [1, 2] : nil
        def never = @on ? [1, 2] : nil
        def short = [1]
        def none = [1].drop(1)
        def none_of_pairs = [[1, 2]].drop(1)
        def pair = [1, "a"]
        def row = Row.new(1, "a")
        def like = Like.new
        def nearly = Nearly.new
      end
    RUBY
    ["#{value} / #{shape}", text, "#{klass}.new.go", "#{klass}#go"]
  end.compact
end
CASES = forms.sample(Integer(ENV.fetch("COUNT", forms.size.to_s)), random: Random.new(Integer(ENV.fetch("SEED", "1")))).freeze
