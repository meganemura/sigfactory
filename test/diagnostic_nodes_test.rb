# frozen_string_literal: true

require "test_helper"

class DiagnosticNodesTest < Minitest::Test
  def test_selector_and_exact_location_keep_the_identity_of_the_current_tree
    project = Sigfactory::ScarpProject.allocate
    trees = %w[first.rb second.rb].map do |path|
      buffer = Parser::Source::Buffer.new(path, 1, source: "x.foo.foo\nx.foo.foo\n")
      Steep::Source.new_parser.parse(buffer)
    end
    assert_equal(*trees)
    refute_same(*trees)
    [*trees, trees.first].each do |root|
      parents = project.send(:parents_of, root)
      outer = root.children.last
      inner = outer.children.first
      assert_same inner, project.send(:node_of, report(2, 5, "foo"), root, parents)
      assert_same outer, project.send(:node_of, report(6, 9, "foo"), root, parents)
      assert_same inner, project.send(:node_of, report(0, 5), root, parents)
      assert_nil project.send(:node_of, report(6, 9, "bar"), root, parents)
      assert_nil project.send(:node_of, report(2, 5), root, parents)
    end
  end

  def report(first, last, name = nil)
    { "start" => { "line" => 2, "column" => first },
      "end" => { "line" => 2, "column" => last },
      "call" => { "method_name" => name } }
  end
end
