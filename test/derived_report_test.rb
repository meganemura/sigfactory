# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require_relative "../lib/sigfactory"

class DerivedReportTest < Minitest::Test
  def setup
    @output = StringIO.new
    @error = StringIO.new
    @cli = Sigfactory::CLI.new(stdout: @output, stderr: @error)
  end

  def test_json_records_both_denominators_and_preserves_sites
    rows = [Sigfactory::CoreObservations::Row.new(
      "ivar", "Cart", "@count", "::Integer", nil, "havoc", ["H_checker_site"], ["cart.rb:2:@count"]
    )]
    @cli.send(:print_derived, rows, json: true)
    ivar, result = @output.string.lines.map { JSON.parse(_1) }
    assert_equal [0, 1], ivar.values_at("same", "total")
    assert_equal({ "havoc" => 1 }, ivar["counts"])
    assert_equal ["cart.rb:2:@count"], ivar.dig("decisions", 0, "sites")
    assert_equal ["H_checker_site"], ivar.dig("decisions", 0, "hypotheses")
    assert_equal ["result", 0, 0], result.values_at("rule", "same", "total")
  end

  def test_text_counts_exact_matches
    rows = [Sigfactory::CoreObservations::Row.new(
      "result", "Cart", "price", "::Integer", "::Integer", "same", [], []
    )]
    @cli.send(:print_derived, rows, json: false)
    assert_includes @output.string, "result: 1/1"
    assert_includes @output.string, "Cart price: same (no named hypotheses)"
  end

  def test_other_modes_cannot_be_combined
    %w[--roots --leaks --preview --with-inputs cart.rb].each do |arg|
      refute_equal 0, @cli.run(["assumed", "--derived", arg])
    end
  end
end
