# frozen_string_literal: true

require "minitest/autorun"
require "sigfactory"

class ProjectParentTest < Minitest::Test
  def setup
    @project = Sigfactory::Project.allocate
  end

  def index(source)
    buffer = Parser::Source::Buffer.new("(shop)", 1, source: source)
    root = Steep::Source.new_parser.parse(buffer)
    @parents = @project.send(:parents_of, root)
    refute @parents.key?(root)
    @reads = []
    visit(root)
    root
  end

  def visit(node)
    @reads << node if node.type == :lvar
    node.children.grep(Parser::AST::Node).each do |child|
      assert_same node, @parents.fetch(child)
      visit(child)
    end
  end

  def test_equal_reads_belong_to_different_blocks
    first, last = index("a.map { |x| x }; b.map { |x| x }").children
    left, right = @reads
    assert_equal left, right
    refute_same left, right
    assert_same first, @project.send(:body_around, left, @parents)
    assert_same last, @project.send(:body_around, right, @parents)

    structural = @parents.to_a.to_h
    assert_same last, @project.send(:body_around, left, structural)
  end

  def test_skip_unrelated_parameter
    outer = index("a.map { |x| b.map { |y| x } }")
    read = @reads.fetch(0)
    assert_same outer.children.last, @project.send(:body_around, read, @parents)
    assert_same outer, @project.send(:binding_block, read, @parents)
  end

  def test_reassignment_blocks_fallback
    index("a.map { |x| b.map { |x| x = 3; x } }")
    assert_nil @project.send(:binding_block, @reads.fetch(0), @parents)
  end
end
