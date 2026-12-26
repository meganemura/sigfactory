# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/written_values"

# WrittenValues says which defs read a collection after they gave it to a
# writer. The probes of test/probes/written-values run writers that fill it.
class WrittenValuesTest < Minitest::Test
  def read(body, *calls) = Sigfactory::WrittenValues.of({ "a.rb" => "class Q\n  def get(jar)\n    #{body}\n  end\nend\n" }, calls)[["a.rb", 2]]

  # A call as the checker gives it, with the type of the value it writes.
  def row(name, type, line = 3)
    Sigfactory::Parameters::Call.new(path: "a.rb", line:, name:, kind: "untyped", receiver: nil, receiver_type: "untyped", reached: [], arguments: [["value", type]], keywords: {}, spread: nil)
  end

  def test_a_def_that_ends_with_the_write_of_a_literal_counts
    ["jar.list = [1]", "jar[:a] = { value: 1 }", "jar&.list = [1]", "(jar.list = [1])", "if jar\n jar.list = [1]\nend", "jar.list = (jar ? 1 : [1])", "jar.list = ([1])",
     "jar.list, other = [1], 2", "jar[0], other = [1], 2", "jar.list ||= [1]", "jar[:a] &&= [1]", "return jar.list = [1]", "x = (jar.list = [1])", "jar.map { jar.list = [1] }",
     "back(jar.list = [1])", "begin\n jar.list = [1]\nrescue\n 1\nend"].each do |body|
      assert_match(/\Ait reads the value of `.*` at line \d, a collection that the writer may have filled\z/, read(body)&.why, body)
    end
  end

  def test_a_value_that_nothing_reads_or_that_no_writer_fills_does_not
    ["jar.list = [1]\n 1", "jar.each { jar.list = [1] }", "if jar\n jar.list = [1]\nend\n 1", "jar.name = 1", "jar.name = \"a\"", "list = [1]", "@list = [1]", "jar == [1]", "a, b = [1], 2",
     "jar.list << [1]", "while jar\n jar.list = [1]\nend"].each { |body| assert_nil read(body), body }
  end

  def test_the_checker_says_which_other_values_are_collections
    assert read("jar.list = made", row("list=", "::Array[::String]"))
    assert read("jar[:a] = made", row("[]=", "(::Hash[::Symbol, ::String] | nil)"))
    assert_nil read("jar.list = made", row("list=", "::String"))
    assert_nil read("jar.list = made", row("list=", "::Array[untyped]"))
    assert_nil read("jar.list = made\n 1", row("list=", "::Array[::String]"))
    assert_nil read("jar == made", row("==", "::Array[::String]"))
  end

  def test_a_value_that_only_takes_an_element_is_not_read
    ["(jar[1] ||= []) << 2\n 3", "jar.each { |each| (jar[each] ||= []) << 2 if each }", "((jar.list = [1])) << 2\n nil"].each { |body| assert_nil read(body), body }
    ["(jar[1] ||= []) << 2", "x = (jar[1] ||= []) << 2", "((jar[1] ||= []) << 2) << 3\n 4", "back((jar[1] ||= []) << 2)\n 3", "(jar[1] ||= []).push(2)\n 3", "jar[2] << (jar[1] ||= [])\n 3",
     "jar.map { (jar[1] ||= []) << 2 }"].each { |body| assert read(body), body }
  end

  # Ruby hands the block the Hash that Hash.new makes, and its writer fills
  # nothing. Any other Hash, writer, or block may be another matter.
  def test_the_default_block_of_a_plain_hash_fills_nothing
    ["Hash.new { |made, key| made[key] = [] }", "::Hash.new { |made, key| made[key] = {} }", "@rows ||= Hash.new { |made, _| made[1] = [2] }"].each { |body| assert_nil read(body), body }
    ["Rows.new { |made, key| made[key] = [] }", "Hash.new { |_, jar| jar[1] = [] }", "Hash.new { |made, key| jar[key] = [] }", "Hash.new { |made, key| back(made[key] = []) }",
     "Hash.new { jar[1] = [] }", "Hash.new { |made, key| made.list = [] }", "Hash.new { |made, key| made = jar; made[key] = [] }", "Hash.new { |made, key| jar.each { made[key] = [] } ; made[key] = [] }"].each { |body| assert read(body), body }
    ["class Hash\n  def []=(key, given) = super(key, given << 1)\nend\n", "Q::Hash = Rows\n", "Hash.prepend(Filling)\n"].each do |other|
      text = "class Q\n  def get(jar)\n    Hash.new { |made, key| made[key] = [] }\n  end\nend\n"
      refute_empty Sigfactory::WrittenValues.of({ "a.rb" => text, "b.rb" => other }, []), other
    end
  end

  # Where the write ends the def, no other value of the def holds it.
  def test_the_lines_that_may_carry_the_value
    assert_empty read("back(1)\n jar.list = [1]").lines
    assert_empty read("if back(1)\n jar.list = [1]\nend").lines
    assert_equal Set[3], read("back(jar.list = [1])").lines
    assert_equal Set[3, 4], read("jar.list = [1] if back(1)\n back(jar.list = [2])").lines
  end
end
