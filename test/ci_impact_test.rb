# frozen_string_literal: true

require "test_helper"
require_relative "ci_impact"

class CIImpactTest < Minitest::Test
  def test_shared_inputs_and_missing_evidence_keep_everything
    assert CIImpact.full?([])
    refute CIImpact.full?(CIImpact::TOOLING)
    assert CIImpact.full?(CIImpact::TOOLING + ["lib/sigfactory/assigned.rb"])
    assert CIImpact.full?(["lib/sigfactory/assigned.rb", "test/gone_test.rb"])
    %W[Gemfile.lock bin/probe test/test_helper.rb test/fixture/shop/Gemfile
       lib/sigfactory/contracts/gem/data.json lib/sigfactory/signatures.rb
       lib/sigfactory/signatures/writer.rb unknown].each do |file|
      assert CIImpact.full?([file, "test/definitions_test.rb"]), file
    end
    assert CIImpact.full?(["lib/sigfactory/assigned.rb"])
    refute CIImpact.full?(["lib/sigfactory/assigned.rb", "test/assigned_test.rb"])
  end

  def test_support_files_do_not_hide_a_change_to_the_program
    program = ["lib/sigfactory/assigned.rb"]
    with_test = program + ["test/assigned_test.rb"]
    support = %w[sig-deps/bundler.rbs .agents/skills/example/SKILL.md
                 test/probes/safe-calls/README.md verification/leaks/run.rb
                 verification/promises/Promises.lean verification/targets/keep_runs.rb]
    assert CIImpact.full?(program + support)
    refute CIImpact.full?(with_test + support)
    %w[test/test_helper.rb lib/sigfactory/reflect.rb verification/contracts/contracts_test.rb
       bin/probe test/probes/safe-calls/.probeignore].each do |input|
      assert CIImpact.full?(with_test + support + [input]), input
    end
  end

  def test_test_selection_keeps_the_historical_regressions_even_on_an_unrelated_edit
    paths = %w[lib/sigfactory/interfaces.rb test/reflect_test.rb]
    files = %w[test/definitions_test.rb test/contract_types_test.rb test/interfaces_shop_test.rb test/reflect_test.rb test/booted_contracts_test.rb]
    assert_equal files.take(4), CIImpact.tests(paths, files, JSON.parse(File.read("test/times.json")))
  end

  def test_cli_changes_keep_the_timer_diagnostic_check
    paths = %w[lib/sigfactory/cli.rb test/cli_test.rb]
    files = %w[test/rbs_progress_test.rb test/shop_test.rb]
    times = { "RbsProgressTest#test_a_closed_reader_cannot_interrupt_a_round" => 5 }
    assert_equal files.take(1), CIImpact.tests(paths, files, times)
  end

  def test_changed_topics_keep_all_cases_and_other_topics_keep_plain_examples_and_a_shop
    files = Dir["test/probes/**/*cases*.rb"].sort
    paths = %w[lib/sigfactory/workspace.rb test/probes/route-parameters/new_cases.rb]
    selected = CIImpact.probes(paths, files)
    assert_operator selected.size, :<, files.size
    assert_empty files.grep(%r{/(route-parameters|expect-owners|group-dispatch)/}) - selected
    plain, shops = files.partition { |file| !File.read(file).match?(/^SHOP\s*=/) }
    assert_empty plain - selected
    assert_equal shops.map { File.dirname(_1) }.uniq, (selected & shops).map { File.dirname(_1) }.uniq
  end

  def test_a_single_shared_file_needs_both_kinds_of_regression
    files = Dir["test/probes/**/*cases*.rb"].sort
    example = "test/probes/route-parameters/action_name_shop_cases.rb"
    CIImpact::COVERAGE.each do |library, suite|
      paths = [library, suite, example]
      assert CIImpact.full?(paths), "bin/test must stay complete"
      selected = CIImpact.pr_probes(paths, files)
      assert_operator selected.size, :<, files.size
      required = CIImpact::CRITICAL + CIImpact::DISPATCH + ["route-parameters"]
      assert_empty files.select { required.include?(File.basename(File.dirname(_1))) } - selected
      assert_empty CIImpact.probes(paths, files) - selected
      assert_empty CIImpact.pr_probes([library, suite], files)
      assert_empty CIImpact.pr_probes([library, example], files)
      %w[lib/sigfactory/workspace.rb test/test_helper.rb test/fixture/shop/Gemfile
         test/gone_test.rb bin/probe Gemfile.lock].each do |other|
        assert_empty CIImpact.pr_probes(paths + [other], files), other
      end
    end
  end
end
