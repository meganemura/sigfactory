# frozen_string_literal: true

require "test_helper"

# The names that a block takes apart a row by, where the text writes the rows
# out, and the ones of a list whose length it gives.
class LiteralRowsTest < Minitest::Test
  def nodes(node) = [node, *node.compact_child_nodes.flat_map { nodes(_1) }]

  def places(text, names = nil)
    program = Prism.parse(text).value
    nodes(program).flat_map do |node|
      case node
      when Prism::CallNode then Sigfactory::LiteralRows.edits(node, program) { names || ["::Array##{_1.name}"] }
      when Prism::StatementsNode then Sigfactory::FilledTargets.edits(node) { names || [{ new: "::Array.new", times: "::Integer#times", map: "::Enumerable#map" }.fetch(_1.name) { |name| "::FactoryBot::Syntax::Methods##{name}" }] }
      else []
      end
    end.map(&:last).join
  end

  def test_only_an_inherited_call_uses_the_child_strategy
    affected = lambda do |call, override|
      program = Prism.parse(<<~RUBY).value
        class Parent
          def pair
            a, b = #{call}
            b.name
          end
        end
        class Child < Parent
          #{override}
        end
      RUBY
      send = nodes(program).find { _1.is_a?(Prism::CallNode) && _1.name.to_s.end_with?("_list", "_pair") }
      Sigfactory::FilledTargets.nil_strategy?(program, send, Sigfactory::FilledTargets.children([program.slice]))
    end
    call = "create_list(:customer, 2)"
    assert affected.call(call, "def create(*) = nil")
    assert affected.call("self.build_pair(:customer)", "def build(*) = nil")
    refute affected.call("FactoryBot.#{call}", "def create(*) = nil")
    refute affected.call(call, "def self.create(*) = nil")
    refute affected.call(call, "def create(*) = super")
    refute affected.call(call, "def build(*) = nil")
    refute affected.call(call, "def create(*) = nil; def pair = 1")
  end

  def test_children_in_other_files_must_inherit_the_caller_and_the_list
    text = "class Parent; def pair; a, b = create_list(:customer, 2); b.name; end; end"
    program = Prism.parse(text).value
    call = nodes(program).find { _1.is_a?(Prism::CallNode) && _1.name == :create_list }
    child = "class Child < Middle; def create(*) = nil; end"
    affected = lambda do |*sources|
      classes = Sigfactory::FilledTargets.children([text, child, *sources])
      Sigfactory::FilledTargets.nil_strategy?(program, call, classes)
    end
    assert affected.call("class Middle < Parent; end")
    refute affected.call("class Middle < Parent; def pair = 1; end")
    refute affected.call("class Middle < Parent; def create_list(*) = []; end")
    refute affected.call("class Middle < Parent; end", "class Child; def create(*) = super; end")
    refute affected.call("class Middle < Other; end")
    refute affected.call
  end

  def test_each_name_takes_its_place_of_the_rows
    {
      "[[\"book\", 12], [\"pen\", 3.5]].each { |name, price| 1 }" => "name=[\"\"].fetch(0);price=[0,0.0].fetch(0);",
      "[[:a, nil], [:b, /x/]].freeze.map do |name, test|\nend" => "name=[:a,:b].fetch(0);test=[nil,//].fetch(0);",
      "{ \"a\" => [1, :b], \"c\" => [2, A::B] }.each { |key, (count, name)| 1 }" => "key=[\"\"].fetch(0);count=[0].fetch(0);name=[:b,A::B].fetch(0);",
      "[[1, [2]], [3, []]].each_with_index { |(one, list), at| 1 }" => "one=[0].fetch(0);list=[[0],[]].fetch(0);",
      "rows = [[1, \"a\"]]\nrows.each { |one, two| 1 }\nrows.map { |one, two| 1 }" => "one=[0].fetch(0);two=[\"\"].fetch(0);" * 2,
      "[[1, 2, 3]].each { |one, two| 1 }" => "one=[0].fetch(0);two=[0].fetch(0);",
      "[[1, -> { 1 }], [2, order.total]].each { |one, two| 1 }" => "one=[0].fetch(0);",
      "[[1, 2], [1]].each { |one, two| 1 }" => "one=[0].fetch(0);"
    }.each { |text, expected| assert_equal expected, places(text), text }
  end

  def test_rows_that_the_text_does_not_give
    [
      "rows.each { |one, two| 1 }", "[*rows, [1, 2]].each { |one, two| 1 }", "[[*row]].each { |one, two| 1 }", "[[1, 2], row].each { |one, two| 1 }", "[].each { |one, two| 1 }",
      "[[1, 2]].each { |row| 1 }", "[[1, 2]].each_slice(2) { |one, two| 1 }", "[[1, 2]].each { |one, two = 3| 1 }", "[[1, 2]].each_with_index { |row, at| 1 }", "[[1, 2]].shuffle.each { |one, two| 1 }",
      "rows = [[1, 2]]\nrows << [3]\nrows.each { |one, two| 1 }", "rows = [[1, 2]]\nrows = [[1]]\nrows.each { |one, two| 1 }", "rows = [[1, 2]]\nrows.each { |row| row.clear }\nrows.each { |one, two| 1 }",
      "rows = [[1, 2]]\nfill(rows)\nrows.each { |one, two| 1 }"
    ].each { assert_empty places(_1), _1 }
    assert_empty places("[[1, 2]].each { |one, two| 1 }", ["::Grid#each"])
    assert_empty places("[[1, 2]].each { |one, two| 1 }", [])
  end

  # Ruby says how many a list has.
  def test_a_list_whose_length_the_text_gives
    ["Array.new(2) { 1 }", "Array.new(3, 1)", "2.times.map { 1 }", "[1, 2].map { _1 }", "%w[a b c].map(&:upcase)", "(1..2).map { _1 }", "(1...4).map { _1 }"].each do |list|
      size = eval(list).size
      fills = %w[one two three].first(size)
      assert_equal "(_filled0=)#{fills.each_with_index.map { |name, at| ";#{name}=_filled0.fetch(#{at})" }.join}", places("#{fills.join(", ")} = #{list}\n1"), list
      assert_empty places("#{[*fills, "more"].join(", ")} = #{list}\n1"), list
    end
    ["create_list(:order, 2)", "build_list(:order, 2, paid: true)", "FactoryBot.create_pair(:order)"].each { assert_includes places("one, two = #{_1}\n1"), "two=_filled0.fetch(1)", _1 }
    [
      "Array.new(count) { 1 }", "count.times.map { 1 }", "2.times.map { break }", "[*list, 1].map { 1 }", "[1, 2].select { 1 }", "(1..).map { 1 }", "create_list(:order, count)", "Grid.new(2)", "[1, 2]&.map { 1 }", "(3..1).map { 1 }"
    ].each { assert_empty places("one, two = #{_1}\n1"), _1 }
    assert_empty places("one, two = Array.new(2) { 1 }"), "no name is read after"
    assert_empty places("one, *two = Array.new(2) { 1 }\n1")
    assert_empty places("one, @two = Array.new(2) { 1 }\n1")
    assert_empty places("one, two = create_list(:order, 2)\n1", ["::Shelf#create_list"])
  end

  def test_the_check_says_what_is_left
    good = ["[[\"book\", 12], [\"pen\", 3]].each { |name, price| puts name.upcase, price.fdiv(100) }", "{ \"a\" => [1, :b] }.map { |key, (count, name)| key.upcase * count + name.name }",
            "left, right = Array.new(2) { \"x\" }\n  left.upcase + right", "one, two = %w[a b].map { |name| name.upcase }\n  one + two"]
    bad = ["[[\"book\", 12], [\"pen\", nil]].each { |name, price| price.fdiv(100) }", "[[\"book\", 12], [\"pen\", 3]].each { |name, price| name.upcsae }", "[[\"book\", 12], [3, 3]].each { |name, price| name.upcase }",
           "[[\"book\", 12], [\"pen\"]].each { |name, price| price.fdiv(100) }", "left, right = Array.new(2) { \"x\" }\n  left.upcsae + right", "one, two = %w[a b].map { |name| name[/x/] }\n  one.upcase"]
    assert_equal (good.size...(good.size + bad.size)).to_a, refused(good + bad)
  end

  private

  # The places of the bodies that a check refuses.
  def refused(bodies)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = bodies.each_with_index.map { |body, at| "def m#{at}\n  #{body}\nend\n" }
      starts = defs.each_with_object([2]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }", "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, = Shop.sigfactory(root, "check", "--no-baseline")
      out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq
    end
  end
end
