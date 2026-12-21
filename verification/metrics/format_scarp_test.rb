# frozen_string_literal: true

require "minitest/autorun"
require_relative "format_scarp"

class FormatScarpTest < Minitest::Test
  def test_rejects_incomplete_and_ambiguous_evidence
    node = FormatOutput.parse("def index; respond_to { |f| f.html { render } }; end")
    terminal = node.children.last
    calls = [terminal.children.first, terminal.children.last.children.last].map do |call|
      a, b, c, d = FormatScarp::RULE.place(call)
      { "start" => {"line" => a, "column" => b}, "end" => {"line" => c, "column" => d},
        "kind" => "typed", "method_decls" => [FormatScarp::RULE::MIME_RESPONDS], "return_type" => "untyped" }
    end
    calls.last.merge!("method_decls" => ["Controller#render"], "return_type" => "::String", "method_name" => "render")
    file = {"status" => "typed", "calls" => calls,
            "results" => [{"method_name" => "index", "start" => {"line" => 1}, "body_type" => "untyped"}]}
    assert_equal :string_candidate, FormatScarp.classify(node, file)
    calls.last["chosen_by_untyped"] = true
    assert_equal "uncertain_call", FormatScarp.classify(node, file)
    calls.last.delete("chosen_by_untyped")
    calls.last["return_type"] = "untyped"
    assert_equal "render", FormatScarp.classify(node, file)
    calls << calls.last
    assert_equal "missing_or_duplicate", FormatScarp.classify(node, file)
    calls.pop(2)
    assert_equal "missing_or_duplicate", FormatScarp.classify(node, file)
  end
end
