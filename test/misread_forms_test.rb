# frozen_string_literal: true

require "test_helper"

# The forms that the checkers read in another way than Ruby: which defs hold
# one, and which lines carry a value in them.
class MisreadFormsTest < Minitest::Test
  def scan(text) = Sigfactory::MisreadForms.scan(text)

  def test_a_block_that_spreads_an_array_in_another_way
    text = "def get(rows)\n  @last = rows.map { |key, value = 2| value }\n  keep(1)\nend\n"
    found = scan(text)
    assert_equal({ 1 => "it holds a block with a default beside another parameter on line 2, which the checker reads in another way than Ruby" }, found.defs)
    assert_equal Set[2, 3], found.lines
    [
      "a { |b = 1, c| c }", "a { |b = 1, c = 2| c }", "a { |b, c = 1, *d| c }", "a { |b = 1, *c| c }", "a { |b,\n  c = 1| c }", "a { |b, c: 1| b }", "a { |b, c:| b }", "a { |b, **c| b }", "a { |b = 1, c: 1| b }",
      "super { |b, c = 1| c }", "super() { |b, c: 1| b }", "a(&->(b) { b })", "a(&(->(b) { b }))", "a(&lambda { |b| b })", "a & 1; b(& ->(c) { c })", "a { |(b)| b }", "a { |(b); c| b }", "a do |\n (b)\n| b end", "lambda { |(b)| b }", "super { |(b)| b }", "a { | # one\n(b)| b }", "a { |( # one\nb)| b }"
    ].each { |line| assert_equal [2], scan("\ndef get(x) = (#{line})").defs.keys, line }
  end

  def test_the_other_blocks_read_the_same
    [
      "a { |b| b }", "a { |b = 1| b }", "a { |b, c| c }", "a { |b, *c| c }", "a { |b, (c, d)| c }", "a { |(b), c| c }", "a { |(b, c)| c }", "a { |(b, *)| b }", "a { |(*b)| b }", "a || (b)", "a { |b, c, d: 1| c }", "a { |*b, c: 1| b }", "a { |b; c| b }", "a { |b, &c| b }", "a { |c: 1| c }", "a { b = 1 || 2 }",
      "lambda { |b, c = 1| c }", "define_method(:x) { |b, c = 1| c }", "->(b, c = 1) { c }", "a(&-> { 1 })", "a(&b)", "a(&:b)", "a(b, ->(c) { c })"
    ].each { |line| assert_empty scan("def get(x) = (#{line})").defs, line }
    assert_empty scan("def get = a { |b, c = ").defs
  end

  def test_the_value_of_a_multiple_assignment
    ["a, b = x", "c = (a, b = x)\nc", "(a, b = x) ? 1 : 2", "a, b = x if x", "[1].map { a, b = x }", "begin\n  a, b = x\nensure\n  1\nend", "case x\nwhen 1 then a, *b = x\nend", "@a, @b = x", "(a, b), c = x", "return (a, b = x)"].each do |body|
      assert_equal ["it takes the value of a multiple assignment on line #{body.start_with?("begin", "case") ? 3 : 2}, which the checker reads in another way than Ruby"], scan("def get(x)\n#{body}\nend").defs.values, body
    end
    ["a, b = x\na", "a, b = 1, 2", "a, b = *x", "[1].each { a, b = x }", "while x do a, b = x end", "begin\n  1\nensure\n  a, b = x\nend", "a = x"].each { |body| assert_empty scan("def get(x)\n#{body}\nend").defs, body }
    # What a def ends with is its value, and no write in it holds it.
    assert_equal [Set.new, Set[2]], ["@a, @b = x", "@c = (@a, @b = x)"].map { scan("def get(x)\n#{_1}\nend").lines }
    assert_empty scan("def initialize(x)\n  @a, @b = x\nend\ndef pair=(x)\n  @a, @b = x\nend\nc, d = 1").defs
  end

  def test_a_local_written_in_the_value_of_a_safe_write
    { "||=" => "order&.note ||= (kept = 1)", "&&=" => "order&.note &&= [kept = 1].first", "+=" => "order&.note += (kept, _ = 1, 2; 1)" }.each do |operator, line|
      assert_equal ["it writes a local in the value of a `#{operator}` after `&.` on line 2, which the checker reads in another way than Ruby"], scan("def get(order)\n  #{line}\n  kept\nend\n").defs.values, line
    end
    ["order.note ||= (kept = 1)", "order&.note ||= 1", "order&.note = (kept = 1)"].each { |line| assert_empty scan("def get(order) = (#{line})").defs, line }
  end

  def test_block_locals_can_still_be_nil
    ["[1].map { |v; x| x }.first", "[1].then { |v; x| x }", "->(v; x) { x }.call(1)",
     "[1].map { |v; x| [2].map { x }.first }.first", "[1].map { |v; x| x = v if false; x }.first"].each do |expr|
      ["x&.to_s and return 0; y", "y&.to_s and return 0; x"].each do |tail|
        assert_equal [1], Sigfactory::MisreadForms.scan("def get(x); y = #{expr}; #{tail}; end").defs.keys, expr
      end
    end
  end

  def test_copies_follow_captured_variables_but_not_block_parameters
    defs = ->(expr) { Sigfactory::MisreadForms.scan("def get(x); y = #{expr}; x&.to_s and return 0; y; end").defs.keys }
    ["[1].map { |x| x }", "[1].map { |x| [2].map { x } }", "[1].then { |x| x.first }",
     "[1].map { |v; x| x = v; x }", "->(x) { x }.call(1)"].each { |expr| assert_empty defs.call(expr), expr }
    ["[1].map { |v| x }", "[1].map { |v| [2].map { x } }", "x.then { |x| x }",
     "[x].map { |x| x }", "->(v) { x }.call(1)"].each { |expr| assert_equal [1], defs.call(expr), expr }
  end

  def test_safe_writes_report_the_assignment_operator
    %w[+= -= *= /= %= **= &= |= ^= <<= >>= ||= &&=].each do |operator|
      line = "order&.count #{operator}"
      found = scan("def update(order) = (#{line} (kept = 1))")
      assert_includes found.defs.fetch(1), "`#{operator}`"
      assert_empty scan("def update(order) = (#{line} 1)").defs
    end
  end

  def test_a_receiver_read_through_another_name
    defs = ->(body) { Sigfactory::MisreadForms.scan("def get(x); #{body}; end").defs.keys }
    ["x.itself", "[x].first", "{ k: x }.fetch(:k)", "x.then { |v| v }", "x.tap {}", "[x].last",
     "x.yield_self { _1 }", "x.public_send(:itself)", "x.method(:itself).call", "[x][0]"].product(["y = ", "y, = ["]).each do |via, prefix|
      copy = "#{prefix}#{via}#{"]" if prefix.end_with?("[")}"
      assert_equal [1], defs.call("#{copy}; x&.to_s and return 0; y"), copy
      assert_equal [1], defs.call("#{copy}; y&.to_s and return 0; x"), copy
      assert_empty defs.call("#{copy}; y&.to_s and return 0; 2"), copy
    end
    ["*, y, z = [x]", "a, *, y, z = [1, x]", "a, *rest, y, z = [1, x]", "*, y, z = [*xs, x]"].each do |copy|
      assert_equal [1], defs.call("#{copy}; x&.to_s and return 0; y"), copy
      assert_equal [1], defs.call("#{copy}; y&.to_s and return 0; x"), copy
    end
    ["*, y, z = [x]", "a, *, y, z = [1, x]", "*, y, z = [x, 2]"].each do |copy|
      assert_empty defs.call("#{copy}; x&.to_s and return 0; z"), copy
    end
    ["y, *rest = [x, 2]", "*, y = [2, x]", "_, *, y = [1, 2, x]", "y, * = [x, *xs]", "*, y = [*xs, x]",
     "y = begin; x; end", "y = (x if true)", "y = (x unless false)", "y = true ? x : 2", "y = (false || x)"].each do |copy|
      assert_equal [1], defs.call("#{copy}; y&.to_s and return 0; x"), copy
      assert_equal [1], defs.call("#{copy}; x&.to_s and return 0; y"), copy
    end
    ["y, *rest = [2, x]", "*, y = [x, 2]", "y = begin; x; 2; end"].each do |copy|
      assert_empty defs.call("#{copy}; x&.to_s and return 0; y"), copy
    end
    ["y = (x)", "y = ((x))", "y = (z = x)", "y = z = (x)", "y, = [x]", "_, y = nil, x",
     "(y, _), = [[x, 2]]", "y, z = (x), 1", "y = (1; x)", "@a = x; y = @a"].each do |copy|
      assert_equal [1], defs.call("#{copy}; y&.to_s and return 0; x"), copy
      assert_equal [1], defs.call("#{copy}; x&.to_s and return 0; y"), copy
      assert_empty defs.call("#{copy}; x&.to_s and return 0; 2"), copy
    end
    ["y = x; y&.to_s and return 0; x", "y = x; x&.to_s and return 0; y", "(y = x)&.to_s and return 0; y",
     "y = x; z = y; z&.to_s and return 0; x", "y = x; z = y; x&.to_s and return 0; z",
     "x&.to_s and return 0; { x: }[:x]", "x&.to_s and (case @a when 1 then return 0 else return 1 end); x",
     "self.top&.to_s and return 0; top", "top()&.to_s and return 0; top", "top&.to_s and return 0; @top",
     "@top&.to_s and return 0; top"].each { assert_equal [1], defs.call(_1), _1 }
    ["y = 2; x&.to_s and return 0; y", "x&.to_s and return 0; @x", "x&.to_s and (case @a when 1 then return 0 end); x"].each { assert_empty defs.call(_1), _1 }
  end

  def test_a_local_read_after_a_chain_of_three_terms
    defs = ->(guard) { Sigfactory::MisreadForms.scan("def got(x); #{guard}; x; end").defs.keys }
    ["1", "0", "x", "x.size"].product(["return 4 if true", "raise unless false", "4", "4 if true", "nil"]).each do |middle, last|
      assert_equal [1], defs.call("x&.size and #{middle} and (#{last})")
      assert_empty defs.call("other&.size and #{middle} and (#{last})")
    end
    %w[true false nil].each { assert_empty defs.call("x&.size and #{_1} and (return 4 if true)") }
    assert_empty Sigfactory::MisreadForms.scan("def got; @x&.size and 1 and (return 4 if true); @x; end").defs
  end

  def test_an_exit_after_a_safe_call_with_the_receiver_read_after
    defs = ->(lines) { Sigfactory::MisreadForms.scan("def got(top)\n  #{lines.join("\n  ")}\nend\n").defs.keys }
    ["top&.succ and return 0", "top&.succ && (return 0)", "(top&.succ&.succ) and raise 'a'", "a = top&.succ and return 0", "top&.succ.zero? and return a",
     "top&.succ and begin return 0 end", "not((top&.size and x = 1)) or return 0", "!((top&.size and x = 1)) || (return 0)",
     "top&.succ and (true ? (return 1) : (return 2))", "top&.succ and (raise rescue (return 1))",
     "top&.succ and @b = 1 and return", "(top)&.succ and (false or return)", "top&.succ(\n) and return"].each do |line|
      assert_equal [1], defs.([line, "top"]), line
      assert_empty defs.([line, "7"]), line
    end
    ["top.succ and return 0", "top&.succ and puts", "return 0 if top&.succ"].each { |line| assert_empty defs.([line, "top"]), line }
    assert_equal [1], defs.(["loop { return top if done?; top&.succ and next }"])
  end

  # Ruby takes an object with no `to_ary` whole, and the checkers call `to_a`.
  def test_a_variable_that_takes_a_value_apart_which_nothing_shows_to_be_an_array
    gives = lambda do |type|
      Sigfactory::Parameters::Call.new(path: "a.rb", line: 2, name: "pair", kind: "typed", receiver: nil, receiver_type: nil, reached: [], arguments: [], keywords: {}, spread: nil, gives: type)
    end
    lines = ->(body, *types) { Sigfactory::MisreadForms.spread("def get(x)\n#{body}\nend", types.map(&gives)).lines.to_a }
    ["@a, @b = { x: 1 }", "@a, b = 1..2", "*@a = nil", "a, (@b, c) = 1, { x: 1 }", "a, (@b, c) = *x, x", "x.a, b = 1..2", "x[0], b = 1..2", "@a, b = x"].each { assert_equal [2], lines.(_1), _1 }
    assert_equal [3], lines.("a,\n@b = x")
    ["@a, @b = 1, { x: 1 }", "@a, @b = *x", "a, b = x", "a, (@b, c) = 1, [2, 3]", "@a = x"].each { assert_empty lines.(_1), _1 }
    ["::Array[::Integer]", "[::Integer, ::String] | nil", "::Array[::Integer] | [::Integer]"].each { assert_empty lines.("@a, @b = pair", _1), _1 }
    [["::Hash[::Symbol, ::Integer]"], ["::Array[::Integer] | ::Range[::Integer]"], ["untyped"], [nil], ["::Array[::Integer]", "::Range[::Integer]"], []].each { assert_equal [2], lines.("@a, @b = pair", *_1), _1.inspect }
    assert_equal [2], lines.("@a, (@b, @c) = pair", "::Array[::Hash[::Symbol, ::Integer]]")
  end

  # A `Hash[pairs]` in no def gives the lines alone.
  def test_a_hash_made_of_pairs_by_the_call_the_checker_found
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 2, name: "[]", kind: "typed", receiver: "Hash", receiver_type: "singleton(::Hash)", reached: ["::Hash.[]"], arguments: [], keywords: {}, spread: nil)
    hashes = ->(line, row = call) { Sigfactory::MisreadForms.hashes("def get(rows)\n  @a = #{line}\nend", [row]) }
    assert_equal({ 1 => "it calls `Hash[]` with one value on line 2, which the checker reads in another way than Ruby" }, hashes.call("Hash[rows]").defs)
    assert_equal Set[2], hashes.call("Hash[rows]").lines
    ["kind[rows]", "Hash.[](rows)", "Hash[*rows]"].each { assert_equal [1], hashes.call(_1).defs.keys, _1 }
    ["Hash[1, 2]", "Hash[a: 1]", "Hash[{ a: 1 }]", "Hash[]", "rows.to_h"].each { assert_empty hashes.call(_1).defs, _1 }
    assert_empty hashes.call("rows[1]", call.with(reached: ["::Array#[]"])).defs
    assert_equal [{}, Set[2]], Sigfactory::MisreadForms.hashes("\n@a = Hash[rows]", [call]).then { [_1.defs, _1.lines] }
  end
end
