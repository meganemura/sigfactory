# frozen_string_literal: true

require_relative "predicate_cases"
require "steep"
require_relative "../../../lib/sigfactory/ends/format_arms"

class FormatArmsPredicateTest < Minitest::Test
  include PredicateCases

  def test_comparison_inputs
    arms = Sigfactory::FormatArms
    each_input do |expected, match, converter|
      source = match ? "format = nil; format.html" : "format = nil; format.other"
      buffer = Parser::Source::Buffer.new("(example)", 1, source: source)
      node = Steep::Source.new_parser.parse(buffer).children.last
      if expected.nil?
        variable = node.children.first.updated(nil, [converter])
        node = node.updated(nil, [variable, :html])
      end
      observe(arms.singleton_class, :format_call?, expected) do
        arms.send(:arm, node, :format, ->(_) { nil }, ->(_) { false })
      end
    end
  end
end
