# frozen_string_literal: true

require "test_helper"
require "sigfactory/results"
require "sigfactory/block_answers"

# Which defs give back what their block gives, and which names a caller's
# block keeps from the type.
class BlockAnswersTest < Minitest::Test
  Answers = Sigfactory::BlockAnswers

  def found(text) = Answers.scan(text).map(&:last)

  def test_the_defs_that_hand_on_what_their_block_gives
    [
      "def one = yield", "def self.one = yield(1)", "def one\n  yield\nensure\n  log\nend", "def one\n  value = yield\n  log\n  value\nend", "def one = lock { yield }", "def one\n  lock do\n    log\n    yield\n  end\nend",
      "def one = @a ? yield : nil", "def one\n  return yield if @a\n  yield\nend", "def one\n  yield\n  yield\nend", "def one\n  yield\nrescue Lost\n  nil\nend", "def one\n  case @a\n  when 1 then yield\n  end\nend", "def one\n  value = yield\n  return value if @a\n  nil\nend"
    ].each { assert_equal ["one"], found(_1), _1 }
  end

  def test_a_value_that_other_code_gets_leaves_the_def_out
    [
      "def one = 1", "def one\n  yield\n  1\nend", "def one = go(yield)", "def one = yield.name", "def one = [yield]", "def one\n  value = yield\n  value << 1\n  value\nend", "def one\n  value = yield\n  keep(value)\n  value\nend", "def one\n  @a = yield\n  yield\nend",
      "def one\n  value = yield\n  value = 1 if @a\n  value\nend", "def one\n  value = yield\n  value ||= 1\n  value\nend", "def one\n  value = yield\n  value, _ = 1, 2\n  value\nend", "def one\n  value = yield\n  @a.each { value = 1 }\n  value\nend"
    ].each { assert_empty found(_1), _1 }
  end

  def test_a_def_whose_end_or_block_the_text_does_not_settle_is_left_out
    [
      "def one = lock { next 1 if @a; yield }", "def one\n  loop { break 1 }\n  yield\nend", "def one\n  yield\nensure\n  return 1\nend", "def one(&block)\n  @block = block\n  yield\nend", "def one(&)\n  two(&)\n  yield\nend", "def one\n  binding\n  yield\nend",
      "def one = -> { yield }", "def one\n  def two = 1\n  yield\nend", "def one\n  super\n  yield\nend", "def one(...)\n  yield\nend", "def one\n  yield"
    ].each { assert_empty found(_1), _1 }
  end

  def test_the_names_whose_callers_blocks_say_less_than_they_give
    assert_equal Set["a", "b", "c", "d"], Answers.refused("a { next 1; 2 }\nb { break }\nc(&go)\nd(&:name)\ne { 1 }\nf { [1].each2 { 1 } }\ng\nh { -> { next 1 } }")
  end

  def test_the_type_for_what_the_checker_prints
    { ["Given"] => "Given", ["Given", "nil"] => "Given?", ["(Given | nil)"] => "Given?", ["(Given | ::String)"] => nil, ["untyped"] => nil, ["nil"] => nil, ["::Array[Given]"] => nil, [] => nil }.each do |exits, type|
      type ? assert_equal(type, Answers.type(exits), exits) : assert_nil(Answers.type(exits), exits)
    end
  end

  def test_the_block_that_a_signature_writes
    assert_equal "{ (?) -> Given }", Answers.block("?{ (?) -> untyped }")
    assert_equal "{ (self, ::Integer) -> Given }", Answers.block("?{ (self, ::Integer) -> untyped }")
  end
end
