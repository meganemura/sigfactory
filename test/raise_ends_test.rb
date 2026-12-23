# frozen_string_literal: true

require "test_helper"

# Whether an exit that ends with raise gives no value (Workspace#raise_ends),
# through the command on a plain project: each of the two names is asked about
# over every file, then whose method the def is. test/probes/raising-ends
# holds the forms.
class RaiseEndsTest < Minitest::Test
  GATE = <<~'APP'
    class Gate
      def initialize(shut) = @shut = shut

      def pass
        raise ArgumentError, "shut" if @shut
      end

      def label
        if @shut
          fail "shut"
        else
          "open"
        end
      end
    end
  APP

  def test_an_exit_that_raises_gives_no_value
    assert_equal({ "pass" => "nil", "label" => "::String" }, results({ "lib/gate.rb" => GATE }))
  end

  def test_a_raise_of_the_apps_own_anywhere_keeps_its_exits_untyped
    own = "module Quiet\n  def raise(*) = :kept\nend\n"
    assert_equal({ "pass" => nil, "label" => "::String" }, results({ "lib/gate.rb" => GATE, "lib/quiet.rb" => own }))
    spelled = "class Quiet\n  config_accessor :raise, :fail\nend\n"
    assert_equal({ "pass" => nil, "label" => nil }, results({ "lib/gate.rb" => GATE, "lib/quiet.rb" => spelled }))
    run = "class Quiet\n  class_eval \"config_accessor :raise\"\nend\n"
    assert_equal({ "pass" => nil, "label" => "::String" }, results({ "lib/gate.rb" => GATE, "lib/quiet.rb" => run }))
  end

  # Thread#raise returns, and a Thread may include the module.
  def test_a_module_or_a_superclass_nobody_names_keeps_the_exits_untyped
    [GATE.sub("class Gate", "module Gate"), GATE.sub("class Gate", "class Gate < DelegateClass(Thread)")].each do |gate|
      assert_equal({ "pass" => nil, "label" => nil }, results({ "lib/gate.rb" => gate }))
    end
  end

  def test_the_switch_turns_the_rule_off
    assert_equal({ "pass" => nil, "label" => nil }, results({ "lib/gate.rb" => GATE }, switch: "0"))
  end

  private

  # The type each method of Gate gets, by name.
  def results(files, switch: nil)
    before = ENV.fetch("SIGFACTORY_BRANCH_ENDS", nil)
    ENV["SIGFACTORY_BRANCH_ENDS"] = switch
    Dir.mktmpdir do |root|
      File.write(File.join(root, "probe.gemspec"), "Gem::Specification.new { |s| s.name = 'probe' }")
      FileUtils.mkdir_p(File.join(root, "lib"))
      files.each { |path, text| File.write(File.join(root, path), text) }
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      rows = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods")
      rows.select { _1["owner"] == "::Gate" && %w[pass label].include?(_1["name"]) }.to_h { [_1["name"], _1["type"]] }
    end
  ensure
    ENV["SIGFACTORY_BRANCH_ENDS"] = before
  end
end
