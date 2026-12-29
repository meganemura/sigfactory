# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require "tmpdir"
require_relative "../lib/sigfactory"

class DerivedReportTest < Minitest::Test
  def setup
    @output = StringIO.new
    @error = StringIO.new
    @cli = Sigfactory::CLI.new(stdout: @output, stderr: @error)
  end

  def test_json_records_both_denominators_and_preserves_sites
    rows = [Sigfactory::CoreObservations::Row.new(
      "ivar", "Cart", "@count", "::Integer", nil, "havoc", ["H_checker_site"], ["cart.rb:2:@count"], []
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
      "result", "Cart", "price", "::Integer", "::Integer", "same", [], [], ["deriveResult"]
    )]
    @cli.send(:print_derived, rows, json: false)
    assert_includes @output.string, "result: 1/1"
    assert_includes @output.string, "Cart price: same (no named hypotheses)"
    assert_includes @output.string, "[deriveResult]"
  end

  def test_fresh_report_runs_the_generated_checker_and_restores_signatures
    Dir.mktmpdir do |root|
      %w[lib config sig].each { Dir.mkdir(File.join(root, _1)) }
      File.write(File.join(root, "shop.gemspec"), "Gem::Specification.new { |s| s.name = 'shop' }")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      File.write(File.join(root, "Steepfile"), "target :lib do\n  signature 'sig'\n  check 'lib'\nend\n")
      File.write(File.join(root, "lib/shop.rb"), "class Cart; def price; 7; end; def echo(x); x; end; end\n")
      cli = Sigfactory::CLI.new(root: root, stdout: @output, stderr: @error)
      assert_equal 0, cli.run(%w[assumed --derived --json]), @error.string
      result = @output.string.lines.map { JSON.parse(_1) }.find { _1["rule"] == "result" }
      assert_equal [1, 2], result.fetch_values("same", "total")
      by_name = result.fetch("decisions").to_h { |row| [row.fetch("name"), row] }
      assert_equal "::Integer", by_name.fetch("price").fetch("derived")
      assert_equal "refused", by_name.fetch("echo").fetch("reason")
      first = @output.string.dup
      @output.truncate(0)
      @output.rewind
      cached = Sigfactory::CLI.new(root: root, stdout: @output, stderr: @error)
      assert_equal 0, cached.run(%w[assumed --derived --json]), @error.string
      assert_equal first, @output.string
      assert_empty Dir.glob(File.join(root, "sig/**/*.rbs"))
    end
  end

  def test_line_premises_are_separate_and_opt_in
    refute_equal 0, @cli.run(%w[assumed --line-premises])
    Dir.mktmpdir do |root|
      %w[lib config sig].each { Dir.mkdir(File.join(root, _1)) }
      File.write(File.join(root, "shop.gemspec"), "Gem::Specification.new { |s| s.name = 'shop' }")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      File.write(File.join(root, "Steepfile"), "target :lib do\n  signature 'sig'\n  check 'lib'\nend\n")
      File.write(File.join(root, "lib/shop.rb"), "class Cart; def price; 7; end; end\nunknown_call\n")
      report = lambda do |*args|
        output = StringIO.new
        cli = Sigfactory::CLI.new(root: root, stdout: output, stderr: @error)
        assert_equal 0, cli.run(["assumed", "--derived", *args]), @error.string
        output.string
      end
      rows = report.call("--line-premises", "--json").lines.map { JSON.parse(_1) }
      assert_equal [nil, nil, true, true], rows.map { _1["conditional"] }
      assert_equal [0, 1], rows[1].fetch_values("same", "total")
      assert_equal [1, 1], rows[3].fetch_values("same", "total")
      assert_equal ["H_line_preserves_types:lib/shop.rb:2"], rows[3]["hypotheses"]
      assert_includes report.call("--line-premises"), "H_line_preserves_types:lib/shop.rb:2"
      assert_equal rows.first(2), report.call("--json").lines.map { JSON.parse(_1) }
      assert_empty Dir.glob(File.join(root, "sig/**/*.rbs"))
    end
  end

  def test_other_modes_cannot_be_combined
    %w[--roots --leaks --preview --with-inputs cart.rb].each do |arg|
      refute_equal 0, @cli.run(["assumed", "--derived", arg])
    end
  end
end
