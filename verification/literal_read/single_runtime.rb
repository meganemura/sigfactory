# frozen_string_literal: true

require "test_helper"
require "open3"

class LiteralRuntime < Minitest::Test
  def run_pair(baseline, candidate, expression, expected)
    original = Module.new
    simulation = Module.new
    [original, simulation].zip([baseline, candidate]).each do |mod, file|
      mod.module_eval(File.read(File.join(__dir__, "#{file}_shop_cases.rb")))
    end
    writes = original.const_get(:SHOP).fetch("write")
    assert_equal writes, simulation.const_get(:SHOP).fetch("write").except("sig/experiment.rbs")
    assert_equal original.const_get(:CASES), simulation.const_get(:CASES)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      writes.each { |path, text| Probe.write(root, path, text) }
      code = <<~CODE
        require_relative "config/environment"
        Rails.application.eager_load!
        p #{expression}
      CODE
      out, err, status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", code, chdir: root) }
      assert status.success?, err
      assert_equal expected, out.lines.last.strip
    end
  end

  def test_fallback
    run_pair("single", "single_candidate", "[SingleProbe::BEFORE, SingleProbe.minutes]", "[:early, 90]")
  end

  def test_outer_module
    run_pair("outer", "outer_candidate", "[Math::Probe::BEFORE, Math::Probe.read, Math::Probe.method(:const_missing).owner]", [Math::PI, 90, Module].inspect)
  end

  def test_shadow
    run_pair("scope", "model", "[ScopeProbe::BEFORE, ScopeProbe::Reader.limit, ScopeProbe::Reader.explicit, ScopeProbe::Reader.control]", "[90, :shadow, 90, 90]")
  end
end
