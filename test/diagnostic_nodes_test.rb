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

  def test_a_selector_can_belong_to_a_multiline_call_or_a_shorter_call_on_its_line
    project = Sigfactory::ScarpProject.allocate
    source = "x.foo(\n  y.foo\n).foo\n"
    root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("chain.rb", 1, source: source))
    parents = project.send(:parents_of, root)
    outer = root.children.first
    inner = outer.children.last
    assert_same inner, project.send(:node_of, report(4, 7, "foo"), root, parents)
    assert_same outer, project.send(:node_of, report(0, 7, "foo"), root, parents)
    selector = report(2, 5, "foo")
    selector["start"]["line"] = selector["end"]["line"] = 3
    assert_same root, project.send(:node_of, selector, root, parents)
  end

  def test_a_second_lookup_does_not_scan_one_line_calls_on_other_lines
    project = Sigfactory::ScarpProject.allocate
    buffer = Parser::Source::Buffer.new("many.rb", 1, source: "x.foo\n" * 50)
    root = Steep::Source.new_parser.parse(buffer)
    parents = project.send(:parents_of, root)
    project.send(:node_of, report(2, 5, "foo"), root, parents)
    visited = []
    project.define_singleton_method(:range_of) do |node|
      visited << node.location.expression.line
      super(node)
    end
    assert_same root.children[1], project.send(:node_of, report(2, 5, "foo"), root, parents)
    assert_empty visited.uniq - [2]
  end

  def report(first, last, name = nil)
    { "start" => { "line" => 2, "column" => first },
      "end" => { "line" => 2, "column" => last },
      "call" => { "method_name" => name } }
  end
end
