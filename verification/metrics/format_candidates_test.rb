# frozen_string_literal: true

require "minitest/autorun"
require_relative "format_candidates"

class FormatCandidatesTest < Minitest::Test
  def count(*arms)
    FormatCandidates.count(arms.map { "def index; respond_to { |f| #{_1} }; end" })
  end

  def test_an_indirect_registration_is_not_a_format
    assert_equal 5, count('f.instance_exec { html { 42 }; "x" }', "f.html { |v| v.phone }",
                          "f.html { f.json }", "f.html { next 1 }", "f&.html")[:other]
  end

  def test_any_fallback_in_the_block_counts_once
    assert_equal({ other: 0, fallback: 2, with_render: 1, without_render: 1 },
                 count("f.html { render :show }; f.json { render json: data }",
                       "f.html { render **opts }", "f.html { render :show }", "f.rss"))
  end

  def test_parse_failure_cannot_shrink_the_inventory
    assert_raises(RuntimeError) { FormatCandidates.count(["def index("]) }
    assert_equal 0, FormatCandidates.count(["def index; respond_to { |f| f.html }; nil; end"]).values.sum
  end
end
