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

  def test_test_selection_keeps_the_historical_regressions_even_on_an_unrelated_edit
    paths = %w[lib/sigfactory/interfaces.rb test/reflect_test.rb]
    files = %w[test/definitions_test.rb test/contract_types_test.rb test/interfaces_shop_test.rb test/reflect_test.rb test/booted_contracts_test.rb]
    assert_equal files.take(4), CIImpact.tests(paths, files, JSON.parse(File.read("test/times.json")))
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
end
