# frozen_string_literal: true

require "test_helper"

class ScopeWritesTest < Minitest::Test
  def parse(text)
    root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("calls.rb", 1, source: text))
    Sigfactory::ScarpProject.allocate.send(:parents_of, root)
  end

  def test_equal_methods_keep_separate_assignments_in_traversal_order
    parents = parse("def run(x)\n  x = 1\n  x = x + 1\n  x\nend\n" * 2)
    reads = parents.keys.select { _1.type == :lvar }.sort_by { _1.location.line }
    scopes = {}.compare_by_identity
    results = reads.map { |read| Sigfactory::OtherOverloads.writes_of(read, parents, scopes) }
    assert_equal [[3, 2], [3, 2], [8, 7], [8, 7]], results.map { |writes, _| writes.map { _1.location.line } }
    assert_equal [1, 1, 6, 6], results.map { |_, args| args.fetch(0).location.line }
    assert_same results[0].first, results[1].first
    refute_same results[0].first, results[2].first
  end

  def test_a_block_parameter_hides_only_the_name_inside_the_block
    parents = parse("x = 1\ny = 2\nx\nitems.each { |x| x + y }\nx\n")
    reads = parents.keys.select { _1.type == :lvar }.sort_by { _1.location.expression.begin_pos }
    scopes = {}.compare_by_identity
    results = reads.map { |read| Sigfactory::OtherOverloads.writes_of(read, parents, scopes) }
    assert_equal [[1], nil, [2], [1]], results.map { |result| result&.first&.map { _1.location.line } }
    assert_equal 1, scopes.size
  end
end
