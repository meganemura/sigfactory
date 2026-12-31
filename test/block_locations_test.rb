# frozen_string_literal: true

require "test_helper"

class BlockLocationsTest < Minitest::Test
  def test_block_body_reports_share_a_lookup_only_within_the_same_tree
    project = Sigfactory::ScarpProject.allocate
    trees = ["a { cost(x) }; b { 1 }\nc do cost(x) end\n", "a { 1 }; b { cost(x) }\nc do 1 end\n"].map do |source|
      root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("calls.rb", 1, source: source))
      [root, project.send(:parents_of, root)]
    end
    project.define_singleton_method(:tree) { |_| trees.shift }
    indexed = []
    project.define_singleton_method(:blocks_by_start) do |root, parents|
      indexed << root
      super(root, parents)
    end
    reports = [[2, 2], [1, 2]].map do |line, column|
      { "code" => "Ruby::BlockBodyTypeMismatch", "severity" => "error", "start" => { "line" => line, "column" => column } }
    end
    file = { "path" => "calls.rb", "status" => "typed", "diagnostics" => reports }
    assert_equal [2, 1], project.send(:lines_of_choice, file)
    assert_equal 1, indexed.size
    assert_empty project.send(:lines_of_choice, file)
    assert_equal 2, indexed.size
  end
end
