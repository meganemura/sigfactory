# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/doubts/open_tests"

# Which tests of a variable lose nothing to a note that hides its nil.
class OpenTestsTest < Minitest::Test
  KEPT = {
    "asks for a value" => "take(@name.nil?)", "denies it" => "!@name", "safe call" => "x = @name&.size", "ends the def" => "@name ? 1 : 2", "ends below another" => "if ready\n  @name ? 1 : 2\nend",
    "leaves" => "x = :a\nreturn 1 unless @name\nx", "raises" => "raise \"no\" if @name.nil?\n1", "changes nothing" => "log(1) if @name\n2", "beside another" => "return unless @name && size > 1\n2"
  }.freeze

  DROPPED = {
    "and" => "@name && 1", "or" => "@name || 1", "or behind a question" => "!@name || 1", "in a local" => "x = @name && 1\nx", "writes a local" => "x = 1 unless @name\nx",
    "writes beside" => "return 1 unless @name || (x = 2)\nx", "reads what it narrows" => "y = find\nreturn y unless @name && y.nil?\n1", "asks inside" => "if @name\n  raise if y.nil?\nend\ny",
    "leaves for a value" => "x = :a\nraise \"yes\" if @name\nx", "loop" => "x = 1 while @name\nx", "case" => "case\nwhen @name then 1\nend", "break" => "loop do\n  break unless @name\n  raise if y.nil?\nend\ny",
    "memo that writes" => "@name ||= (x = 1)\nx"
  }.freeze

  def test_the_tests_that_lose_nothing = KEPT.each { |name, body| assert harmless?(body), name }

  def test_the_tests_that_lose_a_value = DROPPED.each { |name, body| refute harmless?(body), name }

  def test_no_place_loses_nothing
    assert Sigfactory::OpenTests.harmless?(Prism.parse("@name && 1").value, Set.new, {})
  end

  private

  # Every read is a test that may find a nil. A side ends where its last
  # statement leaves.
  def harmless?(body)
    tree = Prism.parse(body).value.statements
    nodes = tree.breadth_first_search_all { true }
    places = nodes.select { |node| node.respond_to?(:name) && node.name == :@name }.to_set { _1.location.start_offset }
    branches = nodes.grep(Prism::IfNode) + nodes.grep(Prism::UnlessNode)
    ends = branches.to_h do |node|
      sides = node.is_a?(Prism::IfNode) ? [node.statements, node.subsequent] : [node.else_clause, node.statements]
      [node.location.start_offset, sides.map { leaves?(_1) }]
    end
    Sigfactory::OpenTests.harmless?(tree, places, ends)
  end

  def leaves?(side)
    last = side.is_a?(Prism::StatementsNode) ? side.body.last : nil
    last.is_a?(Prism::ReturnNode) || last.is_a?(Prism::BreakNode) || (last.is_a?(Prism::CallNode) && last.name == :raise)
  end
end
