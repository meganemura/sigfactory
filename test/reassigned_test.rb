# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/reassigned"

# Which defs read a local that is written again where the checker does not
# follow the write: in a block, a lambda, a loop, a rescue, an ensure, or a
# begin that a retry runs again.
class ReassignedTest < Minitest::Test
  def defs(text) = Sigfactory::Reassigned.defs(text)

  def test_optional_defaults_can_write_only_when_omitted
    scan = Sigfactory::Reassigned.scan(<<~RUBY)
      def pack(label:, other: (label = 1))
        copy = label
        @copy = relay(copy)
      end
    RUBY
    assert_equal [1], scan.defs
    assert_includes scan.lines, 3
    assert_empty Sigfactory::Reassigned.followed(scan.checks, {}, Set.new)
    assert_equal [1], defs("def pack(x, y = (x = 1)) = x")
    assert_equal [1], defs("def pack(x, y = (x ||= 1)) = x")
    assert_equal [1], defs("def pack(x, y = (x, z = [1, 2])) = x")
    assert_equal [1], defs("def pack(x, y = [1].each { |i| x = i }) = x")
    assert_empty defs("def pack(x, y = [1].each { |i| i = 2 }) = x")
    assert_empty defs("def pack(x, y = 1) = x")
    assert_empty defs("def pack(x:, y: x.to_s) = x")
  end

  # A target on a line of its own holds the value as a plain write does.
  def test_a_multiple_assignment_carries_a_local_to_the_line_of_each_target
    text = "def get(list)\n  y = nil\n  list.each { |i| y = i }\n  @a,\n    @b = y, 1\n  @c = 1\nend\n"
    lines = Sigfactory::Reassigned.scan(text).lines
    assert_includes lines, 4
    assert_includes lines, 5
    refute_includes lines, 6
  end

  def test_a_parameter_was_written_before_the_def_ran
    assert_equal [1], defs("def add(price, items) = (items.each { price = _1 }; price)")
    assert_equal [1], defs("def add(price: 1) = (begin; ring; rescue => price; end; price)")
    assert_equal [1], defs("def add((price, _)) = (while price; keep(price); price = 'x'; end)")
    assert_empty defs("def add(price) = (price = 2; price)")
    # No type of a write says what a caller gave.
    scan = Sigfactory::Reassigned.scan("def add(price, items) = (items.each { price = 1 }; price)")
    assert_equal [nil], scan.checks.map(&:first)
  end

  def test_a_pattern_and_a_named_capture_write_past_the_checker
    assert_equal [1], defs("def get(cart) = (item = 1; cart => {item:}; item)")
    assert_equal [1], defs("def get(cart) = (item = 1; cart in [item]; item)")
    assert_equal [1], defs("def get(cart) = (item = 1; case cart; in {item:} then nil; end; item)")
    assert_equal [1], defs("def get(cart) = (item = 1; /(?<item>x)/ =~ cart; item)")
    assert_empty defs("def get(cart) = (cart => {item:}; item)")
    assert_empty defs("def get(cart) = (/(?<item>x)/ =~ cart; item)")
    assert_equal [1], defs("def get(cart) = (item = 1; case cart; in Cart then item = 2; end; item)")
    assert_equal [1], defs('def get(cart) = (item = 1; "#{item = cart}"; item)')
    assert_equal [1], defs("def get(cart) = (item = 1; case 1; when (item = cart) then 2; end; item)")
    assert_empty defs("def get(cart) = (item = 1; case cart; when 1 then item = 2; end; item)")
  end

  # The def around them runs these writes, and no checker reads them there.
  def test_a_write_in_the_receiver_of_a_def_and_in_a_block_argument_counts
    assert_equal [1], defs("def get(cart) = (item = 1; def (item = cart).x = 1; item)")
    assert_equal [1], defs("def get(cart) = (item = 1; class << (item = cart); end; item)")
    assert_equal [1], defs("def get(cart) = (item = 1; keep(&(item = cart; nil)); item)")
    assert_empty defs("def get(cart) = (item = 1; def cart.x = (item = 1); keep(&cart); item)")
  end

  def test_a_blocks_own_local_is_held_as_the_defs
    assert_equal [1], defs("def get(items) = items.each { |item| 2.times { item = 'x' }; keep(item) }")
    assert_equal [1], defs("def get(items) = items.each { |i| item = 1; 2.times { item = 'x' }; keep(item) }")
    assert_empty defs("def get(items) = items.each { |i| item = 1; item = 'x'; keep(item) }")
    # Two blocks may each hold a local of one name.
    assert_empty defs("def get(items) = (items.each { |i| item = i; keep(item) }; items.each { |i| item = 1; keep(item) })")
    assert_empty defs("def get(items) = items.each { |i| while i; item = 1; end; keep(item) }")
  end

  def test_conditional_writes_in_closure_parameters_hold_the_enclosing_def
    text = <<~RUBY
      def get
        f = ->(label, other = (label = 1)) { label }
        @copy = relay(f.call("s", 0))
      end
    RUBY
    scan = Sigfactory::Reassigned.scan(text)
    assert_equal [1], scan.defs
    assert_equal Set[1, 2, 3, 4], scan.lines
    assert_empty Sigfactory::Reassigned.followed(scan.checks, {}, Set.new)
    assert_equal [1], defs('def get = [["s", 0]].map { |x, y = (x = 1)| x }.first')
    assert_equal [1], defs("def get = ->(x:, y: (x ||= 1)) { x }")
    assert_equal [1], defs("def get = items.map { |x| ->(y = (x = 1)) { x } }")
    assert_equal [1], defs("def get(f = ->(x, y = (x = 1)) { x }) = f")
    assert_empty defs("def get = items.map { |x, y = 1| x }")
    assert_empty defs("def get = ->(x, y = x.to_s) { y }")
    assert_empty defs("def get = items.map { |x| x = 1; x }")
  end

  # A block that the call gives less than it takes: the checkers read nil there.
  def test_a_default_of_a_block_parameter_that_is_read_counts
    ['[1].each { |a, b = "s"| return b }', '1.then { |a = "s"| a }', "[1].map { |a, b = 1| [b].each { p b } }"].each { assert_equal [1], defs("def get = #{_1}"), _1 }
    ["[1].map { |a, b = 1| a }", "->(a, b = 1) { b }", "[1].map { |a, b| b }"].each { assert_empty defs("def get = #{_1}"), _1 }
  end

  # The checkers join what the local held before a body with a rescue and what
  # the last write in it gave.
  def test_a_write_that_a_rescue_may_leave_as_the_last_counts
    write = ->(column, line, type) { [[line, column], Sigfactory::Reassigned::LocalWrite.new(path: "a.rb", line:, column:, name: "x", type:)] }
    [["x = nil", "begin", "  x = 's'", "  bad", "  x = 1", "rescue", "end", "x"], ["x = nil", "(", "  x = 's'", "  bad", "  x = 1", ") rescue nil", "x"]].each do |body|
      scan = Sigfactory::Reassigned.scan("def get\n#{body.join("\n")}\nend\n")
      assert_equal [1], scan.defs
      kept = ->(first, last) { Sigfactory::Reassigned.followed(scan.checks, [write.(0, 2, "nil"), write.(2, 4, first), write.(2, 6, last)].to_h, Set.new).any? }
      assert kept.("::Integer", "::Integer")
      assert kept.("nil", "(::Integer | nil)")
      refute kept.("::String", "::Integer")
      refute kept.("untyped", "untyped")
    end
    assert_equal [1], defs("def get\n  x = 's'\n  bad\n  x = 1\nrescue\n  x\nend")
    ["x = nil\nbegin\nx = 1\nrescue\nend\nx", "x = 's'\nx = nil\nbegin\nx = 1\nrescue\nx = 2\nend", "x = 's'\nx = 1\nbad rescue x"].each { assert_empty defs("def get\n#{_1}\nend"), _1 }
  end

  # After `x = one`, the checkers read `x ||= two` as `x = two`.
  def test_a_write_that_may_keep_the_value_before_it_counts
    ["x = one\nx ||= 's'\nx", "x = one\nx &&= 's'\nx", "x = 1 if on\nx ||= 's'\nx"].each { assert_equal [1], defs("def get\n#{_1}\nend"), _1 }
    assert_equal [1], defs("def get(x)\nx ||= 's'\nend")
    ["x ||= 's'\nx", "x = 1\nx += 2\nx"].each { assert_empty defs("def get\n#{_1}\nend"), _1 }

    write = ->(line, type) { [[line, 0], Sigfactory::Reassigned::LocalWrite.new(path: "a.rb", line:, column: 0, name: "x", type:)] }
    stands = ->(operator, first, last) { Sigfactory::Reassigned.followed(Sigfactory::Reassigned.scan("def get\nx = one\nx #{operator} two\nx\nend").checks, [write.(2, first), write.(3, last)].to_h, Set.new).any? }
    assert stands.("||=", "(::String | nil)", "::String")
    refute stands.("||=", "(::Integer | nil)", "::String")
    refute stands.("||=", "bool", "::String")
    assert stands.("&&=", "::Integer", "::String")
    refute stands.("&&=", "(::Integer | nil)", "::String")
    refute stands.("||=", "untyped", "::String")
  end

  # The checkers leave a branch that does not come to its end out of what the
  # local holds in the rescue.
  def test_a_write_in_a_branch_that_may_not_end_counts_before_a_rescue
    ["if on\nx = 's'\nraise\nend", "on && (x = 's'; stop)", "on ? (x = 's'; raise) : 1", "case on\nwhen 1\nx = 's'\nstop!\nend"].each do |body|
      assert_equal [1], defs("def get(on)\nx = 1\nbegin\n#{body}\nrescue\nreturn x\nend\n2\nend"), body
    end
    # The call comes before the write, and the branch goes on to its end.
    assert_empty defs("def get(on)\nx = 1\nbegin\nif on\nbad\nx = made(2)\nend\nrescue\nreturn x\nend\n2\nend")
    assert_empty defs("def get(on)\nx = 1\nif on\nx = 's'\nraise\nend\nx\nend")
  end

  def test_a_local_written_again_in_a_block_counts
    assert_equal [1], defs(<<~RUBY)
      def last(items)
        found = nil
        items.each { |item| found = item }
        found
      end
    RUBY
  end

def test_a_multiple_assignment_from_a_value_that_is_no_array_literal_counts
  assert_equal [1, 6], defs(<<~RUBY)
    def sized(text)
      name, size = text.scan(/(.+)-(\d+)/).first
      size = size.to_i
      [name, size]
    end
    def nested(pair)
      (first, *rest), last = pair
      rest
    end
    def swapped(a, b)
      a, b = b, a
      [a, b]
    end
    def unread(pair)
      x, y = pair
      nil
    end
  RUBY
end

def test_a_value_built_from_such_a_local_counts_too
    assert_equal [1], defs(<<~RUBY)
      def counted(items)
        count = 0
        items.each { count += 1 }
        [count]
      end
    RUBY
  end

  def test_a_loop_a_lambda_a_rescue_an_ensure_and_a_retry_count
    assert_equal [1, 6, 11, 20, 25], defs(<<~RUBY)
      def looped
        line = nil
        while (line = gets); end
        line
      end
      def called
        value = nil
        set = -> { value = 1 }
        value
      end
      def rescued
        value = 1
        begin
          risky
        rescue
          value = "failed"
        end
        value
      end
      def ensured
        value = 1
        begin; risky; ensure; value = 2; end
        value
      end
      def retried
        tries = 0
        begin
          tries = tries + 1
          risky
        rescue
          retry
        end
        tries
      end
    RUBY
  end

  def test_a_branch_a_block_local_a_block_parameter_and_an_unread_local_do_not_count
    assert_empty defs(<<~RUBY)
      def branched(flag)
        value = nil
        value = 1 if flag
        value
      end
      def local(items)
        items.each { |item| seen = item; seen }
      end
      def shadowed(items)
        value = nil
        items.each { |value| value = 1 }
        value
      end
      def unread(items)
        value = nil
        items.each { |item| value = item }
        nil
      end
    RUBY
  end

  def test_a_def_inside_a_def_or_a_class_is_its_own
    assert_equal [3], defs(<<~RUBY)
      def outer(items)
        value = nil
        def inner(items)
          value = nil
          items.each { |item| value = item }
          value
        end
        value
      end
    RUBY
  end
  # The writes of a local the checker typed settle it when each later one
  # is at the first one's type or a member of it, in a def with nothing
  # reported.
  def test_typed_writes_at_the_first_type_settle_a_local
    text = <<~RUBY
      def joined(items)
        text = ""
        items.each { |item| text += item }
        text
      end
    RUBY
    check = Sigfactory::Reassigned.scan(text).checks.fetch(0)
    assert_equal ["text", 2, 2], [check.name, check.first.line, check.first.column]
    assert_equal [[3, 22]], check.again.map { [_1.line, _1.column] }
    write = ->(line, column, type) { [[line, column], Sigfactory::Reassigned::LocalWrite.new(path: "a.rb", line:, column:, name: "text", type:)] }
    followed = ->(later, reported = Set.new) { Sigfactory::Reassigned.followed([check], [write.(2, 2, "(::String | nil)"), write.(3, 22, later)].to_h, reported) }
    assert_equal [check], followed.("::String")
    assert_empty followed.("::Integer")
    assert_empty followed.("untyped")
    assert_empty followed.("::String", Set[3])
  end

  # All that such a local can hold, where the checker typed each write whole.
  def test_the_types_of_the_writes_together_are_what_a_local_holds
    text = <<~RUBY
      def last(items)
        found = nil
        items.each { |item| found = item }
        found
      end
    RUBY
    check = Sigfactory::Reassigned.scan(text).checks.fetch(0)
    write = ->(line, column, type, loose = false) { [[line, column], Sigfactory::Reassigned::LocalWrite.new(path: "a.rb", line:, column:, name: "found", type:, loose:)] }
    held = ->(*writes) { Sigfactory::Reassigned.held(check, writes.to_h) }
    assert_equal "::Shop::Item | nil", held.(write.(2, 2, "nil"), write.(3, 22, "::Shop::Item"))
    assert_equal "::Integer | bool | nil", held.(write.(2, 2, "(::Integer | nil)"), write.(3, 22, "(nil | bool)"))
    assert_equal "nil", held.(write.(2, 2, "nil"), write.(3, 22, "nil"))
    assert_nil held.(write.(2, 2, "nil"), write.(3, 22, "untyped"))
    assert_nil held.(write.(2, 2, "nil"), write.(3, 22, "::Integer", true))
    assert_nil held.(write.(2, 2, "nil"), write.(3, 22, "::Array[::Integer]"))
    assert_nil held.(write.(2, 2, "nil"), write.(3, 22, "self"))
    assert_nil held.(write.(2, 2, "nil"))
    tested = Sigfactory::Reassigned.scan(text.sub("  found\nend", "  found if found\nend")).checks.fetch(0)
    assert_nil Sigfactory::Reassigned.held(tested, [write.(2, 2, "nil"), write.(3, 22, "::Integer")].to_h)
  end

  # A target among the writes, or a first write in a block, leaves no
  # first write to settle the local.
  def test_other_shapes_have_no_first_write
    firsts = Sigfactory::Reassigned.scan(<<~RUBY).checks.map { [_1.name, _1.first.nil?] }
      def inner(items)
        a = 0 while items.pop
        a = 1
        items.each { |item| a = item }
        a
      end
      def target(items)
        b = nil
        items.each { |item| b, _ = item }
        b
      end
    RUBY
    assert_equal [["a", true], ["b", true]], firsts
  end

  # The checker keeps a tested local at its narrowed type past a write in
  # a block, so a write at a member of the first type can leave the type
  # it reads: pick returns Integer where it holds "t".
  def test_a_local_a_condition_reads_has_no_first_write
    firsts = Sigfactory::Reassigned.scan(<<~RUBY).checks.map { [_1.name, _1.first.nil?] }
      def pick(xs, flag)
        x = flag ? 1 : "s"
        if x.is_a?(Integer)
          xs.each { |v| x = "t" }
          return x
        end
        0
      end
      def present(xs, y)
        w = y
        return "" unless w
        xs.each { |v| w = nil }
        w
      end
      def safe(xs, y)
        z = y
        xs.each { |v| z = nil }
        z&.size
      end
      def opened(xs)
        o = ""
        xs.each { |v| o = "a" }
        binding.local_variable_set(:o, 1)
        o
      end
      def plain(xs, flag)
        u = "" if flag
        xs.each { |v| u = "a" }
        u
      end
    RUBY
    assert_equal [["x", true], ["w", true], ["z", true], ["o", true], ["u", false]], firsts
  end

  # A later write the checker follows must hold the first write's type
  # exactly: the checker carries the last followed type into the block,
  # so `x = nil` after `x = name_or_nil` leaves nil where the block writes
  # a String.
  # Code may keep a block and run it after a write that follows it.
  def test_a_block_that_reads_a_local_before_its_last_write_counts
    defs = ->(body) { Sigfactory::Reassigned.defs("def go(given)\n#{body}\nend\n") }
    ["x = 1\nrun = -> { x }\nx = \"a\"\nrun.call", "x = 1\nkeep { given.map { x } }\nx = \"a\"", "run = proc { given }\ngiven = 1\nrun.call",
     "x = 1\nrun = -> { x }\nx += 1\nrun.call", "x = 1\nrun = -> { x }\nif given\n  x = nil\nend\nrun.call"].each do |body|
      assert_equal [1], defs.(body), body
    end
    ["x = 1\nx = 2\nrun = -> { x }\nrun.call", "x = 1\nrun = ->(x) { x }\nx = 2\nrun.call(x)", "x = 1\nrun = -> { y = x; y }\ny = 2\nrun.call + y"].each do |body|
      assert_empty defs.(body), body
    end
    # The types of the writes settle what it holds, as for the others.
    check = Sigfactory::Reassigned.scan("def go\n  x = 1\n  run = -> { x }\n  x = 2\n  run.call\nend\n").checks.first
    write = ->(line, type) { [[line, 2], Sigfactory::Reassigned::LocalWrite.new(path: "a.rb", line: line, column: 2, name: "x", type: type)] }
    followed = ->(type) { Sigfactory::Reassigned.followed([check], [write.(2, "::Integer"), write.(4, type)].to_h, Set.new) }
    assert_equal [check], followed.("::Integer")
    assert_empty followed.("::String")
  end

  def test_a_later_followed_write_holds_the_first_type_exactly
    text = <<~RUBY
      def joined(name, items)
        text = name
        text = nil
        items.each { |item| text = item }
        text
      end
    RUBY
    check = Sigfactory::Reassigned.scan(text).checks.fetch(0)
    assert_equal [[3, 2]], check.same.map { [_1.line, _1.column] }
    assert_equal [[4, 22]], check.again.map { [_1.line, _1.column] }
    write = ->(line, column, type) { [[line, column], Sigfactory::Reassigned::LocalWrite.new(path: "a.rb", line:, column:, name: "text", type:)] }
    followed = ->(same) { Sigfactory::Reassigned.followed([check], [write.(2, 2, "(::String | nil)"), write.(3, 2, same), write.(4, 22, "::String")].to_h, Set.new) }
    assert_empty followed.("nil")
    assert_equal [check], followed.("(::String | nil)")
  end

  def test_members_split_a_union_at_its_top
    assert_equal ["::String", "::Array[::Integer | nil]", "nil"], Sigfactory::Reassigned.members("::String | ::Array[::Integer | nil] | nil")
    assert_equal ["::String", "nil"], Sigfactory::Reassigned.members("(::String | nil)")
    assert_equal ["(::String | nil)", "(::Integer | nil)"], Sigfactory::Reassigned.members("(::String | nil) | (::Integer | nil)")
  end

  # A local whose write the checker typed while a part of its value is
  # untyped counts wherever it is read, and only then.
  def test_a_loose_write_counts_where_the_local_is_read
    text = <<~RUBY
      def kept(item)
        h = { "v" => 3, "f" => item }
        send_it(h["f"])
        h
      end

      def unread(item)
        h = { "v" => 3, "f" => item }
        1
      end
    RUBY
    found = Sigfactory::Reassigned.loose(text, Set[[2, 2], [8, 2]])
    assert_equal [1], found.defs
    assert_equal Set[3], found.lines
    assert_empty Sigfactory::Reassigned.loose(text, Set.new).defs
  end
  # A copy holds what the loose local holds, and the checker gives it the
  # same smaller type, so a call that reads the copy counts too.
  def test_a_copy_of_a_loose_local_is_loose
    text = <<~RUBY
      def copied(item)
        data = { d: item, c: 1 }
        copy = data
        again = copy
        note(again)
        other = 1
        note(other)
      end
    RUBY
    found = Sigfactory::Reassigned.loose(text, Set[[2, 2]])
    assert_equal [1], found.defs
    assert_equal Set[5], found.lines
    assert_equal %i[data copy again].to_set, Sigfactory::Reassigned.copied(Prism.parse(text).value.statements.body.first.body, [:data]).to_set
  end

  def test_a_copy_of_a_local_written_in_a_loop_counts
    {
      "y = x\n@v = y" => [8], "y, z = x, 1\n@v = y" => [7, 8], "x => y\n@v = y" => [8], "case x\nin y\n  @v = y\nend" => [9], "[x].each { |y|\n  @v = y }" => [7, 8], "[x].each {\n  @v = _1 }" => [7, 8],
      "[x].each {\n  @v = it }" => [7, 8], "for y in [x]\n  @v = y\nend" => [8], "y = 1\n@v = y" => []
    }.each do |rest, lines|
      found = Sigfactory::Reassigned.scan("def set(n)\n  x = 1\n  while n\n    n = n.pred\n    x = :t\n  end\n#{rest}\nend\n")
      assert_equal lines, found.lines.select { _1 > 6 }.sort, rest
    end
  end

  def test_a_local_of_a_class_body_that_a_block_closes_over
    bodies = ->(text) { Sigfactory::Reassigned.scan(text).bodies.sort }
    assert_equal [3], bodies.("class T\n  a = 1\n  setup { hand(a) }.go\n  a = 2\nend\n").grep(3)
    assert_includes bodies.("class T\n  setup do\n    a = 1\n    [1].each { a = 2 }\n    @b = a\n  end\nend\n"), 5
    assert_includes bodies.("setup do\n  a = 1\n  [1].each { a = 2 }\n  @b = a\nend\n"), 4
    assert_empty bodies.("class T\n  a = 1\n  setup { hand(a) }\n  test do\n    b = 1\n    b = 2\n    hand(b)\n  end\nend\n")
    assert_empty bodies.("class T\n  def a\n    b = 1\n    [1].each { b = 2 }\n    b\n  end\nend\n")
  end
end
