# frozen_string_literal: true

require "test_helper"
require "sigfactory/same_ends"
require "hegel"

# Which defs give back what they are handed, and what is written for them.
class SameEndsTest < Minitest::Test
  include Hegel::Syntax::Methods

  def found(text) = Sigfactory::SameEnds.scan(text).map { [_1.name, _1.parameter, _1.nils, _1.raises, _1.tested] }

  def test_the_defs_whose_every_exit_is_one_parameter
    {
      "def one(x) = x" => ["one", "x", false, false, false], "def one(x:) = x" => ["one", "x", false, false, false], "def self.one(a, x, b = 1, *c, d:, **e, &f) = x" => ["one", "x", false, false, false],
      "def one(x)\n  return x if x\n  nil\nend" => ["one", "x", true, false, true], "def one(x) = (x if x)" => ["one", "x", true, false, true], "def one(x)\n  return unless x\n  (x)\nend" => ["one", "x", true, false, true],
      "def one(x, y)\n  case y\n  when 1 then x\n  else raise \"no\"\n  end\nend" => ["one", "x", false, true, false], "def one(x) = x ? x : fail" => ["one", "x", false, true, true],
      "def one(x)\n  log 1\n  each { |y| y.go }\n  x\nend" => ["one", "x", false, false, false], "def one(x)\n  def two(x) = x.name\n  x\nend" => ["one", "x", false, false, false]
    }.each { |text, row| assert_equal [row], found(text), text }
  end

  def test_another_exit_another_use_or_a_write_is_left_out
    [
      "def one(x) = 1", "def one(x)\nend", "def one(x) = nil", "def one(x) = raise(\"a\")", "def one = x", "def one(x = 1) = x", "def one(*x) = x", "def one(**x) = x", "def one(&x) = x", "def one(x: 1) = x",
      "def one((x, y)) = x", "def one(x, y) = y ? x : y", "def one(x) = x || nil", "def one(x)\n  x\nrescue\n  1\nend", "def one(x)\n  return x, x if x\n  x\nend", "def one(x)\n  y = 1\n  y\nend",
      "def one(x)\n  x << 1\n  x\nend", "def one(x)\n  log(x)\n  x\nend", "def one(x)\n  @x = x\n  x\nend", "def one(x)\n  { x: }\n  x\nend", "def one(x, y = x) = x", "def one(x)\n  x if x.ok?\n  x\nend",
      "def one(x)\n  x = 1\n  x\nend", "def one(x)\n  x ||= 1\n  x\nend", "def one(x)\n  x &&= 1\n  x\nend", "def one(x)\n  x += 1\n  x\nend", "def one(x)\n  x, y = 1, 2\n  x\nend", "def one(x)\n  for x in [1] do end\n  x\nend",
      "def one(x)\n  case 1\n  in x then 2\n  end\n  x\nend", "def one(x)\n  /(?<x>a)/ =~ \"a\"\n  x\nend", "def one(x)\n  [1].each { |x| 2 }\n  x\nend", "def one(x)\n  go { x }\n  x\nend", "def one(x)\n  -> { return x }\n  x\nend",
      "def one(x)\n  go { return 1 }\n  x\nend", "def one(x)\n  binding.local_variable_set(:x, 1)\n  x\nend", "def one(x)\n  super\n  x\nend", "def one(x)\n  begin\n    1\n  rescue => x\n    2\n  end\n  x\nend", "def one(x)\n  x\n"
    ].each { assert_empty found(_1), _1 }
  end

  # RBS says that loop and sleep never return, and each may.
  def test_the_branch_with_no_value_ends_by_the_raise_or_a_return
    ["raise \"no\" unless x", "unless x\n log\n raise \"no\"\n end", "if x\n log\n else\n y ? raise(\"a\") : fail\n end", "sleep if x", "sleep if y", "loop { log }"].each { |line| refute_empty found("def one(x, y)\n #{line}\n x\nend"), line }
    ["sleep unless x", "loop { log } unless x", "log unless x", "if x\n 1\n else\n sleep\n end", "unless x\n y ? raise(\"a\") : sleep\n end", "unless x\n raise(\"a\") if y\n end", "if x\n 1\n elsif y\n sleep\n else\n raise \"a\"\n end"]
      .each { |line| assert_empty found("def one(x, y)\n #{line}\n x\nend"), line }
    refute_empty found("def one(x)\n  sleep unless x\n  return if x\n  x\nend"), "the result holds nil"
  end

  # Each def the rule takes gives the object it was handed, or nil.
  def test_the_def_gives_back_the_same_object
    exits = ["x", "nil", "return x", "return", "(x)", "(return x if x; nil)", "(x if y)", "(y ? x : nil)", "(x unless x)", "(case y when true then x end)"]
    Hegel.test do |tc|
      parts = tc.draw(arrays(sampled_from(exits), min_size: 1, max_size: 3))
      text = "def one(x, y)\n  #{parts.join("\n  ")}\nend"
      row = found(text).first
      tc.assume(row)
      place = Object.new
      place.instance_eval(text)
      [Object.new, false, nil].product([true, false]).each do |value, flag|
        got = place.one(value, flag)
        assert(got.equal?(value) || (row[2] && got.nil?), text)
      end
    end
  end

  # The switch writes them, and takes back the ones that would refuse a
  # caller that runs.
  def test_a_project_with_the_switch_on
    Dir.mktmpdir do |root|
      File.write(File.join(root, "desk.gemspec"), "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\" }\n")
      FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "config")])
      File.write(File.join(root, "lib/desk.rb"), <<~APP)
        class Desk
          def one(value) = value
          def self.key(at, value:) = (value if value)
          def spread(value) = value
          def named(value) = value
          def held(list) = (list << 1; list)
          def stopped(value) = value ? value : raise("no")
          private def seen(value) = value
          def value(up, value:) = up ? value : nil
          def go
            spread(*[1])
            [1].map(&method(:named))
            seen(1)
            one(1).succ
          end
        end
      APP
      Shop.sigfactory(root, "init")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      types = lambda do
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, err
        written = out[/^wrote a type.*$/]
        [written, *Dir[File.join(root, "sig/sigfactory/**/*.rbs")].sort.flat_map { File.readlines(_1) }.grep(/Value/).map { _1.strip.sub("?{ (?) -> untyped } ", "") }]
      end
      assert_equal [nil], types.call
      ENV["SIGFACTORY_SAME_RESULTS"] = "1"
      # Steep refuses `spread(*[1])` whatever its signature says, so the type
      # brings no new line there. `named` loses it to `map(&method(:named))`.
      assert_equal [
        "wrote a type parameter for 5 methods that give back what they are handed",
        "def one: [Value] (Value value) -> Value",
        "def spread: [Value] (Value value) -> Value",
        "def stopped: [Value] (Value? value) -> Value",
        "def value: [Value] (untyped up, value: Value) -> Value?",
        "def self.key: [Value] (untyped at, value: Value?) -> Value?"
      ], types.call
    end
  ensure
    ENV.delete("SIGFACTORY_SAME_RESULTS")
  end
end
