# frozen_string_literal: true

# A local that the checker follows wrong, put in a collection that another
# method reads: the type of the collection stands on what the checker said of
# the local.
#
#   bin/probe --checker scarp verification/locals_again/kept.rb
row = lambda do |name, set_up, body, read = "@list", more = ""|
  text = <<~RUBY
    class Q
      def numbers = "1 2".split.map(&:to_i)
      def get
        #{set_up}
        x = 1
        [1].each { x = "a" }
        #{body}
        5
      end
      def kept = #{read}
      def ask
        get
        kept
      end
      #{more}
    end
  RUBY
  [name, { "probe.rb" => text }, "Q.new.ask", "Q#kept"]
end
CASES = [
  row.("control: a number goes in", "@list = numbers", "@list << 5"),
  row.("control: a text goes in, reported", "@list = numbers", "@list << \"a\""),
  row.("<<", "@list = numbers", "@list << x"),
  row.("push", "@list = numbers", "@list.push(x)"),
  row.("[]=", "@list = numbers", "@list[0] = x"),
  row.("concat", "@list = numbers", "@list.concat([x])"),
  row.("insert", "@list = numbers", "@list.insert(0, x)"),
  row.("fill", "@list = numbers", "@list.fill(x)"),
  row.("map!", "@list = numbers", "@list.map! { x }"),
  row.("in a block", "@list = numbers", "[1].each { @list << x }"),
  row.("in a block on another line", "@list = numbers", "[1].each do\n  @list << x\nend"),
  row.("a list made of x on another line", "@list = numbers", "y = [x]\n@list.concat(y)"),
  row.("a copy of x on another line", "@list = numbers", "y = x\n@list << y"),
  row.("a block's parameter on another line", "@list = numbers", "[x].each do |y|\n  @list << y\nend"),
  row.("a text of x on another line", "@list = \"b\".split", "y = \"\#{x}\"\n@list << y"),
  row.("a call on x on another line", "@list = numbers", "y = x.itself\n@list << y"),
  row.("a set, <<", "@list = numbers.to_set", "@list << x", "@list.to_a"),
  row.("a set, add", "@list = numbers.to_set", "@list.add(x)", "@list.to_a"),
  row.("a set, a copy on another line", "@list = numbers.to_set", "y = x\n@list.add(y)", "@list.to_a"),
  row.("a hash, []=", "@list = numbers.to_h { [_1, 1] }", "@list[1] = x"),
  row.("a hash, a key", "@list = numbers.to_h { [_1, 1] }", "@list[x] = 1"),
  row.("a hash, store", "@list = numbers.to_h { [_1, 1] }", "@list.store(1, x)"),
  row.("a hash, a copy on another line", "@list = numbers.to_h { [_1, 1] }", "y = x\n@list[1] = y"),
  row.("a list of a method", "", "made << x", "made", "def made = @made ||= numbers"),
  row.("a list of a method, a copy", "", "y = x\nmade << y", "made", "def made = @made ||= numbers"),
  row.("a list handed to a method", "@list = numbers", "put(@list, x)", "@list", "private def put(list, one) = list << one"),
  row.("a list handed to a method, a copy", "@list = numbers", "y = x\nput(@list, y)", "@list", "private def put(list, one) = list << one"),
  row.("a variable written from a copy", "@list = 1", "y = x\n@list = y"),
  row.("an argument of a private method, a copy", "", "y = x\nput(y)", "@one", "private def put(one) = @one = one"),
  row.("spread: a list, b", "@list = numbers", "a, b = \"ab\".scan(/(a)(b)/).first\n@list = [b]"),
  row.("spread: b in a copy", "@list = numbers", "a, b = \"ab\".scan(/(a)(b)/).first\nc = b\n@list = [c]"),
  row.("spread by a block", "@list = nil", "[nil, [1, 2]].each { |a, b| @list = b }"),
  row.("spread by a block, a copy", "@list = nil", "[nil, [1, 2]].each do |a, b|\n  c = b\n  @list = c\nend")
].freeze
